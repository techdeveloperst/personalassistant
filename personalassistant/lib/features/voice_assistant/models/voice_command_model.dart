
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'command_result.dart';

// ============================================================================
// VOICE COMMAND STATUS
// ============================================================================

enum VoiceCommandStatus {
  received,
  transcribing,
  transcribed,
  recognizing,
  recognized,
  needsInput,
  ready,
  executing,
  completed,
  failed,
  cancelled,
}

// ============================================================================
// VOICE COMMAND MODEL
// ============================================================================

/// Represents one command received by Personal Assistant – Kutty.
///
/// This model stores:
/// - Original and normalized user input.
/// - Input source: text, voice, wake word, quick action or routine.
/// - Speech recognition details.
/// - Recognized intent and registered action identifiers.
/// - Extracted arguments and entities.
/// - Missing information required from the user.
/// - App approval, capability and Android permission requirements.
/// - Confirmation requirements and execution lifecycle.
///
/// SECURITY:
/// This model does not execute commands, grant permissions or approve apps.
/// CommandExecutionService must validate every command before execution.
@immutable
class VoiceCommand {
  const VoiceCommand({
    required this.id,
    required this.originalText,
    this.normalizedText = '',
    this.status = VoiceCommandStatus.received,
    this.inputSource = CommandInputSource.text,

    // Language and speech
    this.languageCode = 'en',
    this.recognitionLanguage,
    this.isFinalTranscript = true,
    this.isOfflineRecognition = false,
    this.confidence,

    // Intent and action
    this.intent,
    this.actionId,
    this.handlerId,
    this.nativeMethodId,

    // Extracted information
    this.arguments = const {},
    this.missingArguments = const [],
    this.entities = const {},
    this.metadata = const {},

    // App access requirements
    this.targetPackageName,
    this.requiredAppCapability,

    // Conversation references
    this.conversationId,
    this.messageId,
    this.parentCommandId,

    // Execution requirements
    this.requiresConfirmation = false,
    this.requiresPermission = false,
    this.requiresSpecialAccess = false,
    this.requiresAppApproval = false,
    this.requiresInternet = false,
    this.requiresUnlockedDevice = false,

    // Timestamps
    this.createdAt,
    this.updatedAt,
    this.completedAt,

    // Error details
    this.errorCode,
    this.errorMessage,
  });

  // --------------------------------------------------------------------------
  // IDENTIFICATION
  // --------------------------------------------------------------------------

  final String id;
  final String? conversationId;
  final String? messageId;
  final String? parentCommandId;

  // --------------------------------------------------------------------------
  // USER INPUT
  // --------------------------------------------------------------------------

  /// Original text received from the user or speech recognition engine.
  final String originalText;

  /// Normalized text used for command matching.
  final String normalizedText;

  // --------------------------------------------------------------------------
  // LIFECYCLE
  // --------------------------------------------------------------------------

  final VoiceCommandStatus status;
  final CommandInputSource inputSource;

  // --------------------------------------------------------------------------
  // LANGUAGE AND SPEECH
  // --------------------------------------------------------------------------

  /// Primary language code: en, ta, hi, ml, te, etc.
  final String languageCode;

  /// Language reported by the speech recognition engine.
  final String? recognitionLanguage;

  /// False when the speech engine has returned an interim transcript.
  final bool isFinalTranscript;

  /// True only when recognition was performed offline.
  final bool isOfflineRecognition;

  /// Recognition confidence between 0.0 and 1.0, when available.
  final double? confidence;

  // --------------------------------------------------------------------------
  // INTENT AND ACTION
  // --------------------------------------------------------------------------

  /// Examples:
  /// open_application, create_note, set_alarm, make_phone_call.
  ///
  /// This is descriptive information, not executable code.
  final String? intent;

  /// ID of the registered command action.
  final String? actionId;

  /// Trusted internal handler identifier.
  final String? handlerId;

  /// Registered Kotlin native method identifier, when required.
  final String? nativeMethodId;

  // --------------------------------------------------------------------------
  // EXTRACTED INFORMATION
  // --------------------------------------------------------------------------

  /// Validated structured arguments are still required before execution.
  ///
  /// Example:
  /// {
  ///   'applicationName': 'WhatsApp',
  ///   'recipient': 'John',
  ///   'message': 'Hello'
  /// }
  final Map<String, dynamic> arguments;

  /// Required arguments that Kutty still needs from the user.
  ///
  /// Example: ['recipient', 'message']
  final List<String> missingArguments;

  /// Extracted entities such as person, time, date, app and location.
  final Map<String, dynamic> entities;

  /// Additional non-sensitive recognition metadata.
  final Map<String, dynamic> metadata;

  // --------------------------------------------------------------------------
  // APPROVED APP REQUIREMENTS
  // --------------------------------------------------------------------------

  /// Android package name of the target app, if this command targets an app.
  ///
  /// Example: com.whatsapp
  final String? targetPackageName;

  /// Required capability for the target app.
  ///
  /// Examples:
  /// launch, open_content, supported_intents, notification_read.
  ///
  /// The execution service must verify this capability independently.
  final String? requiredAppCapability;

  // --------------------------------------------------------------------------
  // EXECUTION REQUIREMENTS
  // --------------------------------------------------------------------------

  final bool requiresConfirmation;
  final bool requiresPermission;
  final bool requiresSpecialAccess;
  final bool requiresAppApproval;
  final bool requiresInternet;
  final bool requiresUnlockedDevice;

  // --------------------------------------------------------------------------
  // TIMESTAMPS
  // --------------------------------------------------------------------------

  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? completedAt;

  // --------------------------------------------------------------------------
  // ERROR DETAILS
  // --------------------------------------------------------------------------

  final String? errorCode;
  final String? errorMessage;

  // ==========================================================================
  // BASIC GETTERS
  // ==========================================================================

  bool get isReceived => status == VoiceCommandStatus.received;

  bool get isTranscribing => status == VoiceCommandStatus.transcribing;

  bool get isTranscribed => status == VoiceCommandStatus.transcribed;

  bool get isRecognizing => status == VoiceCommandStatus.recognizing;

  bool get isRecognized => status == VoiceCommandStatus.recognized;

  bool get isReady => status == VoiceCommandStatus.ready;

  bool get isExecuting => status == VoiceCommandStatus.executing;

  bool get isCompleted => status == VoiceCommandStatus.completed;

  bool get isFailed => status == VoiceCommandStatus.failed;

  bool get isCancelled => status == VoiceCommandStatus.cancelled;

  bool get needsInput =>
      status == VoiceCommandStatus.needsInput ||
          missingArguments.isNotEmpty;

  bool get isProcessing =>
      isTranscribing || isRecognizing || isExecuting;

  bool get isTerminal => isCompleted || isFailed || isCancelled;

  bool get hasInput => originalText.trim().isNotEmpty;

  bool get hasNormalizedText => normalizedText.trim().isNotEmpty;

  bool get hasIntent => _hasText(intent);

  bool get hasAction => _hasText(actionId);

  bool get hasHandler => _hasText(handlerId);

  bool get hasNativeMethod => _hasText(nativeMethodId);

  bool get hasArguments => arguments.isNotEmpty;

  bool get hasMissingArguments => missingArguments.isNotEmpty;

  bool get hasEntities => entities.isNotEmpty;

  bool get hasMetadata => metadata.isNotEmpty;

  bool get hasConversation => _hasText(conversationId);

  bool get hasError => _hasText(errorCode) || _hasText(errorMessage);

  bool get hasConfidence => confidence != null;

  bool get isConfidenceValid =>
      confidence == null ||
          (confidence!.isFinite && confidence! >= 0 && confidence! <= 1);

  bool get isVoiceInput =>
      inputSource == CommandInputSource.voice ||
          inputSource == CommandInputSource.wakeWord;

  bool get isTextInput => inputSource == CommandInputSource.text;

  bool get isWakeWordInput =>
      inputSource == CommandInputSource.wakeWord;

  bool get isQuickActionInput =>
      inputSource == CommandInputSource.quickAction;

  bool get isRoutineInput =>
      inputSource == CommandInputSource.routine;

  bool get hasTargetApp => _hasText(targetPackageName);

  bool get hasRequiredAppCapability =>
      _hasText(requiredAppCapability);

  /// Preliminary readiness check only.
  ///
  /// This does not mean the command is safe or authorised to execute.
  /// The execution service must perform its own checks.
  bool get isReadyForValidation =>
      isFinalTranscript &&
          hasInput &&
          hasIntent &&
          hasAction &&
          !hasMissingArguments &&
          isConfidenceValid;

  // ==========================================================================
  // DISPLAY INFORMATION
  // ==========================================================================

  String get displayStatus {
    switch (status) {
      case VoiceCommandStatus.received:
        return 'Command received';
      case VoiceCommandStatus.transcribing:
        return 'Converting speech to text';
      case VoiceCommandStatus.transcribed:
        return 'Speech converted';
      case VoiceCommandStatus.recognizing:
        return 'Understanding command';
      case VoiceCommandStatus.recognized:
        return 'Command recognized';
      case VoiceCommandStatus.needsInput:
        return 'More information required';
      case VoiceCommandStatus.ready:
        return 'Command ready';
      case VoiceCommandStatus.executing:
        return 'Executing command';
      case VoiceCommandStatus.completed:
        return 'Command completed';
      case VoiceCommandStatus.failed:
        return 'Command failed';
      case VoiceCommandStatus.cancelled:
        return 'Command cancelled';
    }
  }

  String get displayInputSource {
    switch (inputSource) {
      case CommandInputSource.text:
        return 'Text';
      case CommandInputSource.voice:
        return 'Voice';
      case CommandInputSource.wakeWord:
        return 'Wake word';
      case CommandInputSource.quickAction:
        return 'Quick action';
      case CommandInputSource.routine:
        return 'Routine';
      case CommandInputSource.system:
        return 'System';
    }
  }

  // ==========================================================================
  // TEXT NORMALIZATION
  // ==========================================================================

  /// Basic normalization for matching.
  ///
  /// Language-specific processing and translation belong in
  /// IntentRecognitionService.
  static String normalizeText(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  // ==========================================================================
  // VALIDATION
  // ==========================================================================

  List<String> validate() {
    final errors = <String>[];

    if (id.trim().isEmpty) {
      errors.add('Command ID cannot be empty.');
    }

    if (originalText.trim().isEmpty) {
      errors.add('Command input cannot be empty.');
    }

    if (languageCode.trim().isEmpty) {
      errors.add('Language code cannot be empty.');
    }

    if (!isConfidenceValid) {
      errors.add('Confidence must be between 0 and 1.');
    }

    if (isReady && !hasAction) {
      errors.add('A ready command must have an action ID.');
    }

    if (isReady && !hasIntent) {
      errors.add('A ready command must have an intent.');
    }

    if (isReady && hasMissingArguments) {
      errors.add('A ready command cannot have missing arguments.');
    }

    if (isCompleted && completedAt == null) {
      errors.add('A completed command must have a completion timestamp.');
    }

    if (isFailed && !hasError) {
      errors.add('A failed command should contain error information.');
    }

    if (requiresAppApproval && !hasTargetApp) {
      errors.add(
        'App approval is required, but no target package name was supplied.',
      );
    }

    if (hasRequiredAppCapability && !hasTargetApp) {
      errors.add(
        'An app capability was supplied without a target package name.',
      );
    }

    if (hasTargetApp &&
        !RegExp(
          r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$',
        ).hasMatch(targetPackageName!.trim())) {
      errors.add('Target app package name is invalid.');
    }

    if (hasRequiredAppCapability &&
        requiredAppCapability!.trim().length > 100) {
      errors.add('Required app capability is too long.');
    }

    if (hasMissingArguments) {
      for (final argument in missingArguments) {
        if (argument.trim().isEmpty) {
          errors.add('Missing argument names cannot be empty.');
          break;
        }
      }
    }

    try {
      jsonEncode({
        'arguments': arguments,
        'entities': entities,
        'metadata': metadata,
      });
    } catch (_) {
      errors.add('Command data must be JSON serializable.');
    }

    return errors;
  }

  // ==========================================================================
  // COPY WITH
  // ==========================================================================

  /// Creates an updated copy.
  ///
  /// Use the clear... flags to explicitly remove nullable fields.
  VoiceCommand copyWith({
    String? id,
    String? originalText,
    String? normalizedText,
    VoiceCommandStatus? status,
    CommandInputSource? inputSource,

    String? languageCode,
    String? recognitionLanguage,
    bool clearRecognitionLanguage = false,
    bool? isFinalTranscript,
    bool? isOfflineRecognition,
    double? confidence,
    bool clearConfidence = false,

    String? intent,
    bool clearIntent = false,
    String? actionId,
    bool clearActionId = false,
    String? handlerId,
    bool clearHandlerId = false,
    String? nativeMethodId,
    bool clearNativeMethodId = false,

    Map<String, dynamic>? arguments,
    List<String>? missingArguments,
    Map<String, dynamic>? entities,
    Map<String, dynamic>? metadata,

    String? targetPackageName,
    bool clearTargetPackageName = false,
    String? requiredAppCapability,
    bool clearRequiredAppCapability = false,

    String? conversationId,
    bool clearConversationId = false,
    String? messageId,
    bool clearMessageId = false,
    String? parentCommandId,
    bool clearParentCommandId = false,

    bool? requiresConfirmation,
    bool? requiresPermission,
    bool? requiresSpecialAccess,
    bool? requiresAppApproval,
    bool? requiresInternet,
    bool? requiresUnlockedDevice,

    DateTime? createdAt,
    bool clearCreatedAt = false,
    DateTime? updatedAt,
    bool clearUpdatedAt = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,

    String? errorCode,
    bool clearErrorCode = false,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return VoiceCommand(
      id: id ?? this.id,
      originalText: originalText ?? this.originalText,
      normalizedText: normalizedText ?? this.normalizedText,
      status: status ?? this.status,
      inputSource: inputSource ?? this.inputSource,

      languageCode: languageCode ?? this.languageCode,
      recognitionLanguage: clearRecognitionLanguage
          ? null
          : recognitionLanguage ?? this.recognitionLanguage,
      isFinalTranscript: isFinalTranscript ?? this.isFinalTranscript,
      isOfflineRecognition: isOfflineRecognition ?? this.isOfflineRecognition,
      confidence: clearConfidence ? null : confidence ?? this.confidence,

      intent: clearIntent ? null : intent ?? this.intent,
      actionId: clearActionId ? null : actionId ?? this.actionId,
      handlerId: clearHandlerId ? null : handlerId ?? this.handlerId,
      nativeMethodId:
      clearNativeMethodId ? null : nativeMethodId ?? this.nativeMethodId,

      arguments: arguments ?? this.arguments,
      missingArguments: missingArguments ?? this.missingArguments,
      entities: entities ?? this.entities,
      metadata: metadata ?? this.metadata,

      targetPackageName: clearTargetPackageName
          ? null
          : targetPackageName ?? this.targetPackageName,
      requiredAppCapability: clearRequiredAppCapability
          ? null
          : requiredAppCapability ?? this.requiredAppCapability,

      conversationId:
      clearConversationId ? null : conversationId ?? this.conversationId,
      messageId: clearMessageId ? null : messageId ?? this.messageId,
      parentCommandId:
      clearParentCommandId ? null : parentCommandId ?? this.parentCommandId,

      requiresConfirmation:
      requiresConfirmation ?? this.requiresConfirmation,
      requiresPermission: requiresPermission ?? this.requiresPermission,
      requiresSpecialAccess:
      requiresSpecialAccess ?? this.requiresSpecialAccess,
      requiresAppApproval: requiresAppApproval ?? this.requiresAppApproval,
      requiresInternet: requiresInternet ?? this.requiresInternet,
      requiresUnlockedDevice:
      requiresUnlockedDevice ?? this.requiresUnlockedDevice,

      createdAt: clearCreatedAt ? null : createdAt ?? this.createdAt,
      updatedAt: clearUpdatedAt ? null : updatedAt ?? this.updatedAt,
      completedAt: clearCompletedAt ? null : completedAt ?? this.completedAt,

      errorCode: clearErrorCode ? null : errorCode ?? this.errorCode,
      errorMessage:
      clearErrorMessage ? null : errorMessage ?? this.errorMessage,
    );
  }

  // ==========================================================================
  // FACTORY METHODS
  // ==========================================================================

  /// Creates a new command from text, voice, wake word or another input.
  factory VoiceCommand.create({
    required String id,
    required String text,
    CommandInputSource inputSource = CommandInputSource.text,
    String languageCode = 'en',
    String? conversationId,
    String? messageId,
    bool isFinalTranscript = true,
    bool isOfflineRecognition = false,
  }) {
    final now = DateTime.now();

    final isSpeechInput =
        inputSource == CommandInputSource.voice ||
            inputSource == CommandInputSource.wakeWord;

    return VoiceCommand(
      id: id,
      originalText: text,
      normalizedText: normalizeText(text),
      inputSource: inputSource,
      languageCode: languageCode,
      recognitionLanguage: isSpeechInput ? languageCode : null,
      conversationId: conversationId,
      messageId: messageId,
      isFinalTranscript: isFinalTranscript,
      isOfflineRecognition: isOfflineRecognition,
      status: isSpeechInput
          ? (isFinalTranscript
          ? VoiceCommandStatus.transcribed
          : VoiceCommandStatus.transcribing)
          : VoiceCommandStatus.received,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Creates an interim speech recognition transcript.
  factory VoiceCommand.interimTranscript({
    required String id,
    required String text,
    String languageCode = 'en',
    String? conversationId,
  }) {
    final now = DateTime.now();

    return VoiceCommand(
      id: id,
      originalText: text,
      normalizedText: normalizeText(text),
      inputSource: CommandInputSource.voice,
      languageCode: languageCode,
      recognitionLanguage: languageCode,
      isFinalTranscript: false,
      status: VoiceCommandStatus.transcribing,
      conversationId: conversationId,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Creates a command after successful intent recognition.
  factory VoiceCommand.recognized({
    required String id,
    required String text,
    required String intent,
    required String actionId,
    CommandInputSource inputSource = CommandInputSource.text,
    String languageCode = 'en',
    double? confidence,
    Map<String, dynamic> arguments = const {},
    Map<String, dynamic> entities = const {},
    String? handlerId,
    String? nativeMethodId,
    String? conversationId,
    String? targetPackageName,
    String? requiredAppCapability,
    bool requiresAppApproval = false,
    bool requiresConfirmation = false,
  }) {
    final now = DateTime.now();

    return VoiceCommand(
      id: id,
      originalText: text,
      normalizedText: normalizeText(text),
      status: VoiceCommandStatus.recognized,
      inputSource: inputSource,
      languageCode: languageCode,
      recognitionLanguage:
      inputSource == CommandInputSource.voice ||
          inputSource == CommandInputSource.wakeWord
          ? languageCode
          : null,
      confidence: confidence,
      intent: intent,
      actionId: actionId,
      handlerId: handlerId,
      nativeMethodId: nativeMethodId,
      arguments: arguments,
      entities: entities,
      targetPackageName: targetPackageName,
      requiredAppCapability: requiredAppCapability,
      requiresAppApproval: requiresAppApproval,
      requiresConfirmation: requiresConfirmation,
      conversationId: conversationId,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Creates a command that needs additional information.
  factory VoiceCommand.needsInput({
    required String id,
    required String text,
    required String intent,
    required String actionId,
    required List<String> missingArguments,
    CommandInputSource inputSource = CommandInputSource.text,
    String languageCode = 'en',
    Map<String, dynamic> arguments = const {},
    String? conversationId,
  }) {
    final now = DateTime.now();

    return VoiceCommand(
      id: id,
      originalText: text,
      normalizedText: normalizeText(text),
      status: VoiceCommandStatus.needsInput,
      inputSource: inputSource,
      languageCode: languageCode,
      intent: intent,
      actionId: actionId,
      arguments: arguments,
      missingArguments: missingArguments,
      conversationId: conversationId,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Creates a command ready for execution-service validation.
  ///
  /// "Ready" does not mean authorised. The execution service must still
  /// check app approval, capabilities, permissions and confirmation.
  factory VoiceCommand.ready({
    required String id,
    required String text,
    required String intent,
    required String actionId,
    CommandInputSource inputSource = CommandInputSource.text,
    String languageCode = 'en',
    Map<String, dynamic> arguments = const {},
    String? handlerId,
    String? nativeMethodId,
    String? conversationId,
    String? targetPackageName,
    String? requiredAppCapability,
    bool requiresAppApproval = false,
    bool requiresConfirmation = false,
    bool requiresPermission = false,
    bool requiresSpecialAccess = false,
    bool requiresInternet = false,
    bool requiresUnlockedDevice = false,
  }) {
    final now = DateTime.now();

    return VoiceCommand(
      id: id,
      originalText: text,
      normalizedText: normalizeText(text),
      status: VoiceCommandStatus.ready,
      inputSource: inputSource,
      languageCode: languageCode,
      intent: intent,
      actionId: actionId,
      handlerId: handlerId,
      nativeMethodId: nativeMethodId,
      arguments: arguments,
      targetPackageName: targetPackageName,
      requiredAppCapability: requiredAppCapability,
      requiresAppApproval: requiresAppApproval,
      requiresConfirmation: requiresConfirmation,
      requiresPermission: requiresPermission,
      requiresSpecialAccess: requiresSpecialAccess,
      requiresInternet: requiresInternet,
      requiresUnlockedDevice: requiresUnlockedDevice,
      conversationId: conversationId,
      createdAt: now,
      updatedAt: now,
    );
  }

  // ==========================================================================
  // JSON SERIALIZATION
  // ==========================================================================

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'originalText': originalText,
      'normalizedText': normalizedText,
      'status': status.name,
      'inputSource': inputSource.name,

      'languageCode': languageCode,
      'recognitionLanguage': recognitionLanguage,
      'isFinalTranscript': isFinalTranscript,
      'isOfflineRecognition': isOfflineRecognition,
      'confidence': confidence,

      'intent': intent,
      'actionId': actionId,
      'handlerId': handlerId,
      'nativeMethodId': nativeMethodId,

      'arguments': arguments,
      'missingArguments': missingArguments,
      'entities': entities,
      'metadata': metadata,

      'targetPackageName': targetPackageName,
      'requiredAppCapability': requiredAppCapability,

      'conversationId': conversationId,
      'messageId': messageId,
      'parentCommandId': parentCommandId,

      'requiresConfirmation': requiresConfirmation,
      'requiresPermission': requiresPermission,
      'requiresSpecialAccess': requiresSpecialAccess,
      'requiresAppApproval': requiresAppApproval,
      'requiresInternet': requiresInternet,
      'requiresUnlockedDevice': requiresUnlockedDevice,

      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),

      'errorCode': errorCode,
      'errorMessage': errorMessage,
    };
  }

  String toJsonString() => jsonEncode(toJson());

  factory VoiceCommand.fromJson(Map<String, dynamic> json) {
    return VoiceCommand(
      id: _stringValue(json['id']),
      originalText: _stringValue(json['originalText']),
      normalizedText: _stringValue(json['normalizedText']),

      status: _enumValue(
        VoiceCommandStatus.values,
        json['status'],
        VoiceCommandStatus.received,
      ),

      inputSource: _enumValue(
        CommandInputSource.values,
        json['inputSource'],
        CommandInputSource.text,
      ),

      languageCode: _stringValue(
        json['languageCode'],
        fallback: 'en',
      ),

      recognitionLanguage: _nullableString(json['recognitionLanguage']),
      isFinalTranscript: _boolValue(
        json['isFinalTranscript'],
        fallback: true,
      ),
      isOfflineRecognition: _boolValue(json['isOfflineRecognition']),
      confidence: _nullableDouble(json['confidence']),

      intent: _nullableString(json['intent']),
      actionId: _nullableString(json['actionId']),
      handlerId: _nullableString(json['handlerId']),
      nativeMethodId: _nullableString(json['nativeMethodId']),

      arguments: _mapValue(json['arguments']),
      missingArguments: _stringListValue(json['missingArguments']),
      entities: _mapValue(json['entities']),
      metadata: _mapValue(json['metadata']),

      targetPackageName: _nullableString(json['targetPackageName']),
      requiredAppCapability: _nullableString(json['requiredAppCapability']),

      conversationId: _nullableString(json['conversationId']),
      messageId: _nullableString(json['messageId']),
      parentCommandId: _nullableString(json['parentCommandId']),

      requiresConfirmation: _boolValue(json['requiresConfirmation']),
      requiresPermission: _boolValue(json['requiresPermission']),
      requiresSpecialAccess: _boolValue(json['requiresSpecialAccess']),
      requiresAppApproval: _boolValue(json['requiresAppApproval']),
      requiresInternet: _boolValue(json['requiresInternet']),
      requiresUnlockedDevice: _boolValue(json['requiresUnlockedDevice']),

      createdAt: _dateValue(json['createdAt']),
      updatedAt: _dateValue(json['updatedAt']),
      completedAt: _dateValue(json['completedAt']),

      errorCode: _nullableString(json['errorCode']),
      errorMessage: _nullableString(json['errorMessage']),
    );
  }

  factory VoiceCommand.fromJsonString(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map) {
      throw const FormatException(
        'VoiceCommand JSON must contain an object.',
      );
    }

    return VoiceCommand.fromJson(
      Map<String, dynamic>.from(decoded),
    );
  }

  // ==========================================================================
  // JSON HELPERS
  // ==========================================================================

  static T _enumValue<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    if (value is! String) return fallback;

    for (final item in values) {
      if (item.name == value) return item;
    }

    return fallback;
  }

  static String _stringValue(
      dynamic value, {
        String fallback = '',
      }) {
    return value is String ? value : fallback;
  }

  static String? _nullableString(dynamic value) {
    if (value is! String || value.trim().isEmpty) {
      return null;
    }

    return value;
  }

  static bool _boolValue(
      dynamic value, {
        bool fallback = false,
      }) {
    if (value is bool) return value;
    if (value is num) return value != 0;

    if (value is String) {
      final normalized = value.toLowerCase().trim();

      if (normalized == 'true') return true;
      if (normalized == 'false') return false;
    }

    return fallback;
  }

  static double? _nullableDouble(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? '');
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
      try {
        return Map<String, dynamic>.from(value);
      } catch (_) {
        return const {};
      }
    }

    return const {};
  }

  static List<String> _stringListValue(dynamic value) {
    if (value is! List) return const [];

    return value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  static bool _hasText(String? value) =>
      value != null && value.trim().isNotEmpty;

  // ==========================================================================
  // DEBUG
  // ==========================================================================

  @override
  String toString() {
    return 'VoiceCommand('
        'id: $id, '
        'status: ${status.name}, '
        'inputSource: ${inputSource.name}, '
        'intent: $intent, '
        'actionId: $actionId, '
        'targetPackageName: $targetPackageName'
        ')';
  }
}
