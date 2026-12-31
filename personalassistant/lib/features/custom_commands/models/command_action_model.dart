

import 'dart:convert';

/// Supported actions that Kutty can execute.
///
/// Every recognized command must be converted into one of these
/// predefined actions before execution.
enum CommandActionType {
  // Communication
  makeCall,
  openDialer,
  sendSms,
  openSmsApp,
  openWhatsApp,
  openWhatsAppBusiness,
  openEmail,
  openContacts,

  // Contacts
  searchContact,
  viewContact,

  // Organizer
  createNote,
  readNotes,
  updateNote,
  deleteNote,
  createReminder,
  updateReminder,
  deleteReminder,
  createAlarm,
  updateAlarm,
  deleteAlarm,
  createTimer,
  cancelTimer,
  createTodo,
  completeTodo,
  deleteTodo,

  // Installed applications
  openApp,
  closeApp,
  searchInstalledApps,

  // Device controls
  enableBluetooth,
  disableBluetooth,
  openBluetoothSettings,
  enableWifi,
  disableWifi,
  openWifiSettings,
  setVolume,
  increaseVolume,
  decreaseVolume,
  setBrightness,
  increaseBrightness,
  decreaseBrightness,
  enableFlashlight,
  disableFlashlight,
  openSettings,
  openDisplaySettings,
  openSoundSettings,
  openLocationSettings,
  enableDoNotDisturb,
  disableDoNotDisturb,

  // Notifications
  readNotifications,
  clearNotifications,
  openNotifications,

  // Assistant controls
  changeAssistantName,
  changeWakePhrase,
  changeLanguage,
  changeVoice,
  changeTheme,
  repeatLastResponse,
  stopSpeaking,

  // Routines
  executeRoutine,
  createRoutine,

  // Navigation and system
  openUrl,
  openCamera,
  openGallery,
  openCalculator,
  openCalendar,
  openClock,

  // General
  answerQuestion,
  showHelp,
  unknown,
}

/// Current execution state of an action.
enum CommandActionStatus {
  pending,
  validating,
  awaitingConfirmation,
  awaitingPermission,
  executing,
  completed,
  failed,
  cancelled,
  skipped,
  expired,
}

/// Risk level associated with an action.
enum CommandActionRisk {
  low,
  medium,
  high,
  critical,
}

/// Permission categories required by actions.
enum CommandPermission {
  none,
  contacts,
  phone,
  sms,
  microphone,
  notifications,
  exactAlarm,
  bluetooth,
  camera,
  location,
  storage,
  doNotDisturb,
  accessibility,
  appLaunch,
  deviceSettings,
}

/// Source through which the command was received.
enum CommandInputSource {
  voice,
  text,
  quickAction,
  routine,
  notification,
  system,
}

/// Result of executing an action.
enum CommandActionResultStatus {
  success,
  failure,
  cancelled,
  permissionDenied,
  unsupported,
  requiresUserInput,
}

/// Immutable model representing one executable Kutty action.
///
/// This model describes an action. It does not execute it.
///
/// The actual execution must happen through a trusted action registry
/// that validates the action type, arguments, permissions and
/// confirmation requirements.
class CommandActionModel {
  const CommandActionModel({
    required this.actionId,
    required this.commandId,
    required this.type,
    required this.status,
    required this.createdAt,
    this.originalCommand = '',
    this.description = '',
    this.arguments = const {},
    this.requiredPermissions = const [],
    this.risk = CommandActionRisk.low,
    this.requiresConfirmation = false,
    this.isConfirmed = false,
    this.inputSource = CommandInputSource.voice,
    this.startedAt,
    this.completedAt,
    this.expiresAt,
    this.resultMessage,
    this.errorCode,
    this.errorMessage,
    this.resultData = const {},
    this.executionAttempt = 0,
    this.parentActionId,
    this.routineId,
  });

  /// Unique ID of this action.
  final String actionId;

  /// ID of the recognized command that created this action.
  final String commandId;

  /// Action to be performed.
  final CommandActionType type;

  /// Current execution status.
  final CommandActionStatus status;

  /// Original text recognized by Kutty.
  final String originalCommand;

  /// Human-readable explanation of the action.
  final String description;

  /// Structured parameters required by the action.
  ///
  /// Example:
  /// {
  ///   "phoneNumber": "+911234567890",
  ///   "contactName": "Arun"
  /// }
  final Map<String, dynamic> arguments;

  /// Permissions required before executing this action.
  final List<CommandPermission> requiredPermissions;

  /// Risk level of this action.
  final CommandActionRisk risk;

  /// Whether the action requires explicit user confirmation.
  final bool requiresConfirmation;

  /// Whether the user has confirmed the action.
  final bool isConfirmed;

  /// How the command entered the assistant.
  final CommandInputSource inputSource;

  /// When the action was created.
  final DateTime createdAt;

  /// When execution started.
  final DateTime? startedAt;

  /// When execution finished.
  final DateTime? completedAt;

  /// Optional expiry time for an action.
  final DateTime? expiresAt;

  /// Human-readable execution result.
  final String? resultMessage;

  /// Machine-readable error code.
  final String? errorCode;

  /// Human-readable error details.
  final String? errorMessage;

  /// Structured result returned by the action executor.
  final Map<String, dynamic> resultData;

  /// Number of execution attempts.
  final int executionAttempt;

  /// Parent action ID when this action belongs to a sequence.
  final String? parentActionId;

  /// Routine ID when this action belongs to a routine.
  final String? routineId;

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  bool get isPending => status == CommandActionStatus.pending;

  bool get isCompleted => status == CommandActionStatus.completed;

  bool get isFailed => status == CommandActionStatus.failed;

  bool get isCancelled => status == CommandActionStatus.cancelled;

  bool get isExecuting => status == CommandActionStatus.executing;

  bool get isWaitingForConfirmation =>
      status == CommandActionStatus.awaitingConfirmation;

  bool get isWaitingForPermission =>
      status == CommandActionStatus.awaitingPermission;

  bool get hasStarted => startedAt != null;

  bool get hasFinished => completedAt != null;

  bool get hasError =>
      errorCode != null || errorMessage != null;

  bool get hasExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  bool get canExecute =>
      status == CommandActionStatus.pending &&
          !hasExpired &&
          (!requiresConfirmation || isConfirmed);

  bool get needsConfirmation =>
      requiresConfirmation && !isConfirmed;

  bool get needsPermissions => requiredPermissions.isNotEmpty;

  bool get isHighRisk =>
      risk == CommandActionRisk.high ||
          risk == CommandActionRisk.critical;

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  /// Validates the action before it reaches the executor.
  ///
  /// Returns a list of validation errors.
  List<String> validate() {
    final errors = <String>[];

    if (actionId.trim().isEmpty) {
      errors.add('Action ID cannot be empty.');
    }

    if (commandId.trim().isEmpty) {
      errors.add('Command ID cannot be empty.');
    }

    if (originalCommand.length > 2000) {
      errors.add('Original command is too long.');
    }

    if (description.length > 1000) {
      errors.add('Action description is too long.');
    }

    if (executionAttempt < 0) {
      errors.add('Execution attempt cannot be negative.');
    }

    if (startedAt != null && startedAt!.isBefore(createdAt)) {
      errors.add('Execution start time cannot be before creation time.');
    }

    if (completedAt != null) {
      if (startedAt == null) {
        errors.add('Completed action must have a start time.');
      } else if (completedAt!.isBefore(startedAt!)) {
        errors.add('Completion time cannot be before start time.');
      }
    }

    if (expiresAt != null && expiresAt!.isBefore(createdAt)) {
      errors.add('Expiry time cannot be before creation time.');
    }

    if (requiresConfirmation && isConfirmed &&
        status == CommandActionStatus.pending) {
      // Valid state: confirmation may have happened before execution.
    }

    if (status == CommandActionStatus.completed &&
        completedAt == null) {
      errors.add('Completed action must have a completion time.');
    }

    if (status == CommandActionStatus.failed &&
        errorCode == null &&
        errorMessage == null) {
      errors.add('Failed action should include error details.');
    }

    if (status == CommandActionStatus.awaitingConfirmation &&
        !requiresConfirmation) {
      errors.add(
        'Action cannot await confirmation when confirmation is not required.',
      );
    }

    if (status == CommandActionStatus.expired && expiresAt == null) {
      errors.add('Expired action must have an expiry time.');
    }

    try {
      jsonEncode(arguments);
    } catch (_) {
      errors.add('Action arguments must contain JSON-serializable values.');
    }

    try {
      jsonEncode(resultData);
    } catch (_) {
      errors.add('Action result data must be JSON-serializable.');
    }

    return errors;
  }

  /// Throws an ArgumentError if this action is invalid.
  void validateOrThrow() {
    final errors = validate();

    if (errors.isNotEmpty) {
      throw ArgumentError(
        'Invalid CommandActionModel: ${errors.join(' ')}',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // STATE TRANSITIONS
  // ---------------------------------------------------------------------------

  /// Marks this action as waiting for confirmation.
  CommandActionModel requestConfirmation() {
    if (!requiresConfirmation) {
      throw StateError(
        'This action does not require confirmation.',
      );
    }

    if (isConfirmed) {
      throw StateError(
        'This action has already been confirmed.',
      );
    }

    if (hasExpired) {
      throw StateError('This action has expired.');
    }

    return copyWith(
      status: CommandActionStatus.awaitingConfirmation,
    );
  }

  /// Records the user's confirmation.
  CommandActionModel confirm() {
    if (!requiresConfirmation) {
      throw StateError(
        'This action does not require confirmation.',
      );
    }

    if (status != CommandActionStatus.awaitingConfirmation &&
        status != CommandActionStatus.pending) {
      throw StateError(
        'This action cannot be confirmed in its current state.',
      );
    }

    if (hasExpired) {
      throw StateError('This action has expired.');
    }

    return copyWith(
      isConfirmed: true,
      status: CommandActionStatus.pending,
    );
  }

  /// Marks this action as waiting for permission.
  CommandActionModel waitForPermission() {
    if (status != CommandActionStatus.pending) {
      throw StateError(
        'Only pending actions can wait for permission.',
      );
    }

    if (needsConfirmation) {
      throw StateError(
        'Confirmation is required before permission handling.',
      );
    }

    return copyWith(
      status: CommandActionStatus.awaitingPermission,
    );
  }

  /// Marks the action as ready for execution.
  CommandActionModel startExecution({
    DateTime? time,
  }) {
    if (hasExpired) {
      throw StateError('This action has expired.');
    }

    if (needsConfirmation) {
      throw StateError(
        'User confirmation is required before execution.',
      );
    }

    if (status != CommandActionStatus.pending &&
        status != CommandActionStatus.awaitingPermission) {
      throw StateError(
        'Action cannot start from its current status.',
      );
    }

    return copyWith(
      status: CommandActionStatus.executing,
      startedAt: time ?? DateTime.now(),
      completedAt: null,
      executionAttempt: executionAttempt + 1,
      clearError: true,
      clearResultMessage: true,
      clearResultData: true,
    );
  }

  /// Marks the action as completed successfully.
  CommandActionModel complete({
    String? message,
    Map<String, dynamic>? data,
    DateTime? time,
  }) {
    if (status != CommandActionStatus.executing) {
      throw StateError(
        'Only executing actions can be completed.',
      );
    }

    return copyWith(
      status: CommandActionStatus.completed,
      completedAt: time ?? DateTime.now(),
      resultMessage: message,
      resultData: data ?? const {},
      clearError: true,
    );
  }

  /// Marks the action as failed.
  CommandActionModel fail({
    required String errorCode,
    required String errorMessage,
    DateTime? time,
  }) {
    if (status != CommandActionStatus.executing &&
        status != CommandActionStatus.pending &&
        status != CommandActionStatus.awaitingPermission) {
      throw StateError(
        'Action cannot be failed from its current status.',
      );
    }

    return copyWith(
      status: CommandActionStatus.failed,
      completedAt: time ?? DateTime.now(),
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }

  /// Cancels an action.
  CommandActionModel cancel({
    String? reason,
    DateTime? time,
  }) {
    if (status == CommandActionStatus.completed ||
        status == CommandActionStatus.failed ||
        status == CommandActionStatus.cancelled) {
      throw StateError(
        'A finished action cannot be cancelled.',
      );
    }

    return copyWith(
      status: CommandActionStatus.cancelled,
      completedAt: time ?? DateTime.now(),
      resultMessage: reason ?? 'Action cancelled by the user.',
    );
  }

  /// Marks an action as expired.
  CommandActionModel expire({
    DateTime? time,
  }) {
    if (expiresAt == null) {
      throw StateError(
        'Cannot expire an action without an expiry time.',
      );
    }

    if (status == CommandActionStatus.completed ||
        status == CommandActionStatus.failed ||
        status == CommandActionStatus.cancelled) {
      throw StateError(
        'A finished action cannot be expired.',
      );
    }

    return copyWith(
      status: CommandActionStatus.expired,
      completedAt: time ?? DateTime.now(),
      resultMessage: 'Action expired.',
    );
  }

  // ---------------------------------------------------------------------------
  // COPY
  // ---------------------------------------------------------------------------

  CommandActionModel copyWith({
    String? actionId,
    String? commandId,
    CommandActionType? type,
    CommandActionStatus? status,
    String? originalCommand,
    String? description,
    Map<String, dynamic>? arguments,
    List<CommandPermission>? requiredPermissions,
    CommandActionRisk? risk,
    bool? requiresConfirmation,
    bool? isConfirmed,
    CommandInputSource? inputSource,
    DateTime? createdAt,
    DateTime? startedAt,
    DateTime? completedAt,
    DateTime? expiresAt,
    String? resultMessage,
    String? errorCode,
    String? errorMessage,
    Map<String, dynamic>? resultData,
    int? executionAttempt,
    String? parentActionId,
    String? routineId,
    bool clearStartedAt = false,
    bool clearCompletedAt = false,
    bool clearExpiresAt = false,
    bool clearResultMessage = false,
    bool clearError = false,
    bool clearResultData = false,
    bool clearParentActionId = false,
    bool clearRoutineId = false,
  }) {
    return CommandActionModel(
      actionId: actionId ?? this.actionId,
      commandId: commandId ?? this.commandId,
      type: type ?? this.type,
      status: status ?? this.status,
      originalCommand: originalCommand ?? this.originalCommand,
      description: description ?? this.description,
      arguments: arguments ?? this.arguments,
      requiredPermissions:
      requiredPermissions ?? this.requiredPermissions,
      risk: risk ?? this.risk,
      requiresConfirmation:
      requiresConfirmation ?? this.requiresConfirmation,
      isConfirmed: isConfirmed ?? this.isConfirmed,
      inputSource: inputSource ?? this.inputSource,
      createdAt: createdAt ?? this.createdAt,
      startedAt:
      clearStartedAt ? null : startedAt ?? this.startedAt,
      completedAt:
      clearCompletedAt ? null : completedAt ?? this.completedAt,
      expiresAt:
      clearExpiresAt ? null : expiresAt ?? this.expiresAt,
      resultMessage: clearResultMessage
          ? null
          : resultMessage ?? this.resultMessage,
      errorCode: clearError ? null : errorCode ?? this.errorCode,
      errorMessage:
      clearError ? null : errorMessage ?? this.errorMessage,
      resultData: clearResultData
          ? const {}
          : resultData ?? this.resultData,
      executionAttempt: executionAttempt ?? this.executionAttempt,
      parentActionId: clearParentActionId
          ? null
          : parentActionId ?? this.parentActionId,
      routineId:
      clearRoutineId ? null : routineId ?? this.routineId,
    );
  }

  // ---------------------------------------------------------------------------
  // DATABASE SERIALIZATION
  // ---------------------------------------------------------------------------

  /// Converts the model into a SQLite-compatible map.
  ///
  /// Enum values are stored by name. Timestamps are stored as
  /// ISO-8601 strings.
  Map<String, dynamic> toMap() {
    return {
      'action_id': actionId,
      'command_id': commandId,
      'action_type': type.name,
      'status': status.name,
      'original_command': originalCommand,
      'description': description,
      'arguments_json': jsonEncode(arguments),
      'required_permissions_json': jsonEncode(
        requiredPermissions.map((item) => item.name).toList(),
      ),
      'risk': risk.name,
      'requires_confirmation': requiresConfirmation ? 1 : 0,
      'is_confirmed': isConfirmed ? 1 : 0,
      'input_source': inputSource.name,
      'created_at': createdAt.toIso8601String(),
      'started_at': startedAt?.toIso8601String(),
      'completed_at': completedAt?.toIso8601String(),
      'expires_at': expiresAt?.toIso8601String(),
      'result_message': resultMessage,
      'error_code': errorCode,
      'error_message': errorMessage,
      'result_data_json': jsonEncode(resultData),
      'execution_attempt': executionAttempt,
      'parent_action_id': parentActionId,
      'routine_id': routineId,
    };
  }

  /// Creates a model from a SQLite-compatible map.
  factory CommandActionModel.fromMap(Map<String, dynamic> map) {
    return CommandActionModel(
      actionId: _requiredString(map['action_id'], 'action_id'),
      commandId: _requiredString(map['command_id'], 'command_id'),
      type: _enumFromName(
        CommandActionType.values,
        map['action_type'],
        CommandActionType.unknown,
      ),
      status: _enumFromName(
        CommandActionStatus.values,
        map['status'],
        CommandActionStatus.pending,
      ),
      originalCommand: _stringValue(map['original_command']),
      description: _stringValue(map['description']),
      arguments: _decodeMap(map['arguments_json']),
      requiredPermissions: _decodePermissions(
        map['required_permissions_json'],
      ),
      risk: _enumFromName(
        CommandActionRisk.values,
        map['risk'],
        CommandActionRisk.low,
      ),
      requiresConfirmation: _boolValue(
        map['requires_confirmation'],
      ),
      isConfirmed: _boolValue(map['is_confirmed']),
      inputSource: _enumFromName(
        CommandInputSource.values,
        map['input_source'],
        CommandInputSource.voice,
      ),
      createdAt: _dateValue(map['created_at']) ?? DateTime.now(),
      startedAt: _dateValue(map['started_at']),
      completedAt: _dateValue(map['completed_at']),
      expiresAt: _dateValue(map['expires_at']),
      resultMessage: _nullableString(map['result_message']),
      errorCode: _nullableString(map['error_code']),
      errorMessage: _nullableString(map['error_message']),
      resultData: _decodeMap(map['result_data_json']),
      executionAttempt: _intValue(map['execution_attempt']),
      parentActionId: _nullableString(map['parent_action_id']),
      routineId: _nullableString(map['routine_id']),
    );
  }

  // ---------------------------------------------------------------------------
  // JSON SERIALIZATION
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() => toMap();

  factory CommandActionModel.fromJson(
      Map<String, dynamic> json,
      ) {
    return CommandActionModel.fromMap(json);
  }

  // ---------------------------------------------------------------------------
  // HELPER METHODS
  // ---------------------------------------------------------------------------

  static String _requiredString(dynamic value, String field) {
    final result = _stringValue(value).trim();

    if (result.isEmpty) {
      throw FormatException(
        'Required field "$field" is missing.',
      );
    }

    return result;
  }

  static String _stringValue(dynamic value) {
    return value?.toString() ?? '';
  }

  static String? _nullableString(dynamic value) {
    if (value == null) return null;

    final result = value.toString();

    return result.isEmpty ? null : result;
  }

  static int _intValue(dynamic value) {
    if (value is int) return value;

    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static bool _boolValue(dynamic value) {
    if (value is bool) return value;

    if (value is num) return value != 0;

    if (value is String) {
      return value.toLowerCase() == 'true' || value == '1';
    }

    return false;
  }

  static DateTime? _dateValue(dynamic value) {
    if (value == null) return null;

    if (value is DateTime) return value;

    return DateTime.tryParse(value.toString());
  }

  static Map<String, dynamic> _decodeMap(dynamic value) {
    if (value == null) return {};

    if (value is Map<String, dynamic>) {
      return Map<String, dynamic>.from(value);
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    if (value is String && value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(value);

        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        return {};
      }
    }

    return {};
  }

  static List<CommandPermission> _decodePermissions(dynamic value) {
    if (value == null) return [];

    dynamic decoded = value;

    if (value is String) {
      try {
        decoded = jsonDecode(value);
      } catch (_) {
        return [];
      }
    }

    if (decoded is! List) return [];

    final result = <CommandPermission>[];

    for (final item in decoded) {
      final permissionName = item?.toString();

      // Ignore unknown permission names instead of assigning a null
      // fallback to the non-nullable CommandPermission enum type.
      for (final permission in CommandPermission.values) {
        if (permission.name == permissionName) {
          if (!result.contains(permission)) {
            result.add(permission);
          }
          break;
        }
      }
    }

    return result;
  }

  static T _enumFromName<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    final name = value?.toString();

    for (final item in values) {
      if (item.name == name) return item;
    }

    return fallback;
  }

  @override
  String toString() {
    return 'CommandActionModel('
        'actionId: $actionId, '
        'commandId: $commandId, '
        'type: ${type.name}, '
        'status: ${status.name}, '
        'risk: ${risk.name}'
        ')';
  }
}
