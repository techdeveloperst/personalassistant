
import 'dart:convert';

/// ============================================================================
/// COMMAND RESULT – KUTTY
/// ============================================================================
///
/// Represents the result of processing or executing a voice/text command.
///
/// Used by:
/// - CommandEngine
/// - IntentRecognitionService
/// - CommandExecutionService
/// - VoiceAssistantProvider
/// - ConversationProvider
///
/// This model does NOT execute commands.
///
/// It communicates:
/// - Whether a command was understood.
/// - Whether an action was found.
/// - Whether confirmation is required.
/// - Whether Android permission is required.
/// - Whether app approval is required.
/// - Whether additional input is required.
/// - Whether execution succeeded or failed.
///
/// SECURITY:
/// A successful recognition result is NOT authorization to execute an action.
/// The execution service must independently validate the registered action,
/// arguments, permissions, risk level and confirmation requirements.
/// ============================================================================

// ============================================================================
// COMMAND RESULT STATUS
// ============================================================================

enum CommandResultStatus {
  /// No command has been processed.
  idle,

  /// Command text is being processed.
  processing,

  /// The command was successfully recognized.
  recognized,

  /// The command was not understood.
  notRecognized,

  /// The recognized command is not supported.
  unsupported,

  /// More information is required from the user.
  needsInput,

  /// User confirmation is required before execution.
  needsConfirmation,

  /// Android runtime permission is required.
  needsPermission,

  /// App-specific approval is required.
  needsAppApproval,

  /// Command is ready for execution.
  ready,

  /// Command execution is in progress.
  executing,

  /// Command was successfully executed.
  success,

  /// Command execution failed.
  failure,

  /// Command was cancelled.
  cancelled,

  /// Command timed out.
  timeout,

  /// Command was blocked by a security or policy check.
  blocked,
}

// ============================================================================
// COMMAND INPUT SOURCE
// ============================================================================

enum CommandInputSource {
  text,
  voice,
  wakeWord,
  quickAction,
  routine,
  system,
}

// ============================================================================
// COMMAND RESULT TYPE
// ============================================================================

enum CommandResultType {
  information,
  application,
  communication,
  deviceControl,
  alarm,
  reminder,
  note,
  navigation,
  system,
  custom,
  unknown,
}

// ============================================================================
// COMMAND FAILURE TYPE
// ============================================================================

enum CommandFailureType {
  none,
  invalidInput,
  recognitionFailed,
  unsupportedCommand,
  actionNotRegistered,
  actionDisabled,
  actionUnavailable,
  invalidArguments,
  missingArguments,
  permissionDenied,
  permissionPermanentlyDenied,
  specialAccessRequired,
  appNotInstalled,
  appNotApproved,
  internetRequired,
  internetUnavailable,
  serviceUnavailable,
  executionFailed,
  confirmationRejected,
  confirmationExpired,
  cancelled,
  timeout,
  securityBlocked,
  unknown,
}

// ============================================================================
// COMMAND RESULT MODEL
// ============================================================================

class CommandResult {
  const CommandResult({
    this.status = CommandResultStatus.idle,
    this.type = CommandResultType.unknown,
    this.inputSource = CommandInputSource.text,
    this.failureType = CommandFailureType.none,

    this.originalInput = '',
    this.normalizedInput = '',
    this.recognizedText = '',
    this.responseMessage = '',

    this.actionId,
    this.handlerId,
    this.nativeMethodId,
    this.commandId,
    this.conversationId,
    this.messageId,

    this.arguments = const {},
    this.missingArguments = const [],
    this.metadata = const {},
    this.executionData = const {},

    this.confidence,
    this.executionDurationMs,
    this.createdAt,
    this.completedAt,

    this.requiresConfirmation = false,
    this.isConfirmed = false,
    this.requiresPermission = false,
    this.requiresSpecialAccess = false,
    this.requiresAppApproval = false,
    this.requiresInternet = false,
    this.isOfflineExecution = false,
    this.canRetry = false,

    this.permissionId,
    this.specialAccessId,
    this.packageName,
    this.confirmationId,

    this.errorCode,
    this.errorMessage,
  });

  // ==========================================================================
  // STATUS
  // ==========================================================================

  final CommandResultStatus status;

  final CommandResultType type;

  final CommandInputSource inputSource;

  final CommandFailureType failureType;

  // ==========================================================================
  // INPUT
  // ==========================================================================

  final String originalInput;

  final String normalizedInput;

  final String recognizedText;

  // ==========================================================================
  // RESPONSE
  // ==========================================================================

  final String responseMessage;

  // ==========================================================================
  // COMMAND REFERENCES
  // ==========================================================================

  /// Registered action ID, for example:
  /// open_application, create_note, set_alarm.
  final String? actionId;

  /// Internal trusted handler identifier.
  final String? handlerId;

  /// Native Kotlin method identifier, if the action needs Android.
  final String? nativeMethodId;

  /// Database command identifier, when applicable.
  final int? commandId;

  final String? conversationId;

  /// Associated assistant conversation message ID.
  final String? messageId;

  // ==========================================================================
  // COMMAND ARGUMENTS AND DATA
  // ==========================================================================

  /// Validated command arguments.
  ///
  /// These are data only. They must never be interpreted as executable code.
  final Map<String, dynamic> arguments;

  /// Argument names that must be collected from the user.
  final List<String> missingArguments;

  /// Additional non-sensitive recognition metadata.
  final Map<String, dynamic> metadata;

  /// Structured execution output.
  final Map<String, dynamic> executionData;

  // ==========================================================================
  // RECOGNITION AND EXECUTION METRICS
  // ==========================================================================

  /// Recognition confidence from 0.0 to 1.0.
  final double? confidence;

  final int? executionDurationMs;

  final DateTime? createdAt;

  final DateTime? completedAt;

  // ==========================================================================
  // SAFETY AND REQUIREMENTS
  // ==========================================================================

  final bool requiresConfirmation;

  /// True only after an explicit confirmation has been received and validated.
  final bool isConfirmed;

  final bool requiresPermission;

  final bool requiresSpecialAccess;

  final bool requiresAppApproval;

  final bool requiresInternet;

  /// Indicates that execution was completed without requiring internet.
  final bool isOfflineExecution;

  final bool canRetry;

  // ==========================================================================
  // PENDING REQUEST REFERENCES
  // ==========================================================================

  final String? permissionId;

  final String? specialAccessId;

  final String? packageName;

  final String? confirmationId;

  // ==========================================================================
  // ERROR INFORMATION
  // ==========================================================================

  final String? errorCode;

  final String? errorMessage;

  // ==========================================================================
  // STATUS GETTERS
  // ==========================================================================

  bool get isIdle => status == CommandResultStatus.idle;

  bool get isProcessing =>
      status == CommandResultStatus.processing;

  bool get isRecognized =>
      status == CommandResultStatus.recognized ||
          status == CommandResultStatus.ready ||
          status == CommandResultStatus.executing ||
          status == CommandResultStatus.success;

  bool get isNotRecognized =>
      status == CommandResultStatus.notRecognized;

  bool get isUnsupported =>
      status == CommandResultStatus.unsupported;

  bool get needsInput =>
      status == CommandResultStatus.needsInput ||
          missingArguments.isNotEmpty;

  bool get needsConfirmation =>
      status == CommandResultStatus.needsConfirmation ||
          (requiresConfirmation && !isConfirmed);

  bool get needsPermission =>
      status == CommandResultStatus.needsPermission ||
          requiresPermission;

  bool get needsSpecialAccess =>
      requiresSpecialAccess;

  bool get needsAppApproval =>
      status == CommandResultStatus.needsAppApproval ||
          requiresAppApproval;

  bool get isReady =>
      status == CommandResultStatus.ready;

  bool get isExecuting =>
      status == CommandResultStatus.executing;

  bool get isSuccess =>
      status == CommandResultStatus.success;

  bool get isFailure =>
      status == CommandResultStatus.failure ||
          status == CommandResultStatus.blocked ||
          status == CommandResultStatus.notRecognized ||
          status == CommandResultStatus.unsupported;

  bool get isCancelled =>
      status == CommandResultStatus.cancelled;

  bool get isTimedOut =>
      status == CommandResultStatus.timeout;

  bool get isBlocked =>
      status == CommandResultStatus.blocked;

  bool get hasError =>
      errorCode != null ||
          errorMessage != null ||
          failureType != CommandFailureType.none;

  bool get hasAction =>
      actionId != null && actionId!.trim().isNotEmpty;

  bool get hasCommandId =>
      commandId != null && commandId! > 0;

  bool get hasArguments => arguments.isNotEmpty;

  bool get hasMissingArguments =>
      missingArguments.isNotEmpty;

  bool get hasResponse =>
      responseMessage.trim().isNotEmpty;

  bool get hasConfirmationId =>
      confirmationId != null &&
          confirmationId!.trim().isNotEmpty;

  bool get hasPermissionId =>
      permissionId != null &&
          permissionId!.trim().isNotEmpty;

  bool get hasPackageName =>
      packageName != null &&
          packageName!.trim().isNotEmpty;

  bool get hasExecutionData =>
      executionData.isNotEmpty;

  bool get hasConfidence => confidence != null;

  bool get isConfidenceValid =>
      confidence == null ||
          (confidence! >= 0 && confidence! <= 1);

  bool get isTerminal =>
      isSuccess ||
          isFailure ||
          isCancelled ||
          isTimedOut;

  bool get isPending =>
      isProcessing ||
          needsInput ||
          needsConfirmation ||
          needsPermission ||
          needsAppApproval ||
          isExecuting;

  bool get canExecute =>
      isReady &&
          hasAction &&
          !needsInput &&
          !needsPermission &&
          !needsSpecialAccess &&
          !needsAppApproval &&
          (!requiresConfirmation || isConfirmed);

  // ==========================================================================
  // DISPLAY LABELS
  // ==========================================================================

  String get displayStatus {
    switch (status) {
      case CommandResultStatus.idle:
        return 'Ready';

      case CommandResultStatus.processing:
        return 'Processing command';

      case CommandResultStatus.recognized:
        return 'Command recognized';

      case CommandResultStatus.notRecognized:
        return 'Command not recognized';

      case CommandResultStatus.unsupported:
        return 'Command not supported';

      case CommandResultStatus.needsInput:
        return 'More information required';

      case CommandResultStatus.needsConfirmation:
        return 'Confirmation required';

      case CommandResultStatus.needsPermission:
        return 'Permission required';

      case CommandResultStatus.needsAppApproval:
        return 'App approval required';

      case CommandResultStatus.ready:
        return 'Ready to execute';

      case CommandResultStatus.executing:
        return 'Executing';

      case CommandResultStatus.success:
        return 'Completed';

      case CommandResultStatus.failure:
        return 'Failed';

      case CommandResultStatus.cancelled:
        return 'Cancelled';

      case CommandResultStatus.timeout:
        return 'Timed out';

      case CommandResultStatus.blocked:
        return 'Blocked';
    }
  }

  String get displayMessage {
    if (responseMessage.trim().isNotEmpty) {
      return responseMessage;
    }

    if (errorMessage?.trim().isNotEmpty == true) {
      return errorMessage!;
    }

    return displayStatus;
  }

  // ==========================================================================
  // VALIDATION
  // ==========================================================================

  List<String> validate() {
    final errors = <String>[];

    if (!isConfidenceValid) {
      errors.add('Confidence must be between 0 and 1.');
    }

    if (executionDurationMs != null &&
        executionDurationMs! < 0) {
      errors.add('Execution duration cannot be negative.');
    }

    if (commandId != null && commandId! <= 0) {
      errors.add('Command ID must be greater than zero.');
    }

    if (isSuccess && hasError) {
      errors.add(
        'A successful result cannot contain failure information.',
      );
    }

    if (status == CommandResultStatus.needsConfirmation) {
      if (!requiresConfirmation) {
        errors.add(
          'Confirmation status requires requiresConfirmation=true.',
        );
      }

      if (!hasConfirmationId) {
        errors.add(
          'Confirmation status requires a confirmation ID.',
        );
      }
    }

    if (status == CommandResultStatus.needsPermission &&
        !requiresPermission) {
      errors.add(
        'Permission status requires requiresPermission=true.',
      );
    }

    if (status == CommandResultStatus.needsAppApproval) {
      if (!requiresAppApproval) {
        errors.add(
          'App approval status requires requiresAppApproval=true.',
        );
      }

      if (!hasPackageName) {
        errors.add(
          'App approval requires a package name.',
        );
      }
    }

    if (status == CommandResultStatus.needsInput &&
        missingArguments.isEmpty) {
      errors.add(
        'Input status requires at least one missing argument.',
      );
    }

    if (isSuccess && completedAt == null) {
      errors.add(
        'A successful command must have a completion timestamp.',
      );
    }

    if (isSuccess && !hasAction) {
      errors.add(
        'A successful command must reference its action.',
      );
    }

    return errors;
  }

  // ==========================================================================
  // COPY WITH
  // ==========================================================================

  CommandResult copyWith({
    CommandResultStatus? status,
    CommandResultType? type,
    CommandInputSource? inputSource,
    CommandFailureType? failureType,

    String? originalInput,
    String? normalizedInput,
    String? recognizedText,
    String? responseMessage,

    String? actionId,
    bool clearActionId = false,

    String? handlerId,
    bool clearHandlerId = false,

    String? nativeMethodId,
    bool clearNativeMethodId = false,

    int? commandId,
    bool clearCommandId = false,

    String? conversationId,
    bool clearConversationId = false,

    String? messageId,
    bool clearMessageId = false,

    Map<String, dynamic>? arguments,
    List<String>? missingArguments,
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? executionData,

    double? confidence,
    bool clearConfidence = false,

    int? executionDurationMs,
    bool clearExecutionDuration = false,

    DateTime? createdAt,
    bool clearCreatedAt = false,

    DateTime? completedAt,
    bool clearCompletedAt = false,

    bool? requiresConfirmation,
    bool? isConfirmed,
    bool? requiresPermission,
    bool? requiresSpecialAccess,
    bool? requiresAppApproval,
    bool? requiresInternet,
    bool? isOfflineExecution,
    bool? canRetry,

    String? permissionId,
    bool clearPermissionId = false,

    String? specialAccessId,
    bool clearSpecialAccessId = false,

    String? packageName,
    bool clearPackageName = false,

    String? confirmationId,
    bool clearConfirmationId = false,

    String? errorCode,
    bool clearErrorCode = false,

    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return CommandResult(
      status: status ?? this.status,
      type: type ?? this.type,
      inputSource: inputSource ?? this.inputSource,
      failureType: failureType ?? this.failureType,

      originalInput: originalInput ?? this.originalInput,
      normalizedInput: normalizedInput ?? this.normalizedInput,
      recognizedText: recognizedText ?? this.recognizedText,
      responseMessage: responseMessage ?? this.responseMessage,

      actionId: clearActionId
          ? null
          : actionId ?? this.actionId,

      handlerId: clearHandlerId
          ? null
          : handlerId ?? this.handlerId,

      nativeMethodId: clearNativeMethodId
          ? null
          : nativeMethodId ?? this.nativeMethodId,

      commandId: clearCommandId
          ? null
          : commandId ?? this.commandId,

      conversationId: clearConversationId
          ? null
          : conversationId ?? this.conversationId,

      messageId: clearMessageId
          ? null
          : messageId ?? this.messageId,

      arguments: arguments ?? this.arguments,
      missingArguments: missingArguments ?? this.missingArguments,
      metadata: metadata ?? this.metadata,
      executionData: executionData ?? this.executionData,

      confidence: clearConfidence
          ? null
          : confidence ?? this.confidence,

      executionDurationMs: clearExecutionDuration
          ? null
          : executionDurationMs ?? this.executionDurationMs,

      createdAt: clearCreatedAt
          ? null
          : createdAt ?? this.createdAt,

      completedAt: clearCompletedAt
          ? null
          : completedAt ?? this.completedAt,

      requiresConfirmation:
      requiresConfirmation ?? this.requiresConfirmation,

      isConfirmed: isConfirmed ?? this.isConfirmed,

      requiresPermission:
      requiresPermission ?? this.requiresPermission,

      requiresSpecialAccess:
      requiresSpecialAccess ?? this.requiresSpecialAccess,

      requiresAppApproval:
      requiresAppApproval ?? this.requiresAppApproval,

      requiresInternet:
      requiresInternet ?? this.requiresInternet,

      isOfflineExecution:
      isOfflineExecution ?? this.isOfflineExecution,

      canRetry: canRetry ?? this.canRetry,

      permissionId: clearPermissionId
          ? null
          : permissionId ?? this.permissionId,

      specialAccessId: clearSpecialAccessId
          ? null
          : specialAccessId ?? this.specialAccessId,

      packageName: clearPackageName
          ? null
          : packageName ?? this.packageName,

      confirmationId: clearConfirmationId
          ? null
          : confirmationId ?? this.confirmationId,

      errorCode: clearErrorCode
          ? null
          : errorCode ?? this.errorCode,

      errorMessage: clearErrorMessage
          ? null
          : errorMessage ?? this.errorMessage,
    );
  }

  // ==========================================================================
  // FACTORY METHODS
  // ==========================================================================

  factory CommandResult.initial() {
    return const CommandResult();
  }

  factory CommandResult.processing({
    required String input,
    CommandInputSource inputSource = CommandInputSource.text,
    String? conversationId,
  }) {
    return CommandResult(
      status: CommandResultStatus.processing,
      inputSource: inputSource,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      conversationId: conversationId,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.recognized({
    required String input,
    required String actionId,
    required String response,
    CommandResultType type = CommandResultType.unknown,
    CommandInputSource inputSource = CommandInputSource.text,
    double? confidence,
    int? commandId,
    String? conversationId,
    Map<String, dynamic> arguments = const {},
  }) {
    return CommandResult(
      status: CommandResultStatus.recognized,
      type: type,
      inputSource: inputSource,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      recognizedText: input,
      responseMessage: response,
      actionId: actionId,
      commandId: commandId,
      conversationId: conversationId,
      arguments: arguments,
      confidence: confidence,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.notRecognized({
    required String input,
    String response = 'Sorry, I could not understand that command.',
    CommandInputSource inputSource = CommandInputSource.text,
  }) {
    return CommandResult(
      status: CommandResultStatus.notRecognized,
      failureType: CommandFailureType.recognitionFailed,
      inputSource: inputSource,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      responseMessage: response,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.unsupported({
    required String input,
    String response = 'This command is not supported yet.',
    CommandInputSource inputSource = CommandInputSource.text,
  }) {
    return CommandResult(
      status: CommandResultStatus.unsupported,
      failureType: CommandFailureType.unsupportedCommand,
      inputSource: inputSource,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      responseMessage: response,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.needsInput({
    required String input,
    required List<String> missingArguments,
    required String response,
    String? actionId,
    String? conversationId,
  }) {
    return CommandResult(
      status: CommandResultStatus.needsInput,
      failureType: CommandFailureType.missingArguments,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      missingArguments: missingArguments,
      responseMessage: response,
      actionId: actionId,
      conversationId: conversationId,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.needsConfirmation({
    required String input,
    required String actionId,
    required String confirmationId,
    required String response,
    Map<String, dynamic> arguments = const {},
    String? conversationId,
  }) {
    return CommandResult(
      status: CommandResultStatus.needsConfirmation,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      actionId: actionId,
      confirmationId: confirmationId,
      arguments: arguments,
      conversationId: conversationId,
      requiresConfirmation: true,
      isConfirmed: false,
      responseMessage: response,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.needsPermission({
    required String input,
    required String permissionId,
    required String response,
    String? actionId,
    String? conversationId,
  }) {
    return CommandResult(
      status: CommandResultStatus.needsPermission,
      failureType: CommandFailureType.permissionDenied,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      actionId: actionId,
      permissionId: permissionId,
      requiresPermission: true,
      conversationId: conversationId,
      responseMessage: response,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.needsAppApproval({
    required String input,
    required String packageName,
    required String response,
    String? actionId,
    String? conversationId,
  }) {
    return CommandResult(
      status: CommandResultStatus.needsAppApproval,
      failureType: CommandFailureType.appNotApproved,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      actionId: actionId,
      packageName: packageName,
      requiresAppApproval: true,
      conversationId: conversationId,
      responseMessage: response,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.ready({
    required String input,
    required String actionId,
    Map<String, dynamic> arguments = const {},
    String? handlerId,
    String? nativeMethodId,
    int? commandId,
    String? conversationId,
    bool isConfirmed = false,
    bool requiresConfirmation = false,
  }) {
    return CommandResult(
      status: CommandResultStatus.ready,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      actionId: actionId,
      handlerId: handlerId,
      nativeMethodId: nativeMethodId,
      commandId: commandId,
      conversationId: conversationId,
      arguments: arguments,
      isConfirmed: isConfirmed,
      requiresConfirmation: requiresConfirmation,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.executing({
    required String input,
    required String actionId,
    Map<String, dynamic> arguments = const {},
    String? conversationId,
  }) {
    return CommandResult(
      status: CommandResultStatus.executing,
      originalInput: input,
      normalizedInput: input.trim().toLowerCase(),
      actionId: actionId,
      arguments: arguments,
      conversationId: conversationId,
      createdAt: DateTime.now(),
    );
  }

  factory CommandResult.success({
    required String actionId,
    required String response,
    String originalInput = '',
    Map<String, dynamic> executionData = const {},
    String? conversationId,
    String? messageId,
    int? commandId,
    int? executionDurationMs,
    bool isOfflineExecution = false,
  }) {
    final now = DateTime.now();

    return CommandResult(
      status: CommandResultStatus.success,
      originalInput: originalInput,
      normalizedInput: originalInput.trim().toLowerCase(),
      actionId: actionId,
      commandId: commandId,
      conversationId: conversationId,
      messageId: messageId,
      responseMessage: response,
      executionData: executionData,
      executionDurationMs: executionDurationMs,
      isOfflineExecution: isOfflineExecution,
      createdAt: now,
      completedAt: now,
    );
  }

  factory CommandResult.failure({
    required String response,
    String? actionId,
    String? errorCode,
    String? errorMessage,
    CommandFailureType failureType = CommandFailureType.executionFailed,
    String originalInput = '',
    String? conversationId,
    bool canRetry = false,
  }) {
    final now = DateTime.now();

    return CommandResult(
      status: CommandResultStatus.failure,
      failureType: failureType,
      originalInput: originalInput,
      normalizedInput: originalInput.trim().toLowerCase(),
      actionId: actionId,
      conversationId: conversationId,
      responseMessage: response,
      errorCode: errorCode,
      errorMessage: errorMessage,
      canRetry: canRetry,
      createdAt: now,
      completedAt: now,
    );
  }

  factory CommandResult.blocked({
    required String response,
    required CommandFailureType failureType,
    String? actionId,
    String? errorCode,
    String originalInput = '',
  }) {
    final now = DateTime.now();

    return CommandResult(
      status: CommandResultStatus.blocked,
      failureType: failureType,
      originalInput: originalInput,
      normalizedInput: originalInput.trim().toLowerCase(),
      actionId: actionId,
      responseMessage: response,
      errorCode: errorCode,
      errorMessage: response,
      createdAt: now,
      completedAt: now,
    );
  }

  factory CommandResult.cancelled({
    String response = 'Command cancelled.',
    String? actionId,
    String originalInput = '',
  }) {
    final now = DateTime.now();

    return CommandResult(
      status: CommandResultStatus.cancelled,
      failureType: CommandFailureType.cancelled,
      originalInput: originalInput,
      normalizedInput: originalInput.trim().toLowerCase(),
      actionId: actionId,
      responseMessage: response,
      createdAt: now,
      completedAt: now,
    );
  }

  factory CommandResult.timeout({
    String response = 'The command took too long to complete.',
    String? actionId,
    String originalInput = '',
  }) {
    final now = DateTime.now();

    return CommandResult(
      status: CommandResultStatus.timeout,
      failureType: CommandFailureType.timeout,
      originalInput: originalInput,
      normalizedInput: originalInput.trim().toLowerCase(),
      actionId: actionId,
      responseMessage: response,
      createdAt: now,
      completedAt: now,
    );
  }

  // ==========================================================================
  // JSON SERIALIZATION
  // ==========================================================================

  Map<String, dynamic> toJson() {
    return {
      'status': status.name,
      'type': type.name,
      'inputSource': inputSource.name,
      'failureType': failureType.name,

      'originalInput': originalInput,
      'normalizedInput': normalizedInput,
      'recognizedText': recognizedText,
      'responseMessage': responseMessage,

      'actionId': actionId,
      'handlerId': handlerId,
      'nativeMethodId': nativeMethodId,
      'commandId': commandId,
      'conversationId': conversationId,
      'messageId': messageId,

      'arguments': arguments,
      'missingArguments': missingArguments,
      'metadata': metadata,
      'executionData': executionData,

      'confidence': confidence,
      'executionDurationMs': executionDurationMs,
      'createdAt': createdAt?.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),

      'requiresConfirmation': requiresConfirmation,
      'isConfirmed': isConfirmed,
      'requiresPermission': requiresPermission,
      'requiresSpecialAccess': requiresSpecialAccess,
      'requiresAppApproval': requiresAppApproval,
      'requiresInternet': requiresInternet,
      'isOfflineExecution': isOfflineExecution,
      'canRetry': canRetry,

      'permissionId': permissionId,
      'specialAccessId': specialAccessId,
      'packageName': packageName,
      'confirmationId': confirmationId,

      'errorCode': errorCode,
      'errorMessage': errorMessage,
    };
  }

  String toJsonString() => jsonEncode(toJson());

  factory CommandResult.fromJson(Map<String, dynamic> json) {
    return CommandResult(
      status: _enumValue(
        CommandResultStatus.values,
        json['status'],
        CommandResultStatus.idle,
      ),

      type: _enumValue(
        CommandResultType.values,
        json['type'],
        CommandResultType.unknown,
      ),

      inputSource: _enumValue(
        CommandInputSource.values,
        json['inputSource'],
        CommandInputSource.text,
      ),

      failureType: _enumValue(
        CommandFailureType.values,
        json['failureType'],
        CommandFailureType.none,
      ),

      originalInput: _stringValue(json['originalInput']),
      normalizedInput: _stringValue(json['normalizedInput']),
      recognizedText: _stringValue(json['recognizedText']),
      responseMessage: _stringValue(json['responseMessage']),

      actionId: _nullableString(json['actionId']),
      handlerId: _nullableString(json['handlerId']),
      nativeMethodId: _nullableString(json['nativeMethodId']),
      commandId: _nullableInt(json['commandId']),
      conversationId: _nullableString(json['conversationId']),
      messageId: _nullableString(json['messageId']),

      arguments: _mapValue(json['arguments']),
      missingArguments: _stringListValue(json['missingArguments']),
      metadata: _mapValue(json['metadata']),
      executionData: _mapValue(json['executionData']),

      confidence: _nullableDouble(json['confidence']),
      executionDurationMs: _nullableInt(json['executionDurationMs']),
      createdAt: _dateValue(json['createdAt']),
      completedAt: _dateValue(json['completedAt']),

      requiresConfirmation:
      _boolValue(json['requiresConfirmation']),

      isConfirmed: _boolValue(json['isConfirmed']),

      requiresPermission:
      _boolValue(json['requiresPermission']),

      requiresSpecialAccess:
      _boolValue(json['requiresSpecialAccess']),

      requiresAppApproval:
      _boolValue(json['requiresAppApproval']),

      requiresInternet:
      _boolValue(json['requiresInternet']),

      isOfflineExecution:
      _boolValue(json['isOfflineExecution']),

      canRetry: _boolValue(json['canRetry']),

      permissionId: _nullableString(json['permissionId']),
      specialAccessId: _nullableString(json['specialAccessId']),
      packageName: _nullableString(json['packageName']),
      confirmationId: _nullableString(json['confirmationId']),

      errorCode: _nullableString(json['errorCode']),
      errorMessage: _nullableString(json['errorMessage']),
    );
  }

  factory CommandResult.fromJsonString(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map) {
      throw const FormatException(
        'CommandResult JSON must contain an object.',
      );
    }

    return CommandResult.fromJson(
      Map<String, dynamic>.from(decoded),
    );
  }

  // ==========================================================================
  // PRIVATE JSON HELPERS
  // ==========================================================================

  static T _enumValue<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    if (value is! String) {
      return fallback;
    }

    for (final item in values) {
      if (item.name == value) {
        return item;
      }
    }

    return fallback;
  }

  static String _stringValue(dynamic value) {
    return value is String ? value : '';
  }

  static String? _nullableString(dynamic value) {
    if (value is! String || value.trim().isEmpty) {
      return null;
    }

    return value;
  }

  static int? _nullableInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static double? _nullableDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static bool _boolValue(dynamic value) {
    if (value is bool) return value;

    if (value is num) {
      return value != 0;
    }

    if (value is String) {
      return value.toLowerCase() == 'true';
    }

    return false;
  }

  static DateTime? _dateValue(dynamic value) {
    if (value is DateTime) return value;

    if (value is String) {
      return DateTime.tryParse(value);
    }

    return null;
  }

  static Map<String, dynamic> _mapValue(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return const {};
  }

  static List<String> _stringListValue(dynamic value) {
    if (value is! List) return const [];

    return value
        .whereType<String>()
        .toList(growable: false);
  }

  // ==========================================================================
  // DEBUG
  // ==========================================================================

  @override
  String toString() {
    return 'CommandResult('
        'status: ${status.name}, '
        'actionId: $actionId, '
        'failureType: ${failureType.name}, '
        'response: $responseMessage'
        ')';
  }
}
