import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../services/native_bridge_service.dart';

/// Current wake-word detector and listening state shown by the UI.
@immutable
class WakeWordState {
  const WakeWordState({
    this.assistantName = 'Kutty',
    this.wakePhrase = 'Hey Kutty',
    this.languageCode = 'en',
    this.isInitialized = false,
    this.isListening = false,
    this.isServiceRunning = false,
    this.isWakeWordEnabled = false,
    this.isBusy = false,
    this.isAssistantActivated = false,
    this.isSpeakerVerified = false, // Legacy UI compatibility only; never gates activation.
    this.message,
    this.errorCode,
    this.lastDetectedAt,
  });

  final String assistantName;
  final String wakePhrase;
  final String languageCode;
  final bool isInitialized;
  final bool isListening;
  final bool isServiceRunning;
  final bool isWakeWordEnabled;
  final bool isBusy;
  final bool isAssistantActivated;
  final bool isSpeakerVerified;
  final String? message;
  final String? errorCode;
  final DateTime? lastDetectedAt;

  bool get hasError => errorCode != null;

  WakeWordState copyWith({
    String? assistantName,
    String? wakePhrase,
    String? languageCode,
    bool? isInitialized,
    bool? isListening,
    bool? isServiceRunning,
    bool? isWakeWordEnabled,
    bool? isBusy,
    bool? isAssistantActivated,
    bool? isSpeakerVerified,
    String? message,
    String? errorCode,
    DateTime? lastDetectedAt,
    bool clearMessage = false,
    bool clearError = false,
    bool clearLastDetectedAt = false,
  }) {
    return WakeWordState(
      assistantName: assistantName ?? this.assistantName,
      wakePhrase: wakePhrase ?? this.wakePhrase,
      languageCode: languageCode ?? this.languageCode,
      isInitialized: isInitialized ?? this.isInitialized,
      isListening: isListening ?? this.isListening,
      isServiceRunning: isServiceRunning ?? this.isServiceRunning,
      isWakeWordEnabled: isWakeWordEnabled ?? this.isWakeWordEnabled,
      isBusy: isBusy ?? this.isBusy,
      isAssistantActivated: isAssistantActivated ?? this.isAssistantActivated,
      isSpeakerVerified: false,
      message: clearMessage ? null : (message ?? this.message),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      lastDetectedAt:
      clearLastDetectedAt ? null : (lastDetectedAt ?? this.lastDetectedAt),
    );
  }

  factory WakeWordState.fromNativeMap(
      Map<String, dynamic> map, {
        WakeWordState? fallback,
      }) {
    final base = fallback ?? const WakeWordState();
    return base.copyWith(
      assistantName: _stringValue(map['assistantName']) ?? base.assistantName,
      wakePhrase: _stringValue(map['wakePhrase']) ?? base.wakePhrase,
      languageCode: _stringValue(map['languageCode']) ?? base.languageCode,
      isInitialized: _boolValue(
        map,
        const ['isInitialized', 'initialized', 'detectorInitialized'],
        fallback: base.isInitialized,
      ),
      isListening: _boolValue(
        map,
        const [
          'isListening',
          'listening',
          'wakeWordListening',
          'wakeWordListeningActive',
          'backgroundWakeRecognitionActive',
          'textWakeRecognitionActive',
          'textRecognitionActive',
          'continuousListening',
        ],
        fallback: base.isListening,
      ),
      isServiceRunning: _boolValue(
        map,
        const [
          'isServiceRunning',
          'serviceRunning',
          'voiceServiceRunning',
          'foregroundStarted',
        ],
        fallback: base.isServiceRunning,
      ),
      isWakeWordEnabled: _boolValue(
        map,
        const [
          'isWakeWordEnabled',
          'wakeWordEnabled',
          'wakeWordListening',
          'wakeWordListeningActive',
          'backgroundWakeRecognitionActive',
          'textWakeRecognitionActive',
          'enabled',
        ],
        // If native status explicitly reports listening, that is stronger
        // evidence than a stale local enabled flag.
        fallback: base.isWakeWordEnabled,
      ),
      isAssistantActivated: _boolValue(
        map,
        const ['isAssistantActivated', 'assistantActivated'],
        fallback: base.isAssistantActivated,
      ),
      message: _stringValue(map['message']) ?? base.message,
      errorCode: _stringValue(map['errorCode']) ?? base.errorCode,
    );
  }

  static bool _boolValue(
      Map<String, dynamic> map,
      List<String> keys, {
        required bool fallback,
      }) {
    for (final key in keys) {
      final value = map[key];
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value is String) {
        final normalized = value.toLowerCase().trim();
        if (normalized == 'true' || normalized == '1') return true;
        if (normalized == 'false' || normalized == '0') return false;
      }
    }
    return fallback;
  }

  static String? _stringValue(Object? value) {
    if (value == null) return null;
    final result = value.toString().trim();
    return result.isEmpty ? null : result;
  }
}

/// Controls the native Sherpa wake-phrase detector and its listening state.
///
/// Android's foreground service owns microphone capture and sends PCM audio to
/// the native wake-word pipeline. Dart does not capture audio or infer speaker
/// verification from transcripts. The same NativeBridgeService instance should
/// be shared with the voice assistant.
class WakeWordService extends ChangeNotifier {
  WakeWordService({
    required this.nativeBridge,
    String assistantName = 'Kutty',
    String wakePhrase = 'Hey Kutty',
    String languageCode = 'en',
  }) : _state = WakeWordState(
    assistantName: assistantName,
    wakePhrase: wakePhrase,
    languageCode: languageCode,
  );

  final NativeBridgeService nativeBridge;

  WakeWordState _state;
  WakeWordState get state => _state;

  StreamSubscription<NativeBridgeEvent>? _eventSubscription;
  bool _isDisposed = false;
  bool _operationInProgress = false;
  bool _initializationInProgress = false;
  Future<void>? _initializationFuture;
  int _statusRefreshGeneration = 0;

  /// Subscribe to native events once and retrieve detector status.
  ///
  /// Repeated calls are safe: concurrent callers share the same initialization
  /// future, while later calls refresh the native state instead of returning
  /// with potentially stale Flutter state.
  Future<void> initialize() {
    if (_isDisposed) return Future<void>.value();

    final pending = _initializationFuture;
    if (pending != null) return pending;

    final operation = _initializeInternal();
    _initializationFuture = operation;
    return operation.whenComplete(() {
      if (identical(_initializationFuture, operation)) {
        _initializationFuture = null;
      }
    });
  }

  Future<void> _initializeInternal() async {
    if (_isDisposed) return;
    _initializationInProgress = true;

    try {
      // Subscribe before activating the native EventChannel because native
      // callbacks can arrive as soon as the channel is started.
      _eventSubscription ??= nativeBridge.events.listen(
        _handleNativeEvent,
        onError: (Object error, StackTrace stackTrace) {
          _setError(
            'Wake-word event stream failed: $error',
            'WAKE_WORD_EVENT_STREAM_ERROR',
          );
        },
        onDone: () {
          _eventSubscription = null;
          if (!_isDisposed) {
            _setError(
              'The native wake-word event stream was closed.',
              'WAKE_WORD_EVENT_STREAM_CLOSED',
            );
          }
        },
      );

      final eventResult = await nativeBridge.startListeningToEvents();
      if (_isDisposed) return;

      if (!eventResult.isSuccess) {
        await _eventSubscription?.cancel();
        _eventSubscription = null;
        _setError(
          eventResult.message ?? 'Unable to subscribe to wake-word events.',
          eventResult.errorCode,
        );
        return;
      }

      // Always refresh, including when the stream was already subscribed.
      // This recovers detector/service state after provider recreation or an
      // Android process/service restart.
      await refreshStatus();
    } catch (error, stackTrace) {
      debugPrint('Wake-word event initialization failed: $error\n$stackTrace');
      _setError(
        'Unable to initialize wake-word event handling: $error',
        'WAKE_WORD_INITIALIZATION_ERROR',
      );
    } finally {
      _initializationInProgress = false;
    }
  }

  /// Initializes the native Sherpa wake-phrase pipeline with the requested configuration.
  Future<bool> initializeDetector({
    String? assistantName,
    String? wakePhrase,
    String? languageCode,
  }) async {
    if (_isDisposed) return false;
    await initialize();
    if (_isDisposed || !_canStartOperation()) return false;

    // Avoid reinitializing native wake-phrase recognition when the requested
    // configuration is already active.
    await refreshStatus();
    if (_isDisposed) return false;

    final name = (assistantName ?? _state.assistantName).trim();
    final phrase = (wakePhrase ?? _state.wakePhrase).trim();
    final language = (languageCode ?? _state.languageCode).trim();

    if (name.isEmpty || phrase.isEmpty || language.isEmpty) {
      _setError('Assistant name, wake phrase and language are required.',
          'INVALID_WAKE_WORD_CONFIGURATION');
      return false;
    }

    if (_state.isInitialized &&
        _state.assistantName == name &&
        _state.wakePhrase == phrase &&
        _state.languageCode == language) {
      return true;
    }

    _setBusy(true);
    try {
      final result = await nativeBridge.initializeWakeWordDetector(
        assistantName: name,
        wakePhrase: phrase,
        languageCode: language,
      );
      if (_isDisposed) return false;

      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to initialize the wake-word detector.',
          result.errorCode,
        );
        return false;
      }

      final data = result.data ?? const <String, dynamic>{};
      _state = WakeWordState.fromNativeMap(
        data,
        fallback: _state.copyWith(
          assistantName: name,
          wakePhrase: phrase,
          languageCode: language,
          isInitialized: true,
          isListening: false,
          isWakeWordEnabled: false,
          clearMessage: true,
          clearError: true,
        ),
      ).copyWith(
        isInitialized: true,
        message: result.message ?? 'Wake-phrase recognition initialized.',
        clearError: true,
      );
      _notify();
      return true;
    } finally {
      _setBusy(false);
    }
  }

  /// Starts native PCM-based background wake-word detection.
  ///
  /// Android's foreground service owns the microphone. Sherpa detects the
  /// configured phrase. A successful exact phrase match is sufficient to
  /// activate the assistant; no enrolled-speaker check is performed.
  Future<bool> startListening() async {
    if (_isDisposed) return false;

    // Make sure the EventChannel is attached before native startup, then use
    // Android status as the source of truth for detector initialization.
    await initialize();
    if (_isDisposed) return false;
    await refreshStatus();
    if (_isDisposed) return false;

    if (_state.isListening && _state.isServiceRunning) {
      return true;
    }

    if (!_state.isInitialized) {
      final initialized = await initializeDetector();
      if (_isDisposed || !initialized) return false;
    }
    if (!_canStartOperation()) return false;

    _setBusy(true);
    var succeeded = false;
    try {
      final result = await nativeBridge.startWakeWordListening();
      if (_isDisposed) return false;
      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to start wake-word listening.',
          result.errorCode,
        );
        return false;
      }

      // NativeBridgeResult<void> has no data payload. Keep the current
      // confirmed listening state until Android status/event confirms a change.
      _state = _state.copyWith(
        message: result.message ??
            'Wake-word start requested; waiting for native listening confirmation.',
        clearError: true,
      );
      _notify();
      succeeded = true;
    } catch (error, stackTrace) {
      debugPrint('Wake-word start failed: $error\n$stackTrace');
      _setError(
        'Unable to start wake-word listening: $error',
        'WAKE_WORD_START_ERROR',
      );
    } finally {
      _setBusy(false);
    }

    if (succeeded) {
      await refreshStatus();
      if (!_isDisposed &&
          !(_state.isListening && _state.isServiceRunning)) {
        _setError(
          'Android accepted the wake-word start request, but the foreground service and detector state were not confirmed.',
          'WAKE_WORD_LISTENING_UNCONFIRMED',
        );
        return false;
      }
    }
    return succeeded;
  }

  /// Stops wake-word detection without disposing the detector or profile.
  Future<bool> stopListening() async {
    if (_isDisposed || !_canStartOperation()) return false;
    if (!_state.isListening &&
        !_state.isWakeWordEnabled &&
        !_state.isServiceRunning) {
      await refreshStatus();
      return !_isDisposed &&
          !_state.isListening &&
          !_state.isWakeWordEnabled &&
          !_state.isServiceRunning;
    }

    _setBusy(true);
    var succeeded = false;
    try {
      final result = await nativeBridge.stopWakeWordListening();
      if (_isDisposed) return false;
      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to stop wake-word listening.',
          result.errorCode,
        );
        return false;
      }

      // The stop command has succeeded, so clear the local listening flags.
      // A subsequent native status refresh remains the source of truth.
      _state = _state.copyWith(
        isAssistantActivated: false,
        message: result.message ??
            'Wake-word stop requested; checking native status.',
        clearError: true,
      );
      _notify();
      succeeded = true;
    } catch (error, stackTrace) {
      debugPrint('Wake-word stop failed: $error\n$stackTrace');
      _setError(
        'Unable to stop wake-word listening: $error',
        'WAKE_WORD_STOP_ERROR',
      );
    } finally {
      _setBusy(false);
    }

    if (succeeded) await refreshStatus();
    return succeeded;
  }

  /// Updates local settings and asks Android to apply the configuration.
  ///
  /// Updates the configured native wake phrase. Flutter state changes only
  /// after Android confirms that the configuration was applied.
  Future<bool> updateConfiguration({
    required String assistantName,
    required String wakePhrase,
    required String languageCode,
  }) async {
    if (!_canStartOperation()) return false;

    final name = assistantName.trim();
    final phrase = wakePhrase.trim();
    final language = languageCode.trim();

    if (name.isEmpty || phrase.isEmpty || language.isEmpty) {
      _setError('Assistant name, wake phrase and language are required.',
          'INVALID_WAKE_WORD_CONFIGURATION');
      return false;
    }

    _setBusy(true);
    try {
      final result = await nativeBridge.updateWakeWordConfiguration(
        assistantName: name,
        wakePhrase: phrase,
        languageCode: language,
      );

      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to update wake-word configuration.',
          result.errorCode,
        );
        return false;
      }

      _state = _state.copyWith(
        assistantName: name,
        wakePhrase: phrase,
        languageCode: language,
        message: result.message ?? 'Wake-word configuration updated.',
        clearError: true,
      );
      _notify();
      return true;
    } finally {
      _setBusy(false);
    }
  }

  /// Reads detector and foreground-service status from Android.
  Future<bool> refreshStatus() async {
    if (_isDisposed || _operationInProgress) return false;
    final generation = ++_statusRefreshGeneration;
    _operationInProgress = true;
    _state = _state.copyWith(isBusy: true);
    _notify();

    try {
      final result = await nativeBridge.getWakeWordStatus();
      if (_isDisposed || generation != _statusRefreshGeneration) return false;
      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to retrieve wake-word status.',
          result.errorCode,
        );
        return false;
      }

      final status = result.data ?? const <String, dynamic>{};
      _state = WakeWordState.fromNativeMap(status, fallback: _state);
      if (status['errorCode'] == null && status['code'] == null) {
        _state = _state.copyWith(clearError: true);
      }
      _notify();
      return true;
    } catch (error, stackTrace) {
      debugPrint('Wake-word status refresh failed: $error\n$stackTrace');
      _setError(
        'Unable to retrieve wake-word status: $error',
        'WAKE_WORD_STATUS_ERROR',
      );
      return false;
    } finally {
      _operationInProgress = false;
      if (!_isDisposed) {
        _state = _state.copyWith(isBusy: false);
        _notify();
      }
    }
  }

  void _handleNativeEvent(NativeBridgeEvent event) {
    if (_isDisposed) return;

    final data = event.data;
    switch (event.type) {
      case NativeEventType.wakeWordInitialized:
        _state = WakeWordState.fromNativeMap(data, fallback: _state).copyWith(
          isInitialized: true,
          message: _readMessage(data) ?? 'Wake-phrase recognition initialized.',
          clearError: true,
        );
        _notify();
        break;

      case NativeEventType.wakeWordListeningStarted:
        _state = WakeWordState.fromNativeMap(data, fallback: _state).copyWith(
          isListening: true,
          isServiceRunning: _readBool(
            data,
            const [
              'isServiceRunning',
              'serviceRunning',
              'voiceServiceRunning',
              'foregroundStarted',
            ],
          ) ??
              true,
          isWakeWordEnabled: true,
          message: _readMessage(data) ?? 'Background wake-phrase recognition started.',
          clearError: true,
        );
        _notify();
        break;

      case NativeEventType.wakeWordListeningStopped:
        _state = WakeWordState.fromNativeMap(data, fallback: _state).copyWith(
          isListening: false,
          isWakeWordEnabled: false,
          isServiceRunning: _readBool(
            data,
            const [
              'isServiceRunning',
              'serviceRunning',
              'voiceServiceRunning',
              'foregroundStarted',
            ],
          ) ??
              _state.isServiceRunning,
          isAssistantActivated: false,
          message: _readMessage(data) ?? 'Background wake-phrase recognition stopped.',
        );
        _notify();
        break;

      case NativeEventType.wakeWordDetected:
      // Detection does not itself prove that the foreground service stopped.
      // Retain the last confirmed listening state unless native says otherwise.
        _state = WakeWordState.fromNativeMap(data, fallback: _state).copyWith(
          lastDetectedAt: event.timestamp,
          isAssistantActivated: false,
          message: _readMessage(data) ?? 'Wake phrase detected.',
          clearError: true,
        );
        _notify();
        break;

      case NativeEventType.assistantActivated:
        final wakeWordMatched = _readBool(
          data,
          const ['wakeWordMatched', 'wakePhraseMatched'],
        ) == true;

        // Sherpa's exact wake-phrase match is the only activation criterion.
        // Microphone-release handover is coordinated by the speech/provider
        // layer; this service only reflects the native activation event.
        if (wakeWordMatched) {
          _state = WakeWordState.fromNativeMap(data, fallback: _state).copyWith(
            isListening: false,
            isWakeWordEnabled: false,
            isAssistantActivated: true,
            message: _readMessage(data) ??
                'Wake phrase matched. Kutty is activated.',
            clearError: true,
          );
        } else {
          _state = _state.copyWith(
            isAssistantActivated: false,
            message: 'Activation ignored because the native event did not confirm a wake-phrase match.',
            errorCode: 'WAKE_PHRASE_NOT_CONFIRMED',
          );
        }
        _notify();
        break;

      case NativeEventType.assistantActivationRejected:
        _state = WakeWordState.fromNativeMap(data, fallback: _state).copyWith(
          isAssistantActivated: false,
          message: _readMessage(data) ?? 'Wake-phrase activation was rejected.',
          errorCode: _readErrorCode(data) ?? 'WAKE_WORD_ACTIVATION_REJECTED',
        );
        _notify();
        break;

      case NativeEventType.speakerRejected:
      case NativeEventType.speakerVerificationFailed:
      // Legacy events are ignored. Speaker verification is disabled for the
      // current wake-word-only activation flow and must not block activation.
        debugPrint('Ignoring legacy speaker-verification event: ${event.type}');
        break;

      case NativeEventType.wakeWordStatusChanged:
        _state = WakeWordState.fromNativeMap(data, fallback: _state);
        _notify();
        break;

      case NativeEventType.listeningStateChanged:
      // This shared event can describe command recognition as well as
      // wake-word listening. Only update wake-word flags when the payload
      // actually contains a wake-word/service status field.
        final hasWakeStatus = const [
          'wakeWordListening',
          'wakeWordListeningActive',
          'backgroundWakeRecognitionActive',
          'textWakeRecognitionActive',
          'isWakeWordEnabled',
          'wakeWordEnabled',
          'isServiceRunning',
          'serviceRunning',
          'voiceServiceRunning',
          'foregroundStarted',
        ].any(data.containsKey);
        if (hasWakeStatus) {
          _state = WakeWordState.fromNativeMap(data, fallback: _state);
          _notify();
        }
        break;

      case NativeEventType.foregroundServiceStarted:
        _state = _state.copyWith(
          isServiceRunning: true,
          message: _readMessage(data) ?? 'Voice foreground service started.',
          clearError: true,
        );
        _notify();
        break;

      case NativeEventType.foregroundServiceStopped:
        _state = _state.copyWith(
          isServiceRunning: false,
          isListening: false,
          isWakeWordEnabled: false,
          isAssistantActivated: false,
          message: _readMessage(data) ?? 'Voice foreground service stopped.',
        );
        _notify();
        break;

      case NativeEventType.wakeWordError:
        _state = WakeWordState.fromNativeMap(data, fallback: _state).copyWith(
          isListening: _readBool(data, const ['isListening', 'listening']) ?? false,
          isWakeWordEnabled: false,
          message: _readMessage(data) ?? 'Wake-word detection failed.',
          errorCode: _readErrorCode(data) ?? 'WAKE_WORD_ERROR',
        );
        _notify();
        break;

      default:
      // Enrollment, speech and TTS events are handled by their own services.
        break;
    }
  }

  static bool? _readBool(Map<String, dynamic> data, List<String> keys) {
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

  bool _canStartOperation() {
    if (_isDisposed) return false;
    if (_operationInProgress) return false;
    return true;
  }

  void _setBusy(bool value) {
    if (_isDisposed) return;
    _operationInProgress = value;
    _state = _state.copyWith(isBusy: value);
    _notify();
  }

  void _setError(String message, [String? code]) {
    if (_isDisposed) return;
    _state = _state.copyWith(
      message: message,
      errorCode: code,
    );
    _notify();
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  static String? _readMessage(Map<String, dynamic> data) {
    final value = data['message'] ?? data['error'];
    final message = value?.toString().trim();
    return message == null || message.isEmpty ? null : message;
  }

  static String? _readErrorCode(Map<String, dynamic> data) {
    final value = data['errorCode'] ?? data['code'];
    final code = value?.toString().trim();
    return code == null || code.isEmpty ? null : code;
  }

  @override
  void dispose() {
    _isDisposed = true;
    ++_statusRefreshGeneration;
    final subscription = _eventSubscription;
    _eventSubscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}

