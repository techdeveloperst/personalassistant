import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../../services/native_bridge_service.dart';

/// ============================================================================
/// WAKE WORD ENGINE – KUTTY
/// ============================================================================
///
/// Responsibilities:
/// - Start and stop Android's wake-word foreground service.
/// - Manage wake-word listening preferences.
/// - Check microphone permission before starting.
/// - Monitor native wake-word events.
/// - Detect when the configured wake phrase is recognized.
/// - Pause and resume background listening.
/// - Synchronize native listening state with Flutter.
/// - Respect the current user's saved settings.
///
/// Architecture:
///
/// Android Microphone Foreground Service
///                ↓
///        NativeBridgeService
///                ↓
///          WakeWordEngine
///                ↓
///      WakeWordEngineEvent
///                ↓
///       VoiceAssistantProvider
///                ↓
///           SpeechEngine
///                ↓
///           CommandEngine
///
/// IMPORTANT:
/// This engine does not train a wake-word model.
/// The Android implementation must provide actual wake-word detection.
/// Saving "Hey Kutty" as a preference does not automatically make
/// Android recognize that phrase.
/// ============================================================================

class WakeWordEngine {
  WakeWordEngine({
    required this._nativeBridge,
    required this._settingsRepository,
    this._config = const WakeWordEngineConfig(),
  });

  final NativeBridgeService _nativeBridge;
  final SettingsRepository _settingsRepository;
  final WakeWordEngineConfig _config;

  final StreamController<WakeWordEngineEvent> _eventController =
  StreamController<WakeWordEngineEvent>.broadcast();

  StreamSubscription<NativeBridgeEvent>? _nativeEventSubscription;

  WakeWordEngineStatus _status = WakeWordEngineStatus.idle;

  WakeWordConfiguration? _configuration;

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isServiceRunning = false;
  bool _isListening = false;
  bool _isPaused = false;
  bool _isStarting = false;
  bool _isStopping = false;

  String? _lastError;
  DateTime? _lastWakeWordDetectedAt;

  // ==========================================================================
  // GETTERS
  // ==========================================================================

  WakeWordEngineStatus get status => _status;

  bool get isInitialized => _isInitialized;

  bool get isDisposed => _isDisposed;

  bool get isServiceRunning => _isServiceRunning;

  bool get isListening => _isListening;

  bool get isPaused => _isPaused;

  bool get isStarting => _isStarting;

  bool get isStopping => _isStopping;

  bool get isEnabled => _configuration?.wakeWordEnabled ?? false;

  bool get isBackgroundListeningEnabled =>
      _configuration?.backgroundListeningEnabled ?? false;

  bool get autoResumeEnabled => _configuration?.autoResumeListening ?? false;

  bool get activationFeedbackEnabled =>
      _configuration?.activationFeedbackEnabled ?? true;

  String get assistantName => _configuration?.assistantName ?? 'Kutty';

  String get wakePhrase => _configuration?.wakePhrase ?? 'Hey Kutty';

  String? get lastError => _lastError;

  DateTime? get lastWakeWordDetectedAt => _lastWakeWordDetectedAt;

  WakeWordConfiguration? get configuration => _configuration;

  Stream<WakeWordEngineEvent> get events => _eventController.stream;

  // ==========================================================================
  // INITIALIZATION
  // ==========================================================================

  /// Initializes the wake-word engine.
  ///
  /// This does not start the microphone foreground service.
  /// The user must explicitly enable background listening.
  Future<WakeWordEngineResult> initialize() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (_isInitialized) {
      return WakeWordEngineResult.success(
        message: 'Wake-word engine is already initialized.',
      );
    }

    if (!_nativeBridge.isSupportedPlatform) {
      _setStatus(WakeWordEngineStatus.unsupportedPlatform);

      return _failure(
        WakeWordEngineStatus.unsupportedPlatform,
        'Wake-word listening is currently supported only on Android.',
      );
    }

    try {
      _setStatus(WakeWordEngineStatus.initializing);

      final settingsResult = await refreshConfiguration();

      if (!settingsResult.isSuccess) {
        _setStatus(WakeWordEngineStatus.settingsUnavailable);

        return settingsResult;
      }

      // Start the shared native event stream.
      //
      // NativeBridgeService prevents duplicate EventChannel subscriptions.
      final eventResult = await _nativeBridge.startListeningToEvents();

      if (!eventResult.isSuccess) {
        _setStatus(WakeWordEngineStatus.error);

        return _failure(
          WakeWordEngineStatus.error,
          eventResult.message ?? 'Unable to start native event listening.',
          errorCode: eventResult.errorCode,
        );
      }

      _nativeEventSubscription ??= _nativeBridge.events.listen(
        _handleNativeEvent,
        onError: (Object error) {
          _lastError = error.toString();

          _setStatus(WakeWordEngineStatus.error);

          _emit(
            WakeWordEngineEvent.error(
              message: 'Native wake-word event stream failed.',
              errorCode: 'NATIVE_EVENT_STREAM_ERROR',
            ),
          );
        },
      );

      _isInitialized = true;

      // Read actual Android state.
      await synchronizeNativeState();

      if (_isServiceRunning) {
        _setStatus(
          _isPaused ? WakeWordEngineStatus.paused : WakeWordEngineStatus.active,
        );
      } else {
        _setStatus(WakeWordEngineStatus.idle);
      }

      return WakeWordEngineResult.success(
        message: 'Wake-word engine initialized.',
      );
    } catch (_) {
      _setStatus(WakeWordEngineStatus.error);

      return _failure(
        WakeWordEngineStatus.error,
        'Unable to initialize wake-word engine.',
        errorCode: 'WAKE_WORD_INITIALIZATION_FAILED',
      );
    }
  }

  // ==========================================================================
  // CONFIGURATION
  // ==========================================================================

  /// Loads the current user's wake-word preferences.
  Future<WakeWordEngineResult> refreshConfiguration() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    try {
      final settings = await _settingsRepository.getSettings();

      if (settings == null) {
        return _failure(
          WakeWordEngineStatus.settingsUnavailable,
          "Unable to load the current user's assistant settings.",
        );
      }

      final name = settings.assistantName.trim();
      final phrase = settings.wakePhrase.trim();
      final language = settings.speechRecognitionLanguage.trim();

      if (name.isEmpty || phrase.isEmpty || language.isEmpty) {
        return _failure(
          WakeWordEngineStatus.invalidConfiguration,
          'Assistant name, wake phrase and recognition language are required.',
        );
      }

      if (phrase.length > _config.maximumWakePhraseLength) {
        return _failure(
          WakeWordEngineStatus.invalidConfiguration,
          'The wake phrase is too long.',
        );
      }

      if (settings.backgroundListeningEnabled && !settings.wakeWordEnabled) {
        return _failure(
          WakeWordEngineStatus.invalidConfiguration,
          'Background listening cannot be enabled while wake-word activation is disabled.',
        );
      }

      if (settings.autoResumeListening &&
          !settings.backgroundListeningEnabled) {
        return _failure(
          WakeWordEngineStatus.invalidConfiguration,
          'Automatic resume requires background listening to be enabled.',
        );
      }

      _configuration = WakeWordConfiguration(
        assistantName: name,
        wakePhrase: phrase,
        languageCode: language,
        wakeWordEnabled: settings.wakeWordEnabled,
        backgroundListeningEnabled: settings.backgroundListeningEnabled,
        autoResumeListening: settings.autoResumeListening,
        activationFeedbackEnabled: settings.activationFeedbackEnabled,
      );

      _emit(
        WakeWordEngineEvent.configurationChanged(
          configuration: _configuration!,
        ),
      );

      return WakeWordEngineResult.success(
        message: 'Wake-word settings loaded.',
      );
    } catch (_) {
      return _failure(
        WakeWordEngineStatus.settingsUnavailable,
        'Unable to read wake-word settings.',
        errorCode: 'WAKE_WORD_SETTINGS_LOAD_FAILED',
      );
    }
  }

  // ==========================================================================
  // MICROPHONE PERMISSION
  // ==========================================================================

  /// Checks Android microphone permission.
  ///
  /// This method does not display a permission dialog.
  Future<WakeWordEngineResult> checkMicrophonePermission() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    try {
      final result = await _nativeBridge.checkPermission(
        permissionId: 'microphone',
      );

      if (!result.isSuccess || result.data == null) {
        return _failure(
          WakeWordEngineStatus.permissionCheckFailed,
          result.message ?? 'Unable to check microphone permission.',
          errorCode: result.errorCode,
        );
      }

      if (!result.data!.isGranted) {
        return _failure(
          WakeWordEngineStatus.microphonePermissionRequired,
          result.data!.message ??
              'Please grant microphone permission to enable wake-word listening.',
        );
      }

      return WakeWordEngineResult.success(
        message: 'Microphone permission granted.',
      );
    } catch (_) {
      return _failure(
        WakeWordEngineStatus.permissionCheckFailed,
        'Unable to check microphone permission.',
      );
    }
  }

  /// Requests microphone permission.
  ///
  /// Call this from a user-triggered action after explaining the reason.
  Future<WakeWordEngineResult> requestMicrophonePermission() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    try {
      final result = await _nativeBridge.requestPermission(
        permissionId: 'microphone',
      );

      if (!result.isSuccess || result.data == null) {
        return _failure(
          WakeWordEngineStatus.microphonePermissionRequired,
          result.message ?? 'Microphone permission was not granted.',
          errorCode: result.errorCode,
        );
      }

      if (!result.data!.isGranted) {
        return _failure(
          WakeWordEngineStatus.microphonePermissionRequired,
          result.data!.message ?? 'Microphone permission is required.',
        );
      }

      return WakeWordEngineResult.success(
        message: 'Microphone permission granted.',
      );
    } catch (_) {
      return _failure(
        WakeWordEngineStatus.permissionCheckFailed,
        'Unable to request microphone permission.',
      );
    }
  }

  // ==========================================================================
  // START WAKE-WORD SERVICE
  // ==========================================================================

  /// Starts Android's microphone foreground service.
  ///
  /// Requirements:
  /// - Wake-word activation enabled in settings.
  /// - Background listening enabled in settings.
  /// - Microphone permission granted.
  /// - Android foreground microphone service implementation available.
  ///
  /// This method does not assume that the service has detected the phrase.
  Future<WakeWordEngineResult> start() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (_isStarting) {
      return _failure(
        WakeWordEngineStatus.busy,
        'Wake-word service is already starting.',
      );
    }

    if (_isServiceRunning && !_isPaused) {
      return WakeWordEngineResult.success(
        message: 'Wake-word service is already running.',
      );
    }

    if (!_isInitialized) {
      final initialization = await initialize();

      if (!initialization.isSuccess) {
        return initialization;
      }
    }

    _isStarting = true;

    try {
      final configurationResult = await refreshConfiguration();

      if (!configurationResult.isSuccess) {
        return configurationResult;
      }

      final config = _configuration!;

      if (!config.wakeWordEnabled) {
        _setStatus(WakeWordEngineStatus.wakeWordDisabled);

        return _failure(
          WakeWordEngineStatus.wakeWordDisabled,
          'Enable wake-word activation in Kutty settings first.',
        );
      }

      if (!config.backgroundListeningEnabled) {
        _setStatus(WakeWordEngineStatus.backgroundListeningDisabled);

        return _failure(
          WakeWordEngineStatus.backgroundListeningDisabled,
          'Enable background listening in Kutty settings first.',
        );
      }

      _setStatus(WakeWordEngineStatus.checkingPermission);

      final permissionResult = await checkMicrophonePermission();

      if (!permissionResult.isSuccess) {
        _setStatus(WakeWordEngineStatus.microphonePermissionRequired);

        return permissionResult;
      }

      _setStatus(WakeWordEngineStatus.starting);

      final result = await _nativeBridge.startWakeWordService(
        assistantName: config.assistantName,
        wakePhrase: config.wakePhrase,
        languageCode: config.languageCode,
      );

      if (!result.isSuccess) {
        final mappedStatus = _mapNativeFailure(result.status);

        _setStatus(mappedStatus);

        _lastError = result.message;

        _emit(
          WakeWordEngineEvent.error(
            message: result.message ?? 'Unable to start wake-word service.',
            errorCode: result.errorCode,
          ),
        );

        return _failure(
          mappedStatus,
          result.message ?? 'Unable to start wake-word service.',
          errorCode: result.errorCode,
        );
      }

      // Native method success means the start request was accepted.
      // Confirm actual running state from Android before reporting active.
      final syncResult = await synchronizeNativeState();

      if (!syncResult.isSuccess) {
        return syncResult;
      }

      if (!_isServiceRunning) {
        _setStatus(WakeWordEngineStatus.startPending);

        return WakeWordEngineResult.success(
          message:
          'Wake-word service start request was accepted. Waiting for Android service confirmation.',
        );
      }

      _isPaused = false;

      _setStatus(WakeWordEngineStatus.active);

      _emit(
        WakeWordEngineEvent.serviceStarted(
          assistantName: config.assistantName,
          wakePhrase: config.wakePhrase,
        ),
      );

      return WakeWordEngineResult.success(
        message: 'Kutty wake-word service is running.',
      );
    } catch (_) {
      _setStatus(WakeWordEngineStatus.error);

      return _failure(
        WakeWordEngineStatus.error,
        'Unable to start wake-word service.',
        errorCode: 'WAKE_WORD_START_FAILED',
      );
    } finally {
      _isStarting = false;
    }
  }

  // ==========================================================================
  // STOP WAKE-WORD SERVICE
  // ==========================================================================

  /// Stops Android's microphone foreground service.
  ///
  /// This is the method to call when:
  /// - User disables wake-word activation.
  /// - User disables background listening.
  /// - User logs out.
  /// - User deletes their local account.
  /// - The app is shutting down its assistant session.
  Future<WakeWordEngineResult> stop() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (_isStopping) {
      return _failure(
        WakeWordEngineStatus.busy,
        'Wake-word service is already stopping.',
      );
    }

    if (!_isServiceRunning) {
      _isListening = false;
      _isPaused = false;

      _setStatus(WakeWordEngineStatus.idle);

      return WakeWordEngineResult.success(
        message: 'Wake-word service is not running.',
      );
    }

    _isStopping = true;

    try {
      _setStatus(WakeWordEngineStatus.stopping);

      final result = await _nativeBridge.stopWakeWordService();

      if (!result.isSuccess) {
        _setStatus(WakeWordEngineStatus.error);

        return _failure(
          WakeWordEngineStatus.error,
          result.message ?? 'Unable to stop wake-word service.',
          errorCode: result.errorCode,
        );
      }

      // Synchronize rather than assuming Android stopped successfully.
      final syncResult = await synchronizeNativeState();

      if (!syncResult.isSuccess) {
        return syncResult;
      }

      if (_isServiceRunning) {
        _setStatus(WakeWordEngineStatus.stopPending);

        return WakeWordEngineResult.success(
          message:
          'Stop request accepted. Waiting for Android service shutdown.',
        );
      }

      _isListening = false;
      _isPaused = false;

      _setStatus(WakeWordEngineStatus.idle);

      _emit(const WakeWordEngineEvent.serviceStopped());

      return WakeWordEngineResult.success(
        message: 'Wake-word service stopped.',
      );
    } catch (_) {
      _setStatus(WakeWordEngineStatus.error);

      return _failure(
        WakeWordEngineStatus.error,
        'Unable to stop wake-word service.',
        errorCode: 'WAKE_WORD_STOP_FAILED',
      );
    } finally {
      _isStopping = false;
    }
  }

  // ==========================================================================
  // PAUSE
  // ==========================================================================

  /// Temporarily pauses wake-word microphone listening.
  ///
  /// The foreground service may remain alive while paused.
  Future<WakeWordEngineResult> pause() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (!_isServiceRunning) {
      return _failure(
        WakeWordEngineStatus.notRunning,
        'Wake-word service is not running.',
      );
    }

    if (_isPaused) {
      return WakeWordEngineResult.success(
        message: 'Wake-word listening is already paused.',
      );
    }

    try {
      final result = await _nativeBridge.pauseWakeWordListening();

      if (!result.isSuccess) {
        return _failure(
          _mapNativeFailure(result.status),
          result.message ?? 'Unable to pause wake-word listening.',
          errorCode: result.errorCode,
        );
      }

      _isPaused = true;
      _isListening = false;

      _setStatus(WakeWordEngineStatus.paused);

      _emit(const WakeWordEngineEvent.paused());

      return WakeWordEngineResult.success(
        message: 'Wake-word listening paused.',
      );
    } catch (_) {
      return _failure(
        WakeWordEngineStatus.error,
        'Unable to pause wake-word listening.',
      );
    }
  }

  // ==========================================================================
  // RESUME
  // ==========================================================================

  /// Resumes a previously paused wake-word service.
  Future<WakeWordEngineResult> resume() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (!_isServiceRunning) {
      // A stopped service must be started through start(), which performs
      // the complete settings and permission checks.
      return start();
    }

    if (!_isPaused) {
      return WakeWordEngineResult.success(
        message: 'Wake-word listening is already active.',
      );
    }

    final configurationResult = await refreshConfiguration();

    if (!configurationResult.isSuccess) {
      return configurationResult;
    }

    final config = _configuration!;

    if (!config.wakeWordEnabled || !config.backgroundListeningEnabled) {
      return _failure(
        WakeWordEngineStatus.wakeWordDisabled,
        'Wake-word and background listening must be enabled to resume.',
      );
    }

    final permissionResult = await checkMicrophonePermission();

    if (!permissionResult.isSuccess) {
      return permissionResult;
    }

    try {
      final result = await _nativeBridge.resumeWakeWordListening();

      if (!result.isSuccess) {
        return _failure(
          _mapNativeFailure(result.status),
          result.message ?? 'Unable to resume wake-word listening.',
          errorCode: result.errorCode,
        );
      }

      _isPaused = false;

      await synchronizeNativeState();

      if (_isServiceRunning && !_isPaused) {
        _setStatus(WakeWordEngineStatus.active);
      }

      _emit(const WakeWordEngineEvent.resumed());

      return WakeWordEngineResult.success(
        message: 'Wake-word listening resumed.',
      );
    } catch (_) {
      return _failure(
        WakeWordEngineStatus.error,
        'Unable to resume wake-word listening.',
      );
    }
  }

  // ==========================================================================
  // APP LIFECYCLE
  // ==========================================================================

  /// Call this when the app returns to the foreground.
  ///
  /// Automatically resumes only when the user has enabled
  /// autoResumeListening and the wake-word service is still running.
  ///
  /// This method does not silently start a service that the user stopped.
  Future<WakeWordEngineResult> onAppResumed() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    final configurationResult = await refreshConfiguration();

    if (!configurationResult.isSuccess) {
      return configurationResult;
    }

    final config = _configuration!;

    if (!config.autoResumeListening) {
      return WakeWordEngineResult.success(
        message: 'Automatic wake-word resume is disabled.',
      );
    }

    if (!_isServiceRunning || !_isPaused) {
      return WakeWordEngineResult.success(
        message: 'No paused wake-word service needs resuming.',
      );
    }

    return resume();
  }

  /// Call when the app goes to the background.
  ///
  /// Does not automatically stop the foreground service. Android owns
  /// the foreground microphone service lifecycle.
  Future<WakeWordEngineResult> onAppPaused() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    return WakeWordEngineResult.success(
      message: 'Wake-word service lifecycle remains managed by Android.',
    );
  }

  // ==========================================================================
  // SYNCHRONIZE ANDROID STATE
  // ==========================================================================

  /// Reads the actual wake-word service state from Android.
  ///
  /// This is useful after app restart, service start, pause or resume.
  Future<WakeWordEngineResult> synchronizeNativeState() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    try {
      final result = await _nativeBridge.getListeningState();

      if (!result.isSuccess || result.data == null) {
        return _failure(
          _mapNativeFailure(result.status),
          result.message ?? 'Unable to retrieve Android listening state.',
          errorCode: result.errorCode,
        );
      }

      final state = result.data!;

      _isServiceRunning = state.isServiceRunning;
      _isListening = state.isListening;

      // A running service that is not currently listening may be paused.
      _isPaused = state.isServiceRunning && !state.isListening;

      _emit(
        WakeWordEngineEvent.stateChanged(
          isServiceRunning: _isServiceRunning,
          isListening: _isListening,
          isPaused: _isPaused,
        ),
      );

      return WakeWordEngineResult.success(
        message: 'Android listening state synchronized.',
      );
    } catch (_) {
      return _failure(
        WakeWordEngineStatus.error,
        'Unable to synchronize Android listening state.',
      );
    }
  }

  // ==========================================================================
  // UPDATE NATIVE WAKE PHRASE
  // ==========================================================================

  /// Pushes the saved wake phrase to the native service.
  ///
  /// This only updates native configuration. It does not train a model.
  ///
  /// The native service must support the selected phrase.
  Future<WakeWordEngineResult> updateNativeConfiguration() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    final configurationResult = await refreshConfiguration();

    if (!configurationResult.isSuccess) {
      return configurationResult;
    }

    if (!_isServiceRunning) {
      return WakeWordEngineResult.success(
        message:
        'Wake-word configuration saved. It will be applied when the service starts.',
      );
    }

    try {
      // NativeBridgeService currently exposes startWakeWordService()
      // with the assistant name, wake phrase and language.
      //
      // Restarting through the existing API applies the new configuration.
      final stopResult = await stop();

      if (!stopResult.isSuccess) {
        return stopResult;
      }

      return start();
    } catch (_) {
      return _failure(
        WakeWordEngineStatus.error,
        'Unable to apply the updated wake-word configuration.',
      );
    }
  }

  // ==========================================================================
  // NATIVE EVENT HANDLING
  // ==========================================================================

  void _handleNativeEvent(NativeBridgeEvent event) {
    if (_isDisposed) return;

    switch (event.type) {
      case NativeEventType.wakeWordDetected:
        _handleWakeWordDetected(event.data);
        break;

      case NativeEventType.wakeWordInitialized:
      // Detector initialization is separate from service/listening state.
        break;

      case NativeEventType.wakeWordListeningStarted:
        _isServiceRunning = true;
        _isListening = true;
        _isPaused = false;
        _setStatus(WakeWordEngineStatus.active);
        _emit(
          WakeWordEngineEvent.serviceStarted(
            assistantName: assistantName,
            wakePhrase: wakePhrase,
          ),
        );
        break;

      case NativeEventType.wakeWordListeningStopped:
        _isListening = false;
        if (_isServiceRunning) {
          _isPaused = true;
          _setStatus(WakeWordEngineStatus.paused);
        } else {
          _isPaused = false;
          _setStatus(WakeWordEngineStatus.idle);
        }
        break;

      case NativeEventType.wakeWordStatusChanged:
      case NativeEventType.listeningStateChanged:
        _handleListeningStateChanged(event.data);
        break;

      case NativeEventType.wakeWordError:
      case NativeEventType.serviceError:
        _handleServiceError(event.data);
        break;

    // Informational lifecycle events. Service readiness alone does not
    // prove that the microphone is actively listening; that state is
    // updated by wakeWordListeningStarted/listening-state events.
      case NativeEventType.wakeWordServiceReady:
      case NativeEventType.microphoneHandoverCompleted:
        break;

      case NativeEventType.listeningStarted:
        _isServiceRunning = true;
        _isListening = true;
        _isPaused = false;
        _setStatus(WakeWordEngineStatus.active);
        _emit(WakeWordEngineEvent.serviceStarted());
        break;

      case NativeEventType.listeningStopped:
        _isServiceRunning = false;
        _isListening = false;
        _isPaused = false;
        _setStatus(WakeWordEngineStatus.idle);
        _emit(const WakeWordEngineEvent.serviceStopped());
        break;

      case NativeEventType.foregroundServiceStarted:
        _isServiceRunning = true;
        _emit(const WakeWordEngineEvent.foregroundServiceStarted());
        break;

      case NativeEventType.foregroundServiceStopped:
        _isServiceRunning = false;
        _isListening = false;
        _isPaused = false;
        _setStatus(WakeWordEngineStatus.idle);
        _emit(const WakeWordEngineEvent.foregroundServiceStopped());
        break;

    // Activation and speaker events are consumed by the provider and
    // speaker-verification workflow. Detection alone never activates Kutty.
      case NativeEventType.assistantActivated:
      case NativeEventType.assistantActivationRejected:
      case NativeEventType.speakerRejected:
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

      // These events belong to speech, TTS, or other assistant services.
      case NativeEventType.ttsStarted:
      case NativeEventType.ttsProgress:
      case NativeEventType.ttsCompleted:
      case NativeEventType.ttsError:
      case NativeEventType.ttsStopped:
      case NativeEventType.ttsLanguageChanged:
      case NativeEventType.ttsVoiceChanged:
      case NativeEventType.speechStarted:
      case NativeEventType.speechRecognized:
      case NativeEventType.speechError:
      case NativeEventType.commandReceived:
      case NativeEventType.notificationReceived:
      case NativeEventType.bluetoothStateChanged:
      case NativeEventType.callStateChanged:
      case NativeEventType.flashlightStateChanged:
      case NativeEventType.permissionChanged:
      case NativeEventType.unknown:
        break;
    }
  }

  void _handleWakeWordDetected(Map<String, dynamic> data) {
    final detectedPhrase =
        _stringValue(data, 'wakePhrase') ??
            _stringValue(data, 'phrase') ??
            _configuration?.wakePhrase ??
            'Hey Kutty';

    final detectedAssistant =
        _stringValue(data, 'assistantName') ??
            _configuration?.assistantName ??
            'Kutty';

    // Ignore events when wake-word activation is disabled.
    if (!isEnabled || !isBackgroundListeningEnabled) {
      return;
    }

    _lastWakeWordDetectedAt = DateTime.now();

    _emit(
      WakeWordEngineEvent.wakeWordDetected(
        assistantName: detectedAssistant,
        wakePhrase: detectedPhrase,
        detectedAt: _lastWakeWordDetectedAt!,
        activationFeedbackEnabled: activationFeedbackEnabled,
      ),
    );

    // The wake-word engine does not start command execution.
    // VoiceAssistantProvider should respond to this event and start
    // SpeechEngine for the user's actual command.
  }

  void _handleListeningStateChanged(Map<String, dynamic> data) {
    // Some native versions publish the state directly; newer versions
    // wrap it in a "status" object. Support both payload shapes.
    final nestedStatus = data['status'];
    final status = nestedStatus is Map
        ? Map<String, dynamic>.from(nestedStatus)
        : data;

    _isServiceRunning = status['isServiceRunning'] == true;

    _isListening = status['isListening'] == true;

    _isPaused =
        status['isPaused'] == true || (_isServiceRunning && !_isListening);

    if (_isPaused) {
      _setStatus(WakeWordEngineStatus.paused);
    } else if (_isListening) {
      _setStatus(WakeWordEngineStatus.active);
    } else {
      _setStatus(WakeWordEngineStatus.idle);
    }

    _emit(
      WakeWordEngineEvent.stateChanged(
        isServiceRunning: _isServiceRunning,
        isListening: _isListening,
        isPaused: _isPaused,
      ),
    );
  }

  void _handleServiceError(Map<String, dynamic> data) {
    final message =
        _stringValue(data, 'message') ??
            'The Android wake-word service reported an error.';

    final errorCode = _stringValue(data, 'errorCode');

    _lastError = message;

    _setStatus(WakeWordEngineStatus.error);

    _emit(WakeWordEngineEvent.error(message: message, errorCode: errorCode));
  }

  // ==========================================================================
  // CLEANUP
  // ==========================================================================

  /// Stops the wake-word service and releases this engine's resources.
  ///
  /// NativeBridgeService may be shared with other features, so this method
  /// does not dispose it or stop its shared EventChannel.
  Future<void> dispose() async {
    if (_isDisposed) return;

    try {
      if (_isServiceRunning) {
        await stop();
      }
    } catch (_) {
      // Continue cleanup.
    }

    await _nativeEventSubscription?.cancel();

    _nativeEventSubscription = null;

    _isInitialized = false;
    _isServiceRunning = false;
    _isListening = false;
    _isPaused = false;

    _isDisposed = true;

    await _eventController.close();
  }

  // ==========================================================================
  // INTERNAL HELPERS
  // ==========================================================================

  String? _stringValue(Map<String, dynamic> data, String key) {
    final value = data[key];

    if (value == null) return null;

    final text = value.toString().trim();

    return text.isEmpty ? null : text;
  }

  WakeWordEngineStatus _mapNativeFailure(NativeBridgeStatus status) {
    switch (status) {
      case NativeBridgeStatus.success:
        return WakeWordEngineStatus.idle;

      case NativeBridgeStatus.unsupportedPlatform:
        return WakeWordEngineStatus.unsupportedPlatform;

      case NativeBridgeStatus.notImplemented:
        return WakeWordEngineStatus.nativeImplementationMissing;

      case NativeBridgeStatus.permissionDenied:
        return WakeWordEngineStatus.microphonePermissionRequired;

      case NativeBridgeStatus.accessRequired:
        return WakeWordEngineStatus.specialAccessRequired;

      case NativeBridgeStatus.invalidArguments:
        return WakeWordEngineStatus.invalidConfiguration;

      case NativeBridgeStatus.notAvailable:
        return WakeWordEngineStatus.serviceUnavailable;

      case NativeBridgeStatus.cancelled:
        return WakeWordEngineStatus.cancelled;

      case NativeBridgeStatus.timeout:
        return WakeWordEngineStatus.timeout;

      case NativeBridgeStatus.error:
        return WakeWordEngineStatus.error;
    }
  }

  void _setStatus(WakeWordEngineStatus status) {
    _status = status;

    _emit(WakeWordEngineEvent.statusChanged(status));
  }

  void _emit(WakeWordEngineEvent event) {
    if (!_isDisposed && !_eventController.isClosed) {
      _eventController.add(event);
    }
  }

  WakeWordEngineResult _failure(
      WakeWordEngineStatus status,
      String message, {
        String? errorCode,
      }) {
    _lastError = message;

    _emit(WakeWordEngineEvent.error(message: message, errorCode: errorCode));

    return WakeWordEngineResult.failure(
      status: status,
      message: message,
      errorCode: errorCode,
    );
  }

  WakeWordEngineResult _disposedResult() {
    return WakeWordEngineResult.failure(
      status: WakeWordEngineStatus.disposed,
      message: 'Wake-word engine is no longer available.',
    );
  }
}

// ============================================================================
// WAKE-WORD CONFIGURATION
// ============================================================================

@immutable
class WakeWordConfiguration {
  const WakeWordConfiguration({
    required this.assistantName,
    required this.wakePhrase,
    required this.languageCode,
    required this.wakeWordEnabled,
    required this.backgroundListeningEnabled,
    required this.autoResumeListening,
    required this.activationFeedbackEnabled,
  });

  final String assistantName;
  final String wakePhrase;
  final String languageCode;

  final bool wakeWordEnabled;
  final bool backgroundListeningEnabled;
  final bool autoResumeListening;
  final bool activationFeedbackEnabled;
}

// ============================================================================
// ENGINE CONFIGURATION
// ============================================================================

@immutable
class WakeWordEngineConfig {
  const WakeWordEngineConfig({this.maximumWakePhraseLength = 100});

  final int maximumWakePhraseLength;
}

// ============================================================================
// ENGINE STATUS
// ============================================================================

enum WakeWordEngineStatus {
  idle,
  initializing,
  checkingPermission,
  starting,
  startPending,
  active,
  paused,
  stopping,
  stopPending,
  wakeWordDisabled,
  backgroundListeningDisabled,
  microphonePermissionRequired,
  permissionCheckFailed,
  specialAccessRequired,
  settingsUnavailable,
  invalidConfiguration,
  unsupportedPlatform,
  nativeImplementationMissing,
  serviceUnavailable,
  notRunning,
  busy,
  timeout,
  cancelled,
  error,
  disposed,
}

// ============================================================================
// ENGINE RESULT
// ============================================================================

@immutable
class WakeWordEngineResult {
  const WakeWordEngineResult({
    required this.status,
    required this.message,
    this.errorCode,
  });

  final WakeWordEngineStatus status;
  final String message;
  final String? errorCode;

  bool get isSuccess =>
      status == WakeWordEngineStatus.idle ||
          status == WakeWordEngineStatus.active ||
          status == WakeWordEngineStatus.paused ||
          status == WakeWordEngineStatus.startPending ||
          status == WakeWordEngineStatus.stopPending;

  bool get isFailure => !isSuccess;

  factory WakeWordEngineResult.success({required String message}) {
    return WakeWordEngineResult(
      status: WakeWordEngineStatus.active,
      message: message,
    );
  }

  factory WakeWordEngineResult.failure({
    required WakeWordEngineStatus status,
    required String message,
    String? errorCode,
  }) {
    return WakeWordEngineResult(
      status: status,
      message: message,
      errorCode: errorCode,
    );
  }
}

// ============================================================================
// ENGINE EVENTS
// ============================================================================

enum WakeWordEngineEventType {
  statusChanged,
  configurationChanged,
  serviceStarted,
  serviceStopped,
  foregroundServiceStarted,
  foregroundServiceStopped,
  wakeWordDetected,
  paused,
  resumed,
  stateChanged,
  error,
}

@immutable
class WakeWordEngineEvent {
  const WakeWordEngineEvent({
    required this.type,
    this.status,
    this.configuration,
    this.assistantName,
    this.wakePhrase,
    this.detectedAt,
    this.activationFeedbackEnabled,
    this.isServiceRunning,
    this.isListening,
    this.isPaused,
    this.message,
    this.errorCode,
  });

  final WakeWordEngineEventType type;

  final WakeWordEngineStatus? status;

  final WakeWordConfiguration? configuration;

  final String? assistantName;
  final String? wakePhrase;

  final DateTime? detectedAt;
  final bool? activationFeedbackEnabled;

  final bool? isServiceRunning;
  final bool? isListening;
  final bool? isPaused;

  final String? message;
  final String? errorCode;

  factory WakeWordEngineEvent.statusChanged(WakeWordEngineStatus status) {
    return WakeWordEngineEvent(
      type: WakeWordEngineEventType.statusChanged,
      status: status,
    );
  }

  factory WakeWordEngineEvent.configurationChanged({
    required WakeWordConfiguration configuration,
  }) {
    return WakeWordEngineEvent(
      type: WakeWordEngineEventType.configurationChanged,
      configuration: configuration,
    );
  }

  factory WakeWordEngineEvent.serviceStarted({
    String? assistantName,
    String? wakePhrase,
  }) {
    return WakeWordEngineEvent(
      type: WakeWordEngineEventType.serviceStarted,
      assistantName: assistantName,
      wakePhrase: wakePhrase,
    );
  }

  const WakeWordEngineEvent.serviceStopped()
      : this(type: WakeWordEngineEventType.serviceStopped);

  const WakeWordEngineEvent.foregroundServiceStarted()
      : this(type: WakeWordEngineEventType.foregroundServiceStarted);

  const WakeWordEngineEvent.foregroundServiceStopped()
      : this(type: WakeWordEngineEventType.foregroundServiceStopped);

  factory WakeWordEngineEvent.wakeWordDetected({
    required String assistantName,
    required String wakePhrase,
    required DateTime detectedAt,
    required bool activationFeedbackEnabled,
  }) {
    return WakeWordEngineEvent(
      type: WakeWordEngineEventType.wakeWordDetected,
      assistantName: assistantName,
      wakePhrase: wakePhrase,
      detectedAt: detectedAt,
      activationFeedbackEnabled: activationFeedbackEnabled,
    );
  }

  const WakeWordEngineEvent.paused()
      : this(type: WakeWordEngineEventType.paused);

  const WakeWordEngineEvent.resumed()
      : this(type: WakeWordEngineEventType.resumed);

  factory WakeWordEngineEvent.stateChanged({
    required bool isServiceRunning,
    required bool isListening,
    required bool isPaused,
  }) {
    return WakeWordEngineEvent(
      type: WakeWordEngineEventType.stateChanged,
      isServiceRunning: isServiceRunning,
      isListening: isListening,
      isPaused: isPaused,
    );
  }

  factory WakeWordEngineEvent.error({
    required String message,
    String? errorCode,
  }) {
    return WakeWordEngineEvent(
      type: WakeWordEngineEventType.error,
      message: message,
      errorCode: errorCode,
    );
  }
}

