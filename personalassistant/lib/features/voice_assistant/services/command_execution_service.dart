import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../data/database/app_database.dart';
import '../../../data/repositories/commands_repository.dart';
import '../../../services/native_bridge_service.dart';

// ============================================================================
// RESULT TYPES
// ============================================================================

enum CommandExecutionStatus {
  success,
  failed,
  invalidInput,
  notAuthenticated,
  actionNotFound,
  actionDisabled,
  actionUnsupported,
  permissionRequired,
  specialAccessRequired,
  appApprovalRequired,
  confirmationRequired,
  confirmationRejected,
  deviceLocked,
  handlerNotRegistered,
  timeout,
  cancelled,
}

class CommandExecutionResult {
  const CommandExecutionResult({
    required this.status,
    required this.message,
    this.actionId,
    this.executionId,
    this.data,
    this.errorCode,
    this.requiresConfirmation = false,
    this.requiresPermission = false,
    this.requiresSpecialAccess = false,
    this.requiresAppApproval = false,
  });

  final CommandExecutionStatus status;
  final String message;
  final String? actionId;
  final String? executionId;
  final Map<String, dynamic>? data;
  final String? errorCode;

  final bool requiresConfirmation;
  final bool requiresPermission;
  final bool requiresSpecialAccess;
  final bool requiresAppApproval;

  bool get isSuccess =>
      status == CommandExecutionStatus.success;

  bool get isFailure => !isSuccess;

  bool get needsUserAction =>
      requiresConfirmation ||
          requiresPermission ||
          requiresSpecialAccess ||
          requiresAppApproval;

  factory CommandExecutionResult.success({
    required String message,
    required String actionId,
    String? executionId,
    Map<String, dynamic>? data,
  }) {
    return CommandExecutionResult(
      status: CommandExecutionStatus.success,
      message: message,
      actionId: actionId,
      executionId: executionId,
      data: data,
    );
  }

  factory CommandExecutionResult.failure({
    required CommandExecutionStatus status,
    required String message,
    String? actionId,
    String? executionId,
    String? errorCode,
  }) {
    return CommandExecutionResult(
      status: status,
      message: message,
      actionId: actionId,
      executionId: executionId,
      errorCode: errorCode,
    );
  }

  factory CommandExecutionResult.confirmationRequired({
    required String actionId,
    required String executionId,
    required String message,
  }) {
    return CommandExecutionResult(
      status: CommandExecutionStatus.confirmationRequired,
      message: message,
      actionId: actionId,
      executionId: executionId,
      requiresConfirmation: true,
    );
  }

  factory CommandExecutionResult.permissionRequired({
    required String actionId,
    required String message,
  }) {
    return CommandExecutionResult(
      status: CommandExecutionStatus.permissionRequired,
      message: message,
      actionId: actionId,
      requiresPermission: true,
    );
  }

  factory CommandExecutionResult.specialAccessRequired({
    required String actionId,
    required String message,
  }) {
    return CommandExecutionResult(
      status: CommandExecutionStatus.specialAccessRequired,
      message: message,
      actionId: actionId,
      requiresSpecialAccess: true,
    );
  }

  factory CommandExecutionResult.appApprovalRequired({
    required String actionId,
    required String message,
  }) {
    return CommandExecutionResult(
      status: CommandExecutionStatus.appApprovalRequired,
      message: message,
      actionId: actionId,
      requiresAppApproval: true,
    );
  }
}

// ============================================================================
// HANDLER CONTRACT
// ============================================================================

/// Every executable command must be registered in trusted Dart code.
/// The registered key must exactly match command_actions.handler_id.
///
/// Do not create handlers from database strings or execute arbitrary
/// native method names received from speech recognition.
abstract interface class CommandActionHandler {
  Future<CommandExecutionResult> execute(
      CommandExecutionContext context,
      );
}

/// Information passed to a trusted action handler.
class CommandExecutionContext {
  const CommandExecutionContext({
    required this.userId,
    required this.actionId,
    required this.handlerId,
    required this.arguments,
    required this.nativeBridge,
    required this.confirmed,
    required this.executionId,
  });

  final int userId;
  final String actionId;
  final String handlerId;
  final Map<String, dynamic> arguments;
  final NativeBridgeService nativeBridge;
  final bool confirmed;
  final String executionId;
}

// ============================================================================
// PENDING CONFIRMATION
// ============================================================================

class PendingCommandExecution {
  const PendingCommandExecution({
    required this.executionId,
    required this.userId,
    required this.actionId,
    required this.handlerId,
    required this.arguments,
    required this.createdAt,
    required this.expiresAt,
  });

  final String executionId;
  final int userId;
  final String actionId;
  final String handlerId;
  final Map<String, dynamic> arguments;
  final DateTime createdAt;
  final DateTime expiresAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

// ============================================================================
// COMMAND EXECUTION SERVICE
// ============================================================================

class CommandExecutionService {
  CommandExecutionService({
    required AppDatabase database,
    required CommandsRepository commandsRepository,
    required NativeBridgeService nativeBridge,
    required int? Function() currentUserId,
    Map<String, CommandActionHandler> handlers = const {},
    this.confirmationTimeout = const Duration(minutes: 2),
  })  : _database = database,
        _commandsRepository = commandsRepository,
        _nativeBridge = nativeBridge,
        _currentUserId = currentUserId {
    if (confirmationTimeout <= Duration.zero ||
        confirmationTimeout > const Duration(minutes: 10)) {
      throw ArgumentError.value(
        confirmationTimeout,
        'confirmationTimeout',
        'Must be greater than zero and no longer than 10 minutes.',
      );
    }
    for (final entry in handlers.entries) {
      final id = entry.key.trim();
      if (id.isEmpty) {
        throw ArgumentError('Handler IDs cannot be empty.');
      }
      if (_handlers.containsKey(id)) {
        throw ArgumentError('Duplicate handler ID: $id');
      }
      _handlers[id] = entry.value;
    }
  }

  final AppDatabase _database;
  final CommandsRepository _commandsRepository;
  final NativeBridgeService _nativeBridge;
  final int? Function() _currentUserId;

  final Duration confirmationTimeout;

  final Map<String, CommandActionHandler> _handlers = {};

  final Map<String, PendingCommandExecution> _pendingExecutions = {};

  bool _disposed = false;

  // ==========================================================================
  // REGISTRATION
  // ==========================================================================

  /// Register a trusted application handler.
  ///
  /// handlerId must match the handler ID stored in command_actions.
  void registerHandler(
      String handlerId,
      CommandActionHandler handler,
      ) {
    _ensureNotDisposed();

    final normalizedId = handlerId.trim();

    if (normalizedId.isEmpty) {
      throw ArgumentError('Handler ID cannot be empty.');
    }

    final existing = _handlers[normalizedId];
    if (existing != null) {
      if (identical(existing, handler)) return;
      throw StateError(
        'A handler is already registered for "$normalizedId". '
            'Unregister it explicitly before replacing it.',
      );
    }
    _handlers[normalizedId] = handler;
  }

  /// Registers a group atomically. If any ID is invalid or already registered,
  /// no handler from [handlers] is added.
  void registerHandlers(Map<String, CommandActionHandler> handlers) {
    _ensureNotDisposed();
    final normalized = <String, CommandActionHandler>{};
    for (final entry in handlers.entries) {
      final id = entry.key.trim();
      if (id.isEmpty) {
        throw ArgumentError('Handler IDs cannot be empty.');
      }
      if (normalized.containsKey(id) || _handlers.containsKey(id)) {
        throw StateError('Duplicate handler ID: $id');
      }
      normalized[id] = entry.value;
    }
    _handlers.addAll(normalized);
  }

  /// A snapshot of registered trusted handler identifiers.
  List<String> get registeredHandlerIds =>
      List<String>.unmodifiable(_handlers.keys);

  void unregisterHandler(String handlerId) {
    if (_disposed) return;
    _handlers.remove(handlerId.trim());
  }

  bool isHandlerRegistered(String handlerId) {
    if (_disposed) return false;
    return _handlers.containsKey(handlerId.trim());
  }

  // ==========================================================================
  // USER VALIDATION
  // ==========================================================================

  int? get _userId {
    final id = _currentUserId();

    if (id == null || id <= 0) {
      return null;
    }

    return id;
  }

  // ==========================================================================
  // MAIN EXECUTION
  // ==========================================================================

  /// Executes a registered action after all security checks.
  ///
  /// If confirmation is required, this method creates a pending
  /// execution and returns confirmationRequired without executing it.
  Future<CommandExecutionResult> execute({
    required String actionId,
    Map<String, dynamic> arguments = const {},
    @Deprecated(
      'Direct confirmation is not trusted. Use confirmExecution(executionId).',
    )
    bool confirmed = false,
  }) async {
    _ensureNotDisposed();

    final userId = _userId;

    if (userId == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.notAuthenticated,
        message: 'Please log in before using Kutty commands.',
        errorCode: 'NOT_AUTHENTICATED',
      );
    }

    final normalizedActionId = actionId.trim();
    // A boolean supplied by a caller is not proof of user confirmation.
    final requestedArguments = Map<String, dynamic>.from(arguments);

    if (normalizedActionId.isEmpty) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'The requested action is invalid.',
        errorCode: 'EMPTY_ACTION_ID',
      );
    }

    if (requestedArguments.length > 50) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'Too many command arguments were supplied.',
        actionId: normalizedActionId,
        errorCode: 'TOO_MANY_ARGUMENTS',
      );
    }

    try {
      // 1. Resolve action from trusted registered action table.
      final action = await _commandsRepository.getActionById(
        normalizedActionId,
      );

      if (action == null || !action.isRegistered) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.actionNotFound,
          message: 'This action is not registered in Kutty.',
          actionId: normalizedActionId,
          errorCode: 'ACTION_NOT_REGISTERED',
        );
      }

      // 2. Check enabled status.
      if (!action.isEnabled) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.actionDisabled,
          message: 'This action is currently disabled.',
          actionId: normalizedActionId,
          errorCode: 'ACTION_DISABLED',
        );
      }

      // 3. Check supported status.
      if (!action.isSupported) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.actionUnsupported,
          message: 'This action is not supported on this device.',
          actionId: normalizedActionId,
          errorCode: 'ACTION_UNSUPPORTED',
        );
      }

      // Native-only actions must not run on unsupported platforms.
      if (action.requiresNativeIntegration &&
          !_nativeBridge.isSupportedPlatform) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.actionUnsupported,
          message: 'This action requires Android integration.',
          actionId: normalizedActionId,
          errorCode: 'NATIVE_INTEGRATION_UNAVAILABLE',
        );
      }

      // Resolve only a handler registered by trusted application code.
      final handlerId = action.handlerId.trim();
      if (handlerId.isEmpty) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.handlerNotRegistered,
          message: 'The action has no registered handler identifier.',
          actionId: normalizedActionId,
          errorCode: 'EMPTY_HANDLER_ID',
        );
      }
      final handler = _handlers[handlerId];

      if (handler == null) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.handlerNotRegistered,
          message: 'The action handler is not available.',
          actionId: normalizedActionId,
          errorCode: 'HANDLER_NOT_REGISTERED',
        );
      }

      // 5. Validate arguments.
      final validation = _validateArguments(
        action: action,
        arguments: requestedArguments,
      );

      if (!validation.isValid) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.invalidInput,
          message: validation.message,
          actionId: normalizedActionId,
          errorCode: 'INVALID_ARGUMENTS',
        );
      }

      // 6. Check Android runtime permission.
      final permissionResult = await _checkRuntimePermission(action);

      if (permissionResult != null) {
        return permissionResult;
      }

      // 7. Check Android special access.
      final specialAccessResult =
      await _checkSpecialAccess(action);

      if (specialAccessResult != null) {
        return specialAccessResult;
      }

      // 8. Check installed app approval and capability.
      final appAccessResult = await _checkAppAccess(
        userId: userId,
        action: action,
        arguments: requestedArguments,
      );

      if (appAccessResult != null) {
        return appAccessResult;
      }

      // 9. Check device unlock requirement.
      if (action.requiresUnlockedDevice) {
        final deviceResult = await _checkDeviceUnlocked(
          normalizedActionId,
        );

        if (deviceResult != null) {
          return deviceResult;
        }
      }

      if (_userId != userId) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.notAuthenticated,
          message: 'The active user changed. Please try the command again.',
          actionId: normalizedActionId,
          errorCode: 'ACTIVE_USER_CHANGED',
        );
      }

      // 10. Check confirmation.
      final mustConfirm =
          action.requiresConfirmation ||
              action.modifiesDataOrDevice ||
              action.isDestructive ||
              _requiresConfirmationForRisk(action.riskLevel) ||
              await _requiresAppCapabilityConfirmation(
                action: action,
                arguments: requestedArguments,
              );

      if (mustConfirm) {
        _removeExpiredPending();
        if (_pendingExecutions.length >= 100) {
          return CommandExecutionResult.failure(
            status: CommandExecutionStatus.failed,
            message: 'Too many confirmation requests are waiting. Please try again shortly.',
            actionId: normalizedActionId,
            errorCode: 'PENDING_CONFIRMATION_LIMIT',
          );
        }
        final executionId = _createExecutionId();

        final pending = PendingCommandExecution(
          executionId: executionId,
          userId: userId,
          actionId: normalizedActionId,
          handlerId: handlerId,
          arguments: _freezeArguments(requestedArguments),
          createdAt: DateTime.now(),
          expiresAt: DateTime.now().add(confirmationTimeout),
        );

        _pendingExecutions[executionId] = pending;

        return CommandExecutionResult.confirmationRequired(
          actionId: normalizedActionId,
          executionId: executionId,
          message:
          'Please confirm before I ${action.actionName.toLowerCase()}.',
        );
      }

      // 11. Execute trusted handler.
      if (_userId != userId) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.notAuthenticated,
          message: 'The active user changed. Please try the command again.',
          actionId: normalizedActionId,
          errorCode: 'ACTIVE_USER_CHANGED',
        );
      }
      final executionId = _createExecutionId();

      return await _executeHandler(
        handler: handler,
        userId: userId,
        actionId: normalizedActionId,
        handlerId: handlerId,
        arguments: requestedArguments,
        confirmed: false,
        executionId: executionId,
        timeoutMilliseconds: action.timeoutMilliseconds,
      );
    } on TimeoutException {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.timeout,
        message: 'The action took too long to complete.',
        actionId: normalizedActionId,
        errorCode: 'EXECUTION_TIMEOUT',
      );
    } catch (error) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: 'Unable to execute this command.',
        actionId: normalizedActionId,
        errorCode: 'EXECUTION_ERROR',
      );
    }
  }

  // ==========================================================================
  // CONFIRM PENDING EXECUTION
  // ==========================================================================

  /// Call this only after the user explicitly taps Confirm or says yes
  /// in the active confirmation flow.
  Future<CommandExecutionResult> confirmExecution(
      String executionId,
      ) async {
    _ensureNotDisposed();
    try {
      return await _confirmExecutionInternal(executionId);
    } on TimeoutException {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.timeout,
        message: 'The confirmation check timed out. Please try again.',
        errorCode: 'CONFIRMATION_CHECK_TIMEOUT',
      );
    } catch (_) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: 'Unable to complete the confirmed command.',
        errorCode: 'CONFIRMATION_EXECUTION_ERROR',
      );
    }
  }

  Future<CommandExecutionResult> _confirmExecutionInternal(
      String executionId,
      ) async {
    final userId = _userId;

    if (userId == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.notAuthenticated,
        message: 'Please log in before confirming this action.',
        errorCode: 'NOT_AUTHENTICATED',
      );
    }

    final pending = _pendingExecutions[executionId];

    if (pending == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'This confirmation request is no longer available.',
        errorCode: 'PENDING_EXECUTION_NOT_FOUND',
      );
    }

    if (pending.userId != userId) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.notAuthenticated,
        message: 'This action belongs to another local user.',
        actionId: pending.actionId,
        errorCode: 'EXECUTION_OWNER_MISMATCH',
      );
    }

    if (pending.isExpired) {
      _pendingExecutions.remove(executionId);
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.cancelled,
        message: 'The confirmation request has expired. Please try again.',
        actionId: pending.actionId,
        errorCode: 'CONFIRMATION_EXPIRED',
      );
    }

    // Consume the token before awaiting anything so it can only be used once.
    _pendingExecutions.remove(executionId);

    // Re-run every security check at confirmation time.
    // Do not trust permissions or app access from the first request.
    final action = await _commandsRepository.getActionById(
      pending.actionId,
    );

    if (action == null ||
        !action.isRegistered ||
        !action.isEnabled ||
        !action.isSupported) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.actionDisabled,
        message: 'This action is no longer available.',
        actionId: pending.actionId,
        errorCode: 'ACTION_NO_LONGER_AVAILABLE',
      );
    }

    if (action.handlerId.trim() != pending.handlerId) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.handlerNotRegistered,
        message: 'The action handler changed. Please issue the command again.',
        actionId: pending.actionId,
        errorCode: 'HANDLER_CONFIGURATION_CHANGED',
      );
    }

    if (action.requiresNativeIntegration &&
        !_nativeBridge.isSupportedPlatform) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.actionUnsupported,
        message: 'This action requires Android integration.',
        actionId: pending.actionId,
        errorCode: 'NATIVE_INTEGRATION_UNAVAILABLE',
      );
    }

    final handler = _handlers[pending.handlerId];

    if (handler == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.handlerNotRegistered,
        message: 'The action handler is no longer available.',
        actionId: pending.actionId,
        errorCode: 'HANDLER_NOT_REGISTERED',
      );
    }

    final validation = _validateArguments(
      action: action,
      arguments: pending.arguments,
    );

    if (!validation.isValid) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: validation.message,
        actionId: pending.actionId,
        errorCode: 'INVALID_ARGUMENTS',
      );
    }

    final permissionResult = await _checkRuntimePermission(action);
    if (permissionResult != null) return permissionResult;

    final specialAccessResult = await _checkSpecialAccess(action);
    if (specialAccessResult != null) return specialAccessResult;

    final appAccessResult = await _checkAppAccess(
      userId: userId,
      action: action,
      arguments: pending.arguments,
    );
    if (appAccessResult != null) return appAccessResult;

    if (action.requiresUnlockedDevice) {
      final deviceResult = await _checkDeviceUnlocked(
        pending.actionId,
      );

      if (deviceResult != null) return deviceResult;
    }

    if (_userId != userId) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.notAuthenticated,
        message: 'The active user changed. Please try the command again.',
        actionId: pending.actionId,
        errorCode: 'ACTIVE_USER_CHANGED',
      );
    }

    return _executeHandler(
      handler: handler,
      userId: userId,
      actionId: pending.actionId,
      handlerId: pending.handlerId,
      arguments: pending.arguments,
      confirmed: true,
      executionId: pending.executionId,
      timeoutMilliseconds: action.timeoutMilliseconds,
    );
  }

  // ==========================================================================
  // REJECT PENDING EXECUTION
  // ==========================================================================

  CommandExecutionResult rejectExecution(String executionId) {
    _ensureNotDisposed();
    final userId = _userId;
    if (userId == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.notAuthenticated,
        message: 'Please log in before cancelling this action.',
        errorCode: 'NOT_AUTHENTICATED',
      );
    }
    final pending = _pendingExecutions[executionId];

    if (pending == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'This confirmation request is no longer available.',
        errorCode: 'PENDING_EXECUTION_NOT_FOUND',
      );
    }

    if (pending.userId != userId) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.notAuthenticated,
        message: 'This confirmation belongs to another local user.',
        actionId: pending.actionId,
        errorCode: 'EXECUTION_OWNER_MISMATCH',
      );
    }

    if (pending.isExpired) {
      _pendingExecutions.remove(executionId);
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.cancelled,
        message: 'The confirmation request has expired.',
        actionId: pending.actionId,
        errorCode: 'CONFIRMATION_EXPIRED',
      );
    }

    _pendingExecutions.remove(executionId);
    return CommandExecutionResult.failure(
      status: CommandExecutionStatus.confirmationRejected,
      message: 'Okay. I cancelled that action.',
      actionId: pending.actionId,
      executionId: pending.executionId,
      errorCode: 'USER_REJECTED',
    );
  }

  void cancelAllPendingExecutions() {
    _pendingExecutions.clear();
  }

  // ==========================================================================
  // RUNTIME PERMISSION CHECK
  // ==========================================================================

  Future<CommandExecutionResult?> _checkRuntimePermission(
      CommandAction action,
      ) async {
    if (!action.requiresRuntimePermission) {
      return null;
    }

    final permissionId =
    action.requiredRuntimePermission?.trim();

    if (permissionId == null || permissionId.isEmpty) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'The action has no configured permission identifier.',
        actionId: action.actionId,
        errorCode: 'MISSING_PERMISSION_CONFIGURATION',
      );
    }

    if (!_nativeBridge.isSupportedPlatform) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.actionUnsupported,
        message: 'This Android permission is not supported on this platform.',
        actionId: action.actionId,
        errorCode: 'UNSUPPORTED_PLATFORM',
      );
    }

    final result = await _nativeBridge.checkPermission(
      permissionId: permissionId,
    );

    if (!result.isSuccess) {
      return _mapNativeAccessFailure(
        actionId: action.actionId,
        resultStatus: result.status,
        message: result.message,
        permissionOrAccess: permissionId,
        isSpecialAccess: false,
      );
    }

    if (result.data == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: 'Android did not return a permission status. Please try again.',
        actionId: action.actionId,
        errorCode: 'PERMISSION_STATUS_MISSING',
      );
    }

    if (!result.data!.isGranted) {
      return CommandExecutionResult.permissionRequired(
        actionId: action.actionId,
        message: result.data!.message ??
            'Please grant the $permissionId permission to continue.',
      );
    }

    return null;
  }

  // ==========================================================================
  // SPECIAL ACCESS CHECK
  // ==========================================================================

  Future<CommandExecutionResult?> _checkSpecialAccess(
      CommandAction action,
      ) async {
    if (!action.requiresSpecialAccess) {
      return null;
    }

    final accessId = action.requiredSpecialAccess?.trim();

    if (accessId == null || accessId.isEmpty) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'The action has no configured special-access identifier.',
        actionId: action.actionId,
        errorCode: 'MISSING_SPECIAL_ACCESS_CONFIGURATION',
      );
    }

    if (!_nativeBridge.isSupportedPlatform) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.actionUnsupported,
        message: 'This special Android access is not supported here.',
        actionId: action.actionId,
        errorCode: 'UNSUPPORTED_PLATFORM',
      );
    }

    final result = await _nativeBridge.checkSpecialAccess(
      accessId: accessId,
    );

    if (!result.isSuccess) {
      return _mapNativeAccessFailure(
        actionId: action.actionId,
        resultStatus: result.status,
        message: result.message,
        permissionOrAccess: accessId,
        isSpecialAccess: true,
      );
    }

    if (result.data == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: 'Android did not return a special-access status. Please try again.',
        actionId: action.actionId,
        errorCode: 'SPECIAL_ACCESS_STATUS_MISSING',
      );
    }

    if (!result.data!.isGranted) {
      return CommandExecutionResult.specialAccessRequired(
        actionId: action.actionId,
        message: result.data!.message ??
            'Please enable $accessId in Android settings.',
      );
    }

    return null;
  }

  /// Distinguishes a real user-grantable denial from a missing or failed
  /// native implementation. A notImplemented bridge must never be presented
  /// to the user as though changing Android settings will fix it.
  CommandExecutionResult _mapNativeAccessFailure({
    required String actionId,
    required NativeBridgeStatus resultStatus,
    required String? message,
    required String permissionOrAccess,
    required bool isSpecialAccess,
  }) {
    final requiredMessage = message ?? (isSpecialAccess
        ? 'Please enable $permissionOrAccess in Android settings.'
        : 'Please grant $permissionOrAccess permission.');

    switch (resultStatus) {
      case NativeBridgeStatus.permissionDenied:
        return CommandExecutionResult.permissionRequired(
          actionId: actionId,
          message: requiredMessage,
        );
      case NativeBridgeStatus.accessRequired:
        return CommandExecutionResult.specialAccessRequired(
          actionId: actionId,
          message: requiredMessage,
        );
      case NativeBridgeStatus.unsupportedPlatform:
      case NativeBridgeStatus.notImplemented:
      case NativeBridgeStatus.notAvailable:
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.actionUnsupported,
          message: message ??
              'The required Android access check is not available yet.',
          actionId: actionId,
          errorCode: 'NATIVE_ACCESS_CHECK_UNAVAILABLE',
        );
      case NativeBridgeStatus.invalidArguments:
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.invalidInput,
          message: message ?? 'The Android access request is invalid.',
          actionId: actionId,
          errorCode: 'NATIVE_ACCESS_INVALID_ARGUMENTS',
        );
      case NativeBridgeStatus.timeout:
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.timeout,
          message: message ?? 'Android access verification timed out.',
          actionId: actionId,
          errorCode: 'NATIVE_ACCESS_CHECK_TIMEOUT',
        );
      case NativeBridgeStatus.cancelled:
      case NativeBridgeStatus.error:
      case NativeBridgeStatus.success:
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.failed,
          message: message ?? 'Unable to verify Android access. Please try again.',
          actionId: actionId,
          errorCode: 'NATIVE_ACCESS_CHECK_FAILED',
        );
    }
  }

  // ==========================================================================
  // APPLICATION ACCESS CHECK
  // ==========================================================================

  Future<CommandExecutionResult?> _checkAppAccess({
    required int userId,
    required CommandAction action,
    required Map<String, dynamic> arguments,
  }) async {
    if (!action.requiresAppAccess) {
      return null;
    }

    final packageName = _extractPackageName(arguments);

    if (packageName == null || packageName.isEmpty) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'The target application was not identified.',
        actionId: action.actionId,
        errorCode: 'APP_PACKAGE_MISSING',
      );
    }

    final access = await (_database.select(
      _database.appAccessTable,
    )..where((table) {
      return table.userId.equals(userId) &
      table.packageName.equals(packageName) &
      table.revokedAt.isNull();
    })).getSingleOrNull();

    if (access == null || !access.isAllowed) {
      return CommandExecutionResult.appApprovalRequired(
        actionId: action.actionId,
        message:
        'Please approve this application in Kutty app access settings before using it.',
      );
    }

    final capabilityId = action.requiredAppCapability?.trim();

    if (capabilityId == null || capabilityId.isEmpty) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'The action has no configured app capability.',
        actionId: action.actionId,
        errorCode: 'MISSING_APP_CAPABILITY_CONFIGURATION',
      );
    }

    final capability = await (_database.select(
      _database.appCapabilitiesTable,
    )..where((table) {
      return table.packageName.equals(packageName) &
      table.capabilityId.equals(capabilityId);
    })).getSingleOrNull();

    if (capability == null ||
        !capability.isSupported ||
        !capability.isAvailable) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.actionUnsupported,
        message:
        'The requested capability is not supported by this application.',
        actionId: action.actionId,
        errorCode: 'APP_CAPABILITY_UNAVAILABLE',
      );
    }

    if (capability.requiresUnlockedDevice) {
      final deviceResult = await _checkDeviceUnlocked(action.actionId);
      if (deviceResult != null) return deviceResult;
    }

    // Verify the user's separate capability approval.
    // Capability approvals are explicit and fail closed.
    // Unknown capability IDs must never inherit broad app approval.
    final allowed = switch (capabilityId) {
      'launch_app' => access.canLaunch,
      'open_content' || 'open_chat' => access.canOpenContent,
      'read_notifications' => access.canReadNotifications,
      'use_supported_actions' => access.canUseSupportedActions,
      _ => false,
    };

    if (!allowed) {
      return CommandExecutionResult.appApprovalRequired(
        actionId: action.actionId,
        message:
        'Please enable the $capabilityId capability for this application in Kutty settings.',
      );
    }

    if (capability.requiresRuntimePermission) {
      final permissionId =
      capability.requiredRuntimePermission?.trim();

      if (permissionId == null || permissionId.isEmpty) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.invalidInput,
          message: 'The app capability has no permission identifier.',
          actionId: action.actionId,
          errorCode: 'MISSING_APP_PERMISSION_CONFIGURATION',
        );
      }

      final permission = await _nativeBridge.checkPermission(
        permissionId: permissionId,
      );
      if (!permission.isSuccess) {
        return _mapNativeAccessFailure(
          actionId: action.actionId,
          resultStatus: permission.status,
          message: permission.message,
          permissionOrAccess: permissionId,
          isSpecialAccess: false,
        );
      }
      if (permission.data == null) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.failed,
          message: 'Android did not return a permission status. Please try again.',
          actionId: action.actionId,
          errorCode: 'APP_PERMISSION_STATUS_MISSING',
        );
      }
      if (!permission.data!.isGranted) {
        return CommandExecutionResult.permissionRequired(
          actionId: action.actionId,
          message: permission.data!.message ??
              'Please grant the $permissionId permission to continue.',
        );
      }
    }

    if (capability.requiresSpecialAccess) {
      final accessId =
      capability.requiredSpecialAccess?.trim();

      if (accessId == null || accessId.isEmpty) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.invalidInput,
          message: 'The app capability has no special-access identifier.',
          actionId: action.actionId,
          errorCode: 'MISSING_APP_SPECIAL_ACCESS_CONFIGURATION',
        );
      }

      final specialAccess = await _nativeBridge.checkSpecialAccess(
        accessId: accessId,
      );
      if (!specialAccess.isSuccess) {
        return _mapNativeAccessFailure(
          actionId: action.actionId,
          resultStatus: specialAccess.status,
          message: specialAccess.message,
          permissionOrAccess: accessId,
          isSpecialAccess: true,
        );
      }
      if (specialAccess.data == null) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.failed,
          message: 'Android did not return a special-access status. Please try again.',
          actionId: action.actionId,
          errorCode: 'APP_SPECIAL_ACCESS_STATUS_MISSING',
        );
      }
      if (!specialAccess.data!.isGranted) {
        return CommandExecutionResult.specialAccessRequired(
          actionId: action.actionId,
          message: specialAccess.data!.message ??
              'Please enable $accessId in Android settings.',
        );
      }
    }

    return null;
  }

  Future<bool> _requiresAppCapabilityConfirmation({
    required CommandAction action,
    required Map<String, dynamic> arguments,
  }) async {
    if (!action.requiresAppAccess) return false;

    final packageName = _extractPackageName(arguments);
    final capabilityId = action.requiredAppCapability?.trim();
    if (packageName == null ||
        packageName.isEmpty ||
        capabilityId == null ||
        capabilityId.isEmpty) {
      return false; // The main app-access check returns a safe failure.
    }

    final capability = await (_database.select(
      _database.appCapabilitiesTable,
    )..where((table) {
      return table.packageName.equals(packageName) &
      table.capabilityId.equals(capabilityId);
    })).getSingleOrNull();

    if (capability == null ||
        !capability.isSupported ||
        !capability.isAvailable) {
      return false; // The main app-access check returns a safe failure.
    }

    return capability.requiresConfirmation ||
        _requiresConfirmationForRisk(capability.riskLevel);
  }

  String? _extractPackageName(
      Map<String, dynamic> arguments,
      ) {
    final value = arguments['packageName'] ??
        arguments['package_name'];

    if (value is! String) return null;

    final normalized = value.trim();

    if (normalized.isEmpty ||
        normalized.length > 255 ||
        !RegExp(r'^[a-zA-Z0-9_]+(\.[a-zA-Z0-9_]+)+$')
            .hasMatch(normalized)) {
      return null;
    }

    return normalized;
  }

  // ==========================================================================
  // DEVICE LOCK CHECK
  // ==========================================================================

  Future<CommandExecutionResult?> _checkDeviceUnlocked(
      String actionId,
      ) async {
    if (!_nativeBridge.isSupportedPlatform) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.actionUnsupported,
        message: 'Device lock status is not available on this platform.',
        actionId: actionId,
        errorCode: 'DEVICE_LOCK_CHECK_UNSUPPORTED',
      );
    }

    final result = await _nativeBridge.isDeviceLocked();

    if (!result.isSuccess || result.data == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: 'Unable to verify whether the device is unlocked.',
        actionId: actionId,
        errorCode: 'DEVICE_LOCK_STATUS_UNKNOWN',
      );
    }

    if (result.data == true) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.deviceLocked,
        message: 'Please unlock your device before continuing.',
        actionId: actionId,
        errorCode: 'DEVICE_LOCKED',
      );
    }

    return null;
  }

  // ==========================================================================
  // ARGUMENT VALIDATION
  // ==========================================================================

  _ArgumentValidation _validateArguments({
    required CommandAction action,
    required Map<String, dynamic> arguments,
  }) {
    try {
      final encoded = jsonEncode(arguments);

      if (encoded.length > 10000) {
        return const _ArgumentValidation.invalid(
          'Command arguments are too large.',
        );
      }

      if (!_isSafeJsonValue(arguments)) {
        return const _ArgumentValidation.invalid(
          'Command arguments contain an unsupported value.',
        );
      }

      final schemaJson = action.argumentSchemaJson;

      if (schemaJson == null || schemaJson.trim().isEmpty) {
        if (arguments.isNotEmpty &&
            !action.allowsOptionalArguments) {
          return const _ArgumentValidation.invalid(
            'This action does not accept additional arguments.',
          );
        }

        return const _ArgumentValidation.valid();
      }

      final decoded = jsonDecode(schemaJson);

      if (decoded is! Map<String, dynamic>) {
        return const _ArgumentValidation.invalid(
          'The registered argument schema is invalid.',
        );
      }

      final properties = decoded['properties'];
      final requiredFields = decoded['required'];

      if (properties is! Map) {
        return const _ArgumentValidation.invalid(
          'The registered argument schema has no valid properties.',
        );
      }

      final requiredNames = requiredFields is List
          ? requiredFields.whereType<String>().toSet()
          : <String>{};

      for (final requiredName in requiredNames) {
        if (!arguments.containsKey(requiredName) ||
            arguments[requiredName] == null) {
          return _ArgumentValidation.invalid(
            'Please provide $requiredName.',
          );
        }
      }

      final allowAdditional =
          decoded['additionalProperties'] == true ||
              action.allowsOptionalArguments;

      for (final entry in arguments.entries) {
        final property = properties[entry.key];

        if (property == null) {
          if (!allowAdditional) {
            return _ArgumentValidation.invalid(
              'Unexpected argument: ${entry.key}.',
            );
          }
          continue;
        }

        if (property is Map) {
          final expectedType = property['type'];

          if (!_matchesSchemaType(
            entry.value,
            expectedType?.toString(),
          )) {
            return _ArgumentValidation.invalid(
              'The value for ${entry.key} has an invalid type.',
            );
          }

          final enumValues = property['enum'];

          if (enumValues is List &&
              !enumValues.contains(entry.value)) {
            return _ArgumentValidation.invalid(
              'The value for ${entry.key} is not allowed.',
            );
          }
        }
      }

      return const _ArgumentValidation.valid();
    } catch (_) {
      return const _ArgumentValidation.invalid(
        'Unable to validate the command arguments.',
      );
    }
  }

  bool _matchesSchemaType(
      dynamic value,
      String? type,
      ) {
    switch (type) {
      case 'string':
        return value is String;
      case 'integer':
        return value is int;
      case 'number':
        return value is num;
      case 'boolean':
        return value is bool;
      case 'object':
        return value is Map;
      case 'array':
        return value is List;
      case 'null':
        return value == null;
      case null:
      case '':
        return true;
      default:
        return false;
    }
  }

  bool _isSafeJsonValue(
      dynamic value, {
        int depth = 0,
      }) {
    if (depth > 10) return false;

    if (value == null ||
        value is String ||
        value is bool ||
        value is int) {
      return true;
    }

    if (value is double) {
      return value.isFinite;
    }

    if (value is List) {
      if (value.length > 100) return false;

      return value.every(
            (item) => _isSafeJsonValue(
          item,
          depth: depth + 1,
        ),
      );
    }

    if (value is Map) {
      if (value.length > 100) return false;

      for (final entry in value.entries) {
        if (entry.key is! String) return false;

        if (!_isSafeJsonValue(
          entry.value,
          depth: depth + 1,
        )) {
          return false;
        }
      }

      return true;
    }

    return false;
  }

  // ==========================================================================
  // HANDLER EXECUTION
  // ==========================================================================

  Future<CommandExecutionResult> _executeHandler({
    required CommandActionHandler handler,
    required int userId,
    required String actionId,
    required String handlerId,
    required Map<String, dynamic> arguments,
    required bool confirmed,
    required String executionId,
    required int timeoutMilliseconds,
  }) async {
    final timeout = timeoutMilliseconds.clamp(1000, 60000).toInt();

    try {
      final context = CommandExecutionContext(
        userId: userId,
        actionId: actionId,
        handlerId: handlerId,
        arguments: _freezeArguments(arguments),
        nativeBridge: _nativeBridge,
        confirmed: confirmed,
        executionId: executionId,
      );

      final result = await handler
          .execute(context)
          .timeout(Duration(milliseconds: timeout));

      if (result.status == CommandExecutionStatus.confirmationRequired ||
          result.requiresConfirmation) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.failed,
          message: 'A handler cannot request confirmation after execution has started.',
          actionId: actionId,
          executionId: executionId,
          errorCode: 'LATE_CONFIRMATION_REQUEST',
        );
      }

      if (result.actionId != null &&
          result.actionId != actionId) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.failed,
          message: 'The action handler returned an invalid result.',
          actionId: actionId,
          executionId: executionId,
          errorCode: 'HANDLER_RESULT_MISMATCH',
        );
      }

      return CommandExecutionResult(
        status: result.status,
        message: result.message,
        actionId: actionId,
        executionId: executionId,
        data: result.data,
        errorCode: result.errorCode,
        requiresConfirmation: result.requiresConfirmation,
        requiresPermission: result.requiresPermission,
        requiresSpecialAccess: result.requiresSpecialAccess,
        requiresAppApproval: result.requiresAppApproval,
      );
    } on TimeoutException {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.timeout,
        message: 'The action timed out. Please try again.',
        actionId: actionId,
        executionId: executionId,
        errorCode: 'HANDLER_TIMEOUT',
      );
    } catch (_) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: 'The action could not be completed.',
        actionId: actionId,
        executionId: executionId,
        errorCode: 'HANDLER_EXECUTION_FAILED',
      );
    }
  }

  // ==========================================================================
  Map<String, dynamic> _freezeArguments(
      Map<String, dynamic> arguments,
      ) {
    return Map<String, dynamic>.unmodifiable(
      arguments.map(
            (key, value) => MapEntry(key, _freezeJsonValue(value)),
      ),
    );
  }

  dynamic _freezeJsonValue(dynamic value) {
    if (value is Map) {
      final frozen = <String, dynamic>{};
      for (final entry in value.entries) {
        if (entry.key is! String) {
          throw ArgumentError('Command argument maps must use string keys.');
        }
        frozen[entry.key as String] = _freezeJsonValue(entry.value);
      }
      return Map<String, dynamic>.unmodifiable(frozen);
    }
    if (value is List) {
      return List<dynamic>.unmodifiable(value.map(_freezeJsonValue));
    }
    return value;
  }

  // RISK POLICY
  // ==========================================================================

  bool _requiresConfirmationForRisk(String riskLevel) {
    switch (riskLevel.trim().toLowerCase()) {
      case 'high':
      case 'critical':
        return true;
      default:
        return false;
    }
  }

  // ==========================================================================
  // EXECUTION ID
  // ==========================================================================

  String _createExecutionId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    final randomPart =
    (now ^ identityHashCode(this)).toRadixString(16);

    return 'exec_${now}_$randomPart';
  }

  // ==========================================================================
  // PENDING EXECUTION ACCESS
  // ==========================================================================

  PendingCommandExecution? getPendingExecution(
      String executionId,
      ) {
    if (_disposed) return null;
    final userId = _userId;
    if (userId == null) return null;
    final pending = _pendingExecutions[executionId];

    if (pending == null || pending.userId != userId) return null;

    if (pending.isExpired) {
      _pendingExecutions.remove(executionId);
      return null;
    }

    return pending;
  }

  List<PendingCommandExecution> get pendingExecutions {
    if (_disposed) return const [];
    _removeExpiredPending();
    final userId = _userId;
    if (userId == null) return const [];
    return List.unmodifiable(
      _pendingExecutions.values.where(
            (pending) => pending.userId == userId,
      ),
    );
  }

  void _removeExpiredPending() {
    _pendingExecutions.removeWhere(
          (_, pending) => pending.isExpired,
    );
  }

  // ==========================================================================
  // ROUTINE SAFETY
  // ==========================================================================

  /// Checks whether an action is allowed inside a routine.
  ///
  /// This method does not execute the action.
  Future<bool> isAllowedInRoutine(String actionId) async {
    if (_disposed || _userId == null) return false;
    final action = await _commandsRepository.getActionById(
      actionId,
    );

    if (action == null ||
        !action.isRegistered ||
        !action.isEnabled ||
        !action.isSupported) {
      return false;
    }

    return action.supportsRoutines &&
        !action.isDestructive &&
        action.riskLevel.toLowerCase() != 'critical';
  }

  // ==========================================================================
  // CLEANUP
  // ==========================================================================

  void _ensureNotDisposed() {
    if (_disposed) {
      throw StateError(
        'CommandExecutionService has already been disposed.',
      );
    }
  }

  void dispose() {
    if (_disposed) return;

    _pendingExecutions.clear();
    _handlers.clear();
    _disposed = true;
  }
}

// ============================================================================
// INTERNAL VALIDATION RESULT
// ============================================================================

class _ArgumentValidation {
  const _ArgumentValidation._({
    required this.isValid,
    required this.message,
  });

  const _ArgumentValidation.valid()
      : this._(
    isValid: true,
    message: 'Arguments are valid.',
  );

  const _ArgumentValidation.invalid(String message)
      : this._(
    isValid: false,
    message: message,
  );

  final bool isValid;
  final String message;
}
