import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../../services/native_bridge_service.dart';

/// ============================================================================
/// SPEECH ENGINE – KUTTY
/// ============================================================================
///
/// Responsibilities:
/// - Manage one-time speech recognition sessions.
/// - Manage microphone permission checks.
/// - Receive speech recognition events from Android.
/// - Support the user's configured recognition language.
/// - Respect offline-mode preferences.
/// - Start and stop the Android background wake-word foreground service.
/// - Start direct command recognition for manual Speak-button requests.
/// - Expose speech events to VoiceAssistantProvider.
///
/// Architecture:
///
/// Flutter UI
///    ↓
/// SpeechEngine
///    ↓
/// SettingsRepository
///    ↓
/// NativeBridgeService
///    ↓
/// Android SpeechRecognizer / Foreground Service
///
/// IMPORTANT:
/// - This engine does not interpret commands.
/// - This engine does not execute commands.
/// - This engine does not train custom wake-word models.
/// - Android must implement the corresponding native channel methods.
/// ============================================================================

class SpeechEngine {
  SpeechEngine({
    required this.nativeBridge,
    required this.settingsRepository,
  });

  final NativeBridgeService nativeBridge;
  final SettingsRepository settingsRepository;

  StreamSubscription<NativeBridgeEvent>? _nativeEventSubscription;

  final StreamController<SpeechEngineEvent> _eventController =
  StreamController<SpeechEngineEvent>.broadcast();

  SpeechEngineStatus _status = SpeechEngineStatus.idle;

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isRecognizing = false;
  bool _isStartingRecognition = false;
  bool _isRecognitionAwaitingReady = false;
  int _recognitionGeneration = 0;
  bool _isWakeWordServiceRunning = false;
  bool _isWakeWordListening = false;
  bool _isListeningToNativeEvents = false;
  bool _isStartingWakeWord = false;
  bool _isStoppingWakeWord = false;
  int _wakeWordStatusGeneration = 0;
  int _wakeWordOperationGeneration = 0;

  String? _lastRecognizedText;
  String? _lastError;
  String? _activeLanguageCode;

  SpeechEngineStatus get status => _status;

  bool get isInitialized => _isInitialized;

  bool get isDisposed => _isDisposed;

  bool get isRecognizing => _isRecognizing;

  bool get isStartingRecognition => _isStartingRecognition;

  bool get isWakeWordServiceRunning =>
      _isWakeWordServiceRunning;

  bool get isWakeWordListening => _isWakeWordListening;

  bool get isListeningToNativeEvents =>
      _isListeningToNativeEvents;

  String? get lastRecognizedText => _lastRecognizedText;

  String? get lastError => _lastError;

  String? get activeLanguageCode => _activeLanguageCode;

  Stream<SpeechEngineEvent> get events =>
      _eventController.stream;

// ==========================================================================
// INITIALIZATION
// ==========================================================================

  /// Initializes the native event stream.
  ///
  /// This does not automatically turn on the microphone.
  Future<SpeechEngineResult> initialize() async {
    if (_isDisposed) {
      return _failure(
        SpeechEngineStatus.disposed,
        'Speech engine is no longer available.',
      );
    }

    if (_isInitialized) {
      return SpeechEngineResult.success(
        message: 'Speech engine is already initialized.',
      );
    }

    if (!nativeBridge.isSupportedPlatform) {
      _setStatus(SpeechEngineStatus.unsupportedPlatform);

      return _failure(
        SpeechEngineStatus.unsupportedPlatform,
        'Speech recognition is currently supported only on Android.',
      );
    }

    try {
      // Attach to the broadcast stream before starting the platform
      // EventChannel so the first native callback cannot be missed.
      _nativeEventSubscription ??= nativeBridge.events.listen(
        _handleNativeEvent,
        onError: (Object error) {
          _lastError = error.toString();
          _isRecognizing = false;
          _setStatus(SpeechEngineStatus.error);
          _emit(
            SpeechEngineEvent.error(
              message: 'The native speech event stream failed.',
              errorCode: 'NATIVE_EVENT_STREAM_ERROR',
            ),
          );
        },
        onDone: () {
          _isListeningToNativeEvents = false;
          _isRecognizing = false;
        },
      );

      final eventResult = await nativeBridge.startListeningToEvents();
      if (!eventResult.isSuccess) {
        await _nativeEventSubscription?.cancel();
        _nativeEventSubscription = null;
        _setStatus(SpeechEngineStatus.error);
        return _failure(
          eventResult.status == NativeBridgeStatus.notImplemented
              ? SpeechEngineStatus.nativeImplementationMissing
              : SpeechEngineStatus.error,
          eventResult.message ??
              'Unable to initialize native speech events.',
          errorCode: eventResult.errorCode,
        );
      }

      _isListeningToNativeEvents = true;
      _isInitialized = true;

      _setStatus(SpeechEngineStatus.idle);

      return SpeechEngineResult.success(
        message: 'Speech engine initialized.',
      );
    } catch (error) {
      _setStatus(SpeechEngineStatus.error);

      return _failure(
        SpeechEngineStatus.error,
        'Unable to initialize the speech engine.',
        errorCode: 'SPEECH_INITIALIZATION_FAILED',
      );
    }
  }

// ==========================================================================
// SETTINGS
// ==========================================================================

  /// Reads the currently authenticated user's speech settings.
  Future<SpeechEngineConfiguration?> getConfiguration() async {
    _ensureNotDisposed();

    final settings = await settingsRepository.getSettings();

    if (settings == null) {
      return null;
    }

    return SpeechEngineConfiguration(
      assistantName: settings.assistantName,
      wakePhrase: settings.wakePhrase,
      recognitionLanguage:
      settings.speechRecognitionLanguage,
      textToSpeechLanguage:
      settings.textToSpeechLanguage,
      preferOfflineMode: settings.preferOfflineMode,
      allowInternetFeatures:
      settings.allowInternetFeatures,
      wakeWordEnabled: settings.wakeWordEnabled,
      backgroundListeningEnabled:
      settings.backgroundListeningEnabled,
      autoResumeListening: settings.autoResumeListening,
      activationFeedbackEnabled:
      settings.activationFeedbackEnabled,
      voiceEnabled: settings.voiceEnabled,
      interruptibleSpeechEnabled:
      settings.interruptibleSpeechEnabled,
    );
  }

// ==========================================================================
// MICROPHONE PERMISSION
// ==========================================================================

  /// Checks whether Android microphone permission is granted.
  ///
  /// This method does not show a permission dialog.
  Future<SpeechEngineResult> checkMicrophonePermission() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (!nativeBridge.isSupportedPlatform) {
      return _failure(
        SpeechEngineStatus.unsupportedPlatform,
        'Microphone permission checking is unavailable on this platform.',
      );
    }

    try {
      // Use the dedicated method that is actually implemented by the
      // current Kotlin VoiceChannel. The generic permission API is not
      // implemented in this project yet.
      final result = await nativeBridge.checkMicrophonePermission();

      if (!result.isSuccess || result.data == null) {
        return _failure(
          result.status == NativeBridgeStatus.notImplemented
              ? SpeechEngineStatus.nativeImplementationMissing
              : SpeechEngineStatus.permissionCheckFailed,
          result.message ?? 'Unable to check microphone permission.',
          errorCode: result.errorCode,
        );
      }

      if (result.data != true) {
        return _failure(
          SpeechEngineStatus.microphonePermissionRequired,
          'Please allow microphone permission to use voice commands.',
        );
      }

      return SpeechEngineResult.success(
        message: 'Microphone permission is granted.',
      );
    } catch (_) {
      return _failure(
        SpeechEngineStatus.permissionCheckFailed,
        'Unable to check microphone permission.',
      );
    }
  }

  /// The current Kotlin VoiceChannel can check microphone permission but
  /// does not expose a runtime permission-request method. Keep this method
  /// explicit so the UI can show guidance instead of reporting false success.
  Future<SpeechEngineResult> requestMicrophonePermission() async {
    if (_isDisposed) return _disposedResult();

    if (!nativeBridge.isSupportedPlatform) {
      return _failure(
        SpeechEngineStatus.unsupportedPlatform,
        'Microphone permission is unavailable on this platform.',
      );
    }

    return _failure(
      SpeechEngineStatus.nativeImplementationMissing,
      'The current Android bridge can check microphone permission, but it '
          'does not yet provide a permission-request method. Grant microphone '
          'permission in Android app settings, then try again.',
      errorCode: 'MICROPHONE_PERMISSION_REQUEST_NOT_IMPLEMENTED',
    );
  }

// ==========================================================================
// ONE-TIME SPEECH RECOGNITION
// ==========================================================================

  /// Starts a single speech recognition session.
  ///
  /// By default, Kutty respects the user's offline preference.
  ///
  /// If preferOfflineMode is true OR internet features are disabled,
  /// Android must use an offline recognition service.
  ///
  /// If no offline recognition service is available, Android must return
  /// a clear failure instead of silently using an online service.
  Future<SpeechEngineResult> startListening({
    String? languageCode,
    bool? requireOffline,
  }) async {
    if (_isDisposed) return _disposedResult();

    if (_isRecognizing) {
      return SpeechEngineResult.success(
        message: 'Speech recognition is already active.',
      );
    }
    if (_isRecognitionAwaitingReady) {
      return _failure(
        SpeechEngineStatus.busy,
        'Android has accepted the speech request and is preparing the microphone.',
        errorCode: 'SPEECH_READY_PENDING',
      );
    }
    if (_isStartingRecognition) {
      return _failure(
        SpeechEngineStatus.busy,
        'Speech recognition is already starting. Please wait.',
        errorCode: 'SPEECH_START_ALREADY_PENDING',
      );
    }

    // Mark the transition before the first await. This prevents two rapid
    // taps/events from starting two Android SpeechRecognizer sessions.
    _isStartingRecognition = true;
    final generation = ++_recognitionGeneration;

    bool requestIsCurrent() =>
        !_isDisposed && generation == _recognitionGeneration;

    try {
      if (!_isInitialized) {
        final initialization = await initialize();
        if (!requestIsCurrent()) return _cancelledStartResult();
        if (!initialization.isSuccess) return initialization;
      }

      _setStatus(SpeechEngineStatus.checkingPermission);
      final permissionResult = await checkMicrophonePermission();
      if (!requestIsCurrent()) return _cancelledStartResult();
      if (!permissionResult.isSuccess) {
        _setStatus(SpeechEngineStatus.microphonePermissionRequired);
        return permissionResult;
      }

      final configuration = await getConfiguration();
      if (!requestIsCurrent()) return _cancelledStartResult();
      if (configuration == null) {
        return _failure(
          SpeechEngineStatus.settingsUnavailable,
          'Unable to load Kutty speech settings. Please log in again.',
        );
      }

      final requestedLanguage =
      (languageCode ?? configuration.recognitionLanguage).trim();
      final selectedLanguage =
      _normalizeRecognitionLanguage(requestedLanguage);
      if (selectedLanguage.isEmpty) {
        return _failure(
          SpeechEngineStatus.invalidLanguage,
          'Please select a speech recognition language.',
        );
      }

      final offlineRequired = requireOffline ??
          (configuration.preferOfflineMode ||
              !configuration.allowInternetFeatures);

      _activeLanguageCode = selectedLanguage;

      // Never let Android SpeechRecognizer compete with the Sherpa recorder.
      // A valid assistantActivated event normally means native has already
      // released it; this guard also protects manual/direct callers.
      if (_isWakeWordListening ||
          _isWakeWordServiceRunning ||
          _isStartingWakeWord) {
        // Do not start Android SpeechRecognizer until the native bridge has
        // confirmed that Sherpa/background wake-word recording has stopped.
        // This prevents two recognizers from competing for the microphone.
        final wakeStop = await stopWakeWordListening();
        if (!requestIsCurrent()) return _cancelledStartResult();
        if (!wakeStop.isSuccess) {
          return _failure(
            wakeStop.status,
            'Kutty cannot start command recognition until wake-word microphone '
                'release is confirmed: ${wakeStop.message}',
            errorCode: 'WAKE_WORD_MICROPHONE_HANDOVER_FAILED',
          );
        }
      }

      _setStatus(SpeechEngineStatus.starting);

      // Keep a cancellable pending state until Android reports onReadyForSpeech
      // (or listeningStarted). The bridge's own immediate acknowledgement only
      // means the MethodChannel request was accepted.
      _isRecognitionAwaitingReady = true;
      final result = await nativeBridge.startSpeechRecognition(
        languageCode: selectedLanguage,
        requireOffline: offlineRequired,
      );

      // A stop/dispose may have been requested while the platform call was
      // pending. Stop again after the start response to close that race.
      if (!requestIsCurrent()) {
        if (result.isSuccess) {
          await nativeBridge.stopSpeechRecognition();
        }
        return _cancelledStartResult();
      }

      if (!result.isSuccess) {
        _isRecognitionAwaitingReady = false;
        _isRecognizing = false;
        final mappedStatus = _mapNativeFailure(result.status, result.errorCode);
        final message = result.message ??
            (offlineRequired
                ? 'Offline speech recognition is unavailable. Install an offline speech language pack or change your offline settings.'
                : 'Unable to start speech recognition.');
        _lastError = message;
        _setStatus(mappedStatus);
        _emit(SpeechEngineEvent.error(
          message: message,
          errorCode: result.errorCode,
        ));
        return _failure(mappedStatus, message, errorCode: result.errorCode);
      }

      _lastError = null;
      if (_isRecognizing) {
        _setStatus(SpeechEngineStatus.listening);
      } else {
        _setStatus(SpeechEngineStatus.starting);
      }

      return SpeechEngineResult.success(
        message: _isRecognizing
            ? 'Kutty is listening.'
            : 'Android accepted the request. Waiting for microphone readiness.',
      );
    } catch (error) {
      if (!requestIsCurrent()) return _cancelledStartResult();
      _isRecognitionAwaitingReady = false;
      _isRecognizing = false;
      _setStatus(SpeechEngineStatus.error);
      return _failure(
        SpeechEngineStatus.error,
        'Unable to start speech recognition: $error',
        errorCode: 'START_LISTENING_FAILED',
      );
    } finally {
      if (generation == _recognitionGeneration) {
        _isStartingRecognition = false;
      }
    }
  }

  /// Stops the current one-time recognition session.
  Future<SpeechEngineResult> stopListening() async {
    if (_isDisposed) return _disposedResult();

    final wasStarting = _isStartingRecognition;
    final wasAwaitingReady = _isRecognitionAwaitingReady;
    final wasRecognizing = _isRecognizing;
    if (!wasStarting && !wasAwaitingReady && !wasRecognizing) {
      return SpeechEngineResult.success(
        message: 'Speech recognition is not active.',
      );
    }

    // Invalidate any pending start. If its platform request completes later,
    // startListening() performs a second native stop before returning.
    ++_recognitionGeneration;
    ++_wakeWordOperationGeneration;
    _isStartingRecognition = false;
    _isStartingWakeWord = false;
    _isRecognitionAwaitingReady = false;
    _setStatus(SpeechEngineStatus.stopping);

    try {
      final result = await nativeBridge.stopSpeechRecognition();
      if (_isDisposed) return _disposedResult();
      if (!result.isSuccess) {
        // Keep the active flag conservative when Android did not confirm stop.
        _isRecognizing = wasRecognizing;
        return _failure(
          _mapNativeFailure(result.status, result.errorCode),
          result.message ?? 'Unable to stop speech recognition.',
          errorCode: result.errorCode ?? 'STOP_LISTENING_UNCONFIRMED',
        );
      }

      _isRecognizing = false;
      _lastError = null;
      _setStatus(_isWakeWordListening
          ? SpeechEngineStatus.wakeWordActive
          : (_isWakeWordServiceRunning
          ? SpeechEngineStatus.paused
          : SpeechEngineStatus.idle));
      return SpeechEngineResult.success(
        message: (wasStarting || wasAwaitingReady)
            ? 'Pending speech recognition start was cancelled.'
            : 'Speech recognition stopped.',
      );
    } catch (error) {
      _isRecognizing = wasRecognizing;
      return _failure(
        SpeechEngineStatus.error,
        'Unable to stop speech recognition: $error',
        errorCode: 'STOP_LISTENING_FAILED',
      );
    }
  }

// ==========================================================================
// WAKE WORD FOREGROUND SERVICE
// ==========================================================================

  /// Starts the Android foreground service and its configured native
  /// wake-word detector. Listening is reported active only after status
  /// refresh confirms the detector state.
  ///
  /// This requires:
  /// - Microphone permission.
  /// - User-enabled wake-word preference.
  /// - User-enabled background listening preference (background mode only).
  /// - Android foreground-service declarations.
  /// - A compatible wake-word engine on Android.
  ///
  /// A custom phrase is configuration only. It does not train a new model.
  /// Legacy compatibility method for callers that explicitly request a
  /// temporary manual wake-word session. The current Speak to Kutty button
  /// must NOT call this method: it should call startListening() directly.
  ///
  /// This path uses exact Sherpa phrase matching only. Speaker verification
  /// is not required. Android must release the wake-word microphone before
  /// emitting assistantActivated.
  Future<SpeechEngineResult> startManualWakeWordListening() async {
    if (_isDisposed) return _disposedResult();
    if (_isStartingWakeWord || _isStoppingWakeWord) {
      return _failure(
        SpeechEngineStatus.busy,
        'A wake-word service transition is already in progress.',
      );
    }

    _isStartingWakeWord = true;
    final operation = ++_wakeWordOperationGeneration;
    bool operationIsCurrent() =>
        !_isDisposed && operation == _wakeWordOperationGeneration;

    try {
      if (!_isInitialized) {
        final initialization = await initialize();
        if (!operationIsCurrent()) return _cancelledWakeWordResult();
        if (!initialization.isSuccess) return initialization;
      }

      final configuration = await getConfiguration();
      if (!operationIsCurrent()) return _cancelledWakeWordResult();
      if (configuration == null) {
        return _failure(
          SpeechEngineStatus.settingsUnavailable,
          'Unable to load assistant settings.',
        );
      }
      if (!configuration.wakeWordEnabled) {
        return _failure(
          SpeechEngineStatus.wakeWordDisabled,
          'Please enable wake-word activation in Kutty settings first.',
        );
      }

      final permissionResult = await checkMicrophonePermission();
      if (!operationIsCurrent()) return _cancelledWakeWordResult();
      if (!permissionResult.isSuccess) return permissionResult;

      _setStatus(SpeechEngineStatus.startingWakeWordService);
      final result = await nativeBridge.startManualWakeWordListening();
      if (!operationIsCurrent()) {
        if (result.isSuccess) {
          await nativeBridge.stopWakeWordListening();
        }
        return _cancelledWakeWordResult();
      }
      if (!result.isSuccess) {
        final mapped = _mapNativeFailure(result.status, result.errorCode);
        _setStatus(mapped);
        return _failure(
          mapped,
          result.message ?? 'Unable to start manual wake-word listening.',
          errorCode: result.errorCode,
        );
      }

      // The native manual-start method returns only after its readiness
      // handover has completed. Do not immediately poll the general status
      // endpoint here: it can briefly describe persistent background standby
      // rather than the one-shot manual wake session and falsely report that
      // the detector is stopped. Use the explicit native acknowledgement;
      // subsequent native status events keep these flags current.
      if (!operationIsCurrent()) {
        await nativeBridge.stopWakeWordListening();
        return _cancelledWakeWordResult();
      }
      _isWakeWordServiceRunning = true;
      _isWakeWordListening = true;

      _lastError = null;
      _setStatus(SpeechEngineStatus.wakeWordActive);
      _emit(SpeechEngineEvent.wakeWordServiceStarted(
        assistantName: configuration.assistantName,
        wakePhrase: configuration.wakePhrase,
      ));
      return SpeechEngineResult.success(
        message: 'Say "${configuration.wakePhrase}" to activate Kutty.',
      );
    } catch (error) {
      _setStatus(SpeechEngineStatus.error);
      return _failure(
        SpeechEngineStatus.error,
        'Unable to start manual wake-word listening: $error',
        errorCode: 'MANUAL_WAKE_WORD_START_FAILED',
      );
    } finally {
      if (operation == _wakeWordOperationGeneration) {
        _isStartingWakeWord = false;
      }
    }
  }

  Future<SpeechEngineResult> startWakeWordListening() async {
    if (_isDisposed) return _disposedResult();
    if (_isStartingWakeWord || _isStoppingWakeWord) {
      return _failure(
        SpeechEngineStatus.busy,
        'A wake-word service transition is already in progress.',
      );
    }

    // Acquire the lock before initialize/settings/permission awaits so rapid
    // repeated calls cannot launch duplicate foreground-service requests.
    _isStartingWakeWord = true;
    final operation = ++_wakeWordOperationGeneration;
    bool operationIsCurrent() =>
        !_isDisposed && operation == _wakeWordOperationGeneration;
    try {
      if (!_isInitialized) {
        final initialization = await initialize();
        if (!operationIsCurrent()) return _cancelledWakeWordResult();
        if (!initialization.isSuccess) return initialization;
      }

      if (_isWakeWordServiceRunning && _isWakeWordListening) {
        return SpeechEngineResult.success(
          message: 'Wake-word detector is already listening.',
        );
      }

      final configuration = await getConfiguration();
      if (!operationIsCurrent()) return _cancelledWakeWordResult();
      if (configuration == null) {
        return _failure(
          SpeechEngineStatus.settingsUnavailable,
          'Unable to load assistant settings.',
        );
      }
      if (!configuration.wakeWordEnabled) {
        return _failure(
          SpeechEngineStatus.wakeWordDisabled,
          'Please enable wake-word activation in Kutty settings first.',
        );
      }
      if (!configuration.backgroundListeningEnabled) {
        return _failure(
          SpeechEngineStatus.backgroundListeningDisabled,
          'Please enable background listening in Kutty settings first.',
        );
      }

      final permissionResult = await checkMicrophonePermission();
      if (!operationIsCurrent()) return _cancelledWakeWordResult();
      if (!permissionResult.isSuccess) return permissionResult;

      _setStatus(SpeechEngineStatus.startingWakeWordService);
      final result = await nativeBridge.startWakeWordListening();
      if (!operationIsCurrent()) {
        if (result.isSuccess) {
          await nativeBridge.stopWakeWordListening();
        }
        return _cancelledWakeWordResult();
      }
      if (!result.isSuccess) {
        final mapped = _mapNativeFailure(result.status, result.errorCode);
        _setStatus(mapped);
        return _failure(
          mapped,
          result.message ?? 'Unable to start wake-word listening.',
          errorCode: result.errorCode,
        );
      }

      // A successful MethodChannel response only means the request was
      // accepted. Confirm the service and detector state independently.
      final refreshed = await refreshWakeWordStatus();
      if (!operationIsCurrent()) {
        await nativeBridge.stopWakeWordListening();
        return _cancelledWakeWordResult();
      }
      if (!refreshed) {
        return _failure(
          SpeechEngineStatus.error,
          'Android accepted the start request, but listening status could not be confirmed.',
          errorCode: 'WAKE_WORD_STATUS_UNCONFIRMED',
        );
      }
      if (!_isWakeWordServiceRunning || !_isWakeWordListening) {
        return _failure(
          SpeechEngineStatus.error,
          'The foreground service or wake-word detector is not confirmed as listening.',
          errorCode: 'WAKE_WORD_NOT_LISTENING',
        );
      }

      _lastError = null;
      _setStatus(SpeechEngineStatus.wakeWordActive);
      _emit(SpeechEngineEvent.wakeWordServiceStarted(
        assistantName: configuration.assistantName,
        wakePhrase: configuration.wakePhrase,
      ));
      return SpeechEngineResult.success(
        message: 'Kutty wake-word detector is listening.',
      );
    } catch (error) {
      _setStatus(SpeechEngineStatus.error);
      return _failure(
        SpeechEngineStatus.error,
        'Unable to start wake-word listening: $error',
        errorCode: 'WAKE_WORD_START_FAILED',
      );
    } finally {
      if (operation == _wakeWordOperationGeneration) {
        _isStartingWakeWord = false;
      }
    }
  }

  Future<SpeechEngineResult> stopWakeWordListening() async {
    if (_isDisposed) return _disposedResult();
    if (_isStoppingWakeWord) {
      return _failure(SpeechEngineStatus.busy,
          'A wake-word service transition is already in progress.');
    }
    final wasStarting = _isStartingWakeWord;
    if (!wasStarting && !_isWakeWordServiceRunning && !_isWakeWordListening) {
      return SpeechEngineResult.success(
          message: 'Wake-word detector is not running.');
    }

    // Invalidate any pending start. If its native call completes afterwards,
    // startWakeWordListening() issues a second stop to close the race.
    ++_wakeWordOperationGeneration;
    _isStartingWakeWord = false;
    _isStoppingWakeWord = true;
    try {
      final result = await nativeBridge.stopWakeWordListening();
      if (_isDisposed) return _disposedResult();
      if (!result.isSuccess) {
        return _failure(_mapNativeFailure(result.status, result.errorCode),
            result.message ?? 'Unable to stop wake-word listening.',
            errorCode: result.errorCode);
      }

      _isWakeWordListening = false;
      final refreshed = await refreshWakeWordStatus();
      if (!refreshed) {
        return _failure(
          SpeechEngineStatus.error,
          'Android accepted the stop request, but the stopped state could not be confirmed.',
          errorCode: 'WAKE_WORD_STOP_STATUS_UNCONFIRMED',
        );
      }
      if (_isWakeWordListening) {
        return _failure(
          SpeechEngineStatus.error,
          'Android still reports the wake-word detector as listening.',
          errorCode: 'WAKE_WORD_STOP_NOT_CONFIRMED',
        );
      }

      if (!_isRecognizing) {
        _setStatus(_isWakeWordServiceRunning
            ? SpeechEngineStatus.paused
            : SpeechEngineStatus.idle);
      }
      _emit(const SpeechEngineEvent.wakeWordServiceStopped());
      return SpeechEngineResult.success(
        message: _isWakeWordServiceRunning
            ? 'Wake-word detection stopped; Android service remains running.'
            : 'Wake-word service stopped.',
      );
    } catch (error) {
      return _failure(SpeechEngineStatus.error,
          'Unable to stop wake-word listening: $error',
          errorCode: 'WAKE_WORD_STOP_FAILED');
    } finally {
      _isStoppingWakeWord = false;
    }
  }

  /// Pause is not supported by the current Kotlin VoiceChannel.
  ///
  /// The bridge's compatibility method stops raw recording; it does not pause
  /// the foreground service. Do not call it as a service pause operation.
  Future<SpeechEngineResult> pauseWakeWordListening() async {
    if (_isDisposed) return _disposedResult();
    return _failure(
      SpeechEngineStatus.nativeImplementationMissing,
      'Pausing the background voice service is not supported by the current '
          'Android implementation.',
      errorCode: 'WAKE_SERVICE_PAUSE_NOT_IMPLEMENTED',
    );
  }

  /// Resume is not supported by the current Kotlin VoiceChannel.
  ///
  /// Restart the foreground service with startWakeWordListening() instead.
  Future<SpeechEngineResult> resumeWakeWordListening() async {
    if (_isDisposed) return _disposedResult();
    return _failure(
      SpeechEngineStatus.nativeImplementationMissing,
      'The current Android implementation does not expose a separate '
          'background voice service resume method. Start the service again instead.',
      errorCode: 'WAKE_SERVICE_RESUME_NOT_IMPLEMENTED',
    );
  }

// ==========================================================================
// NATIVE LISTENING STATE
// ==========================================================================

  /// Reads foreground-service and local detector status from WakeWordManager.
  Future<bool> refreshWakeWordStatus() async {
    if (_isDisposed || !nativeBridge.isSupportedPlatform) return false;
    final generation = ++_wakeWordStatusGeneration;

    try {
      final result = await nativeBridge.getWakeWordStatus();
      if (_isDisposed || generation != _wakeWordStatusGeneration) return false;
      if (!result.isSuccess || result.data == null) return false;

      final raw = Map<String, dynamic>.from(result.data!);
      final nested = raw['status'];
      final data = nested is Map
          ? <String, dynamic>{...raw, ...Map<String, dynamic>.from(nested)}
          : raw;

      bool? readBool(List<String> keys) {
        for (final key in keys) {
          final value = data[key];
          if (value is bool) return value;
          if (value is num) return value != 0;
          if (value is String) {
            final normalized = value.toLowerCase().trim();
            if (normalized == 'true') return true;
            if (normalized == 'false') return false;
          }
        }
        return null;
      }

      final serviceRunning = readBool(const [
        'serviceRunning',
        'isServiceRunning',
        'voiceServiceRunning',
        'foregroundStarted',
        'foregroundServiceRunning',
      ]);
      final explicitReady = readBool(const ['detectorReady']);
      final recognitionListening = readBool(const [
        'recognitionListening',
        'continuousListening',
        'listening',
        'isListening',
      ]);
      if (serviceRunning != null) {
        _isWakeWordServiceRunning = serviceRunning;
      }

      // Prefer the native detectorReady flag. Older native builds may not
      // expose it, so derive readiness from the actual recognition session
      // and the transcript callback rather than from the service alone.
      // Do not infer wake-word readiness from a generic speech-recognition
      // session or transcript consumer. Those can be active without Sherpa
      // actually consuming microphone audio. Require the explicit native
      // detectorReady flag; legacy builds may report a dedicated wake-word
      // listening flag instead.
      final dedicatedWakeListening = readBool(const [
        'wakeWordListening',
        'isWakeWordListening',
        'detectorListening',
      ]);
      final detectorReady = explicitReady ?? dedicatedWakeListening ?? false;

      // A status response is valid when it contains at least one meaningful
      // service/detector state. Do not turn an incomplete response into ready.
      if (serviceRunning == null &&
          explicitReady == null &&
          dedicatedWakeListening == null &&
          recognitionListening == null) {
        return false;
      }

      _isWakeWordListening = detectorReady;

      if (_isWakeWordListening) {
        _setStatus(SpeechEngineStatus.wakeWordActive);
      } else if (_isWakeWordServiceRunning) {
        _setStatus(SpeechEngineStatus.paused);
      } else if (!_isRecognizing) {
        _setStatus(SpeechEngineStatus.idle);
      }

      _emit(SpeechEngineEvent.listeningStateChanged(
        isServiceRunning: _isWakeWordServiceRunning,
        isListening: _isWakeWordListening,
      ));
      return true;
    } catch (error) {
      debugPrint('Wake-word status refresh failed: $error');
      return false;
    }
  }

  /// Compatibility accessor retained for existing callers.
  Future<NativeListeningState?> getNativeListeningState() async {
    if (_isDisposed) return null;
    try {
      final result = await nativeBridge.getListeningState();
      if (!result.isSuccess || result.data == null) return null;
      _isWakeWordServiceRunning = result.data!.isServiceRunning;
      _isWakeWordListening = result.data!.isListening;
      return result.data;
    } catch (_) {
      return null;
    }
  }

// ==========================================================================
// LANGUAGE UPDATE
// ==========================================================================

  /// Changes the language for the next recognition session.
  ///
  /// This method does not modify database settings.
  /// Persist language changes through SettingsProvider or SettingsRepository.
  Future<SpeechEngineResult> updateRecognitionLanguage(
      String languageCode,
      ) async {
    if (_isDisposed) {
      return _disposedResult();
    }

    final language = languageCode.trim();

    if (language.isEmpty) {
      return _failure(
        SpeechEngineStatus.invalidLanguage,
        'Language code cannot be empty.',
      );
    }

    if (_isRecognizing || _isRecognitionAwaitingReady || _isStartingRecognition) {
      final stopResult = await stopListening();

      if (!stopResult.isSuccess) {
        return stopResult;
      }
    }

    _activeLanguageCode = language;

    return SpeechEngineResult.success(
      message: 'Recognition language updated for the next session.',
    );
  }

// ==========================================================================
// NATIVE EVENT HANDLING
// ==========================================================================

  void _handleNativeEvent(NativeBridgeEvent event) {
    if (_isDisposed) return;

    switch (event.type) {
      case NativeEventType.speechStarted:
      // NativeBridgeService also emits an optimistic speechStarted event
      // immediately after the MethodChannel returns. Its payload contains
      // languageCode/requireOffline; only Kotlin's onReadyForSpeech callback
      // (which carries a message) confirms actual recognizer readiness.
        if (event.data.containsKey('requireOffline') ||
            (event.data.containsKey('languageCode') &&
                !event.data.containsKey('message'))) {
          break;
        }
        // Ignore late readiness callbacks from a request that was stopped
        // or superseded before Android delivered this event.
        if (!_isStartingRecognition &&
            !_isRecognitionAwaitingReady &&
            !_isRecognizing) {
          break;
        }
        _isRecognitionAwaitingReady = false;
        final wasRecognizing = _isRecognizing;
        _isRecognizing = true;
        _setStatus(SpeechEngineStatus.listening);
        if (!wasRecognizing) {
          _emit(SpeechEngineEvent.listeningStarted(
            languageCode: _activeLanguageCode,
          ));
        }
        break;

      case NativeEventType.speechRecognized:
        if (_isRecognizing || _isRecognitionAwaitingReady) {
          _handleRecognizedSpeech(event.data);
        }
        break;

      case NativeEventType.speechError:
        if (_isStartingRecognition ||
            _isRecognitionAwaitingReady ||
            _isRecognizing) {
          _isRecognitionAwaitingReady = false;
          _handleSpeechError(event.data);
        }
        break;

    // These events are emitted by the Kotlin bridge when the background
    // foreground service starts/stops. They do not prove wake-word detection.
      case NativeEventType.foregroundServiceStarted:
        _isWakeWordServiceRunning = true;
        if (!_isRecognizing && !_isWakeWordListening) {
          _setStatus(SpeechEngineStatus.paused);
        }
        _emit(SpeechEngineEvent.wakeWordServiceStarted());
        break;

      case NativeEventType.foregroundServiceStopped:
        _isWakeWordServiceRunning = false;
        _isWakeWordListening = false;
        if (!_isRecognizing) _setStatus(SpeechEngineStatus.idle);
        _emit(const SpeechEngineEvent.wakeWordServiceStopped());
        break;

      case NativeEventType.listeningStarted:
        if (event.data['source'] == 'speechRecognition') {
          // A delayed native callback must not resurrect a cancelled session.
          if (!_isStartingRecognition &&
              !_isRecognitionAwaitingReady &&
              !_isRecognizing) {
            break;
          }
          _isRecognitionAwaitingReady = false;
          final wasRecognizing = _isRecognizing;
          _isRecognizing = true;
          _setStatus(SpeechEngineStatus.listening);
          if (!wasRecognizing) {
            _emit(SpeechEngineEvent.listeningStarted(
              languageCode: _activeLanguageCode,
            ));
          }
        }
        break;

      case NativeEventType.listeningStopped:
        if (event.data['source'] == 'speechRecognition' ||
            event.data['cancelled'] == true) {
          final wasActive = _isRecognizing ||
              _isRecognitionAwaitingReady || _isStartingRecognition;
          _isRecognitionAwaitingReady = false;
          _isRecognizing = false;
          if (!_isWakeWordServiceRunning) {
            _setStatus(SpeechEngineStatus.idle);
          }
          if (wasActive) {
            _emit(const SpeechEngineEvent.listeningStopped());
          }
        } else {
          _isWakeWordServiceRunning = false;
          if (!_isRecognizing) _setStatus(SpeechEngineStatus.idle);
          _emit(const SpeechEngineEvent.wakeWordServiceStopped());
        }
        break;

      case NativeEventType.listeningStateChanged:
        _handleListeningStateChanged(event.data);
        break;

      case NativeEventType.wakeWordDetected:
        _emit(
          SpeechEngineEvent.wakeWordDetected(
            assistantName: _stringValue(event.data, 'assistantName'),
            wakePhrase: _stringValue(event.data, 'wakePhrase'),
          ),
        );
        break;

    // Authoritative activation: a complete Sherpa wake-phrase match plus
    // confirmed microphone handover is sufficient. ECAPA/speaker verification
    // is optional and must never block wake-word activation.
    // wakeWordDetected remains informational; assistantActivated is authoritative.
      case NativeEventType.assistantActivated:
      // Keep the legacy speakerVerified value only as diagnostic metadata.
      // It is deliberately not part of the activation decision.
        final speakerVerified =
            _readBool(event.data, const ['speakerVerified', 'isSpeakerVerified']) == true;
        final wakePhraseMatched =
            _readBool(event.data, const ['wakePhraseMatched', 'wakeWordMatched']) == true;
        final microphoneReleased =
            _readBool(event.data, const ['microphoneReleased', 'micReleased']) == true;

        // Require proof of the configured wake phrase and microphone handover.
        // Do not require speakerVerified or verificationStatus.
        if (!wakePhraseMatched || !microphoneReleased) {
          _handleActivationRejected(
            event.data,
            fallbackMessage: !wakePhraseMatched
                ? 'The configured wake phrase was not confirmed.'
                : 'Android has not confirmed that the wake-word microphone was released.',
          );
          break;
        }

        _lastError = null;
        // The native service stops its wake-word recorder before this event.
        _isWakeWordServiceRunning = false;
        _isWakeWordListening = false;
        if (!_isRecognizing) _setStatus(SpeechEngineStatus.wakeWordActive);
        _emit(SpeechEngineEvent.assistantActivated(
          assistantName: _stringValue(event.data, 'assistantName'),
          wakePhrase: _stringValue(event.data, 'wakePhrase') ??
              _stringValue(event.data, 'wakeWord'),
          // False means verification was not performed; it does not mean
          // that the valid Sherpa wake-word match should be rejected.
          speakerVerified: speakerVerified,
          speakerSimilarity: _readDouble(event.data,
              const ['speakerSimilarity', 'similarity', 'score']),
          data: event.data,
        ));
        break;

      case NativeEventType.assistantActivationRejected:
        _handleActivationRejected(
          event.data,
          fallbackMessage: 'The configured wake phrase could not be confirmed.',
        );
        break;

      case NativeEventType.speakerRejected:
      // Speaker verification is disabled for the current Kutty wake flow.
      // Ignore legacy ECAPA rejection callbacks; exact wake-phrase matching
      // plus confirmed microphone release is the activation requirement.
        debugPrint(
          'Ignoring legacy speakerRejected event because speaker verification is disabled.',
        );
        break;

      case NativeEventType.wakeWordStatusChanged:
        final nestedStatus = event.data['status'];
        _handleListeningStateChanged(nestedStatus is Map
            ? Map<String, dynamic>.from(nestedStatus)
            : event.data);
        break;

      case NativeEventType.wakeWordListeningStarted:
        _isWakeWordServiceRunning = true;
        _isWakeWordListening = true;
        if (!_isRecognizing) _setStatus(SpeechEngineStatus.wakeWordActive);
        _emit(SpeechEngineEvent.listeningStateChanged(
            isServiceRunning: true, isListening: true));
        break;

      case NativeEventType.wakeWordListeningStopped:
        _isWakeWordListening = false;
        if (!_isRecognizing) {
          _setStatus(_isWakeWordServiceRunning
              ? SpeechEngineStatus.paused : SpeechEngineStatus.idle);
        }
        _emit(SpeechEngineEvent.listeningStateChanged(
            isServiceRunning: _isWakeWordServiceRunning, isListening: false));
        break;

      case NativeEventType.wakeWordServiceReady:
      // The Android service is ready, but this event alone does not prove
      // that the wake-word detector has started consuming microphone audio.
        _isWakeWordServiceRunning = true;
        if (!_isRecognizing && !_isWakeWordListening) {
          _setStatus(SpeechEngineStatus.paused);
        }
        _emit(SpeechEngineEvent.listeningStateChanged(
          isServiceRunning: true,
          isListening: _isWakeWordListening,
        ));
        break;

      case NativeEventType.microphoneHandoverCompleted:
      // Informational native event. The operation result and subsequent
      // listening/status events remain authoritative for state changes.
        break;

      case NativeEventType.wakeWordInitialized:
      // Initialization alone does not mean the microphone is listening.
        break;

      case NativeEventType.wakeWordError:
        _isWakeWordListening = false;
        _lastError = _stringValue(event.data, 'message') ??
            'Native wake-word detector failed.';
        if (!_isRecognizing) _setStatus(SpeechEngineStatus.error);
        _emit(SpeechEngineEvent.error(
            message: _lastError!,
            errorCode: _stringValue(event.data, 'errorCode')));
        break;

      case NativeEventType.serviceError:
        final message = _stringValue(event.data, 'message') ??
            'The Android speech service reported an error.';
        _lastError = message;
        _isRecognitionAwaitingReady = false;
        _isRecognizing = false;
        _setStatus(SpeechEngineStatus.error);
        _emit(
          SpeechEngineEvent.error(
            message: message,
            errorCode: _stringValue(event.data, 'errorCode'),
          ),
        );
        break;

      case NativeEventType.unknown:
      case NativeEventType.commandReceived:
      case NativeEventType.notificationReceived:
      case NativeEventType.bluetoothStateChanged:
      case NativeEventType.callStateChanged:
      case NativeEventType.flashlightStateChanged:
      // Speaker enrollment and verification events are managed by their
      // dedicated enrollment and speaker-verification services.
      case NativeEventType.speakerProfileEnrolled:
      case NativeEventType.speakerProfileDeleted:
      case NativeEventType.voiceEnrollmentError:
      case NativeEventType.speakerEnrollmentStarted:
      case NativeEventType.speakerEnrollmentProgress:
      case NativeEventType.speakerEnrollmentCompleted:
      case NativeEventType.speakerEnrollmentCancelled:
      case NativeEventType.speakerEnrollmentError:
      case NativeEventType.speakerVerificationPassed:
      case NativeEventType.speakerVerificationFailed:

      case NativeEventType.permissionChanged:
      case NativeEventType.ttsStarted:
      case NativeEventType.ttsProgress:
      case NativeEventType.ttsCompleted:
      case NativeEventType.ttsError:
      case NativeEventType.ttsStopped:
      case NativeEventType.ttsLanguageChanged:
      case NativeEventType.ttsVoiceChanged:
      // TTS and unrelated device events are handled by their own services.
        break;
    }
  }

  void _handleActivationRejected(
      Map<String, dynamic> data, {
        String fallbackMessage =
        'The configured wake phrase could not be confirmed.',
      }) {
    final message = _stringValue(data, 'message') ?? fallbackMessage;
    _lastError = message;
    final listening = _readBool(data, const ['listening', 'isListening']);
    if (listening != null) _isWakeWordListening = listening;
    if (!_isRecognizing) {
      _setStatus(_isWakeWordListening
          ? SpeechEngineStatus.wakeWordActive
          : (_isWakeWordServiceRunning
          ? SpeechEngineStatus.paused
          : SpeechEngineStatus.idle));
    }
    _emit(SpeechEngineEvent.assistantActivationRejected(
      message: message,
      wakePhrase: _stringValue(data, 'wakePhrase') ??
          _stringValue(data, 'wakeWord'),
      speakerSimilarity: _readDouble(data,
          const ['speakerSimilarity', 'similarity', 'score']),
      data: data,
    ));
  }

  bool? _readBool(Map<String, dynamic> data, List<String> keys) {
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

  double? _readDouble(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value is num) return value.toDouble();
      final parsed = double.tryParse(value?.toString() ?? '');
      if (parsed != null) return parsed;
    }
    return null;
  }

  void _handleRecognizedSpeech(Map<String, dynamic> data) {
    final recognizedText =
        _stringValue(data, 'recognizedText') ??
            _stringValue(data, 'text') ??
            _stringValue(data, 'transcript') ??
            _stringValue(data, 'recognized_text');

    final isFinal = data['isFinal'] != false;

    if (recognizedText == null || recognizedText.trim().isEmpty) {
      // Empty partial callbacks are normal on some recognizers.
      if (isFinal) {
        _lastError = 'Android returned an empty speech result.';
        _isRecognitionAwaitingReady = false;
        _isRecognizing = false;
        _setStatus(SpeechEngineStatus.recognitionFailed);
        _emit(
          SpeechEngineEvent.error(
            message: _lastError!,
            errorCode: 'EMPTY_SPEECH_RESULT',
          ),
        );
      }
      return;
    }

    final text = recognizedText.trim();
    final confidence = _doubleValue(data, 'confidence');

    debugPrint(
      'Kutty speech transcript received: '
          'final=$isFinal, characters=${text.length}, '
          'language=${_stringValue(data, 'languageCode') ?? _activeLanguageCode ?? 'unknown'}',
    );

    if (isFinal) {
      _lastRecognizedText = text;
      _isRecognitionAwaitingReady = false;

      // Keep the session marked active until the owner calls stopListening().
      // The provider handles the final transcript and must explicitly stop
      // Android recognition before TTS or returning to wake-word standby.
      // Clearing this flag here made stopListening() skip the native stop.
      _isRecognizing = true;
      _lastError = null;
      _setStatus(SpeechEngineStatus.recognized);
    } else {
      // Keep the recognition session active until the final callback arrives.
      _isRecognizing = true;
      _setStatus(SpeechEngineStatus.listening);
    }

    _emit(
      SpeechEngineEvent.speechRecognized(
        text: text,
        languageCode:
        _stringValue(data, 'languageCode') ?? _activeLanguageCode,
        confidence: confidence,
        isFinal: isFinal,
      ),
    );
  }

  void _handleSpeechError(Map<String, dynamic> data) {
    final message =
        _stringValue(data, 'message') ??
            _stringValue(data, 'error') ??
            'Speech recognition failed.';

    final errorCode =
        _stringValue(data, 'errorCode') ??
            _stringValue(data, 'code');

    _lastError = message;

    _isRecognitionAwaitingReady = false;
    _isRecognizing = false;

    _setStatus(
      SpeechEngineStatus.recognitionFailed,
    );

    _emit(
      SpeechEngineEvent.error(
        message: message,
        errorCode: errorCode,
      ),
    );
  }

  void _handleListeningStateChanged(
      Map<String, dynamic> data,
      ) {
    final serviceRunning = _readBool(data, const [
      'isServiceRunning', 'serviceRunning', 'voiceServiceRunning'
    ]);
    final detectorEnabled = _readBool(data, const [
      'isWakeWordEnabled', 'wakeWordEnabled', 'enabled', 'activationEnabled'
    ]);
    final detectorListening = _readBool(data, const [
      'isListening', 'listening'
    ]);

    if (serviceRunning != null) {
      _isWakeWordServiceRunning = serviceRunning;
    }
    _isWakeWordListening = detectorListening == true &&
        (detectorEnabled ?? true);

    if (_isWakeWordListening) {
      if (!_isRecognizing) _setStatus(SpeechEngineStatus.wakeWordActive);
    } else if (_isWakeWordServiceRunning) {
      if (!_isRecognizing) _setStatus(SpeechEngineStatus.paused);
    } else if (!_isRecognizing) {
      _setStatus(SpeechEngineStatus.idle);
    }

    _emit(SpeechEngineEvent.listeningStateChanged(
      isServiceRunning: _isWakeWordServiceRunning,
      isListening: _isWakeWordListening,
    ));
  }

// ==========================================================================
// CLEANUP
// ==========================================================================

  /// Stops active recognition and wake-word listening.
  ///
  /// Does not dispose NativeBridgeService because it may be shared
  /// with other app features.
  Future<void> stopAll() async {
    if (_isDisposed) return;

    if (_isRecognizing || _isRecognitionAwaitingReady || _isStartingRecognition) {
      await stopListening();
    }

    if (_isStartingWakeWord || _isWakeWordServiceRunning || _isWakeWordListening) {
      await stopWakeWordListening();
    }
  }

  /// Releases this engine's event subscription and stream controller.
  ///
  /// Do not call this if the engine will be reused.
  Future<void> dispose() async {
    if (_isDisposed) return;

    await stopAll();

    ++_recognitionGeneration;
    ++_wakeWordOperationGeneration;
    _isStartingRecognition = false;
    _isStartingWakeWord = false;
    _isRecognitionAwaitingReady = false;
    _isDisposed = true;

    await _nativeEventSubscription?.cancel();

    _nativeEventSubscription = null;

    ++_wakeWordStatusGeneration;
    _isListeningToNativeEvents = false;
    _isInitialized = false;
    _isWakeWordListening = false;
    _isWakeWordServiceRunning = false;

    await _eventController.close();
  }

// ==========================================================================
// INTERNAL HELPERS
// ==========================================================================

  void _ensureNotDisposed() {
    if (_isDisposed) {
      throw StateError(
        'SpeechEngine has already been disposed.',
      );
    }
  }

  void _setStatus(SpeechEngineStatus status) {
    _status = status;

    _emit(
      SpeechEngineEvent.statusChanged(status),
    );
  }

  void _emit(SpeechEngineEvent event) {
    if (!_isDisposed && !_eventController.isClosed) {
      _eventController.add(event);
    }
  }

  String? _stringValue(
      Map<String, dynamic> data,
      String key,
      ) {
    final value = data[key];

    if (value == null) return null;

    final text = value.toString().trim();

    return text.isEmpty ? null : text;
  }

  String _normalizeRecognitionLanguage(String languageCode) {
    final normalized = languageCode.trim().replaceAll('_', '-');
    if (normalized.isEmpty) return '';

    const regionalDefaults = <String, String>{
      'en': 'en-IN',
      'ta': 'ta-IN',
      'hi': 'hi-IN',
      'ml': 'ml-IN',
      'te': 'te-IN',
    };

    return regionalDefaults[normalized.toLowerCase()] ?? normalized;
  }

  double? _doubleValue(
      Map<String, dynamic> data,
      String key,
      ) {
    final value = data[key];

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '');
  }

  SpeechEngineStatus _mapNativeFailure(
      NativeBridgeStatus status,
      String? errorCode,
      ) {
    switch (status) {
      case NativeBridgeStatus.unsupportedPlatform:
        return SpeechEngineStatus.unsupportedPlatform;

      case NativeBridgeStatus.permissionDenied:
        return SpeechEngineStatus.microphonePermissionRequired;

      case NativeBridgeStatus.accessRequired:
        return SpeechEngineStatus.permissionRequired;

      case NativeBridgeStatus.notImplemented:
        return SpeechEngineStatus.nativeImplementationMissing;

      case NativeBridgeStatus.notAvailable:
        return SpeechEngineStatus.recognitionUnavailable;

      case NativeBridgeStatus.cancelled:
        return SpeechEngineStatus.cancelled;

      case NativeBridgeStatus.timeout:
        return SpeechEngineStatus.timeout;

      case NativeBridgeStatus.invalidArguments:
        return SpeechEngineStatus.invalidLanguage;

      case NativeBridgeStatus.success:
        return SpeechEngineStatus.idle;

      case NativeBridgeStatus.error:
        if (errorCode == 'OFFLINE_RECOGNIZER_UNAVAILABLE' ||
            errorCode == 'OFFLINE_LANGUAGE_UNAVAILABLE') {
          return SpeechEngineStatus.offlineRecognitionUnavailable;
        }

        return SpeechEngineStatus.error;
    }
  }

  SpeechEngineResult _failure(
      SpeechEngineStatus status,
      String message, {
        String? errorCode,
      }) {
    _lastError = message;

    return SpeechEngineResult.failure(
      status: status,
      message: message,
      errorCode: errorCode,
    );
  }

  SpeechEngineResult _cancelledWakeWordResult() {
    return SpeechEngineResult.failure(
      status: SpeechEngineStatus.cancelled,
      message: 'Wake-word service start was cancelled.',
      errorCode: 'WAKE_WORD_START_CANCELLED',
    );
  }

  SpeechEngineResult _cancelledStartResult() {
    return SpeechEngineResult.failure(
      status: SpeechEngineStatus.cancelled,
      message: 'Speech recognition start was cancelled.',
      errorCode: 'SPEECH_START_CANCELLED',
    );
  }

  SpeechEngineResult _disposedResult() {
    return _failure(
      SpeechEngineStatus.disposed,
      'Speech engine is no longer available.',
    );
  }
}

// ============================================================================
// CONFIGURATION MODEL
// ============================================================================

@immutable
class SpeechEngineConfiguration {
  const SpeechEngineConfiguration({
    required this.assistantName,
    required this.wakePhrase,
    required this.recognitionLanguage,
    required this.textToSpeechLanguage,
    required this.preferOfflineMode,
    required this.allowInternetFeatures,
    required this.wakeWordEnabled,
    required this.backgroundListeningEnabled,
    required this.autoResumeListening,
    required this.activationFeedbackEnabled,
    required this.voiceEnabled,
    required this.interruptibleSpeechEnabled,
  });

  final String assistantName;
  final String wakePhrase;

  final String recognitionLanguage;
  final String textToSpeechLanguage;

  final bool preferOfflineMode;
  final bool allowInternetFeatures;

  final bool wakeWordEnabled;
  final bool backgroundListeningEnabled;
  final bool autoResumeListening;
  final bool activationFeedbackEnabled;

  final bool voiceEnabled;
  final bool interruptibleSpeechEnabled;

  bool get requiresOfflineRecognition =>
      preferOfflineMode || !allowInternetFeatures;
}

// ============================================================================
// SPEECH ENGINE STATUS
// ============================================================================

enum SpeechEngineStatus {
  success,
  idle,
  checkingPermission,
  starting,
  listening,
  stopping,
  recognized,
  recognitionFailed,
  startingWakeWordService,
  wakeWordActive,
  paused,
  microphonePermissionRequired,
  permissionCheckFailed,
  permissionRequired,
  wakeWordDisabled,
  backgroundListeningDisabled,
  settingsUnavailable,
  invalidLanguage,
  unsupportedPlatform,
  nativeImplementationMissing,
  recognitionUnavailable,
  offlineRecognitionUnavailable,
  timeout,
  cancelled,
  busy,
  error,
  disposed,
}

// ============================================================================
// SPEECH ENGINE RESULT
// ============================================================================

@immutable
class SpeechEngineResult {
  const SpeechEngineResult({
    required this.status,
    required this.message,
    this.errorCode,
  });

  final SpeechEngineStatus status;
  final String message;
  final String? errorCode;

  bool get isSuccess =>
      status == SpeechEngineStatus.success;

  bool get isFailure => !isSuccess;

  factory SpeechEngineResult.success({
    required String message,
  }) {
    return SpeechEngineResult(
      status: SpeechEngineStatus.success,
      message: message,
    );
  }

  factory SpeechEngineResult.failure({
    required SpeechEngineStatus status,
    required String message,
    String? errorCode,
  }) {
    return SpeechEngineResult(
      status: status,
      message: message,
      errorCode: errorCode,
    );
  }
}

// ============================================================================
// SPEECH ENGINE EVENTS
// ============================================================================

enum SpeechEngineEventType {
  statusChanged,
  listeningStarted,
  listeningStopped,
  speechRecognized,
  wakeWordDetected,
  assistantActivated,
  assistantActivationRejected,
  wakeWordServiceStarted,
  wakeWordServiceStopped,
  wakeWordServicePaused,
  wakeWordServiceResumed,
  listeningStateChanged,
  error,
}

@immutable
class SpeechEngineEvent {
  const SpeechEngineEvent({
    required this.type,
    this.status,
    this.text,
    this.message,
    this.errorCode,
    this.languageCode,
    this.confidence,
    this.isFinal,
    this.offlineRequired,
    this.assistantName,
    this.wakePhrase,
    this.speakerVerified,
    this.speakerSimilarity,
    this.data = const {},
    this.isServiceRunning,
    this.isListening,
  });

  final SpeechEngineEventType type;

  final SpeechEngineStatus? status;

  final String? text;
  final String? message;
  final String? errorCode;

  final String? languageCode;
  final double? confidence;
  final bool? isFinal;
  final bool? offlineRequired;

  final String? assistantName;
  final String? wakePhrase;
  final bool? speakerVerified;
  final double? speakerSimilarity;
  final Map<String, dynamic> data;

  final bool? isServiceRunning;
  final bool? isListening;

  factory SpeechEngineEvent.statusChanged(
      SpeechEngineStatus status,
      ) {
    return SpeechEngineEvent(
      type: SpeechEngineEventType.statusChanged,
      status: status,
    );
  }

  factory SpeechEngineEvent.listeningStarted({
    String? languageCode,
    bool? offlineRequired,
  }) {
    return SpeechEngineEvent(
      type: SpeechEngineEventType.listeningStarted,
      languageCode: languageCode,
      offlineRequired: offlineRequired,
    );
  }

  const SpeechEngineEvent.listeningStopped()
      : this(
    type: SpeechEngineEventType.listeningStopped,
  );

  factory SpeechEngineEvent.speechRecognized({
    required String text,
    String? languageCode,
    double? confidence,
    bool isFinal = true,
  }) {
    return SpeechEngineEvent(
      type: SpeechEngineEventType.speechRecognized,
      text: text,
      languageCode: languageCode,
      confidence: confidence,
      isFinal: isFinal,
    );
  }

  factory SpeechEngineEvent.wakeWordDetected({
    String? assistantName,
    String? wakePhrase,
  }) {
    return SpeechEngineEvent(
      type: SpeechEngineEventType.wakeWordDetected,
      assistantName: assistantName,
      wakePhrase: wakePhrase,
    );
  }

  factory SpeechEngineEvent.assistantActivated({
    String? assistantName,
    String? wakePhrase,
    required bool speakerVerified,
    double? speakerSimilarity,
    Map<String, dynamic> data = const {},
  }) {
    return SpeechEngineEvent(
      type: SpeechEngineEventType.assistantActivated,
      assistantName: assistantName,
      wakePhrase: wakePhrase,
      speakerVerified: speakerVerified,
      speakerSimilarity: speakerSimilarity,
      data: Map<String, dynamic>.unmodifiable(data),
    );
  }

  factory SpeechEngineEvent.assistantActivationRejected({
    required String message,
    String? wakePhrase,
    double? speakerSimilarity,
    Map<String, dynamic> data = const {},
  }) {
    return SpeechEngineEvent(
      type: SpeechEngineEventType.assistantActivationRejected,
      message: message,
      wakePhrase: wakePhrase,
      speakerVerified: false,
      speakerSimilarity: speakerSimilarity,
      data: Map<String, dynamic>.unmodifiable(data),
    );
  }

  factory SpeechEngineEvent.wakeWordServiceStarted({
    String? assistantName,
    String? wakePhrase,
  }) {
    return SpeechEngineEvent(
      type: SpeechEngineEventType.wakeWordServiceStarted,
      assistantName: assistantName,
      wakePhrase: wakePhrase,
    );
  }

  const SpeechEngineEvent.wakeWordServiceStopped()
      : this(
    type: SpeechEngineEventType.wakeWordServiceStopped,
  );

  const SpeechEngineEvent.wakeWordServicePaused()
      : this(
    type: SpeechEngineEventType.wakeWordServicePaused,
  );

  const SpeechEngineEvent.wakeWordServiceResumed()
      : this(
    type: SpeechEngineEventType.wakeWordServiceResumed,
  );

  factory SpeechEngineEvent.listeningStateChanged({
    required bool isServiceRunning,
    required bool isListening,
  }) {
    return SpeechEngineEvent(
      type: SpeechEngineEventType.listeningStateChanged,
      isServiceRunning: isServiceRunning,
      isListening: isListening,
    );
  }

  factory SpeechEngineEvent.error({
    required String message,
    String? errorCode,
  }) {
    return SpeechEngineEvent(
      type: SpeechEngineEventType.error,
      message: message,
      errorCode: errorCode,
    );
  }
}
