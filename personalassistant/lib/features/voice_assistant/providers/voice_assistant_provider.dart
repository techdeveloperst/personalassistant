



import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../data/database/app_database.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../services/native_bridge_service.dart';

import '../models/assistant_message.dart';
import '../models/assistant_state.dart';
import '../models/command_result.dart';
import '../models/voice_command_model.dart';
import 'conversation_provider.dart';
import '../engine/speech_engine.dart';

// ============================================================================
// COMMAND PROCESSOR CONTRACT
// ============================================================================

abstract interface class AssistantCommandProcessor {
  /// Recognise and validate a command. This must not execute the action.
  Future<CommandResult> process(VoiceCommand command);

  /// Execute a validated command through CommandExecutionService.
  Future<CommandResult> execute(VoiceCommand command);

  /// Continue collecting missing command information.
  Future<CommandResult> continueWithInput({
    required VoiceCommand previousCommand,
    required String additionalInput,
  });

  /// Validate and consume a pending confirmation.
  Future<CommandResult> confirm({
    required VoiceCommand command,
    required String confirmationId,
  });

  /// Reject a pending confirmation.
  Future<CommandResult> reject({
    required VoiceCommand command,
    required String confirmationId,
  });
}

// ============================================================================
// SPEECH OUTPUT CONTRACT
// ============================================================================

abstract interface class AssistantSpeechOutput {
  Future<bool> speak(String text);
  Future<void> stop();
  Future<void> dispose();
}

// ============================================================================
// PROVIDER
// ============================================================================

/// Coordinates local speech recognition, command validation, confirmation,
/// execution, conversation history and optional local text-to-speech.
///
/// Security boundary:
/// - process() only recognizes/validates; it never performs an action.
/// - execute() is called only after a command is ready and any confirmation
///   has been explicitly granted.
/// - app approval and Android permission checks remain enforced by the
///   command processor / native execution layer.
class VoiceAssistantProvider extends ChangeNotifier with WidgetsBindingObserver {
  VoiceAssistantProvider({
    required SettingsRepository settingsRepository,
    required NativeBridgeService nativeBridge,
    required ConversationProvider conversationProvider,
    required AssistantCommandProcessor commandProcessor,
    required int userId,
    required String Function() generateId,
    AssistantSpeechOutput? speechOutput,
  }) : _settingsRepository = settingsRepository,
        _nativeBridge = nativeBridge,
        _conversationProvider = conversationProvider,
        _commandProcessor = commandProcessor,
        _userId = userId,
        _generateId = generateId,
        _speechOutput = speechOutput,
        _speechEngine = SpeechEngine(
          nativeBridge: nativeBridge,
          settingsRepository: settingsRepository,
        ) {
    if (userId <= 0) {
      throw ArgumentError('A valid local user ID is required.');
    }
    _state = AssistantState.initial();
  }

  final SettingsRepository _settingsRepository;
  final NativeBridgeService _nativeBridge;
  final ConversationProvider _conversationProvider;
  final AssistantCommandProcessor _commandProcessor;
  final AssistantSpeechOutput? _speechOutput;
  final SpeechEngine _speechEngine;
  StreamSubscription<SpeechEngineEvent>? _speechEventSubscription;
  StreamSubscription<NativeBridgeEvent>? _nativeEventSubscription;
  Completer<bool>? _nativeTtsCompletion;
  String? _nativeTtsExpectedUtteranceId;
  final Map<String, bool> _earlyNativeTtsResults = <String, bool>{};
  final int _userId;
  final String Function() _generateId;

  late AssistantState _state;
  AssistantSettings? _settings;

  VoiceCommand? _currentCommand;
  CommandResult _lastCommandResult = CommandResult.initial();

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isListeningRequestActive = false;
  bool _manualCommandStartInProgress = false;
  bool _isProcessingCommand = false;
  bool _isInitializing = false;
  bool _isHandlingTranscript = false;
  bool _wakeActivationInProgress = false;
  bool _manualWakeActivationPending = false;
  bool _lifecycleObserverRegistered = false;
  Future<bool>? _wakeServiceSyncFuture;
  bool _isWakeServiceCommandInProgress = false;

  bool _isWakeWordDetectorInitialized = false;
  bool _isVoiceEnrollmentInProgress = false;
  bool _hasEnrolledVoiceProfile = false;
  bool _isAssistantActivated = false;
  int _enrollmentRecordingCount = 0;
  int _minimumEnrollmentRecordings = 3;
  int _maximumEnrollmentRecordings = 5;
  Map<String, dynamic> _wakeWordNativeStatus = const {};
  Map<String, dynamic> _voiceEnrollmentNativeStatus = const {};
  DateTime? _lastAssistantActivationAt;

  int _operationGeneration = 0;
  int _speechGeneration = 0;
  int _wakeStatusRefreshGeneration = 0;
  int _enrollmentStatusRefreshGeneration = 0;

  AssistantState get state => _state;
  AssistantSettings? get settings => _settings;
  ConversationProvider get conversationProvider => _conversationProvider;
  VoiceCommand? get currentCommand => _currentCommand;
  CommandResult get lastCommandResult => _lastCommandResult;

  bool get isInitialized => _isInitialized;
  bool get isListening => _state.isListening;
  bool get isSpeaking => _state.isSpeaking;
  bool get isProcessing => _isProcessingCommand;
  bool get isWakeWordEnabled => _state.isWakeWordEnabled;
  bool get isWakeWordDetectorInitialized => _isWakeWordDetectorInitialized;
  bool get isVoiceEnrollmentInProgress => _isVoiceEnrollmentInProgress;
  bool get hasEnrolledVoiceProfile => _hasEnrolledVoiceProfile;
  bool get isAssistantActivated => _isAssistantActivated;
  int get enrollmentRecordingCount => _enrollmentRecordingCount;
  int get minimumEnrollmentRecordings => _minimumEnrollmentRecordings;
  int get maximumEnrollmentRecordings => _maximumEnrollmentRecordings;
  Map<String, dynamic> get wakeWordNativeStatus =>
      Map.unmodifiable(_wakeWordNativeStatus);
  Map<String, dynamic> get voiceEnrollmentNativeStatus =>
      Map.unmodifiable(_voiceEnrollmentNativeStatus);
  DateTime? get lastAssistantActivationAt => _lastAssistantActivationAt;
  bool get hasCurrentCommand => _currentCommand != null;
  String get assistantName => _settings?.assistantName ?? 'Kutty';
  String get wakePhrase => _settings?.wakePhrase ?? 'Hey Kutty';
  String get recognitionLanguage =>
      _settings?.speechRecognitionLanguage ?? 'en-IN';
  String get responseLanguage => _settings?.textToSpeechLanguage ?? 'en-IN';

  // ==========================================================================
  // INITIALIZATION
  // ==========================================================================

  Future<bool> initialize() async {
    if (_isDisposed) return false;
    if (_isInitialized) return true;
    if (_isInitializing) return false;

    _isInitializing = true;
    if (!_lifecycleObserverRegistered) {
      WidgetsBinding.instance.addObserver(this);
      _lifecycleObserverRegistered = true;
    }
    final generation = ++_operationGeneration;
    _updateState(AssistantState.initializing());

    try {
      final settingsResult = await _settingsRepository.getOrCreateSettings();

      if (!_isCurrent(generation)) return false;

      if (!settingsResult.isSuccess || settingsResult.data == null) {
        _setError(
          settingsResult.message ?? 'Unable to load assistant settings.',
          errorCode: 'SETTINGS_INITIALIZATION_FAILED',
        );
        return false;
      }
      _settings = settingsResult.data;

      if (_conversationProvider.userId != _userId) {
        _setError(
          'Conversation user does not match the local user.',
          errorCode: 'USER_MISMATCH',
        );
        return false;
      }

      final conversationResult = await _conversationProvider.initialize();
      if (!_isCurrent(generation)) return false;

      if (conversationResult.isFailure) {
        _setError(
          conversationResult.message ?? 'Unable to initialize conversation.',
          errorCode: 'CONVERSATION_INITIALIZATION_FAILED',
        );
        return false;
      }

      var microphoneGranted = false;
      var wakeServiceRunning = false;
      var wakeListening = false;

      if (_nativeBridge.isSupportedPlatform) {
        final speechInit = await _speechEngine.initialize();
        if (!_isCurrent(generation)) return false;
        if (!speechInit.isSuccess) {
          _setError(
            speechInit.message,
            errorCode: 'SPEECH_ENGINE_INITIALIZATION_FAILED',
          );
          return false;
        }

        _speechEventSubscription ??= _speechEngine.events.listen(
          _handleSpeechEngineEvent,
          onError: (Object error, StackTrace stackTrace) {
            if (!_isDisposed) {
              _setError(
                'Speech event stream failed.',
                errorCode: 'SPEECH_EVENT_STREAM_ERROR',
              );
            }
          },
        );

        final nativeEventsResult = await _nativeBridge.startListeningToEvents();
        if (!_isCurrent(generation)) return false;
        if (nativeEventsResult.isSuccess) {
          _nativeEventSubscription ??= _nativeBridge.events.listen(
            _handleNativeBridgeEvent,
            onError: (Object error, StackTrace stackTrace) {
              if (!_isDisposed) {
                debugPrint('Kutty native event stream failed: $error');
              }
            },
          );
        } else {
          debugPrint(
            'Kutty native event stream unavailable: ${nativeEventsResult.message}',
          );
        }

        final permissionResult = await _speechEngine
            .checkMicrophonePermission();
        microphoneGranted = permissionResult.isSuccess;

        final nativeState = await _speechEngine.getNativeListeningState();
        wakeServiceRunning = nativeState?.isServiceRunning ?? false;
        wakeListening = nativeState?.isListening ?? false;
      }

      if (!_isCurrent(generation)) return false;

      _isInitialized = true;
      _updateState(
        AssistantState.ready(
          assistantName: assistantName,
          wakePhrase: wakePhrase,
          recognitionLanguage: recognitionLanguage,
          responseLanguage: responseLanguage,
        ).copyWith(
          isMicrophonePermissionGranted: microphoneGranted,
          isWakeWordEnabled: _settings!.wakeWordEnabled,
          isBackgroundListeningEnabled: _settings!.backgroundListeningEnabled,
          isWakeWordServiceRunning: wakeServiceRunning,
          isWakeWordListening: wakeListening,
          isTextToSpeechEnabled: _settings!.voiceEnabled,
          isOfflineMode: _settings!.preferOfflineMode,
          currentConversationId: _conversationProvider.currentConversationId,
        ),
      );
      if (_nativeBridge.isSupportedPlatform) {
        // Wake activation is based only on an exact Sherpa wake-phrase match.
        // Speaker enrollment is not required for manual or background listening.
        final serviceSynchronized = await synchronizeWakeWordService();
        if (_isDisposed) return false;
        if (!serviceSynchronized) {
          // Keep the assistant usable even if Android denies microphone,
          // enrollment, or foreground-service startup. The provider state
          // explains why background listening could not be started.
          debugPrint(
            'Kutty initialized, but background wake-word service could not be synchronized.',
          );
        }
      }
      return true;
    } catch (error, stackTrace) {
      debugPrint('Kutty initialization error: $error\n$stackTrace');
      if (_isCurrent(generation)) {
        _setError(
          'Unable to initialize Kutty.',
          errorCode: 'INITIALIZATION_ERROR',
        );
      }
      return false;
    } finally {
      _isInitializing = false;
    }
  }

  Future<bool> refreshSettings() async {
    if (_isDisposed) return false;
    try {
      final updated = await _settingsRepository.getSettings();
      if (_isDisposed || updated == null) return false;
      _settings = updated;

      _updateState(
        _state.copyWith(
          assistantName: updated.assistantName,
          wakePhrase: updated.wakePhrase,
          recognitionLanguage: updated.speechRecognitionLanguage,
          responseLanguage: updated.textToSpeechLanguage,
          isWakeWordEnabled: updated.wakeWordEnabled,
          isBackgroundListeningEnabled: updated.backgroundListeningEnabled,
          isTextToSpeechEnabled: updated.voiceEnabled,
          isOfflineMode: updated.preferOfflineMode,
          currentConversationId: _conversationProvider.currentConversationId,
        ),
      );

      // Refreshing persisted settings must never control the native microphone
      // service. Status refreshes and UI rebuilds call this method frequently;
      // stopping/restarting here caused the wake-word service to drop out.
      // Explicit startWakeWordService/stopWakeWordService methods own lifecycle.
      return true;
    } catch (error) {
      debugPrint('Kutty settings refresh failed: $error');
      return false;
    }
  }

  // ==========================================================================
  // MICROPHONE PERMISSION
  // ==========================================================================

  Future<bool> checkMicrophonePermission() async {
    if (_isDisposed || !_nativeBridge.isSupportedPlatform) return false;
    try {
      final result = await _speechEngine.checkMicrophonePermission();
      if (_isDisposed) return false;
      final granted = result.isSuccess;
      _updateState(_state.copyWith(isMicrophonePermissionGranted: granted));
      return granted;
    } catch (error) {
      debugPrint('Microphone permission check failed: $error');
      return false;
    }
  }

  Future<bool> requestMicrophonePermission() async {
    if (_isDisposed || !_nativeBridge.isSupportedPlatform) return false;
    try {
      final result = await _speechEngine.requestMicrophonePermission();
      if (_isDisposed) return false;
      final granted = result.isSuccess;
      _updateState(_state.copyWith(isMicrophonePermissionGranted: granted));
      return granted;
    } catch (error) {
      debugPrint('Microphone permission request failed: $error');
      return false;
    }
  }

  // ==========================================================================
  // SPEECH RECOGNITION
  // ==========================================================================

  Future<bool> startListening({
    CommandInputSource inputSource = CommandInputSource.voice,
  }) async {
    if (_isDisposed || !_isInitialized) return false;
    if (!_nativeBridge.isSupportedPlatform) {
      _setError(
        'Voice recognition is available only on supported Android devices.',
        errorCode: 'UNSUPPORTED_PLATFORM',
      );
      return false;
    }

    if (_isProcessingCommand ||
        _isListeningRequestActive ||
        (inputSource == CommandInputSource.voice &&
            _manualCommandStartInProgress)) {
      return false;
    }

    // The Speak to Kutty button is a direct command-listening action.
    // Lock immediately, before any await, to prevent rapid taps from creating
    // overlapping microphone handovers.
    final isManualButtonStart = inputSource == CommandInputSource.voice;
    if (isManualButtonStart) {
      _manualCommandStartInProgress = true;
      // A manual button press is independent of a previous wake-word session.
      _wakeActivationInProgress = false;
      _isAssistantActivated = false;
      _manualWakeActivationPending = false;
    }

    try {
      // Wake-word command sessions are accepted only after a native exact
      // phrase match. Manual button sessions do not need a wake phrase.
      if (inputSource == CommandInputSource.wakeWord &&
          (!_wakeActivationInProgress || !_isAssistantActivated)) {
        debugPrint('Rejected command session without native wake activation.');
        return false;
      }

      if (_state.isSpeaking) await stopSpeaking();
      if (_isDisposed) return false;

      // Release Sherpa's microphone before manual command recognition.
      // The background wake-word activation path has already released it.
      if (isManualButtonStart) {
        _updateState(_state.copyWith(
          status: AssistantStatus.idle,
          activity: AssistantActivity.none,
          inputMode: AssistantInputMode.none,
          isBusy: true,
          isSpeechRecognitionActive: false,
          isWakeWordListening: false,
          statusMessage: 'Preparing Kutty to listen...',
          clearErrorCode: true,
          clearErrorMessage: true,
        ));

        final wakeStop = await _speechEngine.stopWakeWordListening();
        if (_isDisposed) return false;
        if (!wakeStop.isSuccess) {
          _updateState(_state.copyWith(
            isWakeWordServiceRunning: true,
            isWakeWordListening: false,
            status: AssistantStatus.error,
            isBusy: false,
            statusMessage: 'Could not release the wake-word microphone.',
          ));
          _setError(
            wakeStop.message,
            errorCode:
            wakeStop.errorCode ?? 'WAKE_WORD_MICROPHONE_RELEASE_FAILED',
          );
          return false;
        }

        _updateState(_state.copyWith(
          isWakeWordServiceRunning: false,
          isWakeWordListening: false,
        ));

        // Acknowledge the button press, then open command recognition.
        // TTS must finish before Android SpeechRecognizer takes the microphone.
        if (_settings?.voiceEnabled == true) {
          final acknowledged = await _speakResponse(
            'Yes, I\'m listening. How can I help you?',
          );
          if (_isDisposed) return false;
          if (!acknowledged) {
            _setError(
              'Kutty could not complete the acknowledgement. Please try again.',
              errorCode: 'MANUAL_LISTENING_ACKNOWLEDGEMENT_FAILED',
            );
            await _resumeWakeWordAfterVoiceTurn();
            return false;
          }
        }
      }

      if (_isDisposed) return false;

      _isListeningRequestActive = true;
      final generation = ++_operationGeneration;
      _updateState(
        _state.copyWith(
          status: AssistantStatus.listening,
          activity: AssistantActivity.speechRecognition,
          inputMode: inputSource == CommandInputSource.wakeWord
              ? AssistantInputMode.wakeWord
              : AssistantInputMode.voice,
          isBusy: true,
          isSpeechRecognitionActive: true,
          isSpeechRecognized: false,
          isSpeaking: false,
          currentInput: '',
          recognizedText: '',
          clearErrorCode: true,
          clearErrorMessage: true,
          statusMessage: '$assistantName is listening...',
          lastActivityAt: DateTime.now(),
        ),
      );

      try {
        final result = await _speechEngine.startListening(
          languageCode: recognitionLanguage,
          requireOffline: _settings?.preferOfflineMode ?? true,
        );
        if (!_isCurrent(generation)) return false;
        if (!result.isSuccess) {
          _isListeningRequestActive = false;
          _updateState(
            _state.copyWith(
              status: AssistantStatus.idle,
              activity: AssistantActivity.none,
              isBusy: false,
              isSpeechRecognitionActive: false,
            ),
          );
          _setError(
            result.message,
            errorCode: 'SPEECH_RECOGNITION_START_FAILED',
          );
          await _resumeWakeWordAfterVoiceTurn();
          return false;
        }
        return true;
      } catch (error) {
        if (_isCurrent(generation)) {
          _isListeningRequestActive = false;
          _updateState(
            _state.copyWith(
              status: AssistantStatus.idle,
              activity: AssistantActivity.none,
              isBusy: false,
              isSpeechRecognitionActive: false,
            ),
          );
          _setError(
            'Unable to start speech recognition.',
            errorCode: 'SPEECH_RECOGNITION_ERROR',
          );
          await _resumeWakeWordAfterVoiceTurn();
        }
        return false;
      }
    } finally {
      if (isManualButtonStart) {
        _manualCommandStartInProgress = false;
      }
    }
  }

  Future<void> stopListening() async {
    if (_isDisposed || !_nativeBridge.isSupportedPlatform) return;
    ++_operationGeneration;
    _isListeningRequestActive = false;
    try {
      await _speechEngine.stopListening();
    } catch (error) {
      debugPrint('Speech stop failed: $error');
    }
    if (_isDisposed) return;
    _updateState(
      _state.copyWith(
        status: _hasPendingUserAction
            ? _pendingStatus
            : (_state.isSpeaking
            ? AssistantStatus.speaking
            : AssistantStatus.idle),
        activity: _hasPendingUserAction
            ? _pendingActivity
            : (_state.isSpeaking
            ? AssistantActivity.textToSpeech
            : AssistantActivity.none),
        inputMode: AssistantInputMode.none,
        isBusy:
        _isProcessingCommand || _state.isSpeaking || _hasPendingUserAction,
        isSpeechRecognitionActive: false,
        isSpeechRecognized: false,
        lastActivityAt: DateTime.now(),
      ),
    );
    // stopListening() is also used for a user-cancelled voice turn. Once the
    // native recognizer has stopped, restore hands-free listening if enabled.
    unawaited(_resumeWakeWordAfterVoiceTurn());
  }

  // ==========================================================================
  // TEXT / TRANSCRIPT COMMAND ENTRY
  // ==========================================================================

  /// Submit typed text. An exact configured wake phrase starts command
  /// speech recognition directly. It does not start the Sherpa detector again.
  Future<CommandResult> submitText(String text) async {
    final value = text.trim();
    if (!_isWakePhrase(value)) {
      return handleUserInput(value, inputSource: CommandInputSource.text);
    }

    if (_isDisposed || !_isInitialized) {
      return CommandResult.failure(
        response: 'Kutty is not ready yet. Please try again.',
        errorCode: 'ASSISTANT_NOT_READY',
        originalInput: value,
      );
    }
    if (_isHandlingTranscript ||
        _isProcessingCommand ||
        _wakeActivationInProgress ||
        _isListeningRequestActive) {
      return CommandResult.failure(
        response: 'Kutty is already active or processing another command.',
        errorCode: 'ASSISTANT_BUSY',
        originalInput: value,
        canRetry: true,
      );
    }

    _wakeActivationInProgress = true;
    _isAssistantActivated = true;
    _updateState(_state.copyWith(
      status: AssistantStatus.wakeWordListening,
      activity: AssistantActivity.none,
      inputMode: AssistantInputMode.none,
      isBusy: true,
      isSpeechRecognitionActive: false,
      isWakeWordListening: false,
      statusMessage: 'Wake phrase entered. Preparing command listening...',
      clearErrorCode: true,
      clearErrorMessage: true,
    ));

    try {
      // Release the background Sherpa recorder before TTS or Android
      // SpeechRecognizer attempts to use the microphone.
      final stopped = await _speechEngine.stopWakeWordListening();
      if (_isDisposed) {
        return CommandResult.failure(
          response: 'Kutty is no longer available.',
          errorCode: 'ASSISTANT_DISPOSED',
          originalInput: value,
        );
      }
      if (!stopped.isSuccess) {
        throw StateError(
          stopped.message.isNotEmpty
              ? stopped.message
              : 'Could not release the wake-word microphone.',
        );
      }
      _updateState(_state.copyWith(
        isWakeWordServiceRunning: false,
        isWakeWordListening: false,
        status: AssistantStatus.speaking,
        activity: AssistantActivity.textToSpeech,
        statusMessage: 'Kutty is getting ready to listen...',
      ));

      if (_settings?.voiceEnabled == true) {
        final acknowledged = await _speakResponse(
          'Yes, I\'m listening. How can I help you?',
        );
        if (_isDisposed) {
          return CommandResult.failure(
            response: 'Kutty is no longer available.',
            errorCode: 'ASSISTANT_DISPOSED',
            originalInput: value,
          );
        }
        if (!acknowledged) {
          throw StateError('Kutty acknowledgement did not complete.');
        }
      }

      if (_isDisposed) return CommandResult.failure(
        response: 'Kutty is no longer available.',
        errorCode: 'ASSISTANT_DISPOSED',
        originalInput: value,
      );

      // Keep the activation guard set while starting the command recognizer.
      // CommandInputSource.voice would incorrectly start Sherpa wake detection
      // again, so use the guarded wakeWord command-session path here.
      final started = await startListening(
        inputSource: CommandInputSource.wakeWord,
      );
      if (!started) {
        _wakeActivationInProgress = false;
        _isAssistantActivated = false;
        await _resumeWakeWordAfterVoiceTurn();
        return CommandResult.failure(
          response: 'Kutty could not start listening. Please try again.',
          errorCode: 'COMMAND_LISTENING_START_FAILED',
          originalInput: value,
          canRetry: true,
        );
      }
      return CommandResult.initial();
    } catch (error, stackTrace) {
      debugPrint('Typed wake phrase activation failed: $error\n$stackTrace');
      _wakeActivationInProgress = false;
      _isAssistantActivated = false;
      _setError(
        'Kutty could not start the voice session.',
        errorCode: 'TYPED_WAKE_ACTIVATION_FAILED',
      );
      await _resumeWakeWordAfterVoiceTurn();
      return CommandResult.failure(
        response: 'Kutty could not start the voice session.',
        errorCode: 'TYPED_WAKE_ACTIVATION_FAILED',
        errorMessage: error.toString(),
        originalInput: value,
        canRetry: true,
      );
    }
  }

  bool _isWakePhrase(String input) {
    // Match the native WakeWordManager normalization: case-insensitive,
    // punctuation-insensitive and Unicode letter/number aware. This keeps
    // manually recognized and background-recognized wake phrases consistent.
    String normalize(String value) => value
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final configured = normalize(wakePhrase);
    return configured.isNotEmpty && normalize(input) == configured;
  }

  bool _isGoodbyePhrase(String input) {
    String normalize(String value) => value
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final normalized = normalize(input);
    return normalized == 'bye kutty' || normalized == 'goodbye kutty';
  }

  Future<CommandResult> _handleGoodbyeCommand(
      String input, {
        required CommandInputSource inputSource,
        double? confidence,
        required bool isOfflineRecognition,
      }) async {
    if (_isDisposed || !_isInitialized) {
      return CommandResult.failure(
        response: 'Kutty is not ready yet. Please try again.',
        errorCode: 'ASSISTANT_NOT_READY',
        originalInput: input,
      );
    }
    if (_isHandlingTranscript || _isProcessingCommand) {
      return CommandResult.failure(
        response: 'Kutty is already processing another command.',
        errorCode: 'ASSISTANT_BUSY',
        originalInput: input,
        canRetry: true,
      );
    }

    _isHandlingTranscript = true;
    _isProcessingCommand = true;
    _isListeningRequestActive = false;
    final generation = ++_operationGeneration;
    final goodbye = 'Goodbye! I will be waiting for you to say "$wakePhrase".';

    try {
      await _addMessage(
        role: AssistantMessageRole.user,
        content: input,
        source: _messageSourceFor(inputSource),
        type: AssistantMessageType.voiceTranscript,
        isVoiceInput: true,
        confidence: confidence,
      );

      // Stop command recognition before TTS takes ownership of audio output.
      await _speechEngine.stopListening();
      if (_isDisposed || !_isCurrent(generation)) {
        return CommandResult.failure(
          response: 'The voice session was interrupted.',
          errorCode: 'GOODBYE_SESSION_INTERRUPTED',
          originalInput: input,
        );
      }

      _wakeActivationInProgress = false;
      _isAssistantActivated = false;
      _manualWakeActivationPending = false;
      _updateState(_state.copyWith(
        status: AssistantStatus.speaking,
        activity: AssistantActivity.textToSpeech,
        inputMode: AssistantInputMode.none,
        isBusy: true,
        isSpeechRecognitionActive: false,
        isSpeaking: false,
        isSpeechRecognized: false,
        currentInput: input,
        recognizedText: input,
        currentResponse: goodbye,
        statusMessage: 'Kutty is saying goodbye...',
      ));

      await _addAssistantResponse(goodbye, type: AssistantMessageType.text);

      // A disabled TTS setting still permits returning to standby.
      if (_settings?.voiceEnabled == true) {
        await _speakResponse(goodbye);
      }
      if (_isDisposed || !_isCurrent(generation)) {
        return CommandResult.failure(
          response: 'The voice session was interrupted.',
          errorCode: 'GOODBYE_SESSION_INTERRUPTED',
          originalInput: input,
        );
      }

      // Native VoiceChannel owns the handover and confirms the Sherpa listener
      // is back before Flutter reports the assistant as inactive.
      final standby = await _nativeBridge.returnToWakeWordStandby();
      if (_isDisposed || !_isCurrent(generation)) {
        return CommandResult.failure(
          response: 'The voice session was interrupted.',
          errorCode: 'GOODBYE_SESSION_INTERRUPTED',
          originalInput: input,
        );
      }

      var resumed = standby.isSuccess;
      if (!resumed &&
          _settings?.wakeWordEnabled == true &&
          _settings?.backgroundListeningEnabled == true) {
        resumed = await startWakeWordService();
      }

      _isAssistantActivated = false;
      _wakeActivationInProgress = false;
      _updateState(_state.copyWith(
        status: resumed ? AssistantStatus.wakeWordListening : AssistantStatus.idle,
        activity: AssistantActivity.none,
        inputMode: AssistantInputMode.none,
        isBusy: false,
        isSpeechRecognitionActive: false,
        isSpeaking: false,
        isWakeWordServiceRunning: resumed,
        isWakeWordListening: resumed,
        isCommandExecuting: false,
        statusMessage: resumed
            ? 'Kutty is in wake-word standby. Say "$wakePhrase" to activate.'
            : 'Goodbye completed. Wake-word standby could not be confirmed.',
      ));

      return resumed
          ? CommandResult.initial()
          : CommandResult.failure(
        response: 'Goodbye was spoken, but wake-word standby could not be restarted.',
        errorCode: 'WAKE_WORD_STANDBY_RESTART_FAILED',
        originalInput: input,
        canRetry: true,
      );
    } catch (error, stackTrace) {
      debugPrint('Kutty goodbye handling failed: $error\n$stackTrace');
      if (!_isDisposed) {
        _setError(
          'Kutty could not complete the goodbye sequence.',
          errorCode: 'GOODBYE_HANDLING_FAILED',
        );
      }
      return CommandResult.failure(
        response: 'Kutty could not complete the goodbye sequence.',
        errorCode: 'GOODBYE_HANDLING_FAILED',
        errorMessage: error.toString(),
        originalInput: input,
        canRetry: true,
      );
    } finally {
      _isHandlingTranscript = false;
      _isProcessingCommand = false;
      if (!_isDisposed && _state.status != AssistantStatus.error) {
        _updateState(_state.copyWith(
          isBusy: false,
          isSpeaking: false,
          isSpeechRecognitionActive: false,
        ));
      }
    }
  }

  /// Handles final recognized speech or typed input.
  Future<CommandResult> handleUserInput(
      String input, {
        CommandInputSource inputSource = CommandInputSource.text,
        double? confidence,
        bool isOfflineRecognition = false,
      }) async {
    final text = input.trim();
    if (inputSource == CommandInputSource.wakeWord &&
        (!_wakeActivationInProgress || !_isAssistantActivated)) {
      return CommandResult.failure(
        response: 'Wake-word commands require verified native activation.',
        errorCode: 'UNVERIFIED_WAKE_WORD_COMMAND',
        originalInput: text,
        failureType: CommandFailureType.securityBlocked,
      );
    }
    if (_isDisposed || !_isInitialized) {
      return CommandResult.failure(
        response: 'Kutty is not ready yet. Please try again.',
        errorCode: 'ASSISTANT_NOT_READY',
        originalInput: text,
      );
    }
    if (text.isEmpty) {
      return CommandResult.failure(
        response: 'Please say or type a command.',
        errorCode: 'EMPTY_INPUT',
        originalInput: text,
      );
    }
    if (_isHandlingTranscript || _isProcessingCommand) {
      return CommandResult.failure(
        response: 'Kutty is already processing another command.',
        errorCode: 'ASSISTANT_BUSY',
        originalInput: text,
        canRetry: true,
      );
    }

    // "Bye Kutty" ends the current voice session; it is not sent to the
    // general command processor. Wait for goodbye TTS before restoring Sherpa.
    if (_isGoodbyePhrase(text)) {
      return _handleGoodbyeCommand(
        text,
        inputSource: inputSource,
        confidence: confidence,
        isOfflineRecognition: isOfflineRecognition,
      );
    }

    _isHandlingTranscript = true;
    _isProcessingCommand = true;
    final conversationId = _conversationProvider.currentConversationId;
    final command = VoiceCommand(
      id: _generateId(),
      originalText: text,
      normalizedText: VoiceCommand.normalizeText(text),
      inputSource: inputSource,
      languageCode: recognitionLanguage,
      recognitionLanguage: recognitionLanguage,
      isFinalTranscript: true,
      isOfflineRecognition: isOfflineRecognition,
      confidence: confidence,
      conversationId: conversationId,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _currentCommand = command;

    _updateState(
      _state.copyWith(
        status: AssistantStatus.processing,
        activity: AssistantActivity.intentRecognition,
        inputMode: _inputModeFor(inputSource),
        isBusy: true,
        isCommandExecuting: false,
        isCommandCompleted: false,
        isCommandFailed: false,
        isWaitingForConfirmation: false,
        clearPendingConfirmationId: true,
        isWaitingForPermission: false,
        isWaitingForAppApproval: false,
        isWaitingForUserInput: false,
        currentInput: text,
        recognizedText: inputSource == CommandInputSource.text ? '' : text,
        clearErrorCode: true,
        clearErrorMessage: true,
        statusMessage: 'Understanding your command...',
        lastActivityAt: DateTime.now(),
      ),
    );

    await _addMessage(
      role: AssistantMessageRole.user,
      content: text,
      source: _messageSourceFor(inputSource),
      type: inputSource == CommandInputSource.text
          ? AssistantMessageType.text
          : AssistantMessageType.voiceTranscript,
      isVoiceInput: inputSource != CommandInputSource.text,
      confidence: confidence,
    );

    try {
      final result = await _commandProcessor.process(command);
      if (_isDisposed) return result;
      _lastCommandResult = result;
      await _applyCommandResult(result, command);
      return result;
    } catch (error, stackTrace) {
      debugPrint('Kutty command processing failed: $error\n$stackTrace');
      final failure = CommandResult.failure(
        response: 'I could not process that command. Please try again.',
        originalInput: text,
        errorCode: 'COMMAND_PROCESSING_ERROR',
        errorMessage: error.toString(),
        canRetry: true,
      );
      _lastCommandResult = failure;
      _setError(
        failure.responseMessage,
        errorCode: failure.errorCode ?? 'COMMAND_PROCESSING_ERROR',
      );
      await _addAssistantResponse(
        failure.responseMessage,
        type: AssistantMessageType.error,
        status: AssistantMessageStatus.failed,
      );
      return failure;
    } finally {
      _isHandlingTranscript = false;
      _isProcessingCommand = false;
      if (!_isDisposed &&
          !_state.isWaitingForConfirmation &&
          !_state.isWaitingForPermission &&
          !_state.isWaitingForAppApproval &&
          !_state.isWaitingForUserInput &&
          !_state.isSpeaking) {
        _updateState(
          _state.copyWith(
            isBusy: false,
            isCommandExecuting: false,
            status: _state.hasError
                ? AssistantStatus.error
                : AssistantStatus.idle,
            activity: AssistantActivity.none,
          ),
        );
      }
      if (!_isDisposed && inputSource == CommandInputSource.wakeWord) {
        _wakeActivationInProgress = false;
        _isAssistantActivated = false;
        unawaited(_resumeWakeWordAfterVoiceTurn());
      }
    }
  }

  // ==========================================================================
  // COMMAND EXECUTION / CONTINUATION / CONFIRMATION
  // ==========================================================================

  /// Explicitly execute the validated current command. This is never called
  /// automatically for commands requiring confirmation or missing input.
  Future<CommandResult> executeCurrentCommand() async {
    final command = _currentCommand;
    if (_isDisposed || command == null || !command.isReady) {
      return CommandResult.failure(
        response: 'There is no validated command ready to execute.',
        errorCode: 'NO_READY_COMMAND',
      );
    }
    if (command.requiresConfirmation) {
      final confirmationId = _state.pendingConfirmationId;
      if (confirmationId == null || confirmationId.trim().isEmpty) {
        return CommandResult.failure(
          response:
          'The confirmation request is no longer valid. Please submit the command again.',
          actionId: command.actionId,
          originalInput: command.originalText,
          conversationId: command.conversationId,
          errorCode: 'MISSING_CONFIRMATION_TOKEN',
          failureType: CommandFailureType.securityBlocked,
        );
      }
      return CommandResult.needsConfirmation(
        input: command.originalText,
        actionId: command.actionId ?? '',
        confirmationId: confirmationId,
        response: 'Please confirm before I continue.',
        arguments: command.arguments,
        conversationId: command.conversationId,
      );
    }
    return _executeCommand(command);
  }

  /// UI-facing alias retained for the current voice assistant screen.
  Future<CommandResult> continueCurrentCommand(String additionalInput) =>
      continueWithInput(additionalInput);

  Future<CommandResult> continueWithInput(String additionalInput) async {
    final previous = _currentCommand;
    if (_isDisposed || previous == null || !previous.needsInput) {
      return CommandResult.failure(
        response: 'There is no pending question to answer.',
        errorCode: 'NO_PENDING_INPUT',
        originalInput: additionalInput,
      );
    }
    final input = additionalInput.trim();
    if (input.isEmpty) {
      return CommandResult.failure(
        response: 'Please provide the missing information.',
        errorCode: 'EMPTY_FOLLOW_UP',
      );
    }
    if (_isProcessingCommand) {
      return CommandResult.failure(
        response: 'Kutty is still processing. Please wait.',
        errorCode: 'ASSISTANT_BUSY',
      );
    }

    _isProcessingCommand = true;
    _updateState(
      _state.copyWith(
        status: AssistantStatus.processing,
        activity: AssistantActivity.commandValidation,
        isBusy: true,
        isWaitingForUserInput: false,
        statusMessage: 'Updating your command...',
      ),
    );
    try {
      final result = await _commandProcessor.continueWithInput(
        previousCommand: previous,
        additionalInput: input,
      );
      if (_isDisposed) return result;
      _lastCommandResult = result;
      await _applyCommandResult(result, previous);
      return result;
    } catch (error) {
      final failure = CommandResult.failure(
        response: 'I could not use that information. Please try again.',
        originalInput: input,
        errorCode: 'FOLLOW_UP_PROCESSING_ERROR',
        errorMessage: error.toString(),
        canRetry: true,
      );
      _lastCommandResult = failure;
      _setError(failure.responseMessage, errorCode: failure.errorCode);
      return failure;
    } finally {
      _isProcessingCommand = false;
      if (!_isDisposed && !_hasPendingUserAction && !_state.isSpeaking) {
        _updateState(
          _state.copyWith(
            isBusy: false,
            status: _state.hasError
                ? AssistantStatus.error
                : AssistantStatus.idle,
            activity: AssistantActivity.none,
          ),
        );
      }
      _scheduleWakeWordResumeForCommand(previous);
    }
  }

  Future<CommandResult> confirmCurrentCommand() async {
    final command = _currentCommand;
    final confirmationId = _state.pendingConfirmationId;
    if (_isDisposed ||
        command == null ||
        confirmationId == null ||
        confirmationId.trim().isEmpty ||
        !_state.isWaitingForConfirmation) {
      return CommandResult.failure(
        response: 'There is no pending confirmation.',
        errorCode: 'NO_PENDING_CONFIRMATION',
      );
    }
    if (_isProcessingCommand) {
      return CommandResult.failure(
        response: 'Kutty is still processing. Please wait.',
        errorCode: 'ASSISTANT_BUSY',
      );
    }

    _isProcessingCommand = true;
    _updateState(
      _state.copyWith(
        status: AssistantStatus.processing,
        activity: AssistantActivity.confirmation,
        isBusy: true,
        isWaitingForConfirmation: false,
        clearPendingConfirmationId: true,
        statusMessage: 'Confirming your request...',
      ),
    );
    try {
      final result = await _commandProcessor.confirm(
        command: command,
        confirmationId: confirmationId,
      );
      if (_isDisposed) return result;
      _lastCommandResult = result;

      // LocalAssistantCommandProcessor.confirm() consumes the confirmation
      // token and performs the execution through CommandExecutionService.
      // Never call _executeCommand() again here: doing so could run the same
      // real-world action twice (for example, sending two messages).
      if (result.isReady) {
        final unexpected = CommandResult.failure(
          response:
          'The confirmation was accepted, but execution was not reported. Please check the action status before trying again.',
          actionId: command.actionId,
          originalInput: command.originalText,
          conversationId: command.conversationId,
          errorCode: 'CONFIRMATION_EXECUTION_NOT_COMPLETED',
          failureType: CommandFailureType.securityBlocked,
        );
        _lastCommandResult = unexpected;
        await _applyCommandResult(unexpected, command);
        return unexpected;
      }

      _currentCommand = command.copyWith(
        requiresConfirmation: false,
        updatedAt: DateTime.now(),
      );
      await _applyCommandResult(result, command);
      return result;
    } catch (error) {
      final failure = CommandResult.failure(
        response: 'Unable to confirm this command.',
        originalInput: command.originalText,
        actionId: command.actionId,
        errorCode: 'CONFIRMATION_ERROR',
        errorMessage: error.toString(),
      );
      _lastCommandResult = failure;
      _setError(failure.responseMessage, errorCode: failure.errorCode);
      return failure;
    } finally {
      _isProcessingCommand = false;
      if (!_isDisposed && !_hasPendingUserAction && !_state.isSpeaking) {
        _updateState(
          _state.copyWith(
            isBusy: false,
            status: _state.hasError
                ? AssistantStatus.error
                : AssistantStatus.idle,
            activity: AssistantActivity.none,
          ),
        );
      }
      _scheduleWakeWordResumeForCommand(command);
    }
  }

  Future<CommandResult> rejectCurrentCommand() async {
    final command = _currentCommand;
    final confirmationId = _state.pendingConfirmationId;
    if (_isDisposed ||
        command == null ||
        confirmationId == null ||
        confirmationId.trim().isEmpty ||
        !_state.isWaitingForConfirmation) {
      return CommandResult.failure(
        response: 'There is no pending confirmation.',
        errorCode: 'NO_PENDING_CONFIRMATION',
      );
    }
    if (_isProcessingCommand) {
      return CommandResult.failure(
        response: 'Kutty is still processing. Please wait.',
        errorCode: 'ASSISTANT_BUSY',
      );
    }

    _isProcessingCommand = true;
    try {
      final result = await _commandProcessor.reject(
        command: command,
        confirmationId: confirmationId,
      );
      if (_isDisposed) return result;
      _lastCommandResult = result;
      _currentCommand = null;
      _updateState(
        _state.copyWith(
          status: AssistantStatus.idle,
          activity: AssistantActivity.none,
          isBusy: false,
          isWaitingForConfirmation: false,
          isCommandExecuting: false,
          isCommandFailed: false,
          clearPendingConfirmationId: true,
          clearCurrentActionId: true,
          currentResponse: result.responseMessage,
          statusMessage: 'Request cancelled.',
        ),
      );
      await _addAssistantResponse(
        result.responseMessage,
        type: AssistantMessageType.commandResult,
      );
      return result;
    } catch (error) {
      final failure = CommandResult.failure(
        response: 'Unable to cancel the pending request.',
        errorCode: 'REJECTION_ERROR',
        errorMessage: error.toString(),
      );
      _lastCommandResult = failure;
      _setError(failure.responseMessage, errorCode: failure.errorCode);
      return failure;
    } finally {
      _isProcessingCommand = false;
      _scheduleWakeWordResumeForCommand(command);
    }
  }

  Future<CommandResult> _executeCommand(VoiceCommand command) async {
    if (_isDisposed) {
      return CommandResult.failure(response: 'Kutty is unavailable.');
    }
    if (!command.isReady || !command.hasAction || command.needsInput) {
      return CommandResult.failure(
        response: 'This command is not ready to execute.',
        actionId: command.actionId,
        errorCode: 'COMMAND_NOT_READY',
        originalInput: command.originalText,
      );
    }
    if (command.requiresConfirmation &&
        !_state.pendingConfirmationId.isNullOrEmpty) {
      return CommandResult.needsConfirmation(
        input: command.originalText,
        actionId: command.actionId!,
        confirmationId: _state.pendingConfirmationId!,
        response: 'Please confirm before execution.',
        arguments: command.arguments,
        conversationId: command.conversationId,
      );
    }

    final startedAt = DateTime.now();
    _currentCommand = command.copyWith(
      status: VoiceCommandStatus.executing,
      updatedAt: startedAt,
    );
    _updateState(
      _state.copyWith(
        status: AssistantStatus.executing,
        activity: AssistantActivity.commandExecution,
        isBusy: true,
        isCommandExecuting: true,
        isCommandCompleted: false,
        isCommandFailed: false,
        isWaitingForConfirmation: false,
        isWaitingForPermission: false,
        isWaitingForAppApproval: false,
        isWaitingForUserInput: false,
        currentActionId: command.actionId,
        currentInput: command.originalText,
        clearPendingConfirmationId: true,
        clearPendingPermissionId: true,
        clearPendingPackageName: true,
        statusMessage: 'Performing your request...',
      ),
    );

    try {
      final result = await _commandProcessor.execute(
        command.copyWith(
          status: VoiceCommandStatus.ready,
          updatedAt: DateTime.now(),
        ),
      );
      if (_isDisposed) return result;
      _lastCommandResult = result;
      final elapsed = DateTime.now().difference(startedAt).inMilliseconds;

      if (result.isSuccess) {
        _currentCommand = command.copyWith(
          status: VoiceCommandStatus.completed,
          completedAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        _updateState(
          _state.copyWith(
            status: AssistantStatus.idle,
            activity: AssistantActivity.none,
            isBusy: false,
            isCommandExecuting: false,
            isCommandCompleted: true,
            isCommandFailed: false,
            currentResponse: result.responseMessage,
            lastCommandCompletedAt: DateTime.now(),
            statusMessage: 'Command completed.',
            clearCurrentActionId: true,
          ),
        );
        await _addAssistantResponse(
          result.responseMessage,
          type: AssistantMessageType.commandResult,
          resultData: result.executionData,
        );
        await _speakResponse(result.responseMessage);
      } else {
        _currentCommand = command.copyWith(
          status: VoiceCommandStatus.failed,
          errorCode: result.errorCode ?? 'COMMAND_EXECUTION_FAILED',
          errorMessage: result.responseMessage,
          updatedAt: DateTime.now(),
        );
        await _applyCommandResult(result, command);
      }
      return result.copyWith(executionDurationMs: elapsed);
    } catch (error) {
      final failure = CommandResult.failure(
        response: 'The command could not be completed.',
        actionId: command.actionId,
        originalInput: command.originalText,
        errorCode: 'COMMAND_EXECUTION_ERROR',
        errorMessage: error.toString(),
        canRetry: true,
      );
      _lastCommandResult = failure;
      _currentCommand = command.copyWith(
        status: VoiceCommandStatus.failed,
        errorCode: failure.errorCode,
        errorMessage: failure.responseMessage,
        updatedAt: DateTime.now(),
      );
      _setError(failure.responseMessage, errorCode: failure.errorCode);
      await _addAssistantResponse(
        failure.responseMessage,
        type: AssistantMessageType.error,
        status: AssistantMessageStatus.failed,
      );
      return failure;
    } finally {
      if (!_isDisposed) {
        _updateState(
          _state.copyWith(
            isBusy: _hasPendingUserAction || _state.isSpeaking,
            isCommandExecuting: false,
            status: _hasPendingUserAction
                ? _pendingStatus
                : (_state.isSpeaking
                ? AssistantStatus.speaking
                : AssistantStatus.idle),
            activity: _hasPendingUserAction
                ? _pendingActivity
                : (_state.isSpeaking
                ? AssistantActivity.textToSpeech
                : AssistantActivity.none),
          ),
        );
      }
      _scheduleWakeWordResumeForCommand(command);
    }
  }

  Future<void> _applyCommandResult(
      CommandResult result,
      VoiceCommand sourceCommand,
      ) async {
    if (_isDisposed) return;
    final response = result.responseMessage;
    _currentCommand = sourceCommand;

    if (result.needsInput) {
      _currentCommand = sourceCommand.copyWith(
        status: VoiceCommandStatus.needsInput,
        missingArguments: result.missingArguments,
        updatedAt: DateTime.now(),
      );
      _updateState(
        _state.copyWith(
          status: AssistantStatus.waitingForInput,
          activity: AssistantActivity.commandValidation,
          isBusy: false,
          isWaitingForUserInput: true,
          isWaitingForConfirmation: false,
          clearPendingConfirmationId: true,
          isWaitingForPermission: false,
          isWaitingForAppApproval: false,
          currentResponse: response,
          currentActionId: result.actionId,
          statusMessage: response,
        ),
      );
      await _addAssistantResponse(response, type: AssistantMessageType.text);
      await _speakResponse(response);
      return;
    }

    if (result.needsConfirmation) {
      _currentCommand = sourceCommand.copyWith(
        status: VoiceCommandStatus.ready,
        actionId: result.actionId,
        arguments: result.arguments,
        requiresConfirmation: true,
        updatedAt: DateTime.now(),
      );
      _updateState(
        _state.copyWith(
          status: AssistantStatus.waitingForConfirmation,
          activity: AssistantActivity.confirmation,
          isBusy: false,
          isWaitingForConfirmation: true,
          isWaitingForUserInput: false,
          isWaitingForPermission: false,
          isWaitingForAppApproval: false,
          currentActionId: result.actionId,
          pendingConfirmationId: result.confirmationId,
          currentResponse: response,
          statusMessage: response,
        ),
      );
      await _addAssistantResponse(
        response,
        type: AssistantMessageType.confirmation,
      );
      await _speakResponse(response);
      return;
    }

    if (result.needsPermission || result.needsSpecialAccess) {
      _currentCommand = sourceCommand.copyWith(
        status: VoiceCommandStatus.ready,
        actionId: result.actionId,
        requiresPermission: result.needsPermission,
        requiresSpecialAccess: result.needsSpecialAccess,
        updatedAt: DateTime.now(),
      );
      _updateState(
        _state.copyWith(
          status: AssistantStatus.waitingForPermission,
          activity: AssistantActivity.permissionChecking,
          isBusy: false,
          isWaitingForPermission: true,
          isWaitingForConfirmation: false,
          clearPendingConfirmationId: true,
          isWaitingForUserInput: false,
          pendingPermissionId: result.permissionId ?? result.specialAccessId,
          currentActionId: result.actionId,
          currentResponse: response,
          statusMessage: response,
        ),
      );
      await _addAssistantResponse(
        response,
        type: AssistantMessageType.permissionRequest,
      );
      await _speakResponse(response);
      return;
    }

    if (result.needsAppApproval) {
      _currentCommand = sourceCommand.copyWith(
        status: VoiceCommandStatus.ready,
        actionId: result.actionId,
        targetPackageName: result.packageName,
        requiresAppApproval: true,
        updatedAt: DateTime.now(),
      );
      _updateState(
        _state.copyWith(
          status: AssistantStatus.waitingForAppApproval,
          activity: AssistantActivity.appApproval,
          isBusy: false,
          isWaitingForAppApproval: true,
          isWaitingForConfirmation: false,
          clearPendingConfirmationId: true,
          isWaitingForPermission: false,
          isWaitingForUserInput: false,
          pendingPackageName: result.packageName,
          currentActionId: result.actionId,
          currentResponse: response,
          statusMessage: response,
        ),
      );
      await _addAssistantResponse(
        response,
        type: AssistantMessageType.appApprovalRequest,
      );
      await _speakResponse(response);
      return;
    }

    if (result.isReady) {
      _currentCommand = sourceCommand.copyWith(
        status: VoiceCommandStatus.ready,
        actionId: result.actionId,
        handlerId: result.handlerId,
        nativeMethodId: result.nativeMethodId,
        arguments: result.arguments,
        requiresConfirmation: result.requiresConfirmation,
        updatedAt: DateTime.now(),
      );
      _updateState(
        _state.copyWith(
          status: AssistantStatus.idle,
          activity: AssistantActivity.none,
          isBusy: false,
          isCommandExecuting: false,
          isWaitingForConfirmation: false,
          clearPendingConfirmationId: true,
          isWaitingForPermission: false,
          isWaitingForAppApproval: false,
          isWaitingForUserInput: false,
          currentActionId: result.actionId,
          currentResponse: 'Your command is ready.',
          statusMessage: 'Command validated. Ready for execution.',
        ),
      );
      return;
    }

    if (result.isSuccess) {
      _currentCommand = sourceCommand.copyWith(
        status: VoiceCommandStatus.completed,
        completedAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      _updateState(
        _state.copyWith(
          status: AssistantStatus.idle,
          activity: AssistantActivity.none,
          isBusy: false,
          isCommandCompleted: true,
          isCommandFailed: false,
          isWaitingForConfirmation: false,
          clearPendingConfirmationId: true,
          currentResponse: response,
          statusMessage: response,
        ),
      );
      await _addAssistantResponse(
        response,
        type: AssistantMessageType.commandResult,
      );
      await _speakResponse(response);
      return;
    }

    _currentCommand = sourceCommand.copyWith(
      status: VoiceCommandStatus.failed,
      errorCode: result.errorCode ?? 'COMMAND_NOT_COMPLETED',
      errorMessage: result.errorMessage ?? response,
      updatedAt: DateTime.now(),
    );
    _updateState(
      _state.copyWith(
        status: result.isBlocked
            ? AssistantStatus.disabled
            : AssistantStatus.error,
        activity: AssistantActivity.none,
        isBusy: false,
        isCommandFailed: true,
        isCommandCompleted: false,
        isWaitingForConfirmation: false,
        clearPendingConfirmationId: true,
        currentResponse: response,
        errorCode: result.errorCode ?? 'COMMAND_NOT_COMPLETED',
        errorMessage: result.errorMessage ?? response,
        statusMessage: response,
      ),
    );
    await _addAssistantResponse(
      response,
      type: AssistantMessageType.error,
      status: AssistantMessageStatus.failed,
    );
    await _speakResponse(response);
  }

  // ==========================================================================
  // NATIVE EVENTS
  // ==========================================================================

  void _handleSpeechEngineEvent(SpeechEngineEvent event) {
    if (_isDisposed) return;

    switch (event.type) {
      case SpeechEngineEventType.wakeWordDetected:
      // Keyword detection alone is not proof of identity. Wait for the
      // explicit post-verification assistantActivated event.
        break;

      case SpeechEngineEventType.assistantActivated:
        final payload = event.data;
        final wakeWordMatched = _readEventBool(
          payload,
          const ['wakeWordMatched', 'wakePhraseMatched'],
        );
        if (wakeWordMatched == true) {
          _handleAssistantActivation(
            source: 'speechEngine',
            payload: <String, dynamic>{
              ...payload,
              'wakeWordMatched': true,
            },
          );
        } else {
          _handleAssistantActivationRejected(
            'The configured wake phrase was not confirmed.',
            'WAKE_WORD_MATCH_FAILED',
          );
        }
        break;

      case SpeechEngineEventType.assistantActivationRejected:
        _handleAssistantActivationRejected(
          event.message ?? 'Wake-word activation was rejected.',
          event.errorCode ?? 'SPEAKER_VERIFICATION_REJECTED',
        );
        break;

      case SpeechEngineEventType.listeningStarted:
        _isListeningRequestActive = true;
        _updateState(
          _state.copyWith(
            status: AssistantStatus.listening,
            activity: AssistantActivity.speechRecognition,
            isSpeechRecognitionActive: true,
            isBusy: true,
            statusMessage: '$assistantName is listening...',
          ),
        );
        break;

      case SpeechEngineEventType.speechRecognized:
        final text = event.text?.trim() ?? '';
        if (text.isNotEmpty) {
          _updateState(
            _state.copyWith(
              recognizedText: text,
              currentInput: text,
              isSpeechRecognized: event.isFinal ?? true,
              isSpeechRecognitionActive: !(event.isFinal ?? true),
            ),
          );
          if ((event.isFinal ?? true) && !_isHandlingTranscript) {
            _isListeningRequestActive = false;

            // A manually requested microphone session can also be used to say
            // the configured wake phrase. Do not send that phrase to the
            // command processor as if it were an actionable user command.
            if (_isWakePhrase(text)) {
              _setError(
                'A speech transcript alone cannot activate Kutty. The native Sherpa detector must confirm the exact wake phrase.',
                errorCode: 'UNVERIFIED_TRANSCRIPT_WAKE_PHRASE',
              );
              if (_state.inputMode == AssistantInputMode.wakeWord) {
                _wakeActivationInProgress = false;
                _isAssistantActivated = false;
                unawaited(_resumeWakeWordAfterVoiceTurn());
              }
            } else {
              handleUserInput(
                text,
                inputSource: _state.inputMode == AssistantInputMode.wakeWord
                    ? CommandInputSource.wakeWord
                    : CommandInputSource.voice,
                confidence: event.confidence,
                isOfflineRecognition: _settings?.preferOfflineMode ?? false,
              );
            }
          }
        }
        break;

      case SpeechEngineEventType.listeningStopped:
        _isListeningRequestActive = false;
        // Do not clear _wakeActivationInProgress here. Android can emit the
        // listening-stopped event immediately before the final transcript.
        // The transcript handler still needs the activation guard to accept
        // a wake-word command. handleUserInput() clears it after processing.
        _updateState(
          _state.copyWith(
            isSpeechRecognitionActive: false,
            isBusy:
            _isProcessingCommand ||
                _hasPendingUserAction ||
                _state.isSpeaking,
            status: _hasPendingUserAction
                ? _pendingStatus
                : (_isProcessingCommand
                ? AssistantStatus.processing
                : (_state.isSpeaking
                ? AssistantStatus.speaking
                : AssistantStatus.idle)),
            activity: _hasPendingUserAction
                ? _pendingActivity
                : (_state.isSpeaking
                ? AssistantActivity.textToSpeech
                : AssistantActivity.none),
          ),
        );
        // Android may end a recognition session without producing a final
        // transcript (silence timeout, user cancellation, or service stop).
        // In that case handleUserInput() never runs its finally block, so
        // explicitly restore the background listener when the voice turn is
        // otherwise idle. The resume helper guards against racing a command.
        unawaited(_resumeWakeWordAfterVoiceTurn());
        break;

      case SpeechEngineEventType.wakeWordServiceStarted:
      case SpeechEngineEventType.wakeWordServiceResumed:
        _updateState(
          _state.copyWith(
            isWakeWordServiceRunning: true,
            isWakeWordListening: true,
          ),
        );
        break;

      case SpeechEngineEventType.wakeWordServiceStopped:
      case SpeechEngineEventType.wakeWordServicePaused:
        _updateState(
          _state.copyWith(
            isWakeWordListening: false,
            isWakeWordServiceRunning:
            event.type == SpeechEngineEventType.wakeWordServicePaused
                ? _state.isWakeWordServiceRunning
                : false,
          ),
        );
        break;

      case SpeechEngineEventType.listeningStateChanged:
        _updateState(
          _state.copyWith(
            isWakeWordServiceRunning: event.isServiceRunning ?? false,
            isWakeWordListening: event.isListening ?? false,
          ),
        );
        break;

      case SpeechEngineEventType.error:
        _isListeningRequestActive = false;
        _wakeActivationInProgress = false;
        _isAssistantActivated = false;
        _setError(
          event.message ?? 'Speech recognition failed.',
          errorCode: event.errorCode ?? 'SPEECH_ENGINE_ERROR',
        );
        // A recognizer error must not leave the assistant permanently without
        // its background wake-word listener. Stop the recognizer first so the
        // wake-word service never races it for microphone ownership.
        unawaited(_recoverWakeWordAfterSpeechFailure());
        break;

      case SpeechEngineEventType.statusChanged:
        break;
    }
  }

  // ==========================================================================
  // WAKE WORD DETECTOR, ENROLLMENT AND NATIVE ACTIVATION EVENTS
  // ==========================================================================

  /// Initializes the native Sherpa wake-phrase detector. An exact configured
  /// wake-phrase match is sufficient for activation; speaker verification is
  /// not part of the current wake-word flow.
  Future<bool> initializeWakeWordDetector() async {
    if (_isDisposed || !_isInitialized || !_nativeBridge.isSupportedPlatform) {
      return false;
    }
    final result = await _nativeBridge.initializeWakeWordDetector(
      assistantName: assistantName,
      wakePhrase: wakePhrase,
      languageCode: recognitionLanguage,
    );
    if (_isDisposed) return false;
    if (!result.isSuccess) {
      _setError(
        result.message ?? 'Unable to initialize the wake-word detector.',
        errorCode: result.errorCode ?? 'WAKE_WORD_INITIALIZATION_FAILED',
      );
      return false;
    }
    _wakeWordNativeStatus = result.data ?? const {};
    _isWakeWordDetectorInitialized = true;
    notifyListeners();
    return true;
  }

  Future<bool> refreshWakeWordStatus() async {
    if (_isDisposed || !_nativeBridge.isSupportedPlatform) return false;
    final generation = ++_wakeStatusRefreshGeneration;

    try {
      // Keep the saved preferences and native runtime snapshot in sync.
      final settingsRefreshed = await refreshSettings();
      if (_isDisposed || generation != _wakeStatusRefreshGeneration) {
        return false;
      }
      if (!settingsRefreshed) {
        debugPrint('Kutty wake-word status: saved settings could not be refreshed.');
        return false;
      }

      final result = await _nativeBridge.getWakeWordStatus();
      if (_isDisposed ||
          generation != _wakeStatusRefreshGeneration ||
          !result.isSuccess ||
          result.data == null) {
        return false;
      }

      final raw = Map<String, dynamic>.from(result.data!);
      final nested = raw['status'];
      final status = nested is Map
          ? <String, dynamic>{...raw, ...Map<String, dynamic>.from(nested)}
          : raw;
      _wakeWordNativeStatus = status;

      bool? readBool(List<String> keys) => _readEventBool(status, keys);

      final serviceRunning = readBool(const [
        'serviceRunning',
        'isServiceRunning',
        'foregroundStarted',
        'foregroundServiceRunning',
      ]) ?? false;
      final recognitionListening = readBool(const [
        'recognitionListening',
        'continuousListening',
        'listening',
        'isListening',
      ]) ?? false;
      final pcmConsumerReady = readBool(const [
        'pcmConsumerRegistered',
        'wakeWordAudioConsumerRegistered',
        'audioConsumerRegistered',
      ]);
      // wakeWordEnabled is a transient session flag: it becomes false while
      // SpeechRecognizer is restarting between continuous sessions. Do not
      // treat that transient value as detector unavailability.
      final nativeReady = readBool(const ['detectorReady']);

      // The native service exposes detectorReady;
      // older versions expose only continuousListening/listening or wakeWordEnabled. Prefer the
      // explicit readiness flag, otherwise derive readiness conservatively.
      final detectorReady = nativeReady ??
          (serviceRunning &&
              recognitionListening &&
              pcmConsumerReady != false);
      final initialized = readBool(const ['initialized', 'isInitialized']);
      if (initialized != null) {
        _isWakeWordDetectorInitialized = initialized;
      } else if (serviceRunning || detectorReady) {
        _isWakeWordDetectorInitialized = true;
      }

      _updateState(_state.copyWith(
        isWakeWordServiceRunning: serviceRunning,
        isWakeWordListening: detectorReady,
      ));
      return true;
    } catch (error) {
      debugPrint('Kutty wake-word status refresh failed: $error');
      return false;
    }
  }

  Future<bool> startSpeakerEnrollment({
    int minimumRecordings = 3,
    int maximumRecordings = 5,
  }) async {
    if (_isDisposed || !_isInitialized || !_nativeBridge.isSupportedPlatform) {
      return false;
    }
    final result = await _nativeBridge.startVoiceEnrollment(
      minimumRecordings: minimumRecordings,
      maximumRecordings: maximumRecordings,
    );
    if (_isDisposed) return false;
    if (!result.isSuccess) {
      _setError(
        result.message ?? 'Unable to start voice enrollment.',
        errorCode: result.errorCode ?? 'VOICE_ENROLLMENT_START_FAILED',
      );
      return false;
    }
    _minimumEnrollmentRecordings = minimumRecordings;
    _maximumEnrollmentRecordings = maximumRecordings;
    _enrollmentRecordingCount =
        NativeBridgeService.toInt(result.data?['recordingCount']) ?? 0;
    _isVoiceEnrollmentInProgress = true;
    _voiceEnrollmentNativeStatus = result.data ?? const {};
    notifyListeners();
    return true;
  }

  Future<bool> captureSpeakerEnrollmentSample() async {
    if (_isDisposed || !_isVoiceEnrollmentInProgress) return false;
    final result = await _nativeBridge.captureEnrollmentSample();
    if (_isDisposed) return false;
    if (!result.isSuccess) {
      _setError(
        result.message ?? 'Unable to capture an enrollment sample.',
        errorCode: result.errorCode ?? 'VOICE_ENROLLMENT_CAPTURE_FAILED',
      );
      return false;
    }
    _voiceEnrollmentNativeStatus = result.data ?? const {};
    _enrollmentRecordingCount =
        NativeBridgeService.toInt(result.data?['recordingCount']) ??
            (_enrollmentRecordingCount + 1);
    notifyListeners();
    return true;
  }

  Future<bool> completeSpeakerEnrollment() async {
    if (_isDisposed || !_isVoiceEnrollmentInProgress) return false;
    if (_enrollmentRecordingCount < _minimumEnrollmentRecordings) {
      _setError(
        'Record at least $_minimumEnrollmentRecordings voice samples first.',
        errorCode: 'INSUFFICIENT_ENROLLMENT_SAMPLES',
      );
      return false;
    }
    final result = await _nativeBridge.completeVoiceEnrollment();
    if (_isDisposed) return false;
    if (!result.isSuccess) {
      _setError(
        result.message ?? 'Unable to complete voice enrollment.',
        errorCode: result.errorCode ?? 'VOICE_ENROLLMENT_COMPLETION_FAILED',
      );
      return false;
    }
    _voiceEnrollmentNativeStatus = result.data ?? const {};
    _isVoiceEnrollmentInProgress = false;
    _hasEnrolledVoiceProfile = true;
    notifyListeners();
    await refreshVoiceEnrollmentStatus();
    await refreshWakeWordStatus();
    return true;
  }

  Future<bool> cancelSpeakerEnrollment() async {
    if (_isDisposed || !_isVoiceEnrollmentInProgress) return false;
    final result = await _nativeBridge.cancelVoiceEnrollment();
    if (_isDisposed || !result.isSuccess) return false;
    _isVoiceEnrollmentInProgress = false;
    _enrollmentRecordingCount = 0;
    _voiceEnrollmentNativeStatus = const {};
    notifyListeners();
    await refreshVoiceEnrollmentStatus();
    return true;
  }

  Future<bool> refreshVoiceEnrollmentStatus() async {
    if (_isDisposed || !_nativeBridge.isSupportedPlatform) return false;
    final generation = ++_enrollmentStatusRefreshGeneration;

    try {
      final results = await Future.wait([
        _nativeBridge.getVoiceEnrollmentStatus(),
        _nativeBridge.hasEnrolledVoiceProfile(),
      ]);
      if (_isDisposed || generation != _enrollmentStatusRefreshGeneration) {
        return false;
      }

      final statusResult =
      results[0] as NativeBridgeResult<Map<String, dynamic>>;
      final profileResult = results[1] as NativeBridgeResult<bool>;
      var refreshed = false;

      if (statusResult.isSuccess && statusResult.data != null) {
        final status = Map<String, dynamic>.from(statusResult.data!);
        _voiceEnrollmentNativeStatus = status;

        int? readInt(List<String> keys) {
          for (final key in keys) {
            final value = NativeBridgeService.toInt(status[key]);
            if (value != null) return value;
          }
          return null;
        }

        bool? readBool(List<String> keys) {
          for (final key in keys) {
            final value = status[key];
            if (value is bool) return value;
            if (value is num) return value != 0;
          }
          return null;
        }

        _enrollmentRecordingCount =
            readInt(const ['recordingCount', 'recordingsCount']) ?? 0;
        _minimumEnrollmentRecordings =
            readInt(const ['minimumRecordings']) ?? _minimumEnrollmentRecordings;
        _maximumEnrollmentRecordings =
            readInt(const ['maximumRecordings']) ?? _maximumEnrollmentRecordings;

        final inProgress = readBool(
          const ['isInProgress', 'isEnrolling', 'enrollmentInProgress'],
        );
        _isVoiceEnrollmentInProgress = inProgress ??
            (readBool(const ['readyForEnrollment']) == true &&
                readBool(const ['enrollmentCompleted']) != true);

        final saved = readBool(
          const ['speakerProfileSaved', 'hasSavedProfile', 'profileSaved'],
        );
        final enrolled = readBool(
          const ['speakerEnrolled', 'hasEnrolledProfile'],
        );
        if (saved == true || enrolled == true) {
          _hasEnrolledVoiceProfile = true;
        } else if (saved == false && enrolled == false) {
          _hasEnrolledVoiceProfile = false;
        }
        refreshed = true;
      }

      if (profileResult.isSuccess) {
        // Native storage existence is authoritative for persisted enrollment.
        _hasEnrolledVoiceProfile = profileResult.data == true;
        refreshed = true;
      }

      if (refreshed) notifyListeners();
      return refreshed;
    } catch (error) {
      debugPrint('Kutty enrollment status refresh failed: $error');
      return false;
    }
  }

  Future<bool> deleteSpeakerVoiceProfile() async {
    if (_isDisposed || !_nativeBridge.isSupportedPlatform) return false;
    final result = await _nativeBridge.deleteEnrolledVoiceProfile();
    if (_isDisposed || !result.isSuccess) return false;
    ++_enrollmentStatusRefreshGeneration;
    _hasEnrolledVoiceProfile = false;
    _isVoiceEnrollmentInProgress = false;
    _enrollmentRecordingCount = 0;
    _voiceEnrollmentNativeStatus = const {};
    notifyListeners();
    return true;
  }

  void _handleNativeBridgeEvent(NativeBridgeEvent event) {
    if (_isDisposed) return;
    switch (event.type) {
      case NativeEventType.wakeWordInitialized:
        _isWakeWordDetectorInitialized = true;
        _wakeWordNativeStatus = Map<String, dynamic>.from(event.data);
        notifyListeners();
        break;
      case NativeEventType.wakeWordListeningStarted:
        _applyNativeWakeWordStatus({
          ...event.data,
          'serviceRunning': true,
          'detectorReady': _readEventBool(
            event.data,
            const ['detectorReady'],
          ) ??
              true,
        });
        _updateState(_state.copyWith(
          statusMessage: 'Waiting for "$wakePhrase"...',
        ));
        break;
      case NativeEventType.wakeWordListeningStopped:
        _applyNativeWakeWordStatus({
          ...event.data,
          'recognitionListening': false,
          'detectorReady': false,
        });
        break;
      case NativeEventType.wakeWordDetected:
      // Informational event only; do not start command recognition here.
        break;
      case NativeEventType.assistantActivated:
        final wakeWordMatched = _readEventBool(
          event.data,
          const ['wakeWordMatched', 'wakePhraseMatched'],
        );
        if (wakeWordMatched == true) {
          _handleAssistantActivation(
            source: 'nativeEvent',
            payload: event.data,
          );
        } else {
          _handleAssistantActivationRejected(
            'Native activation did not confirm the configured wake phrase.',
            'WAKE_WORD_MATCH_FAILED',
          );
        }
        break;
      case NativeEventType.assistantActivationRejected:
      case NativeEventType.speakerRejected:
        _handleAssistantActivationRejected(
          event.data['message']?.toString() ??
              'Wake-word activation was rejected.',
          event.data['errorCode']?.toString() ??
              'SPEAKER_VERIFICATION_REJECTED',
        );
        break;
      case NativeEventType.wakeWordStatusChanged:
      case NativeEventType.listeningStateChanged:
        _applyNativeWakeWordStatus(event.data);
        break;
      case NativeEventType.foregroundServiceStarted:
        _updateState(_state.copyWith(
          isWakeWordServiceRunning: true,
          statusMessage: event.data['message']?.toString() ??
              'Voice foreground service started.',
        ));
        break;
      case NativeEventType.foregroundServiceStopped:
      // This stop is expected during verified wake activation: the native
      // service releases its microphone before Flutter starts TTS/command
      // recognition. Do not clear the activation lock here, or a duplicate
      // native/SpeechEngine event can start a second activation sequence.
        _updateState(_state.copyWith(
          isWakeWordServiceRunning: false,
          isWakeWordListening: false,
          statusMessage: event.data['message']?.toString() ??
              'Voice foreground service stopped.',
        ));
        break;
      case NativeEventType.wakeWordError:
        _setError(
          event.data['message']?.toString() ?? 'Wake-word detector error.',
          errorCode: event.data['errorCode']?.toString() ?? 'WAKE_WORD_ERROR',
        );
        break;
      case NativeEventType.speakerEnrollmentStarted:
      case NativeEventType.speakerEnrollmentProgress:
        _isVoiceEnrollmentInProgress = true;
        _voiceEnrollmentNativeStatus = Map<String, dynamic>.from(event.data);
        _enrollmentRecordingCount =
            NativeBridgeService.toInt(event.data['recordingCount']) ??
                _enrollmentRecordingCount;
        notifyListeners();
        break;
      case NativeEventType.speakerEnrollmentCompleted:
        _isVoiceEnrollmentInProgress = false;
        _hasEnrolledVoiceProfile = true;
        _voiceEnrollmentNativeStatus = Map<String, dynamic>.from(event.data);
        _enrollmentRecordingCount =
            NativeBridgeService.toInt(event.data['recordingCount']) ??
                _enrollmentRecordingCount;
        notifyListeners();
        break;
      case NativeEventType.speakerEnrollmentCancelled:
        _isVoiceEnrollmentInProgress = false;
        _enrollmentRecordingCount = 0;
        _voiceEnrollmentNativeStatus = Map<String, dynamic>.from(event.data);
        notifyListeners();
        break;
      case NativeEventType.speakerEnrollmentError:
        _isVoiceEnrollmentInProgress = false;
        _voiceEnrollmentNativeStatus = Map<String, dynamic>.from(event.data);
        _setError(
          event.data['message']?.toString() ?? 'Voice enrollment failed.',
          errorCode:
          event.data['errorCode']?.toString() ?? 'VOICE_ENROLLMENT_ERROR',
        );
        break;
      case NativeEventType.speakerVerificationPassed:
        _voiceEnrollmentNativeStatus = {
          ..._voiceEnrollmentNativeStatus,
          'lastVerificationPassed': true,
          ...event.data,
        };
        notifyListeners();
        break;
      case NativeEventType.speakerVerificationFailed:
        _voiceEnrollmentNativeStatus = {
          ..._voiceEnrollmentNativeStatus,
          'lastVerificationPassed': false,
          ...event.data,
        };
        notifyListeners();
        break;
      case NativeEventType.ttsStarted:
        _handleNativeTtsStarted(event);
        break;
      case NativeEventType.ttsCompleted:
        _completeNativeTtsWaiter(event, success: true);
        break;
      case NativeEventType.ttsError:
      case NativeEventType.ttsStopped:
        _completeNativeTtsWaiter(event, success: false);
        break;
      default:
        break;
    }
  }

  bool? _readEventBool(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value is String) {
        final normalized = value.trim().toLowerCase();
        if (normalized == 'true' || normalized == '1') return true;
        if (normalized == 'false' || normalized == '0') return false;
      }
    }
    return null;
  }

  void _applyNativeWakeWordStatus(Map<String, dynamic> data) {
    final nested = data['status'];
    final status = nested is Map
        ? <String, dynamic>{...data, ...Map<String, dynamic>.from(nested)}
        : data;

    final serviceRunning = _readEventBool(status, const [
      'serviceRunning',
      'isServiceRunning',
      'foregroundStarted',
      'foregroundServiceRunning',
    ]);
    final recognitionListening = _readEventBool(status, const [
      'recognitionListening',
      'continuousListening',
      'listening',
      'isListening',
    ]);
    final pcmConsumerReady = _readEventBool(status, const [
      'pcmConsumerRegistered',
      'wakeWordAudioConsumerRegistered',
      'audioConsumerRegistered',
    ]);
    final explicitReady = _readEventBool(status, const [
      'detectorReady',
    ]);

    final ready = explicitReady ??
        ((serviceRunning ?? _state.isWakeWordServiceRunning) &&
            (recognitionListening ?? false) &&
            pcmConsumerReady != false);

    final initialized = _readEventBool(status, const ['initialized', 'isInitialized']);
    if (initialized != null) {
      _isWakeWordDetectorInitialized = initialized;
    } else if (serviceRunning == true || ready) {
      _isWakeWordDetectorInitialized = true;
    }

    _wakeWordNativeStatus = {..._wakeWordNativeStatus, ...status};
    _updateState(_state.copyWith(
      isWakeWordServiceRunning:
      serviceRunning ?? _state.isWakeWordServiceRunning,
      isWakeWordListening: ready,
    ));
  }

  void _handleAssistantActivationRejected(String message, String code) {
    if (_isDisposed) return;
    _wakeActivationInProgress = false;
    _manualWakeActivationPending = false;
    _isAssistantActivated = false;
    _updateState(_state.copyWith(
      isSpeechRecognitionActive: false,
      status: _state.isWakeWordListening
          ? AssistantStatus.wakeWordListening
          : AssistantStatus.idle,
      activity: AssistantActivity.none,
      isBusy: _isProcessingCommand || _hasPendingUserAction,
      statusMessage: message,
      errorMessage: message,
      errorCode: code,
    ));
    // Native speaker rejection restarts background recognition asynchronously.
    // Refresh shortly through the existing event/status path rather than
    // leaving the UI stuck showing the pre-rejection stopped state.
    unawaited(Future<void>.delayed(const Duration(milliseconds: 250), () async {
      if (!_isDisposed) await refreshWakeWordStatus();
    }));
  }

  void _handleAssistantActivation({
    required String source,
    required Map<String, dynamic> payload,
  }) {
    if (_isDisposed) return;

    // Sherpa's exact configured wake-phrase match is the sole activation
    // requirement. Speaker verification / ECAPA is intentionally bypassed.
    final wakeWordMatched = _readEventBool(
      payload,
      const ['wakeWordMatched', 'wakePhraseMatched'],
    );
    if (wakeWordMatched != true) {
      _handleAssistantActivationRejected(
        'The configured wake phrase was not confirmed. Command recognition was not started.',
        'WAKE_WORD_MATCH_FAILED',
      );
      return;
    }

    // Ignore detections when the user has disabled either setting. Native
    // callbacks can arrive late while a service is stopping.
    final activationMode =
        payload['activationMode']?.toString().toLowerCase() ?? 'background';
    final isManualActivation =
        activationMode.startsWith('manual') || _manualWakeActivationPending;
    if (_settings?.wakeWordEnabled != true ||
        (!isManualActivation &&
            _settings?.backgroundListeningEnabled != true)) {
      return;
    }
    _manualWakeActivationPending = false;

    // The same native detection may arrive through both the native bridge and
    // SpeechEngine streams. Only the first event may start command recognition.
    if (_wakeActivationInProgress ||
        _isListeningRequestActive ||
        _isProcessingCommand) {
      return;
    }

    final now = DateTime.now();
    _lastAssistantActivationAt = now;
    _isAssistantActivated = true;
    _updateState(
      _state.copyWith(
        lastWakeWordDetectedAt: now,
        isWakeWordServiceRunning: false,
        isWakeWordListening: false,
        isSpeechRecognitionActive: false,
        status: AssistantStatus.idle,
        activity: AssistantActivity.none,
        statusMessage: 'Wake phrase detected. Preparing to listen...',
        clearErrorCode: true,
        clearErrorMessage: true,
      ),
    );
    _wakeActivationInProgress = true;
    unawaited(_runWakeWordActivation());
  }

  Future<void> _runWakeWordActivation() async {
    try {
      // Android speech recognition and the wake-word detector cannot safely
      // share the microphone. Wait for native recorder shutdown before TTS/STT.
      final stopped = await _speechEngine.stopWakeWordListening();
      if (_isDisposed) return;
      if (!stopped.isSuccess) {
        _wakeActivationInProgress = false;
        _isAssistantActivated = false;
        _setError(
          stopped.message,
          errorCode: stopped.errorCode ?? 'WAKE_WORD_MICROPHONE_RELEASE_FAILED',
        );
        return;
      }

      _updateState(_state.copyWith(
        isWakeWordListening: false,
        isWakeWordServiceRunning: false,
        statusMessage: '$assistantName is ready to listen.',
      ));

      // This is an assistant-owned utterance. Await its actual completion
      // before opening Android speech recognition.
      if (_settings?.voiceEnabled == true) {
        final acknowledged = await _speakResponse(
          'Yes, I\'m listening. How can I help you?',
        );
        if (_isDisposed) return;
        if (!acknowledged) {
          _wakeActivationInProgress = false;
          _isAssistantActivated = false;
          _setError(
            'Kutty could not finish the acknowledgement, so speech recognition was not started.',
            errorCode: 'WAKE_WORD_ACKNOWLEDGEMENT_FAILED',
          );
          // The wake-word recorder was already stopped for TTS. Recover it
          // even when TTS fails, otherwise one failed acknowledgement disables
          // all subsequent hands-free activation until the user intervenes.
          await _resumeWakeWordAfterVoiceTurn();
          return;
        }
      }
      if (_isDisposed) return;

      final started = await startListening(
        inputSource: CommandInputSource.wakeWord,
      );
      if (_isDisposed) return;
      if (!started) {
        _wakeActivationInProgress = false;
        _isAssistantActivated = false;
        // Speech recognition failed to acquire the microphone. Return to
        // background wake-word mode instead of remaining idle indefinitely.
        await _resumeWakeWordAfterVoiceTurn();
      }
    } catch (error, stackTrace) {
      debugPrint('Kutty wake activation failed: $error\n$stackTrace');
      if (!_isDisposed) {
        _wakeActivationInProgress = false;
        _isAssistantActivated = false;
        _setError(
          'Unable to activate voice listening. Please try again.',
          errorCode: 'WAKE_WORD_ACTIVATION_FAILED',
        );
        await _resumeWakeWordAfterVoiceTurn();
      }
    }
  }

  // ==========================================================================
  // WAKE WORD SERVICE CONTROLS
  // ==========================================================================

  /// Starts a one-shot manual wake-word session from the Speak to Kutty button.
  /// No TTS or command recognition starts until Sherpa detects the exact phrase.
  Future<bool> startManualWakeWordSession() async {
    if (_isDisposed || !_isInitialized || !_nativeBridge.isSupportedPlatform) {
      return false;
    }
    if (_isWakeServiceCommandInProgress || _manualWakeActivationPending ||
        _wakeActivationInProgress || _isListeningRequestActive) {
      return false;
    }

    final permissionGranted = await checkMicrophonePermission();
    if (_isDisposed) return false;
    if (!permissionGranted) {
      _setError(
        'Microphone permission is required to listen for the wake phrase.',
        errorCode: 'MICROPHONE_PERMISSION_REQUIRED',
      );
      return false;
    }
    if (_settings?.wakeWordEnabled != true) {
      _setError(
        'Enable the custom wake word in Settings before using Speak to Kutty.',
        errorCode: 'WAKE_WORD_DISABLED',
      );
      return false;
    }

    _isWakeServiceCommandInProgress = true;
    _manualWakeActivationPending = true;
    try {
      final result = await _speechEngine.startManualWakeWordListening();
      if (_isDisposed) return false;
      if (!result.isSuccess) {
        _manualWakeActivationPending = false;
        _setError(
          result.message,
          errorCode: result.errorCode ?? 'MANUAL_WAKE_WORD_START_FAILED',
        );
        return false;
      }
      _updateState(_state.copyWith(
        status: AssistantStatus.wakeWordListening,
        activity: AssistantActivity.none,
        isBusy: false,
        isSpeechRecognitionActive: false,
        isWakeWordServiceRunning: true,
        isWakeWordListening: true,
        statusMessage: 'Listening for "$wakePhrase"...',
        clearErrorCode: true,
        clearErrorMessage: true,
      ));
      return true;
    } catch (error, stackTrace) {
      debugPrint('Manual wake-word start failed: $error\\n$stackTrace');
      _manualWakeActivationPending = false;
      _setError(
        'Unable to start the manual wake-word listener.',
        errorCode: 'MANUAL_WAKE_WORD_START_FAILED',
      );
      return false;
    } finally {
      _isWakeServiceCommandInProgress = false;
    }
  }

  Future<bool> startWakeWordService() async {
    if (_isDisposed || !_isInitialized || !_nativeBridge.isSupportedPlatform) {
      return false;
    }
    if (_isWakeServiceCommandInProgress) return false;
    _isWakeServiceCommandInProgress = true;
    try {
      return await _startWakeWordServiceInternal();
    } finally {
      _isWakeServiceCommandInProgress = false;
    }
  }

  Future<bool> _startWakeWordServiceInternal() async {
    // Settings may have changed after this provider was initialized.
    // Reload the persisted values before deciding whether listening is allowed.
    final settingsRefreshed = await refreshSettings();
    if (_isDisposed) return false;
    if (!settingsRefreshed) {
      _setError(
        'Unable to load saved wake-word settings. Refresh settings and try again.',
        errorCode: 'WAKE_WORD_SETTINGS_REFRESH_FAILED',
      );
      return false;
    }

    if (_settings?.wakeWordEnabled != true ||
        _settings?.backgroundListeningEnabled != true) {
      _setError(
        'Enable wake-word and background listening in settings first.',
        errorCode: 'WAKE_WORD_DISABLED',
      );
      return false;
    }

    final permissionGranted = await checkMicrophonePermission();
    if (_isDisposed) return false;
    if (!permissionGranted) {
      _setError(
        'Microphone permission is required for background wake-word listening.',
        errorCode: 'MICROPHONE_PERMISSION_REQUIRED',
      );
      return false;
    }

    // The detector may already be initialized natively after a provider
    // recreation. Refresh native status before attempting initialization.
    await refreshWakeWordStatus();
    if (_isDisposed) return false;
    if (!_isWakeWordDetectorInitialized) {
      final initialized = await initializeWakeWordDetector();
      if (_isDisposed || !initialized) return false;
    }

    final result = await _speechEngine.startWakeWordListening();
    if (_isDisposed) return false;
    if (!result.isSuccess) {
      _setError(
        result.message,
        errorCode: result.errorCode ?? 'WAKE_WORD_START_FAILED',
      );
      return false;
    }
    // The native start call completes after the foreground service and
    // continuous text-recognition listener are ready. Verify the reported
    // native state; a missing status response is not success.
    final nativeState = await _speechEngine.getNativeListeningState();
    if (_isDisposed) return false;
    final confirmed = nativeState != null &&
        nativeState.isServiceRunning &&
        nativeState.isListening &&
        nativeState.isWakeWordEnabled;
    if (!confirmed) {
      await _speechEngine.stopWakeWordListening();
      if (_isDisposed) return false;
      _updateState(_state.copyWith(
        isWakeWordServiceRunning: false,
        isWakeWordListening: false,
        status: AssistantStatus.error,
        statusMessage: 'Wake-word service startup was not confirmed.',
      ));
      _setError(
        nativeState?.message ??
            'Android did not confirm that the wake-word service and microphone are ready.',
        errorCode: 'WAKE_WORD_SERVICE_NOT_CONFIRMED',
      );
      return false;
    }
    _updateState(
      _state.copyWith(
        isWakeWordServiceRunning: true,
        isWakeWordListening: true,
        status: AssistantStatus.wakeWordListening,
        statusMessage: 'Waiting for "$wakePhrase"...',
      ),
    );
    return true;
  }

  Future<bool> stopWakeWordService() async {
    if (_isDisposed || !_nativeBridge.isSupportedPlatform) return false;
    if (_isWakeServiceCommandInProgress) return false;
    _isWakeServiceCommandInProgress = true;
    _wakeActivationInProgress = false;
    _isAssistantActivated = false;
    _manualWakeActivationPending = false;
    try {
      return await _stopWakeWordServiceInternal();
    } finally {
      _isWakeServiceCommandInProgress = false;
    }
  }

  Future<bool> _stopWakeWordServiceInternal() async {
    final result = await _speechEngine.stopWakeWordListening();
    if (_isDisposed) return false;
    if (!result.isSuccess) {
      _setError(
        result.message,
        errorCode: result.errorCode ?? 'WAKE_WORD_STOP_FAILED',
      );
      return false;
    }
    _updateState(
      _state.copyWith(
        isWakeWordServiceRunning: false,
        isWakeWordListening: false,
        status: AssistantStatus.idle,
        statusMessage: '$assistantName is ready.',
      ),
    );
    return true;
  }

  Future<bool> pauseWakeWordListening() async {
    if (_isDisposed || !_nativeBridge.isSupportedPlatform) return false;
    final result = await _speechEngine.pauseWakeWordListening();
    if (_isDisposed || !result.isSuccess) return false;
    _updateState(
      _state.copyWith(
        isWakeWordListening: false,
        status: AssistantStatus.paused,
        statusMessage: 'Wake-word listening paused.',
      ),
    );
    return true;
  }

  Future<bool> resumeWakeWordListening() async {
    if (_isDisposed || !_nativeBridge.isSupportedPlatform) return false;
    final result = await _speechEngine.resumeWakeWordListening();
    if (_isDisposed || !result.isSuccess) {
      if (!_isDisposed) {
        _setError(
          result.message,
          errorCode: result.errorCode ?? 'WAKE_WORD_RESUME_FAILED',
        );
      }
      return false;
    }
    _updateState(
      _state.copyWith(
        isWakeWordServiceRunning: true,
        isWakeWordListening: true,
        status: AssistantStatus.wakeWordListening,
        statusMessage: 'Waiting for "$wakePhrase"...',
      ),
    );
    return true;
  }

  /// Reconcile the persisted preferences with the native foreground service.
  ///
  /// Call this after the settings screen successfully saves wakeWordEnabled or
  /// backgroundListeningEnabled. refreshSettings() alone intentionally does
  /// not start/stop the microphone service.
  Future<bool> synchronizeWakeWordService() {
    if (_isDisposed) return Future.value(false);
    final existing = _wakeServiceSyncFuture;
    if (existing != null) return existing;

    final operation = _synchronizeWakeWordServiceInternal();
    _wakeServiceSyncFuture = operation;
    return operation.whenComplete(() {
      if (identical(_wakeServiceSyncFuture, operation)) {
        _wakeServiceSyncFuture = null;
      }
    });
  }

  Future<bool> _synchronizeWakeWordServiceInternal() async {
    final refreshed = await refreshSettings();
    if (_isDisposed || !refreshed) return false;
    await refreshWakeWordStatus();
    if (_isDisposed) return false;

    final shouldListen = _settings?.wakeWordEnabled == true &&
        _settings?.backgroundListeningEnabled == true;

    if (!shouldListen) {
      if (_state.isWakeWordServiceRunning || _state.isWakeWordListening) {
        return stopWakeWordService();
      }
      return true;
    }

    if (!_nativeBridge.isSupportedPlatform) return false;
    if (_state.isWakeWordServiceRunning && _state.isWakeWordListening) {
      return true;
    }
    return startWakeWordService();
  }

  /// Keep the Android foreground service alive while the app is backgrounded.
  /// Android owns the service lifecycle; Flutter must not stop it merely
  /// because the Activity becomes paused or inactive.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isDisposed || !_isInitialized || !_nativeBridge.isSupportedPlatform) {
      return;
    }

    if (state == AppLifecycleState.resumed) {
      unawaited(_handleAppResumed());
    }
    // inactive/paused/hidden: deliberately do not stop the foreground
    // listening service. It is expected to continue under its notification.
  }

  Future<void> _handleAppResumed() async {
    if (_isDisposed) return;
    await refreshSettings();
    if (_isDisposed) return;
    await refreshWakeWordStatus();
    if (_isDisposed) return;

    final shouldListen = _settings?.wakeWordEnabled == true &&
        _settings?.backgroundListeningEnabled == true;
    if (!shouldListen) return;

    // Recover only while the app is foregrounded. Android may reject attempts
    // to start a foreground service from the background.
    if (!_state.isWakeWordServiceRunning || !_state.isWakeWordListening) {
      await synchronizeWakeWordService();
    }
  }

  // ==========================================================================
  // TEXT TO SPEECH
  // ==========================================================================

  Future<bool> speakResponse(String text) => _speakResponse(text);

  Future<bool> _speakResponse(String text) async {
    final speech = _speechOutput;
    final value = text.trim();
    if (_isDisposed || value.isEmpty || _settings?.voiceEnabled != true) {
      return false;
    }

    final generation = ++_speechGeneration;
    _updateState(
      _state.copyWith(
        status: AssistantStatus.speaking,
        activity: AssistantActivity.textToSpeech,
        isSpeaking: true,
        isBusy: true,
        currentResponse: value,
        statusMessage: '$assistantName is speaking...',
      ),
    );

    Completer<bool>? nativeCompletion;
    try {
      bool success;
      if (speech != null) {
        // Injected speech output resolves only after playback completes.
        success = await speech.speak(value);
      } else {
        nativeCompletion = Completer<bool>();
        _nativeTtsCompletion = nativeCompletion;
        _nativeTtsExpectedUtteranceId = null;

        final request = await _nativeBridge.speak(
          value,
          language: responseLanguage,
        );

        if (!request.isSuccess) {
          success = false;
        } else {
          final utteranceId = request.data?['utteranceId']?.toString().trim();
          if (utteranceId == null || utteranceId.isEmpty) {
            debugPrint('Kutty TTS response did not contain an utteranceId.');
            success = false;
          } else {
            _nativeTtsExpectedUtteranceId = utteranceId;
            final earlyResult = _earlyNativeTtsResults.remove(utteranceId);
            if (earlyResult != null) {
              if (!nativeCompletion.isCompleted) {
                nativeCompletion.complete(earlyResult);
              }
            }
            // A MethodChannel response only confirms that Android accepted
            // the request. Wait for the matching utterance terminal event.
            success = await nativeCompletion.future.timeout(
              const Duration(seconds: 45),
              onTimeout: () {
                debugPrint('Kutty TTS timed out for utterance $utteranceId.');
                return false;
              },
            );
          }
        }
      }

      if (_isDisposed || generation != _speechGeneration) return false;
      _updateState(
        _state.copyWith(
          status: _hasPendingUserAction ? _pendingStatus : AssistantStatus.idle,
          activity: _hasPendingUserAction
              ? _pendingActivity
              : AssistantActivity.none,
          isSpeaking: false,
          isBusy: _hasPendingUserAction || _isProcessingCommand,
          statusMessage: success ? 'Response spoken.' : 'Response displayed.',
        ),
      );
      return success;
    } catch (error, stackTrace) {
      if (!_isDisposed && generation == _speechGeneration) {
        _updateState(
          _state.copyWith(
            isSpeaking: false,
            isBusy: _hasPendingUserAction || _isProcessingCommand,
            status: _hasPendingUserAction
                ? _pendingStatus
                : AssistantStatus.idle,
            activity: _hasPendingUserAction
                ? _pendingActivity
                : AssistantActivity.none,
          ),
        );
      }
      debugPrint('Kutty TTS failed: $error\n$stackTrace');
      return false;
    } finally {
      if (nativeCompletion != null && !nativeCompletion.isCompleted) {
        nativeCompletion.complete(false);
      }
      if (nativeCompletion != null &&
          identical(_nativeTtsCompletion, nativeCompletion)) {
        _nativeTtsCompletion = null;
        _nativeTtsExpectedUtteranceId = null;
      }
    }
  }

  void _handleNativeTtsStarted(NativeBridgeEvent event) {
    final utteranceId = event.data['utteranceId']?.toString().trim();
    if (utteranceId == null || utteranceId.isEmpty) return;
    final expectedId = _nativeTtsExpectedUtteranceId;
    if (expectedId == null || utteranceId != expectedId) return;
    if (event.data['requestMatched'] == false) return;

    if (!_isDisposed && _state.isSpeaking) {
      _updateState(_state.copyWith(
        statusMessage: '$assistantName is speaking...',
      ));
    }
  }

  void _completeNativeTtsWaiter(
      NativeBridgeEvent event, {
        required bool success,
      }) {
    final utteranceId = event.data['utteranceId']?.toString().trim();
    if (utteranceId == null || utteranceId.isEmpty) {
      debugPrint('Ignoring native TTS event without utteranceId.');
      return;
    }
    if (event.data['requestMatched'] == false) {
      debugPrint('Ignoring unmatched native TTS terminal event: $utteranceId');
      return;
    }

    final expectedId = _nativeTtsExpectedUtteranceId;
    if (expectedId == null) {
      // NativeBridgeService can emit a terminal event just before its speak()
      // future returns. Hold it briefly until the matching ID is registered.
      if (_nativeTtsCompletion != null && !_nativeTtsCompletion!.isCompleted) {
        if (_earlyNativeTtsResults.length >= 16) {
          _earlyNativeTtsResults.remove(_earlyNativeTtsResults.keys.first);
        }
        _earlyNativeTtsResults.putIfAbsent(utteranceId, () => success);
      }
      return;
    }

    if (utteranceId != expectedId) return;
    final completer = _nativeTtsCompletion;
    if (completer != null && !completer.isCompleted) {
      completer.complete(success);
    }
  }

  Future<void> _recoverWakeWordAfterSpeechFailure() async {
    if (_isDisposed) return;
    try {
      // An error callback can arrive before Android has fully released the
      // SpeechRecognizer microphone. Explicitly stop it before restarting the
      // foreground wake-word recorder.
      await _speechEngine.stopListening();
    } catch (error) {
      debugPrint('Kutty could not stop the failed speech session: $error');
    }
    if (_isDisposed) return;
    _isListeningRequestActive = false;
    _wakeActivationInProgress = false;
    _isAssistantActivated = false;
    await _resumeWakeWordAfterVoiceTurn();
  }

  Future<void> _resumeWakeWordAfterVoiceTurn() async {
    if (_isDisposed ||
        _hasPendingUserAction ||
        _isProcessingCommand ||
        _isHandlingTranscript ||
        _isListeningRequestActive ||
        _wakeActivationInProgress ||
        _currentCommand?.isReady == true ||
        _state.isSpeaking ||
        _settings?.wakeWordEnabled != true ||
        _settings?.backgroundListeningEnabled != true) {
      return;
    }

    // Refresh settings immediately before restarting the foreground service;
    // the user may have disabled wake-word/background listening during a turn.
    await refreshSettings();
    if (_isDisposed ||
        _settings?.wakeWordEnabled != true ||
        _settings?.backgroundListeningEnabled != true ||
        _hasPendingUserAction ||
        _isProcessingCommand ||
        _isHandlingTranscript ||
        _state.isSpeaking) {
      return;
    }
    await startWakeWordService();
  }

  void _scheduleWakeWordResumeForCommand(VoiceCommand? command) {
    if (_isDisposed) return;

    // Any completed voice turn may have temporarily released the wake-word
    // microphone (including a manually started voice command). Restore
    // background detection according to the persisted settings, not according
    // to the command's input source. Text-only turns leave the service alone;
    // synchronizeWakeWordService() is idempotent when it is already running.
    if (_settings?.wakeWordEnabled == true &&
        _settings?.backgroundListeningEnabled == true) {
      unawaited(_resumeWakeWordAfterVoiceTurn());
    }
  }

  Future<void> stopSpeaking() async {
    if (_isDisposed) return;
    ++_speechGeneration;
    final pendingTts = _nativeTtsCompletion;
    if (pendingTts != null && !pendingTts.isCompleted) {
      pendingTts.complete(false);
    }
    try {
      if (_speechOutput != null) {
        await _speechOutput.stop();
      } else if (_nativeBridge.isSupportedPlatform) {
        await _nativeBridge.stopSpeaking();
      }
    } catch (error) {
      debugPrint('Kutty speech stop failed: $error');
    }
    if (_isDisposed) return;
    _updateState(
      _state.copyWith(
        isSpeaking: false,
        isBusy: _isProcessingCommand || _hasPendingUserAction,
        status: _hasPendingUserAction
            ? _pendingStatus
            : (_isProcessingCommand
            ? AssistantStatus.processing
            : AssistantStatus.idle),
        activity: _hasPendingUserAction
            ? _pendingActivity
            : AssistantActivity.none,
      ),
    );
  }

  // ==========================================================================
  // CONVERSATION HELPERS
  // ==========================================================================

  Future<void> _addMessage({
    required AssistantMessageRole role,
    required String content,
    required AssistantMessageSource source,
    required AssistantMessageType type,
    AssistantMessageStatus status = AssistantMessageStatus.completed,
    bool isVoiceInput = false,
    double? confidence,
  }) async {
    if (_isDisposed || !_conversationProvider.hasCurrentConversation) return;
    final message = AssistantMessage(
      id: _generateId(),
      role: role,
      content: content,
      createdAt: DateTime.now(),
      source: source,
      type: type,
      status: status,
      userId: _userId,
      conversationId: _conversationProvider.currentConversationId,
      isVoiceInput: isVoiceInput,
      confidence: confidence,
    );
    final result = await _conversationProvider.addMessage(message);
    if (!_isDisposed && result.isFailure) {
      debugPrint('Kutty message was not persisted: ${result.message}');
    }
  }

  Future<void> _addAssistantResponse(
      String content, {
        AssistantMessageType type = AssistantMessageType.text,
        AssistantMessageStatus status = AssistantMessageStatus.completed,
        Map<String, dynamic> resultData = const {},
      }) async {
    await _addMessage(
      role: AssistantMessageRole.assistant,
      content: content,
      source: AssistantMessageSource.system,
      type: type,
      status: status,
    );
  }

  // ==========================================================================
  // STATE / UTILITY HELPERS
  // ==========================================================================

  bool get _hasPendingUserAction =>
      _state.isWaitingForConfirmation ||
          _state.isWaitingForPermission ||
          _state.isWaitingForAppApproval ||
          _state.isWaitingForUserInput;

  AssistantStatus get _pendingStatus {
    if (_state.isWaitingForConfirmation) {
      return AssistantStatus.waitingForConfirmation;
    }
    if (_state.isWaitingForPermission) {
      return AssistantStatus.waitingForPermission;
    }
    if (_state.isWaitingForAppApproval) {
      return AssistantStatus.waitingForAppApproval;
    }
    return AssistantStatus.waitingForInput;
  }

  AssistantActivity get _pendingActivity {
    if (_state.isWaitingForConfirmation) return AssistantActivity.confirmation;
    if (_state.isWaitingForPermission)
      return AssistantActivity.permissionChecking;
    if (_state.isWaitingForAppApproval) return AssistantActivity.appApproval;
    return AssistantActivity.commandValidation;
  }

  AssistantInputMode _inputModeFor(CommandInputSource source) {
    switch (source) {
      case CommandInputSource.voice:
        return AssistantInputMode.voice;
      case CommandInputSource.wakeWord:
        return AssistantInputMode.wakeWord;
      case CommandInputSource.text:
        return AssistantInputMode.text;
      case CommandInputSource.quickAction:
        return AssistantInputMode.quickAction;
      case CommandInputSource.routine:
        return AssistantInputMode.routine;
      case CommandInputSource.system:
        return AssistantInputMode.none;
    }
  }

  AssistantMessageSource _messageSourceFor(CommandInputSource source) {
    switch (source) {
      case CommandInputSource.voice:
        return AssistantMessageSource.voice;
      case CommandInputSource.wakeWord:
        return AssistantMessageSource.wakeWord;
      case CommandInputSource.text:
        return AssistantMessageSource.text;
      case CommandInputSource.quickAction:
        return AssistantMessageSource.quickAction;
      case CommandInputSource.routine:
        return AssistantMessageSource.routine;
      case CommandInputSource.system:
        return AssistantMessageSource.system;
    }
  }

  bool _isCurrent(int generation) =>
      !_isDisposed && generation == _operationGeneration;

  void _setError(String message, {String? errorCode}) {
    if (_isDisposed) return;
    _updateState(
      _state.copyWith(
        status: AssistantStatus.error,
        activity: AssistantActivity.none,
        isBusy: _isProcessingCommand,
        isSpeaking: false,
        errorMessage: message,
        errorCode: errorCode ?? 'ASSISTANT_ERROR',
        statusMessage: message,
      ),
    );
  }

  void _updateState(AssistantState newState) {
    if (_isDisposed) return;
    _state = newState;
    notifyListeners();
  }

  Future<void> clearCurrentCommand() async {
    if (_isDisposed) return;
    if (_isProcessingCommand) return;
    _currentCommand = null;
    _lastCommandResult = CommandResult.initial();
    _updateState(
      _state.copyWith(
        status: AssistantStatus.idle,
        activity: AssistantActivity.none,
        isBusy: false,
        isCommandExecuting: false,
        isWaitingForConfirmation: false,
        isWaitingForPermission: false,
        isWaitingForAppApproval: false,
        isWaitingForUserInput: false,
        clearCurrentActionId: true,
        clearPendingConfirmationId: true,
        clearPendingPermissionId: true,
        clearPendingPackageName: true,
        currentResponse: '',
        statusMessage: '$assistantName is ready.',
      ),
    );
  }

  // ==========================================================================
  // DISPOSAL
  // ==========================================================================

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    if (_lifecycleObserverRegistered) {
      WidgetsBinding.instance.removeObserver(this);
      _lifecycleObserverRegistered = false;
    }
    ++_operationGeneration;
    ++_speechGeneration;
    ++_wakeStatusRefreshGeneration;
    ++_enrollmentStatusRefreshGeneration;
    _isListeningRequestActive = false;
    final pendingTts = _nativeTtsCompletion;
    if (pendingTts != null && !pendingTts.isCompleted) {
      pendingTts.complete(false);
    }
    _nativeTtsCompletion = null;
    _nativeTtsExpectedUtteranceId = null;
    _earlyNativeTtsResults.clear();

    final speechSubscription = _speechEventSubscription;
    _speechEventSubscription = null;
    if (speechSubscription != null) {
      unawaited(speechSubscription.cancel());
    }
    final nativeSubscription = _nativeEventSubscription;
    _nativeEventSubscription = null;
    if (nativeSubscription != null) {
      unawaited(nativeSubscription.cancel());
    }

    // Release native microphone / wake-word resources before disposing the
    // engine. ChangeNotifier.dispose must remain synchronous.
    unawaited(_speechEngine.dispose());

    if (_speechOutput != null) {
      unawaited(_speechOutput.stop());
      unawaited(_speechOutput.dispose());
    } else if (_nativeBridge.isSupportedPlatform) {
      unawaited(_nativeBridge.stopSpeaking());
    }

    super.dispose();
  }
}

extension on String? {
  bool get isNullOrEmpty => this == null || this!.trim().isEmpty;
}
