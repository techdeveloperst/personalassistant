
import 'dart:convert';

import '../../../data/repositories/commands_repository.dart';
import '../models/command_result.dart' show CommandInputSource;
import '../../../features/custom_commands/models/command_action_model.dart' hide CommandInputSource;

/// ============================================================================
/// COMMAND ENGINE
/// ============================================================================
///
/// Main orchestration layer for Personal Assistant – Kutty.
///
/// Flow:
///
/// User input
///    ↓
/// Normalize input
///    ↓
/// Check exact custom-command match
///    ↓
/// If no custom command, recognize built-in intent
///    ↓
/// Resolve registered action
///    ↓
/// Validate action and arguments
///    ↓
/// Delegate permission and confirmation checks
///    ↓
/// Execute through trusted execution service
///    ↓
/// Return structured result
///
/// SECURITY:
/// - Never execute arbitrary shell commands.
/// - Never evaluate Dart code generated from user input.
/// - Never execute an unregistered action.
/// - Never trust action arguments without validation.
/// - Never bypass permission or confirmation checks.
/// - Custom commands only reference registered action IDs.
/// ============================================================================

class CommandEngine {
  CommandEngine({
    required CommandsRepository commandsRepository,
    required CommandIntentRecognizer intentRecognizer,
    required CommandActionExecutor actionExecutor,
    this.config = const CommandEngineConfig(),
  })  : _commandsRepository = commandsRepository,
        _intentRecognizer = intentRecognizer,
        _actionExecutor = actionExecutor;

  final CommandsRepository _commandsRepository;
  final CommandIntentRecognizer _intentRecognizer;
  final CommandActionExecutor _actionExecutor;

  /// Immutable command-processing configuration.
  final CommandEngineConfig config;

  /// Internal alias retained to keep the engine implementation readable.
  CommandEngineConfig get _config => config;

  bool _isProcessing = false;
  bool _isDisposed = false;

  /// Whether the engine is currently processing a command.
  bool get isProcessing => _isProcessing;

  /// Whether the engine has been disposed.
  bool get isDisposed => _isDisposed;

  // ==========================================================================
  // PUBLIC COMMAND PROCESSING
  // ==========================================================================

  /// Recognises and validates a user command without executing it.
  ///
  /// A successful non-sensitive command returns [CommandEngineStatus.ready]
  /// with a pending request. The caller must pass that request to
  /// [executePreparedCommand] after the UI/user flow explicitly authorises it.
  /// Sensitive commands return [CommandEngineStatus.confirmationRequired].
  ///
  /// [confirmed] is retained for source compatibility, but deliberately
  /// rejected: confirmations must use [confirmAndExecute] with the exact
  /// pending request returned by this method.
  Future<CommandEngineResult> processCommand({
    required String input,
    CommandInputSource source = CommandInputSource.voice,
    bool confirmed = false,
    String? routineId,
    bool allowCustomCommands = true,
  }) async {
    if (_isDisposed) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.engineDisposed,
        message: 'Kutty command engine is no longer available.',
      );
    }

    if (confirmed) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.invalidConfirmation,
        message: 'Use the pending confirmation flow to confirm an action.',
      );
    }

    if (_isProcessing) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.busy,
        message: 'Kutty is already processing another command.',
      );
    }

    final normalizedInput = normalizeInput(input);

    if (normalizedInput.isEmpty) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.emptyInput,
        message: 'Please say or enter a command.',
      );
    }

    if (input.trim().length > _config.maximumInputLength) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.inputTooLong,
        message: 'The command is too long. Please try again.',
      );
    }

    _isProcessing = true;

    try {
      // 1. Check custom commands first.
      if (allowCustomCommands) {
        final customResult = await _tryCustomCommand(
          input: input,
          normalizedInput: normalizedInput,
          source: source,
          confirmed: confirmed,
          routineId: routineId,
        );

        if (_isDisposed) {
          return _disposedResult();
        }
        if (customResult != null) {
          return customResult;
        }
      }

      // 2. Recognize a built-in intent.
      final recognition = await _intentRecognizer.recognize(
        input: input,
        normalizedInput: normalizedInput,
        source: source,
      );
      if (_isDisposed) return _disposedResult();

      if (recognition.status ==
          IntentRecognitionStatus.needsUserInput) {
        return CommandEngineResult.needsUserInput(
          message: recognition.message ??
              'I need a little more information.',
          missingFields: recognition.missingFields,
          originalInput: input,
        );
      }

      if (recognition.status ==
          IntentRecognitionStatus.unknown) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.unknownCommand,
          message: recognition.message ??
              'Sorry, I could not understand that command.',
          originalInput: input,
        );
      }

      if (recognition.status ==
          IntentRecognitionStatus.lowConfidence) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.lowConfidence,
          message: recognition.message ??
              'I am not confident about that command. Please try saying it another way.',
          originalInput: input,
          confidence: recognition.confidence,
        );
      }

      if (recognition.status != IntentRecognitionStatus.recognized) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.recognitionFailed,
          message: recognition.message ??
              'Unable to recognize the command.',
          originalInput: input,
        );
      }

      if (!recognition.confidence.isFinite ||
          recognition.confidence < _config.minimumRecognitionConfidence) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.lowConfidence,
          message: 'I am not confident enough to prepare that command. Please clarify.',
          originalInput: input,
          confidence: recognition.confidence.isFinite
              ? recognition.confidence
              : 0,
        );
      }

      final intent = recognition.intent;

      if (intent == null) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.invalidIntent,
          message: 'The recognized command did not contain an action.',
          originalInput: input,
        );
      }

      // 3. Validate recognized intent.
      final intentValidation = intent.validate();

      if (intentValidation.isNotEmpty) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.invalidIntent,
          message: intentValidation.join(' '),
          originalInput: input,
        );
      }

      // 4. Resolve action against trusted database registry.
      final registeredAction =
      await _commandsRepository.getActionById(
        intent.actionId,
      );
      if (_isDisposed) return _disposedResult();

      if (registeredAction == null) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.actionNotRegistered,
          message:
          'This action is not registered in Kutty and cannot be executed.',
          originalInput: input,
          actionId: intent.actionId,
        );
      }

      if (!registeredAction.isRegistered) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.actionNotRegistered,
          message: 'This action is not registered.',
          originalInput: input,
          actionId: intent.actionId,
        );
      }

      if (!registeredAction.isEnabled) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.actionDisabled,
          message: 'This action is currently disabled.',
          originalInput: input,
          actionId: intent.actionId,
        );
      }

      if (!registeredAction.isSupported) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.actionUnsupported,
          message:
          'This action is not supported by the current app or device.',
          originalInput: input,
          actionId: intent.actionId,
        );
      }

      // 5. Routine-specific validation.
      if (source == CommandInputSource.routine) {
        if (routineId == null || routineId.trim().isEmpty) {
          return CommandEngineResult.failure(
            status: CommandEngineStatus.invalidRoutine,
            message: 'A valid routine ID is required.',
            originalInput: input,
          );
        }
        if (!registeredAction.supportsRoutines) {
          return CommandEngineResult.failure(
            status: CommandEngineStatus.notAllowedInRoutine,
            message: 'This action cannot be used inside a routine.',
            originalInput: input,
            actionId: registeredAction.actionId,
          );
        }
      }

      // 6. Create an immutable, validated request. No action runs here.
      final request = CommandExecutionRequest(
        actionId: registeredAction.actionId,
        handlerId: registeredAction.handlerId,
        nativeMethodId: registeredAction.nativeMethodId,
        arguments: Map<String, dynamic>.unmodifiable(
          intent.arguments,
        ),
        originalInput: input,
        description: intent.description.isNotEmpty
            ? intent.description
            : registeredAction.actionName,
        source: source,
        requiresConfirmation:
        registeredAction.requiresConfirmation ||
            registeredAction.isDestructive ||
            _requiresConfirmationByRisk(
              registeredAction.riskLevel,
            ),
        isConfirmed: confirmed,
        requiresUnlockedDevice:
        registeredAction.requiresUnlockedDevice,
        requiresRuntimePermission:
        registeredAction.requiresRuntimePermission,
        requiredRuntimePermission:
        registeredAction.requiredRuntimePermission,
        requiresSpecialAccess:
        registeredAction.requiresSpecialAccess,
        requiredSpecialAccess:
        registeredAction.requiredSpecialAccess,
        requiresAppAccess:
        registeredAction.requiresAppAccess,
        requiredAppCapability:
        registeredAction.requiredAppCapability,
        riskLevel: registeredAction.riskLevel,
        isDestructive: registeredAction.isDestructive,
        routineId: routineId,
      );

      // 7. Return a prepared request. The execution service is not called
      // until the caller explicitly invokes executePreparedCommand().
      return _preparedResult(request);
    } on CommandEngineException catch (error) {
      return CommandEngineResult.failure(
        status: error.status,
        message: error.message,
        originalInput: input,
        errorCode: error.code,
      );
    } catch (_) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.internalError,
        message: 'Something went wrong while processing your command.',
        originalInput: input,
        errorCode: 'COMMAND_ENGINE_ERROR',
      );
    } finally {
      _isProcessing = false;
    }
  }

  // ==========================================================================
  // CUSTOM COMMAND MATCHING
  // ==========================================================================

  Future<CommandEngineResult?> _tryCustomCommand({
    required String input,
    required String normalizedInput,
    required CommandInputSource source,
    required bool confirmed,
    required String? routineId,
  }) async {
    final resolved =
    await _commandsRepository.findMatchingCommand(
      normalizedInput,
    );

    if (resolved == null) {
      return null;
    }

    final customCommand = resolved.command;
    final action = resolved.action;

    // The repository already checks ownership, command status,
    // action registration, enabled status and support.
    //
    // Recheck critical values before execution.
    if (!customCommand.isEnabled) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.customCommandDisabled,
        message: 'This custom command is disabled.',
        originalInput: input,
      );
    }

    if (!action.isRegistered ||
        !action.isEnabled ||
        !action.isSupported) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.actionUnavailable,
        message: 'The action for this custom command is unavailable.',
        originalInput: input,
        actionId: action.actionId,
      );
    }

    // The current Drift CustomCommand row does not persist separate
    // voiceEnabled/textEnabled flags. Until those columns are added through
    // a database migration and repository mapping, enabled custom commands
    // are available to both voice and text input sources.
    //
    // Keep the routine-specific restrictions below; they are persisted
    // through allowInRoutines and action.supportsRoutines.

    if (source == CommandInputSource.routine) {
      if (routineId == null || routineId.trim().isEmpty) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.invalidRoutine,
          message: 'A valid routine ID is required.',
          originalInput: input,
        );
      }

      if (!customCommand.allowInRoutines ||
          !action.supportsRoutines) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.notAllowedInRoutine,
          message:
          'This custom command cannot be used inside a routine.',
          originalInput: input,
          actionId: action.actionId,
        );
      }
    }

    // Parse only JSON data. Never evaluate it as code.
    final argumentsResult = _decodeArguments(
      customCommand.argumentsJson,
    );

    if (!argumentsResult.isSuccess) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.invalidArguments,
        message: argumentsResult.message,
        originalInput: input,
        actionId: action.actionId,
      );
    }

    final requiresConfirmation =
        customCommand.requiresConfirmation ||
            action.requiresConfirmation ||
            action.isDestructive ||
            _requiresConfirmationByRisk(action.riskLevel);

    final request = CommandExecutionRequest(
      actionId: action.actionId,
      handlerId: action.handlerId,
      nativeMethodId: action.nativeMethodId,
      arguments: Map<String, dynamic>.unmodifiable(
        argumentsResult.arguments,
      ),
      originalInput: input,
      description: customCommand.commandName,
      source: source,
      requiresConfirmation: requiresConfirmation,
      isConfirmed: confirmed,
      requiresUnlockedDevice: action.requiresUnlockedDevice,
      requiresRuntimePermission:
      action.requiresRuntimePermission,
      requiredRuntimePermission:
      action.requiredRuntimePermission,
      requiresSpecialAccess: action.requiresSpecialAccess,
      requiredSpecialAccess: action.requiredSpecialAccess,
      requiresAppAccess: action.requiresAppAccess,
      requiredAppCapability: action.requiredAppCapability,
      riskLevel: action.riskLevel,
      isDestructive: action.isDestructive,
      routineId: routineId,
      customCommandId: customCommand.id,
    );

    return _preparedResult(request);
  }

  // ==========================================================================
  // PREPARED COMMAND / EXPLICIT EXECUTION
  // ==========================================================================

  CommandEngineResult _preparedResult(CommandExecutionRequest request) {
    if (request.requiresConfirmation) {
      return CommandEngineResult.confirmationRequired(
        message: _confirmationMessage(request),
        originalInput: request.originalInput,
        actionId: request.actionId,
        riskLevel: request.riskLevel,
        request: request,
      );
    }

    return CommandEngineResult.ready(
      message: 'Command is ready to execute.',
      originalInput: request.originalInput,
      actionId: request.actionId,
      request: request,
    );
  }

  /// Executes a previously prepared, non-confirmation command.
  ///
  /// This method rechecks the trusted action registry and all request
  /// security metadata before delegating to the execution service.
  Future<CommandEngineResult> executePreparedCommand(
      CommandExecutionRequest request,
      ) async {
    if (_isDisposed) return _disposedResult();
    if (_isProcessing) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.busy,
        message: 'Kutty is already processing another command.',
      );
    }
    if (request.requiresConfirmation) {
      return CommandEngineResult.confirmationRequired(
        message: _confirmationMessage(request),
        originalInput: request.originalInput,
        actionId: request.actionId,
        riskLevel: request.riskLevel,
        request: request,
      );
    }

    _isProcessing = true;
    try {
      final validated = await _revalidateRequest(request);
      if (validated.error != null) return validated.error!;
      final freshRequest = validated.request!;
      if (freshRequest.requiresConfirmation && !freshRequest.isConfirmed) {
        return CommandEngineResult.confirmationRequired(
          message: _confirmationMessage(freshRequest),
          originalInput: freshRequest.originalInput,
          actionId: freshRequest.actionId,
          riskLevel: freshRequest.riskLevel,
          request: freshRequest,
        );
      }
      return await _executeRequest(freshRequest);
    } catch (_) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.internalError,
        message: 'Unable to execute the prepared command.',
        originalInput: request.originalInput,
        actionId: request.actionId,
      );
    } finally {
      _isProcessing = false;
    }
  }

  // ==========================================================================
  // EXECUTION
  // ==========================================================================

  Future<CommandEngineResult> _executeRequest(
      CommandExecutionRequest request,
      ) async {
    // This private method is reachable only through explicit execution APIs.
    // Never allow the engine to bypass confirmation.
    if (request.requiresConfirmation && !request.isConfirmed) {
      return CommandEngineResult.confirmationRequired(
        message: _confirmationMessage(request),
        originalInput: request.originalInput,
        actionId: request.actionId,
        riskLevel: request.riskLevel,
        request: request,
      );
    }

    final result = await _actionExecutor.execute(request);

    // Record custom-command usage only after the executor returns. A failure
    // to update analytics must never change the actual execution result.
    if (request.customCommandId != null) {
      try {
        await _commandsRepository.recordCommandExecution(
          commandId: request.customCommandId!,
          successful: result.status == CommandExecutionStatus.success,
          errorCode: result.errorCode,
        );
      } catch (_) {
        // Usage tracking is best-effort and is not execution authority.
      }
    }

    switch (result.status) {
      case CommandExecutionStatus.success:
        return CommandEngineResult.success(
          message: result.message,
          originalInput: request.originalInput,
          actionId: request.actionId,
          resultData: result.data,
        );

      case CommandExecutionStatus.requiresConfirmation:
        return CommandEngineResult.confirmationRequired(
          message: result.message,
          originalInput: request.originalInput,
          actionId: request.actionId,
          riskLevel: request.riskLevel,
          request: request,
        );

      case CommandExecutionStatus.permissionDenied:
        return CommandEngineResult.failure(
          status: CommandEngineStatus.permissionDenied,
          message: result.message,
          originalInput: request.originalInput,
          actionId: request.actionId,
          errorCode: result.errorCode,
        );

      case CommandExecutionStatus.requiresPermission:
        return CommandEngineResult.permissionRequired(
          message: result.message,
          originalInput: request.originalInput,
          actionId: request.actionId,
          permission: result.requiredPermission,
          specialAccess: result.requiredSpecialAccess,
        );

      case CommandExecutionStatus.requiresAppApproval:
        return CommandEngineResult.appApprovalRequired(
          message: result.message,
          originalInput: request.originalInput,
          actionId: request.actionId,
          packageName: result.packageName,
        );

      case CommandExecutionStatus.requiresUnlockedDevice:
        return CommandEngineResult.failure(
          status: CommandEngineStatus.deviceLocked,
          message: result.message,
          originalInput: request.originalInput,
          actionId: request.actionId,
        );

      case CommandExecutionStatus.requiresUserInput:
        return CommandEngineResult.needsUserInput(
          message: result.message,
          originalInput: request.originalInput,
          missingFields: result.missingFields,
          actionId: request.actionId,
        );

      case CommandExecutionStatus.unsupported:
        return CommandEngineResult.failure(
          status: CommandEngineStatus.actionUnsupported,
          message: result.message,
          originalInput: request.originalInput,
          actionId: request.actionId,
          errorCode: result.errorCode,
        );

      case CommandExecutionStatus.cancelled:
        return CommandEngineResult.failure(
          status: CommandEngineStatus.cancelled,
          message: result.message,
          originalInput: request.originalInput,
          actionId: request.actionId,
        );

      case CommandExecutionStatus.failed:
        return CommandEngineResult.failure(
          status: CommandEngineStatus.executionFailed,
          message: result.message,
          originalInput: request.originalInput,
          actionId: request.actionId,
          errorCode: result.errorCode,
        );
    }
  }

  // ==========================================================================
  // TRUSTED REQUEST REVALIDATION
  // ==========================================================================

  Future<_RequestValidationResult> _revalidateRequest(
      CommandExecutionRequest request,
      ) async {
    final action = await _commandsRepository.getActionById(request.actionId);
    if (_isDisposed) {
      return _RequestValidationResult.failure(_disposedResult());
    }
    if (action == null || !action.isRegistered) {
      return _RequestValidationResult.failure(
        CommandEngineResult.failure(
          status: CommandEngineStatus.actionNotRegistered,
          message: 'This action is no longer registered.',
          originalInput: request.originalInput,
          actionId: request.actionId,
        ),
      );
    }
    if (!action.isEnabled) {
      return _RequestValidationResult.failure(
        CommandEngineResult.failure(
          status: CommandEngineStatus.actionDisabled,
          message: 'This action is currently disabled.',
          originalInput: request.originalInput,
          actionId: request.actionId,
        ),
      );
    }
    if (!action.isSupported) {
      return _RequestValidationResult.failure(
        CommandEngineResult.failure(
          status: CommandEngineStatus.actionUnsupported,
          message: 'This action is not supported on this device.',
          originalInput: request.originalInput,
          actionId: request.actionId,
        ),
      );
    }

    if (request.source == CommandInputSource.routine) {
      if (request.routineId == null || request.routineId!.trim().isEmpty) {
        return _RequestValidationResult.failure(
          CommandEngineResult.failure(
            status: CommandEngineStatus.invalidRoutine,
            message: 'A valid routine ID is required.',
            originalInput: request.originalInput,
            actionId: request.actionId,
          ),
        );
      }
      if (!action.supportsRoutines) {
        return _RequestValidationResult.failure(
          CommandEngineResult.failure(
            status: CommandEngineStatus.notAllowedInRoutine,
            message: 'This action cannot be used inside a routine.',
            originalInput: request.originalInput,
            actionId: request.actionId,
          ),
        );
      }
    }

    if (request.customCommandId != null) {
      final resolved = await _commandsRepository.resolveCommandForExecution(
        request.customCommandId!,
      );
      if (_isDisposed) {
        return _RequestValidationResult.failure(_disposedResult());
      }
      if (resolved == null ||
          resolved.command.actionId != request.actionId ||
          resolved.action.actionId != action.actionId) {
        return _RequestValidationResult.failure(
          CommandEngineResult.failure(
            status: CommandEngineStatus.actionUnavailable,
            message: 'This custom command is no longer available.',
            originalInput: request.originalInput,
            actionId: request.actionId,
          ),
        );
      }
      if (request.source == CommandInputSource.routine &&
          (!resolved.command.allowInRoutines || !action.supportsRoutines)) {
        return _RequestValidationResult.failure(
          CommandEngineResult.failure(
            status: CommandEngineStatus.notAllowedInRoutine,
            message: 'This custom command cannot be used inside a routine.',
            originalInput: request.originalInput,
            actionId: request.actionId,
          ),
        );
      }
      final latestArguments = _decodeArguments(resolved.command.argumentsJson);
      if (!latestArguments.isSuccess ||
          jsonEncode(latestArguments.arguments) != jsonEncode(request.arguments)) {
        return _RequestValidationResult.failure(
          CommandEngineResult.failure(
            status: CommandEngineStatus.invalidConfirmation,
            message: 'This custom command changed after it was prepared. Please issue it again.',
            originalInput: request.originalInput,
            actionId: request.actionId,
          ),
        );
      }
    }

    final requiresConfirmation = request.requiresConfirmation ||
        action.requiresConfirmation ||
        _requiresConfirmationByRisk(action.riskLevel) ||
        action.isDestructive;

    final trustedRequest = CommandExecutionRequest(
      actionId: action.actionId,
      handlerId: action.handlerId,
      nativeMethodId: action.nativeMethodId,
      arguments: Map<String, dynamic>.unmodifiable(request.arguments),
      originalInput: request.originalInput,
      description: request.description,
      source: request.source,
      requiresConfirmation: requiresConfirmation,
      isConfirmed: request.isConfirmed,
      requiresUnlockedDevice: action.requiresUnlockedDevice,
      requiresRuntimePermission: action.requiresRuntimePermission,
      requiredRuntimePermission: action.requiredRuntimePermission,
      requiresSpecialAccess: action.requiresSpecialAccess,
      requiredSpecialAccess: action.requiredSpecialAccess,
      requiresAppAccess: action.requiresAppAccess,
      requiredAppCapability: action.requiredAppCapability,
      riskLevel: action.riskLevel,
      isDestructive: action.isDestructive,
      routineId: request.routineId,
      customCommandId: request.customCommandId,
    );
    return _RequestValidationResult.success(trustedRequest);
  }

  CommandEngineResult _disposedResult() =>
      CommandEngineResult.failure(
        status: CommandEngineStatus.engineDisposed,
        message: 'Kutty command engine is no longer available.',
      );

  // ==========================================================================
  // ARGUMENT HANDLING
  // ==========================================================================

  _ArgumentsDecodeResult _decodeArguments(String json) {
    if (json.trim().isEmpty) {
      return _ArgumentsDecodeResult.success({});
    }

    try {
      final decoded = jsonDecode(json);

      if (decoded is! Map) {
        return _ArgumentsDecodeResult.failure(
          'Command arguments must be a JSON object.',
        );
      }

      final result = <String, dynamic>{};

      for (final entry in decoded.entries) {
        if (entry.key is! String) {
          return _ArgumentsDecodeResult.failure(
            'Command argument keys must be strings.',
          );
        }

        result[entry.key as String] = entry.value;
      }

      return _ArgumentsDecodeResult.success(result);
    } on FormatException {
      return _ArgumentsDecodeResult.failure(
        'The saved custom command contains invalid arguments.',
      );
    } catch (_) {
      return _ArgumentsDecodeResult.failure(
        'Unable to read custom command arguments.',
      );
    }
  }

  // ==========================================================================
  // RISK AND CONFIRMATION
  // ==========================================================================

  bool _requiresConfirmationByRisk(String riskLevel) {
    final normalized = riskLevel.trim().toLowerCase();

    return normalized == 'high' || normalized == 'critical';
  }

  String _confirmationMessage(
      CommandExecutionRequest request,
      ) {
    if (request.isDestructive) {
      return 'This action may permanently change or delete data. Do you want to continue?';
    }

    if (request.riskLevel.toLowerCase() == 'critical') {
      return 'This is a critical action. Please confirm before Kutty continues.';
    }

    if (request.riskLevel.toLowerCase() == 'high') {
      return 'This action needs your confirmation before it can continue.';
    }

    return 'Should I continue with this action?';
  }

  // ==========================================================================
  // INPUT NORMALIZATION
  // ==========================================================================

  /// Normalizes text for matching.
  ///
  /// This is not speech recognition or translation.
  static String normalizeInput(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  // ==========================================================================
  // CONFIRMATION CONTINUATION
  // ==========================================================================

  /// Continues a previously confirmed execution request.
  ///
  /// Call this only after receiving an explicit confirmation from the user.
  ///
  /// The execution service must revalidate current permissions,
  /// action availability and app access before executing.
  Future<CommandEngineResult> confirmAndExecute(
      CommandExecutionRequest request,
      ) async {
    if (_isDisposed) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.engineDisposed,
        message: 'Kutty command engine is no longer available.',
      );
    }

    if (_isProcessing) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.busy,
        message: 'Kutty is already processing another command.',
      );
    }

    if (!request.requiresConfirmation) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.invalidConfirmation,
        message: 'This action is not waiting for confirmation.',
        actionId: request.actionId,
      );
    }

    _isProcessing = true;

    try {
      // Revalidate the action, custom-command ownership/status and current
      // security requirements before consuming this confirmation.
      final validated = await _revalidateRequest(request);
      if (validated.error != null) return validated.error!;

      final freshRequest = validated.request!;
      if (!freshRequest.requiresConfirmation) {
        return CommandEngineResult.failure(
          status: CommandEngineStatus.invalidConfirmation,
          message: 'This command is no longer awaiting confirmation.',
          actionId: request.actionId,
        );
      }

      final confirmedRequest = freshRequest.copyWith(
        isConfirmed: true,
      );
      return await _executeRequest(confirmedRequest);
    } catch (_) {
      return CommandEngineResult.failure(
        status: CommandEngineStatus.internalError,
        message: 'Unable to continue the confirmed action.',
        actionId: request.actionId,
      );
    } finally {
      _isProcessing = false;
    }
  }

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  void dispose() {
    _isDisposed = true;
  }
}

// ============================================================================
// CONFIGURATION
// ============================================================================

class CommandEngineConfig {
  const CommandEngineConfig({
    this.maximumInputLength = 2000,
    this.minimumRecognitionConfidence = 0.65,
  }) : assert(maximumInputLength > 0),
        assert(minimumRecognitionConfidence >= 0 &&
            minimumRecognitionConfidence <= 1);

  final int maximumInputLength;

  /// Reserved for recognizer implementations.
  final double minimumRecognitionConfidence;
}

// ============================================================================
// INTENT RECOGNITION CONTRACT
// ============================================================================

/// Adapter boundary for the app's IntentRecognitionService.
///
/// The recognizer service currently returns RecognizedIntent, while this
/// engine uses IntentRecognitionResult. Keep the conversion in a dedicated
/// adapter rather than duplicating recognition logic or importing UI/provider
/// models into this orchestration layer.
abstract class CommandIntentRecognizer {
  Future<IntentRecognitionResult> recognize({
    required String input,
    required String normalizedInput,
    required CommandInputSource source,
  });
}

enum IntentRecognitionStatus {
  recognized,
  unknown,
  lowConfidence,
  needsUserInput,
  failed,
}

class IntentRecognitionResult {
  const IntentRecognitionResult({
    required this.status,
    this.intent,
    this.confidence = 0,
    this.message,
    this.missingFields = const [],
  });

  final IntentRecognitionStatus status;
  final RecognizedCommandIntent? intent;
  final double confidence;
  final String? message;
  final List<String> missingFields;

  factory IntentRecognitionResult.recognized({
    required RecognizedCommandIntent intent,
    required double confidence,
  }) {
    return IntentRecognitionResult(
      status: IntentRecognitionStatus.recognized,
      intent: intent,
      confidence: confidence,
    );
  }

  factory IntentRecognitionResult.unknown({
    String? message,
  }) {
    return IntentRecognitionResult(
      status: IntentRecognitionStatus.unknown,
      message: message,
    );
  }

  factory IntentRecognitionResult.lowConfidence({
    required double confidence,
    String? message,
  }) {
    return IntentRecognitionResult(
      status: IntentRecognitionStatus.lowConfidence,
      confidence: confidence,
      message: message,
    );
  }

  factory IntentRecognitionResult.needsUserInput({
    required List<String> missingFields,
    String? message,
  }) {
    return IntentRecognitionResult(
      status: IntentRecognitionStatus.needsUserInput,
      missingFields: missingFields,
      message: message,
    );
  }

  factory IntentRecognitionResult.failure({
    String? message,
  }) {
    return IntentRecognitionResult(
      status: IntentRecognitionStatus.failed,
      message: message,
    );
  }
}

// ============================================================================
// RECOGNIZED INTENT
// ============================================================================

class RecognizedCommandIntent {
  const RecognizedCommandIntent({
    required this.actionId,
    this.arguments = const {},
    this.description = '',
  });

  /// Must match a registered action ID.
  final String actionId;

  /// Structured action arguments.
  final Map<String, dynamic> arguments;

  /// Human-readable action description.
  final String description;

  List<String> validate() {
    final errors = <String>[];

    if (actionId.trim().isEmpty) {
      errors.add('Action ID cannot be empty.');
    }

    if (actionId.length > 150) {
      errors.add('Action ID is too long.');
    }

    if (description.length > 1000) {
      errors.add('Action description is too long.');
    }

    try {
      jsonEncode(arguments);
    } catch (_) {
      errors.add('Action arguments must be JSON serializable.');
    }

    return errors;
  }
}

// ============================================================================
// EXECUTION REQUEST
// ============================================================================

class CommandExecutionRequest {
  const CommandExecutionRequest({
    required this.actionId,
    required this.handlerId,
    required this.arguments,
    required this.originalInput,
    required this.description,
    required this.source,
    required this.requiresConfirmation,
    required this.isConfirmed,
    required this.requiresUnlockedDevice,
    required this.requiresRuntimePermission,
    required this.requiresSpecialAccess,
    required this.requiresAppAccess,
    required this.riskLevel,
    required this.isDestructive,
    this.nativeMethodId,
    this.requiredRuntimePermission,
    this.requiredSpecialAccess,
    this.requiredAppCapability,
    this.routineId,
    this.customCommandId,
  });

  final String actionId;
  final String handlerId;
  final String? nativeMethodId;

  final Map<String, dynamic> arguments;

  final String originalInput;
  final String description;
  final CommandInputSource source;

  final bool requiresConfirmation;
  final bool isConfirmed;
  final bool requiresUnlockedDevice;

  final bool requiresRuntimePermission;
  final String? requiredRuntimePermission;

  final bool requiresSpecialAccess;
  final String? requiredSpecialAccess;

  final bool requiresAppAccess;
  final String? requiredAppCapability;

  final String riskLevel;
  final bool isDestructive;

  final String? routineId;
  final int? customCommandId;

  CommandExecutionRequest copyWith({
    bool? isConfirmed,
  }) {
    return CommandExecutionRequest(
      actionId: actionId,
      handlerId: handlerId,
      nativeMethodId: nativeMethodId,
      arguments: arguments,
      originalInput: originalInput,
      description: description,
      source: source,
      requiresConfirmation:
      requiresConfirmation,
      isConfirmed: isConfirmed ?? this.isConfirmed,
      requiresUnlockedDevice: requiresUnlockedDevice,
      requiresRuntimePermission: requiresRuntimePermission,
      requiredRuntimePermission: requiredRuntimePermission,
      requiresSpecialAccess: requiresSpecialAccess,
      requiredSpecialAccess: requiredSpecialAccess,
      requiresAppAccess: requiresAppAccess,
      requiredAppCapability: requiredAppCapability,
      riskLevel: riskLevel,
      isDestructive: isDestructive,
      routineId: routineId,
      customCommandId: customCommandId,
    );
  }
}

// ============================================================================
// EXECUTION SERVICE CONTRACT
// ============================================================================

/// Adapter boundary for CommandExecutionService.
///
/// CommandExecutionService owns its own one-use confirmation IDs. An adapter
/// must preserve those IDs and call confirmExecution() for confirmation; it
/// must never translate confirmation into a caller-supplied boolean.
abstract class CommandActionExecutor {
  /// Executes only through a trusted action registry.
  ///
  /// The implementation must:
  /// 1. Resolve handlerId from a fixed handler registry.
  /// 2. Validate arguments against the registered schema.
  /// 3. Check current user app approval and app capability.
  /// 4. Check Android runtime permissions.
  /// 5. Check Android special access.
  /// 6. Check device unlock requirement.
  /// 7. Enforce confirmation and risk policies.
  /// 8. Execute only a registered handler.
  /// 9. Return an explicit execution result.
  Future<CommandExecutionOutcome> execute(
      CommandExecutionRequest request,
      );
}

enum CommandExecutionStatus {
  success,
  failed,
  cancelled,
  requiresConfirmation,
  requiresPermission,
  permissionDenied,
  requiresAppApproval,
  requiresUnlockedDevice,
  requiresUserInput,
  unsupported,
}

class CommandExecutionOutcome {
  const CommandExecutionOutcome({
    required this.status,
    required this.message,
    this.data = const {},
    this.errorCode,
    this.requiredPermission,
    this.requiredSpecialAccess,
    this.packageName,
    this.missingFields = const [],
  });

  final CommandExecutionStatus status;
  final String message;
  final Map<String, dynamic> data;
  final String? errorCode;
  final String? requiredPermission;
  final String? requiredSpecialAccess;
  final String? packageName;
  final List<String> missingFields;

  factory CommandExecutionOutcome.success({
    required String message,
    Map<String, dynamic> data = const {},
  }) {
    return CommandExecutionOutcome(
      status: CommandExecutionStatus.success,
      message: message,
      data: data,
    );
  }

  factory CommandExecutionOutcome.failure({
    required String message,
    String? errorCode,
  }) {
    return CommandExecutionOutcome(
      status: CommandExecutionStatus.failed,
      message: message,
      errorCode: errorCode,
    );
  }

  factory CommandExecutionOutcome.permissionRequired({
    required String message,
    String? permission,
    String? specialAccess,
  }) {
    return CommandExecutionOutcome(
      status: CommandExecutionStatus.requiresPermission,
      message: message,
      requiredPermission: permission,
      requiredSpecialAccess: specialAccess,
    );
  }

  factory CommandExecutionOutcome.appApprovalRequired({
    required String message,
    String? packageName,
  }) {
    return CommandExecutionOutcome(
      status: CommandExecutionStatus.requiresAppApproval,
      message: message,
      packageName: packageName,
    );
  }

  factory CommandExecutionOutcome.needsUserInput({
    required String message,
    required List<String> missingFields,
  }) {
    return CommandExecutionOutcome(
      status: CommandExecutionStatus.requiresUserInput,
      message: message,
      missingFields: missingFields,
    );
  }
}

// ============================================================================
// ENGINE RESULT
// ============================================================================

enum CommandEngineStatus {
  success,
  emptyInput,
  inputTooLong,
  busy,
  engineDisposed,
  unknownCommand,
  lowConfidence,
  recognitionFailed,
  invalidIntent,
  invalidArguments,
  actionNotRegistered,
  actionDisabled,
  actionUnsupported,
  actionUnavailable,
  customCommandDisabled,
  inputSourceNotAllowed,
  invalidRoutine,
  notAllowedInRoutine,
  ready,
  needsUserInput,
  confirmationRequired,
  invalidConfirmation,
  permissionRequired,
  permissionDenied,
  appApprovalRequired,
  deviceLocked,
  executionFailed,
  cancelled,
  internalError,
}

class CommandEngineResult {
  const CommandEngineResult({
    required this.status,
    required this.message,
    this.originalInput,
    this.actionId,
    this.errorCode,
    this.confidence,
    this.resultData = const {},
    this.missingFields = const [],
    this.requiredPermission,
    this.requiredSpecialAccess,
    this.packageName,
    this.riskLevel,
    this.pendingRequest,
  });

  final CommandEngineStatus status;
  final String message;
  final String? originalInput;
  final String? actionId;
  final String? errorCode;
  final double? confidence;

  final Map<String, dynamic> resultData;
  final List<String> missingFields;

  final String? requiredPermission;
  final String? requiredSpecialAccess;
  final String? packageName;

  final String? riskLevel;
  final CommandExecutionRequest? pendingRequest;

  bool get isSuccess => status == CommandEngineStatus.success;

  bool get isFailure =>
      !isSuccess &&
          !isReady &&
          !needsConfirmation &&
          !needsPermission &&
          !needsAppApproval &&
          !needsUserInput;

  bool get needsConfirmation =>
      status == CommandEngineStatus.confirmationRequired;

  bool get needsPermission =>
      status == CommandEngineStatus.permissionRequired;

  bool get needsAppApproval =>
      status == CommandEngineStatus.appApprovalRequired;

  bool get isReady => status == CommandEngineStatus.ready;

  bool get needsUserInput =>
      status == CommandEngineStatus.needsUserInput || missingFields.isNotEmpty;

  factory CommandEngineResult.success({
    required String message,
    String? originalInput,
    String? actionId,
    Map<String, dynamic> resultData = const {},
  }) {
    return CommandEngineResult(
      status: CommandEngineStatus.success,
      message: message,
      originalInput: originalInput,
      actionId: actionId,
      resultData: resultData,
    );
  }

  factory CommandEngineResult.failure({
    required CommandEngineStatus status,
    required String message,
    String? originalInput,
    String? actionId,
    String? errorCode,
    double? confidence,
  }) {
    return CommandEngineResult(
      status: status,
      message: message,
      originalInput: originalInput,
      actionId: actionId,
      errorCode: errorCode,
      confidence: confidence,
    );
  }

  factory CommandEngineResult.ready({
    required String message,
    String? originalInput,
    String? actionId,
    required CommandExecutionRequest request,
  }) {
    return CommandEngineResult(
      status: CommandEngineStatus.ready,
      message: message,
      originalInput: originalInput,
      actionId: actionId,
      pendingRequest: request,
    );
  }

  factory CommandEngineResult.confirmationRequired({
    required String message,
    String? originalInput,
    String? actionId,
    String? riskLevel,
    required CommandExecutionRequest request,
  }) {
    return CommandEngineResult(
      status: CommandEngineStatus.confirmationRequired,
      message: message,
      originalInput: originalInput,
      actionId: actionId,
      riskLevel: riskLevel,
      pendingRequest: request,
    );
  }

  factory CommandEngineResult.permissionRequired({
    required String message,
    String? originalInput,
    String? actionId,
    String? permission,
    String? specialAccess,
  }) {
    return CommandEngineResult(
      status: CommandEngineStatus.permissionRequired,
      message: message,
      originalInput: originalInput,
      actionId: actionId,
      requiredPermission: permission,
      requiredSpecialAccess: specialAccess,
    );
  }

  factory CommandEngineResult.appApprovalRequired({
    required String message,
    String? originalInput,
    String? actionId,
    String? packageName,
  }) {
    return CommandEngineResult(
      status: CommandEngineStatus.appApprovalRequired,
      message: message,
      originalInput: originalInput,
      actionId: actionId,
      packageName: packageName,
    );
  }

  factory CommandEngineResult.needsUserInput({
    required String message,
    String? originalInput,
    String? actionId,
    List<String> missingFields = const [],
  }) {
    return CommandEngineResult(
      status: CommandEngineStatus.needsUserInput,
      message: message,
      originalInput: originalInput,
      actionId: actionId,
      missingFields: missingFields,
    );
  }
}

// ============================================================================
// INTERNAL REQUEST VALIDATION RESULT
// ============================================================================

class _RequestValidationResult {
  const _RequestValidationResult._({this.request, this.error});

  factory _RequestValidationResult.success(CommandExecutionRequest request) =>
      _RequestValidationResult._(request: request);

  factory _RequestValidationResult.failure(CommandEngineResult error) =>
      _RequestValidationResult._(error: error);

  final CommandExecutionRequest? request;
  final CommandEngineResult? error;
}

// ============================================================================
// ENGINE EXCEPTION
// ============================================================================

class CommandEngineException implements Exception {
  const CommandEngineException({
    required this.message,
    required this.status,
    this.code,
  });

  final String message;
  final CommandEngineStatus status;
  final String? code;

  @override
  String toString() => message;
}

// ============================================================================
// INTERNAL ARGUMENT DECODER RESULT
// ============================================================================

class _ArgumentsDecodeResult {
  const _ArgumentsDecodeResult._({
    required this.isSuccess,
    required this.arguments,
    required this.message,
  });

  factory _ArgumentsDecodeResult.success(
      Map<String, dynamic> arguments,
      ) {
    return _ArgumentsDecodeResult._(
      isSuccess: true,
      arguments: arguments,
      message: '',
    );
  }

  factory _ArgumentsDecodeResult.failure(String message) {
    return _ArgumentsDecodeResult._(
      isSuccess: false,
      arguments: const {},
      message: message,
    );
  }

  final bool isSuccess;
  final Map<String, dynamic> arguments;
  final String message;
}


