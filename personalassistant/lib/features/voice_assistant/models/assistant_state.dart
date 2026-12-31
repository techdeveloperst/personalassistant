
import 'package:flutter/foundation.dart';

/// ============================================================================
/// ASSISTANT STATE – KUTTY
/// ============================================================================
///
/// Represents the overall state of Personal Assistant – Kutty.
///
/// This model is consumed by:
/// - VoiceAssistantProvider
/// - VoiceAssistantScreen
/// - ConversationScreen
/// - ListeningIndicator
/// - VoiceInputButton
///
/// It coordinates the visible assistant state without owning or executing
/// speech recognition, wake-word detection, commands or TTS.
///
/// MAIN FLOW:
///
/// idle
///   ↓
/// listening
///   ↓
/// processing
///   ↓
/// waitingForConfirmation / waitingForPermission
///   ↓
/// executing
///   ↓
/// speaking
///   ↓
/// idle
///
/// OTHER STATES:
/// - initializing
/// - wakeWordListening
/// - paused
/// - waitingForInput
/// - error
/// - disabled
///
/// IMPORTANT:
/// This is an immutable UI/domain state model.
/// Use copyWith() to create updated states.
/// ============================================================================

// ============================================================================
// ASSISTANT STATUS
// ============================================================================

enum AssistantStatus {
  /// Assistant is ready and waiting for input.
  idle,

  /// Assistant dependencies are being initialized.
  initializing,

  /// Assistant is listening for a user's command.
  listening,

  /// Assistant is waiting for the wake phrase.
  wakeWordListening,

  /// Assistant is converting speech into text.
  recognizing,

  /// Assistant is identifying the user's intent.
  processing,

  /// Assistant is waiting for additional information.
  waitingForInput,

  /// Assistant is waiting for explicit user confirmation.
  waitingForConfirmation,

  /// Assistant is waiting for an Android permission.
  waitingForPermission,

  /// Assistant is waiting for per-app approval.
  waitingForAppApproval,

  /// Assistant is executing an approved command.
  executing,

  /// Assistant is speaking a response.
  speaking,

  /// Assistant is temporarily paused.
  paused,

  /// Assistant encountered an error.
  error,

  /// Assistant has been disabled by the user.
  disabled,
}

// ============================================================================
// ASSISTANT INPUT MODE
// ============================================================================

enum AssistantInputMode {
  /// User enters commands using the keyboard.
  text,

  /// User speaks commands using the microphone.
  voice,

  /// User activates Kutty using the wake phrase.
  wakeWord,

  /// User selects a quick action.
  quickAction,

  /// A routine invokes the assistant.
  routine,

  /// No input source is currently active.
  none,
}

// ============================================================================
// ASSISTANT OUTPUT MODE
// ============================================================================

enum AssistantOutputMode {
  /// Display the response as text.
  text,

  /// Speak the response.
  voice,

  /// Display and speak the response.
  both,

  /// No response output.
  none,
}

// ============================================================================
// ASSISTANT ACTIVITY
// ============================================================================

enum AssistantActivity {
  none,
  initializing,
  wakeWordDetection,
  speechRecognition,
  intentRecognition,
  commandValidation,
  permissionChecking,
  confirmation,
  appApproval,
  commandExecution,
  textToSpeech,
  loadingConversation,
  savingConversation,
}

// ============================================================================
// ASSISTANT STATE MODEL
// ============================================================================

@immutable
class AssistantState {
  const AssistantState({
    this.status = AssistantStatus.idle,
    this.inputMode = AssistantInputMode.none,
    this.outputMode = AssistantOutputMode.text,
    this.activity = AssistantActivity.none,

    this.isInitialized = false,
    this.isEnabled = true,
    this.isBusy = false,

    this.isMicrophonePermissionGranted = false,
    this.isWakeWordEnabled = false,
    this.isBackgroundListeningEnabled = false,
    this.isWakeWordServiceRunning = false,
    this.isWakeWordListening = false,
    this.isManualListening = false,
    this.isAssistantActivated = false,

    this.isSpeechRecognitionActive = false,
    this.isSpeechRecognized = false,
    this.isTextToSpeechEnabled = true,
    this.isSpeaking = false,

    this.isOfflineMode = false,
    this.isInternetAvailable = false,

    this.isWaitingForConfirmation = false,
    this.isWaitingForPermission = false,
    this.isWaitingForAppApproval = false,
    this.isWaitingForUserInput = false,

    this.isCommandExecuting = false,
    this.isCommandCompleted = false,
    this.isCommandFailed = false,

    this.assistantName = 'Kutty',
    this.wakePhrase = 'Hey Kutty',
    this.recognitionLanguage = 'en',
    this.responseLanguage = 'en',

    this.currentInput = '',
    this.recognizedText = '',
    this.currentResponse = '',

    this.currentActionId,
    this.currentCommandId,
    this.currentConversationId,
    this.pendingConfirmationId,
    this.pendingPermissionId,
    this.pendingPackageName,

    this.errorCode,
    this.errorMessage,
    this.statusMessage,

    this.lastActivityAt,
    this.lastWakeWordDetectedAt,
    this.lastCommandCompletedAt,

    this.progress,
    this.metadata = const {},
  });

  // ==========================================================================
  // MAIN STATE
  // ==========================================================================

  final AssistantStatus status;

  final AssistantInputMode inputMode;

  final AssistantOutputMode outputMode;

  final AssistantActivity activity;

  // ==========================================================================
  // GENERAL FLAGS
  // ==========================================================================

  final bool isInitialized;

  final bool isEnabled;

  final bool isBusy;

  // ==========================================================================
  // MICROPHONE AND WAKE WORD
  // ==========================================================================

  final bool isMicrophonePermissionGranted;

  final bool isWakeWordEnabled;

  final bool isBackgroundListeningEnabled;

  final bool isWakeWordServiceRunning;

  final bool isWakeWordListening;

  /// True only while the user-started microphone command session is active.
  /// Background Sherpa standby does not set this flag.
  final bool isManualListening;

  /// True after Kutty has accepted a wake phrase and is handling that turn.
  /// This is independent of whether background wake-word standby is enabled.
  final bool isAssistantActivated;

  // ==========================================================================
  // SPEECH RECOGNITION
  // ==========================================================================

  final bool isSpeechRecognitionActive;

  final bool isSpeechRecognized;

  // ==========================================================================
  // TEXT TO SPEECH
  // ==========================================================================

  final bool isTextToSpeechEnabled;

  final bool isSpeaking;

  // ==========================================================================
  // CONNECTIVITY
  // ==========================================================================

  final bool isOfflineMode;

  /// True only when actual internet reachability has been verified.
  ///
  /// This should be updated by ConnectivityService, not inferred from
  /// Wi-Fi or mobile network connection alone.
  final bool isInternetAvailable;

  // ==========================================================================
  // PENDING OPERATIONS
  // ==========================================================================

  final bool isWaitingForConfirmation;

  final bool isWaitingForPermission;

  final bool isWaitingForAppApproval;

  final bool isWaitingForUserInput;

  // ==========================================================================
  // COMMAND EXECUTION
  // ==========================================================================

  final bool isCommandExecuting;

  final bool isCommandCompleted;

  final bool isCommandFailed;

  // ==========================================================================
  // ASSISTANT IDENTITY AND LANGUAGE
  // ==========================================================================

  final String assistantName;

  final String wakePhrase;

  final String recognitionLanguage;

  final String responseLanguage;

  // ==========================================================================
  // CURRENT CONVERSATION CONTENT
  // ==========================================================================

  final String currentInput;

  final String recognizedText;

  final String currentResponse;

  // ==========================================================================
  // CURRENT OPERATION REFERENCES
  // ==========================================================================

  final String? currentActionId;

  final int? currentCommandId;

  final String? currentConversationId;

  /// Reference to a pending confirmation request.
  ///
  /// This should be linked to the pending execution request managed by
  /// VoiceAssistantProvider, not used as authorization by itself.
  final String? pendingConfirmationId;

  final String? pendingPermissionId;

  final String? pendingPackageName;

  // ==========================================================================
  // ERROR INFORMATION
  // ==========================================================================

  final String? errorCode;

  final String? errorMessage;

  final String? statusMessage;

  // ==========================================================================
  // TIMESTAMPS
  // ==========================================================================

  final DateTime? lastActivityAt;

  final DateTime? lastWakeWordDetectedAt;

  final DateTime? lastCommandCompletedAt;

  // ==========================================================================
  // PROGRESS
  // ==========================================================================

  /// Optional operation progress between 0.0 and 1.0.
  ///
  /// Null means that progress is not available.
  final double? progress;

  // ==========================================================================
  // METADATA
  // ==========================================================================

  /// Additional non-sensitive state information.
  final Map<String, dynamic> metadata;

  // ==========================================================================
  // BASIC GETTERS
  // ==========================================================================

  bool get isIdle =>
      status == AssistantStatus.idle;

  bool get isInitializing =>
      status == AssistantStatus.initializing;

  bool get isListening =>
      status == AssistantStatus.listening;

  bool get isWakeWordActive =>
      isWakeWordListening && isWakeWordServiceRunning;

  /// True when the assistant is in background standby, not command capture.
  bool get isBackgroundWakeWordStandby =>
      isBackgroundListeningEnabled && isWakeWordActive;

  /// True when command capture is active, regardless of how it was started.
  bool get isCommandListening =>
      isSpeechRecognitionActive && (isManualListening || isAssistantActivated);

  bool get isRecognizing =>
      status == AssistantStatus.recognizing;

  bool get isProcessing =>
      status == AssistantStatus.processing;

  bool get isExecuting =>
      status == AssistantStatus.executing;

  bool get isWaiting =>
      status == AssistantStatus.waitingForInput ||
          status == AssistantStatus.waitingForConfirmation ||
          status == AssistantStatus.waitingForPermission ||
          status == AssistantStatus.waitingForAppApproval;

  bool get isPaused =>
      status == AssistantStatus.paused;

  bool get hasError =>
      status == AssistantStatus.error ||
          errorCode != null ||
          errorMessage != null;

  bool get hasPendingConfirmation =>
      isWaitingForConfirmation &&
          pendingConfirmationId != null;

  bool get hasPendingPermission =>
      isWaitingForPermission &&
          pendingPermissionId != null;

  bool get hasPendingAppApproval =>
      isWaitingForAppApproval &&
          pendingPackageName != null;

  bool get hasCurrentInput =>
      currentInput.trim().isNotEmpty;

  bool get hasRecognizedText =>
      recognizedText.trim().isNotEmpty;

  bool get hasResponse =>
      currentResponse.trim().isNotEmpty;

  bool get hasCurrentAction =>
      currentActionId != null &&
          currentActionId!.trim().isNotEmpty;

  bool get hasCurrentConversation =>
      currentConversationId != null &&
          currentConversationId!.trim().isNotEmpty;

  bool get hasInternet =>
      isInternetAvailable && !isOfflineMode;

  bool get requiresInternet =>
      !isOfflineMode && !isInternetAvailable;

  bool get isVoiceMode =>
      inputMode == AssistantInputMode.voice ||
          inputMode == AssistantInputMode.wakeWord;

  bool get isTextMode =>
      inputMode == AssistantInputMode.text;

  bool get isRoutineMode =>
      inputMode == AssistantInputMode.routine;

  bool get isTerminalCommandState =>
      isCommandCompleted || isCommandFailed;

  bool get canAcceptInput =>
      isInitialized &&
          isEnabled &&
          !isBusy &&
          !isWaiting &&
          status != AssistantStatus.disabled &&
          status != AssistantStatus.error;

  bool get canListen =>
      canAcceptInput &&
          isMicrophonePermissionGranted;

  bool get canUseWakeWord =>
      isEnabled &&
          isInitialized &&
          isMicrophonePermissionGranted &&
          isWakeWordEnabled &&
          isBackgroundListeningEnabled;

  bool get canSpeak =>
      isInitialized &&
          isEnabled &&
          isTextToSpeechEnabled;

  bool get hasProgress =>
      progress != null;

  bool get isProgressValid =>
      progress == null ||
          (progress! >= 0 && progress! <= 1);

  // ==========================================================================
  // DISPLAY LABELS
  // ==========================================================================

  String get displayStatus {
    switch (status) {
      case AssistantStatus.idle:
        return 'Ready';

      case AssistantStatus.initializing:
        return 'Starting Kutty';

      case AssistantStatus.listening:
        return 'Listening';

      case AssistantStatus.wakeWordListening:
        return 'Waiting for $wakePhrase';

      case AssistantStatus.recognizing:
        return 'Recognizing speech';

      case AssistantStatus.processing:
        return 'Thinking';

      case AssistantStatus.waitingForInput:
        return 'Waiting for your response';

      case AssistantStatus.waitingForConfirmation:
        return 'Waiting for confirmation';

      case AssistantStatus.waitingForPermission:
        return 'Permission required';

      case AssistantStatus.waitingForAppApproval:
        return 'App approval required';

      case AssistantStatus.executing:
        return 'Working';

      case AssistantStatus.speaking:
        return '$assistantName is speaking';

      case AssistantStatus.paused:
        return 'Paused';

      case AssistantStatus.error:
        return 'Something went wrong';

      case AssistantStatus.disabled:
        return 'Assistant disabled';
    }
  }

  String get displayActivity {
    switch (activity) {
      case AssistantActivity.none:
        return 'Ready';

      case AssistantActivity.initializing:
        return 'Initializing assistant';

      case AssistantActivity.wakeWordDetection:
        return 'Waiting for wake phrase';

      case AssistantActivity.speechRecognition:
        return 'Listening to your voice';

      case AssistantActivity.intentRecognition:
        return 'Understanding your command';

      case AssistantActivity.commandValidation:
        return 'Checking command';

      case AssistantActivity.permissionChecking:
        return 'Checking permissions';

      case AssistantActivity.confirmation:
        return 'Waiting for confirmation';

      case AssistantActivity.appApproval:
        return 'Waiting for app approval';

      case AssistantActivity.commandExecution:
        return 'Executing command';

      case AssistantActivity.textToSpeech:
        return 'Preparing voice response';

      case AssistantActivity.loadingConversation:
        return 'Loading conversation';

      case AssistantActivity.savingConversation:
        return 'Saving conversation';
    }
  }

  // ==========================================================================
  // VALIDATION
  // ==========================================================================

  List<String> validate() {
    final errors = <String>[];

    if (assistantName.trim().isEmpty) {
      errors.add('Assistant name cannot be empty.');
    }

    if (wakePhrase.trim().isEmpty) {
      errors.add('Wake phrase cannot be empty.');
    }

    if (recognitionLanguage.trim().isEmpty) {
      errors.add('Recognition language cannot be empty.');
    }

    if (responseLanguage.trim().isEmpty) {
      errors.add('Response language cannot be empty.');
    }

    if (currentCommandId != null &&
        currentCommandId! <= 0) {
      errors.add('Command ID must be greater than zero.');
    }

    if (progress != null &&
        (progress! < 0 || progress! > 1)) {
      errors.add('Progress must be between 0 and 1.');
    }

    if (isWaitingForConfirmation &&
        pendingConfirmationId == null) {
      errors.add(
        'A pending confirmation must have a confirmation reference.',
      );
    }

    if (isWaitingForPermission &&
        pendingPermissionId == null) {
      errors.add(
        'A pending permission request must have a permission reference.',
      );
    }

    if (isWaitingForAppApproval &&
        pendingPackageName == null) {
      errors.add(
        'A pending app approval must have a package name.',
      );
    }

    if (status == AssistantStatus.speaking &&
        !isSpeaking) {
      errors.add(
        'Speaking state must have isSpeaking set to true.',
      );
    }

    if (status == AssistantStatus.executing &&
        !isCommandExecuting) {
      errors.add(
        'Executing state must have isCommandExecuting set to true.',
      );
    }

    if (status == AssistantStatus.disabled &&
        isEnabled) {
      errors.add(
        'Disabled state cannot have isEnabled set to true.',
      );
    }

    return errors;
  }

  // ==========================================================================
  // COPY WITH
  // ==========================================================================

  AssistantState copyWith({
    AssistantStatus? status,
    AssistantInputMode? inputMode,
    AssistantOutputMode? outputMode,
    AssistantActivity? activity,

    bool? isInitialized,
    bool? isEnabled,
    bool? isBusy,

    bool? isMicrophonePermissionGranted,
    bool? isWakeWordEnabled,
    bool? isBackgroundListeningEnabled,
    bool? isWakeWordServiceRunning,
    bool? isWakeWordListening,
    bool? isManualListening,
    bool? isAssistantActivated,

    bool? isSpeechRecognitionActive,
    bool? isSpeechRecognized,
    bool? isTextToSpeechEnabled,
    bool? isSpeaking,

    bool? isOfflineMode,
    bool? isInternetAvailable,

    bool? isWaitingForConfirmation,
    bool? isWaitingForPermission,
    bool? isWaitingForAppApproval,
    bool? isWaitingForUserInput,

    bool? isCommandExecuting,
    bool? isCommandCompleted,
    bool? isCommandFailed,

    String? assistantName,
    String? wakePhrase,
    String? recognitionLanguage,
    String? responseLanguage,

    String? currentInput,
    String? recognizedText,
    String? currentResponse,

    String? currentActionId,
    bool clearCurrentActionId = false,

    int? currentCommandId,
    bool clearCurrentCommandId = false,

    String? currentConversationId,
    bool clearCurrentConversationId = false,

    String? pendingConfirmationId,
    bool clearPendingConfirmationId = false,

    String? pendingPermissionId,
    bool clearPendingPermissionId = false,

    String? pendingPackageName,
    bool clearPendingPackageName = false,

    String? errorCode,
    bool clearErrorCode = false,

    String? errorMessage,
    bool clearErrorMessage = false,

    String? statusMessage,
    bool clearStatusMessage = false,

    DateTime? lastActivityAt,
    bool clearLastActivityAt = false,

    DateTime? lastWakeWordDetectedAt,
    bool clearLastWakeWordDetectedAt = false,

    DateTime? lastCommandCompletedAt,
    bool clearLastCommandCompletedAt = false,

    double? progress,
    bool clearProgress = false,

    Map<String, dynamic>? metadata,
  }) {
    return AssistantState(
      status: status ?? this.status,
      inputMode: inputMode ?? this.inputMode,
      outputMode: outputMode ?? this.outputMode,
      activity: activity ?? this.activity,

      isInitialized: isInitialized ?? this.isInitialized,
      isEnabled: isEnabled ?? this.isEnabled,
      isBusy: isBusy ?? this.isBusy,

      isMicrophonePermissionGranted:
      isMicrophonePermissionGranted ??
          this.isMicrophonePermissionGranted,

      isWakeWordEnabled:
      isWakeWordEnabled ?? this.isWakeWordEnabled,

      isBackgroundListeningEnabled:
      isBackgroundListeningEnabled ??
          this.isBackgroundListeningEnabled,

      isWakeWordServiceRunning:
      isWakeWordServiceRunning ??
          this.isWakeWordServiceRunning,

      isWakeWordListening:
      isWakeWordListening ?? this.isWakeWordListening,

      isManualListening: isManualListening ?? this.isManualListening,
      isAssistantActivated:
      isAssistantActivated ?? this.isAssistantActivated,

      isSpeechRecognitionActive:
      isSpeechRecognitionActive ??
          this.isSpeechRecognitionActive,

      isSpeechRecognized:
      isSpeechRecognized ?? this.isSpeechRecognized,

      isTextToSpeechEnabled:
      isTextToSpeechEnabled ??
          this.isTextToSpeechEnabled,

      isSpeaking: isSpeaking ?? this.isSpeaking,

      isOfflineMode: isOfflineMode ?? this.isOfflineMode,

      isInternetAvailable:
      isInternetAvailable ?? this.isInternetAvailable,

      isWaitingForConfirmation:
      isWaitingForConfirmation ??
          this.isWaitingForConfirmation,

      isWaitingForPermission:
      isWaitingForPermission ??
          this.isWaitingForPermission,

      isWaitingForAppApproval:
      isWaitingForAppApproval ??
          this.isWaitingForAppApproval,

      isWaitingForUserInput:
      isWaitingForUserInput ??
          this.isWaitingForUserInput,

      isCommandExecuting:
      isCommandExecuting ?? this.isCommandExecuting,

      isCommandCompleted:
      isCommandCompleted ?? this.isCommandCompleted,

      isCommandFailed:
      isCommandFailed ?? this.isCommandFailed,

      assistantName: assistantName ?? this.assistantName,
      wakePhrase: wakePhrase ?? this.wakePhrase,
      recognitionLanguage:
      recognitionLanguage ?? this.recognitionLanguage,
      responseLanguage:
      responseLanguage ?? this.responseLanguage,

      currentInput: currentInput ?? this.currentInput,
      recognizedText: recognizedText ?? this.recognizedText,
      currentResponse:
      currentResponse ?? this.currentResponse,

      currentActionId: clearCurrentActionId
          ? null
          : currentActionId ?? this.currentActionId,

      currentCommandId: clearCurrentCommandId
          ? null
          : currentCommandId ?? this.currentCommandId,

      currentConversationId: clearCurrentConversationId
          ? null
          : currentConversationId ?? this.currentConversationId,

      pendingConfirmationId: clearPendingConfirmationId
          ? null
          : pendingConfirmationId ?? this.pendingConfirmationId,

      pendingPermissionId: clearPendingPermissionId
          ? null
          : pendingPermissionId ?? this.pendingPermissionId,

      pendingPackageName: clearPendingPackageName
          ? null
          : pendingPackageName ?? this.pendingPackageName,

      errorCode: clearErrorCode
          ? null
          : errorCode ?? this.errorCode,

      errorMessage: clearErrorMessage
          ? null
          : errorMessage ?? this.errorMessage,

      statusMessage: clearStatusMessage
          ? null
          : statusMessage ?? this.statusMessage,

      lastActivityAt: clearLastActivityAt
          ? null
          : lastActivityAt ?? this.lastActivityAt,

      lastWakeWordDetectedAt: clearLastWakeWordDetectedAt
          ? null
          : lastWakeWordDetectedAt ?? this.lastWakeWordDetectedAt,

      lastCommandCompletedAt: clearLastCommandCompletedAt
          ? null
          : lastCommandCompletedAt ?? this.lastCommandCompletedAt,

      progress: clearProgress
          ? null
          : progress ?? this.progress,

      metadata: metadata ?? this.metadata,
    );
  }

  // ==========================================================================
  // PREDEFINED STATES
  // ==========================================================================

  factory AssistantState.initial() {
    return const AssistantState();
  }

  factory AssistantState.initializing() {
    return const AssistantState(
      status: AssistantStatus.initializing,
      activity: AssistantActivity.initializing,
      isBusy: true,
      statusMessage: 'Starting Kutty...',
    );
  }

  factory AssistantState.ready({
    String assistantName = 'Kutty',
    String wakePhrase = 'Hey Kutty',
    String recognitionLanguage = 'en',
    String responseLanguage = 'en',
  }) {
    return AssistantState(
      status: AssistantStatus.idle,
      activity: AssistantActivity.none,
      isInitialized: true,
      assistantName: assistantName,
      wakePhrase: wakePhrase,
      recognitionLanguage: recognitionLanguage,
      responseLanguage: responseLanguage,
      statusMessage: '$assistantName is ready.',
    );
  }

  factory AssistantState.listening({
    AssistantInputMode inputMode = AssistantInputMode.voice,
    String? conversationId,
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.listening,
      activity: AssistantActivity.speechRecognition,
      inputMode: inputMode,
      isInitialized: true,
      isBusy: true,
      isSpeechRecognitionActive: true,
      isManualListening: inputMode == AssistantInputMode.voice,
      isAssistantActivated: inputMode == AssistantInputMode.wakeWord,
      currentConversationId: conversationId,
      assistantName: assistantName,
      statusMessage: '$assistantName is listening...',
      lastActivityAt: DateTime.now(),
    );
  }

  factory AssistantState.processing({
    required String input,
    String? conversationId,
    String? actionId,
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.processing,
      activity: AssistantActivity.intentRecognition,
      inputMode: AssistantInputMode.voice,
      isInitialized: true,
      isBusy: true,
      isSpeechRecognized: true,
      recognizedText: input,
      currentInput: input,
      currentActionId: actionId,
      currentConversationId: conversationId,
      assistantName: assistantName,
      statusMessage: '$assistantName is processing your command...',
      lastActivityAt: DateTime.now(),
    );
  }

  factory AssistantState.executing({
    required String input,
    required String actionId,
    String? conversationId,
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.executing,
      activity: AssistantActivity.commandExecution,
      inputMode: AssistantInputMode.voice,
      isInitialized: true,
      isBusy: true,
      isCommandExecuting: true,
      isSpeechRecognized: true,
      currentInput: input,
      recognizedText: input,
      currentActionId: actionId,
      currentConversationId: conversationId,
      assistantName: assistantName,
      statusMessage: '$assistantName is executing your command...',
      lastActivityAt: DateTime.now(),
    );
  }

  factory AssistantState.speaking({
    required String response,
    String assistantName = 'Kutty',
    String? conversationId,
  }) {
    return AssistantState(
      status: AssistantStatus.speaking,
      activity: AssistantActivity.textToSpeech,
      outputMode: AssistantOutputMode.voice,
      isInitialized: true,
      isBusy: true,
      isSpeaking: true,
      currentResponse: response,
      assistantName: assistantName,
      currentConversationId: conversationId,
      statusMessage: '$assistantName is speaking...',
      lastActivityAt: DateTime.now(),
    );
  }

  factory AssistantState.waitingForConfirmation({
    required String actionId,
    required String confirmationId,
    required String message,
    String? conversationId,
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.waitingForConfirmation,
      activity: AssistantActivity.confirmation,
      isInitialized: true,
      isBusy: false,
      isWaitingForConfirmation: true,
      currentActionId: actionId,
      pendingConfirmationId: confirmationId,
      currentResponse: message,
      currentConversationId: conversationId,
      assistantName: assistantName,
      statusMessage: 'Waiting for your confirmation.',
      lastActivityAt: DateTime.now(),
    );
  }

  factory AssistantState.waitingForPermission({
    required String permissionId,
    required String message,
    String? actionId,
    String? conversationId,
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.waitingForPermission,
      activity: AssistantActivity.permissionChecking,
      isInitialized: true,
      isWaitingForPermission: true,
      pendingPermissionId: permissionId,
      currentActionId: actionId,
      currentResponse: message,
      currentConversationId: conversationId,
      assistantName: assistantName,
      statusMessage: 'Permission required.',
      lastActivityAt: DateTime.now(),
    );
  }

  factory AssistantState.waitingForAppApproval({
    required String packageName,
    required String message,
    String? actionId,
    String? conversationId,
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.waitingForAppApproval,
      activity: AssistantActivity.appApproval,
      isInitialized: true,
      isWaitingForAppApproval: true,
      pendingPackageName: packageName,
      currentActionId: actionId,
      currentResponse: message,
      currentConversationId: conversationId,
      assistantName: assistantName,
      statusMessage: 'App approval required.',
      lastActivityAt: DateTime.now(),
    );
  }

  factory AssistantState.waitingForInput({
    required String message,
    String? conversationId,
    String? actionId,
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.waitingForInput,
      activity: AssistantActivity.intentRecognition,
      isInitialized: true,
      isWaitingForUserInput: true,
      currentResponse: message,
      currentActionId: actionId,
      currentConversationId: conversationId,
      assistantName: assistantName,
      statusMessage: 'Waiting for more information.',
      lastActivityAt: DateTime.now(),
    );
  }

  factory AssistantState.wakeWordListening({
    String assistantName = 'Kutty',
    String wakePhrase = 'Hey Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.wakeWordListening,
      activity: AssistantActivity.wakeWordDetection,
      isInitialized: true,
      isEnabled: true,
      isWakeWordEnabled: true,
      isBackgroundListeningEnabled: true,
      isWakeWordServiceRunning: true,
      isWakeWordListening: true,
      isManualListening: false,
      isAssistantActivated: false,
      assistantName: assistantName,
      wakePhrase: wakePhrase,
      statusMessage: 'Waiting for $wakePhrase...',
    );
  }

  factory AssistantState.paused({
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.paused,
      isInitialized: true,
      isBusy: false,
      assistantName: assistantName,
      statusMessage: '$assistantName is paused.',
    );
  }

  factory AssistantState.error({
    required String message,
    String? errorCode,
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.error,
      isInitialized: true,
      isBusy: false,
      isSpeaking: false,
      isSpeechRecognitionActive: false,
      isManualListening: false,
      isAssistantActivated: false,
      isCommandExecuting: false,
      isCommandFailed: true,
      errorCode: errorCode,
      errorMessage: message,
      statusMessage: message,
      assistantName: assistantName,
      lastActivityAt: DateTime.now(),
    );
  }

  factory AssistantState.disabled({
    String assistantName = 'Kutty',
  }) {
    return AssistantState(
      status: AssistantStatus.disabled,
      isEnabled: false,
      isInitialized: true,
      isBusy: false,
      isWakeWordServiceRunning: false,
      isWakeWordListening: false,
      isSpeechRecognitionActive: false,
      isManualListening: false,
      isAssistantActivated: false,
      isSpeaking: false,
      assistantName: assistantName,
      statusMessage: '$assistantName is disabled.',
    );
  }

  // ==========================================================================
  // STATE RESET HELPERS
  // ==========================================================================

  /// Clears the current command without changing assistant preferences.
  AssistantState clearCurrentCommand() {
    return copyWith(
      currentInput: '',
      recognizedText: '',
      currentResponse: '',
      clearCurrentActionId: true,
      clearCurrentCommandId: true,
      clearPendingConfirmationId: true,
      clearPendingPermissionId: true,
      clearPendingPackageName: true,
      isSpeechRecognized: false,
      isCommandExecuting: false,
      isCommandCompleted: false,
      isCommandFailed: false,
      isWaitingForConfirmation: false,
      isWaitingForPermission: false,
      isWaitingForAppApproval: false,
      isWaitingForUserInput: false,
      clearProgress: true,
      clearErrorCode: true,
      clearErrorMessage: true,
      activity: AssistantActivity.none,
      lastActivityAt: DateTime.now(),
    );
  }

  /// Resets temporary operation flags.
  ///
  /// This does not change user preferences, conversation ID or
  /// wake-word configuration.
  AssistantState resetOperation() {
    return copyWith(
      status: AssistantStatus.idle,
      activity: AssistantActivity.none,
      inputMode: AssistantInputMode.none,
      isBusy: false,
      isSpeechRecognitionActive: false,
      isManualListening: false,
      isAssistantActivated: false,
      isSpeechRecognized: false,
      isSpeaking: false,
      isWaitingForConfirmation: false,
      isWaitingForPermission: false,
      isWaitingForAppApproval: false,
      isWaitingForUserInput: false,
      isCommandExecuting: false,
      isCommandCompleted: false,
      isCommandFailed: false,
      clearCurrentActionId: true,
      clearCurrentCommandId: true,
      clearPendingConfirmationId: true,
      clearPendingPermissionId: true,
      clearPendingPackageName: true,
      clearProgress: true,
      clearErrorCode: true,
      clearErrorMessage: true,
      clearStatusMessage: true,
      lastActivityAt: DateTime.now(),
    );
  }

  /// Clears error information and returns the assistant to an idle state.
  AssistantState clearError() {
    return copyWith(
      status: AssistantStatus.idle,
      activity: AssistantActivity.none,
      isBusy: false,
      isSpeaking: false,
      isSpeechRecognitionActive: false,
      isManualListening: false,
      isAssistantActivated: false,
      isCommandExecuting: false,
      isCommandFailed: false,
      clearErrorCode: true,
      clearErrorMessage: true,
      clearStatusMessage: true,
      lastActivityAt: DateTime.now(),
    );
  }

  /// Disables all active listening and speaking flags.
  ///
  /// This changes the Flutter state only. The provider must separately
  /// stop the actual native services.
  AssistantState stopAllActivities() {
    return copyWith(
      status: AssistantStatus.idle,
      activity: AssistantActivity.none,
      inputMode: AssistantInputMode.none,
      isBusy: false,
      isWakeWordServiceRunning: false,
      isWakeWordListening: false,
      isSpeechRecognitionActive: false,
      isManualListening: false,
      isAssistantActivated: false,
      isSpeaking: false,
      isCommandExecuting: false,
      isWaitingForConfirmation: false,
      isWaitingForPermission: false,
      isWaitingForAppApproval: false,
      isWaitingForUserInput: false,
      lastActivityAt: DateTime.now(),
    );
  }

  @override
  String toString() {
    return 'AssistantState('
        'status: ${status.name}, '
        'activity: ${activity.name}, '
        'isInitialized: $isInitialized, '
        'isBusy: $isBusy'
        ')';
  }
}

