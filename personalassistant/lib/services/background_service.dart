import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Current state of Kutty's Android foreground voice service.
enum BackgroundServiceStatus {
  stopped,
  starting,
  running,
  paused,
  stopping,
  unavailable,
  error,
}

/// Events exposed by the native voice EventChannel.
///
/// The Android VoiceChannel currently forwards voice/TTS/recognition events.
/// Background-service lifecycle events are accepted as well when the native
/// service starts emitting them.
enum BackgroundServiceEventType {
  started,
  stopped,
  paused,
  resumed,
  wakeWordDetected,
  wakeWordServiceReady,
  wakeWordStatusChanged,
  wakeWordListeningStopped,
  assistantActivated,
  speakerRejected,
  assistantActivationRejected,
  listeningStarted,
  listeningStopped,
  microphoneError,
  permissionRequired,
  notificationAction,
  serviceError,
  unknown,
}

@immutable
class BackgroundServiceEvent {
  const BackgroundServiceEvent({
    required this.type,
    this.message,
    this.timestamp,
    this.data = const <String, dynamic>{},
  });

  final BackgroundServiceEventType type;
  final String? message;
  final DateTime? timestamp;
  final Map<String, dynamic> data;

  factory BackgroundServiceEvent.fromMap(Map<Object?, Object?> map) {
    final rawType = (map['type'] ?? map['event'] ?? 'unknown')
        .toString()
        .trim();

    final normalizedType = switch (rawType) {
      'serviceStarted' || 'foregroundServiceStarted' => 'started',
      'serviceStopped' || 'foregroundServiceStopped' => 'stopped',
      'servicePaused' => 'paused',
      'serviceResumed' => 'resumed',
      'wake_word_detected' => 'wakeWordDetected',
      'wake_word_service_ready' => 'wakeWordServiceReady',
      'wake_word_status_changed' => 'wakeWordStatusChanged',
      'wake_word_listening_stopped' => 'wakeWordListeningStopped',
      'assistant_activated' => 'assistantActivated',
      'speaker_rejected' => 'speakerRejected',
      'assistant_activation_rejected' => 'assistantActivationRejected',
      'listening_started' => 'listeningStarted',
      'listening_stopped' => 'listeningStopped',
      'microphone_error' => 'microphoneError',
      'permission_required' => 'permissionRequired',
      'notification_action' => 'notificationAction',
      'service_error' => 'serviceError',
      _ => rawType,
    };

    final eventType = BackgroundServiceEventType.values.firstWhere(
          (event) => event.name == normalizedType,
      orElse: () => BackgroundServiceEventType.unknown,
    );

    final rawData = map['data'];
    final data = <String, dynamic>{};

    if (rawData is Map) {
      for (final entry in rawData.entries) {
        data[entry.key.toString()] = entry.value;
      }
    }

    // Preserve additional top-level native fields without overwriting data.
    for (final entry in map.entries) {
      final key = entry.key?.toString();
      if (key != null &&
          key != 'type' &&
          key != 'event' &&
          key != 'message' &&
          key != 'timestamp' &&
          key != 'data') {
        data.putIfAbsent(key, () => entry.value);
      }
    }

    return BackgroundServiceEvent(
      type: eventType,
      message: map['message']?.toString(),
      timestamp: _parseTimestamp(map['timestamp']),
      data: Map<String, dynamic>.unmodifiable(data),
    );
  }

  static DateTime? _parseTimestamp(Object? value) {
    if (value is int) {
      // Native code may send epoch milliseconds or seconds.
      final milliseconds = value < 1000000000000 ? value * 1000 : value;
      return DateTime.fromMillisecondsSinceEpoch(milliseconds);
    }
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}

/// User-approved configuration forwarded to VoiceChannel.
///
/// The current Kotlin VoiceChannel.startBackgroundService implementation
/// initializes WakeWordManager/Sherpa, starts the foreground microphone service,
/// connects PCM audio to the detector, and completes only after the native
/// readiness checks succeed.
@immutable
class BackgroundServiceConfiguration {
  const BackgroundServiceConfiguration({
    this.assistantName = 'Kutty',
    this.wakePhrase = 'Hey Kutty',
    this.languageCode = 'en-IN',
    this.voiceGender = 'male',
    this.speechSpeed = 1.0,
    this.backgroundListeningEnabled = false,
    this.wakeWordEnabled = false,
    this.speechEnabled = true,
    this.notificationTitle = 'Kutty is ready',
    this.notificationContent = 'Background listening is active.',
  });

  final String assistantName;
  final String wakePhrase;
  final String languageCode;
  final String voiceGender;
  final double speechSpeed;
  final bool backgroundListeningEnabled;
  final bool wakeWordEnabled;
  final bool speechEnabled;
  final String notificationTitle;
  final String notificationContent;

  /// Arguments consumed by VoiceChannel.startBackgroundService.
  Map<String, dynamic> toNativeStartArguments() => <String, dynamic>{
    'assistantName': assistantName,
    'wakePhrase': wakePhrase,
  };

  Map<String, dynamic> toMap() => <String, dynamic>{
    'assistantName': assistantName,
    'wakePhrase': wakePhrase,
    'languageCode': languageCode,
    'voiceGender': voiceGender,
    'speechSpeed': speechSpeed,
    'backgroundListeningEnabled': backgroundListeningEnabled,
    'wakeWordEnabled': wakeWordEnabled,
    'speechEnabled': speechEnabled,
    'notificationTitle': notificationTitle,
    'notificationContent': notificationContent,
  };

  BackgroundServiceConfiguration copyWith({
    String? assistantName,
    String? wakePhrase,
    String? languageCode,
    String? voiceGender,
    double? speechSpeed,
    bool? backgroundListeningEnabled,
    bool? wakeWordEnabled,
    bool? speechEnabled,
    String? notificationTitle,
    String? notificationContent,
  }) {
    return BackgroundServiceConfiguration(
      assistantName: assistantName ?? this.assistantName,
      wakePhrase: wakePhrase ?? this.wakePhrase,
      languageCode: languageCode ?? this.languageCode,
      voiceGender: voiceGender ?? this.voiceGender,
      speechSpeed: speechSpeed ?? this.speechSpeed,
      backgroundListeningEnabled:
      backgroundListeningEnabled ?? this.backgroundListeningEnabled,
      wakeWordEnabled: wakeWordEnabled ?? this.wakeWordEnabled,
      speechEnabled: speechEnabled ?? this.speechEnabled,
      notificationTitle: notificationTitle ?? this.notificationTitle,
      notificationContent:
      notificationContent ?? this.notificationContent,
    );
  }
}

@immutable
class BackgroundServiceResult {
  const BackgroundServiceResult({
    required this.success,
    required this.status,
    this.message,
    this.errorCode,
  });

  final bool success;
  final BackgroundServiceStatus status;
  final String? message;
  final String? errorCode;

  factory BackgroundServiceResult.success({
    required BackgroundServiceStatus status,
    String? message,
  }) {
    return BackgroundServiceResult(
      success: true,
      status: status,
      message: message,
    );
  }

  factory BackgroundServiceResult.failure({
    required BackgroundServiceStatus status,
    required String message,
    String? errorCode,
  }) {
    return BackgroundServiceResult(
      success: false,
      status: status,
      message: message,
      errorCode: errorCode,
    );
  }
}

/// Flutter controller for the native Android foreground voice service.
///
/// IMPORTANT NATIVE CONTRACT:
/// - MethodChannel: com.example.personalassistant.kutty/voice
/// - EventChannel:  com.example.personalassistant.kutty/voice_events
/// - startBackgroundService(arguments: assistantName, wakePhrase)
/// - stopBackgroundService()
/// - isVoiceServiceRunning()
/// - getVoiceStatus()
///
/// IMPORTANT: In the current VoiceChannel.kt, startBackgroundService does
/// more than start a notification. It initializes the Sherpa wake-word
/// manager, starts detector processing, attaches it to VoiceForegroundService,
/// and waits for microphone PCM readiness. Do not start a second detector from
/// Dart; that would create competing lifecycle calls.
///
/// `isRunning` means the Android service process is running.
/// `isListening` means native reports the full wake-word audio pipeline ready.
class BackgroundService {
  BackgroundService({
    BackgroundServiceConfiguration? initialConfiguration,
  }) : _configuration =
      initialConfiguration ?? const BackgroundServiceConfiguration();

  static const String methodChannelName =
      'com.example.personalassistant.kutty/voice';
  static const String eventChannelName =
      'com.example.personalassistant.kutty/voice_events';

  static const MethodChannel _methodChannel =
  MethodChannel(methodChannelName);
  static const EventChannel _eventChannel =
  EventChannel(eventChannelName);

  BackgroundServiceConfiguration _configuration;
  BackgroundServiceStatus _status = BackgroundServiceStatus.stopped;

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isOperationInProgress = false;

  StreamSubscription<dynamic>? _nativeEventSubscription;

  final StreamController<BackgroundServiceEvent> _eventController =
  StreamController<BackgroundServiceEvent>.broadcast();

  final ValueNotifier<BackgroundServiceStatus> statusNotifier =
  ValueNotifier<BackgroundServiceStatus>(
    BackgroundServiceStatus.stopped,
  );

  final ValueNotifier<bool> isListeningNotifier =
  ValueNotifier<bool>(false);

  final ValueNotifier<String?> errorNotifier =
  ValueNotifier<String?>(null);

  Stream<BackgroundServiceEvent> get events => _eventController.stream;
  BackgroundServiceStatus get status => _status;
  BackgroundServiceConfiguration get configuration => _configuration;
  bool get isRunning => _status == BackgroundServiceStatus.running;
  bool get isListening => isListeningNotifier.value;
  bool get isPaused => _status == BackgroundServiceStatus.paused;
  bool get isInitialized => _isInitialized;
  bool get isDisposed => _isDisposed;

  Future<BackgroundServiceResult> initialize() async {
    if (_isDisposed) {
      return _failure(
        'BackgroundService has already been disposed.',
        'SERVICE_DISPOSED',
      );
    }

    if (!_isAndroid) {
      _setStatus(BackgroundServiceStatus.unavailable);
      return BackgroundServiceResult.failure(
        status: _status,
        message: 'Background listening is supported only on Android.',
        errorCode: 'UNSUPPORTED_PLATFORM',
      );
    }

    if (_isInitialized) {
      return BackgroundServiceResult.success(
        status: _status,
        message: 'Background service is already initialized.',
      );
    }

    try {
      _listenToNativeEvents();

      final nativeStatus = await _readNativeVoiceStatus();
      final running = nativeStatus?['voiceServiceRunning'] == true;
      _setStatus(
        running
            ? BackgroundServiceStatus.running
            : BackgroundServiceStatus.stopped,
      );
      isListeningNotifier.value = _isWakePipelineReady(nativeStatus);
      _isInitialized = true;

      return BackgroundServiceResult.success(
        status: _status,
        message: 'Background service initialized.',
      );
    } on MissingPluginException {
      _setStatus(BackgroundServiceStatus.unavailable);
      _cancelNativeEvents();
      return _failure(
        'The native VoiceChannel is not registered. Check MainActivity.',
        'VOICE_CHANNEL_NOT_REGISTERED',
      );
    } on PlatformException catch (error) {
      _setStatus(BackgroundServiceStatus.error);
      _cancelNativeEvents();
      return _failure(
        error.message ?? 'Unable to initialize the background service.',
        error.code,
      );
    } catch (error) {
      _setStatus(BackgroundServiceStatus.error);
      _cancelNativeEvents();
      return _failure(
        'Unexpected background service initialization error: $error',
        'INITIALIZATION_ERROR',
      );
    }
  }

  Future<BackgroundServiceResult> startListening({
    BackgroundServiceConfiguration? configuration,
  }) async {
    if (!_canOperate) return _unavailableResult();
    if (_isOperationInProgress) return _operationInProgressResult();

    final nextConfiguration = configuration ?? _configuration;

    if (!nextConfiguration.backgroundListeningEnabled) {
      return _failure(
        'Enable background listening in Kutty settings first.',
        'BACKGROUND_LISTENING_DISABLED',
      );
    }

    if (!nextConfiguration.wakeWordEnabled) {
      return _failure(
        'Enable wake-word detection before starting background listening.',
        'WAKE_WORD_DISABLED',
      );
    }

    if (nextConfiguration.assistantName.trim().isEmpty ||
        nextConfiguration.wakePhrase.trim().isEmpty) {
      return _failure(
        'Assistant name and wake phrase cannot be empty.',
        'INVALID_CONFIGURATION',
      );
    }

    _isOperationInProgress = true;
    _setStatus(BackgroundServiceStatus.starting);
    isListeningNotifier.value = false;
    errorNotifier.value = null;

    try {
      _configuration = nextConfiguration;

      // Check the complete native state, not just whether the Android
      // foreground-service process happens to be running.
      final currentStatus = await _readNativeVoiceStatus();
      if (_isWakePipelineReady(currentStatus)) {
        _setStatus(BackgroundServiceStatus.running);
        isListeningNotifier.value = true;
        return BackgroundServiceResult.success(
          status: _status,
          message: 'Kutty wake-word detection is already receiving microphone audio.',
        );
      }

      // VoiceChannel.startBackgroundService is the single native entry point.
      // It initializes Sherpa + WakeWordManager, starts the foreground service,
      // attaches the PCM stream, and waits for the first audio data.
      final nativeResult = await _methodChannel.invokeMethod<Object?>(
        'startBackgroundService',
        nextConfiguration.toNativeStartArguments(),
      );

      final response = _asStringKeyedMap(nativeResult);
      final nativeSuccess = nativeResult == true ||
          response?['success'] == true;

      if (!nativeSuccess) {
        _setStatus(BackgroundServiceStatus.error);
        return _failure(
          response?['message']?.toString() ??
              'Android did not confirm that Sherpa wake-word listening started.',
          response?['errorCode']?.toString() ?? 'START_FAILED',
        );
      }

      // VoiceChannel returns getVoiceStatus() after its native readiness
      // checks. Re-query as a fallback for older response payloads.
      var voiceStatus = _asStringKeyedMap(response?['status']);
      if (!_isWakePipelineReady(voiceStatus)) {
        voiceStatus = await _readNativeVoiceStatus();
      }

      final running = voiceStatus?['voiceServiceRunning'] == true ||
          await _invokeBool('isVoiceServiceRunning');

      _setStatus(
        running
            ? BackgroundServiceStatus.running
            : BackgroundServiceStatus.starting,
      );

      if (!_isWakePipelineReady(voiceStatus)) {
        isListeningNotifier.value = false;
        return _failure(
          'Android started the request, but the complete Sherpa microphone pipeline could not be confirmed. Check native wake-word status and Logcat.',
          'WAKE_PIPELINE_NOT_CONFIRMED',
        );
      }

      isListeningNotifier.value = true;
      return BackgroundServiceResult.success(
        status: _status,
        message: 'Kutty Sherpa wake-word detection is active and receiving microphone audio.',
      );
    } on MissingPluginException {
      _setStatus(BackgroundServiceStatus.error);
      return _failure(
        'The native startBackgroundService method is not registered.',
        'NATIVE_METHOD_NOT_FOUND',
      );
    } on PlatformException catch (error) {
      _setStatus(BackgroundServiceStatus.error);
      isListeningNotifier.value = false;
      return _failure(
        error.message ?? 'Could not start background wake-word listening.',
        error.code,
      );
    } catch (error) {
      _setStatus(BackgroundServiceStatus.error);
      isListeningNotifier.value = false;
      return _failure(
        'Unexpected error while starting background listening: $error',
        'START_ERROR',
      );
    } finally {
      _isOperationInProgress = false;
    }
  }

  /// Pause is not implemented by the current Kotlin VoiceChannel.
  ///
  /// It is intentionally not simulated by stopping the service because that
  /// would change the existing lifecycle semantics.
  Future<BackgroundServiceResult> pauseListening() async {
    if (!_canOperate) return _unavailableResult();
    return _unsupportedOperation(
      'Pause listening is not yet implemented by the native VoiceChannel.',
      'PAUSE_NOT_SUPPORTED',
    );
  }

  /// Resume is not implemented by the current Kotlin VoiceChannel.
  Future<BackgroundServiceResult> resumeListening() async {
    if (!_canOperate) return _unavailableResult();
    return _unsupportedOperation(
      'Resume listening is not yet implemented by the native VoiceChannel.',
      'RESUME_NOT_SUPPORTED',
    );
  }

  Future<BackgroundServiceResult> stopListening() async {
    if (_isDisposed) {
      return _failure(
        'Background service has been disposed.',
        'SERVICE_DISPOSED',
      );
    }
    if (!_isAndroid) {
      _setStatus(BackgroundServiceStatus.unavailable);
      return _unavailableResult();
    }
    if (_isOperationInProgress) return _operationInProgressResult();

    if (_status == BackgroundServiceStatus.stopped) {
      return BackgroundServiceResult.success(
        status: _status,
        message: 'Background listening is already stopped.',
      );
    }

    _isOperationInProgress = true;
    _setStatus(BackgroundServiceStatus.stopping);

    try {
      // Kotlin VoiceChannel.stopBackgroundService currently returns bool.
      final result = await _methodChannel.invokeMethod<Object?>(
        'stopBackgroundService',
      );

      final stopResponse = _asStringKeyedMap(result);
      final success = result == true || stopResponse?['success'] == true;
      final microphoneReleased =
          result == true || stopResponse?['microphoneReleased'] == true;

      if (!success || !microphoneReleased) {
        _setStatus(BackgroundServiceStatus.error);
        return _failure(
          'Android did not confirm that the microphone was released.',
          'STOP_FAILED',
        );
      }

      _setStatus(BackgroundServiceStatus.stopped);
      isListeningNotifier.value = false;

      return BackgroundServiceResult.success(
        status: _status,
        message: 'Kutty foreground service stop requested.',
      );
    } on MissingPluginException {
      _setStatus(BackgroundServiceStatus.error);
      return _failure(
        'The native stopBackgroundService method is not registered.',
        'NATIVE_METHOD_NOT_FOUND',
      );
    } on PlatformException catch (error) {
      _setStatus(BackgroundServiceStatus.error);
      return _failure(
        error.message ?? 'Could not stop background listening.',
        error.code,
      );
    } catch (error) {
      _setStatus(BackgroundServiceStatus.error);
      return _failure(
        'Unexpected error while stopping background listening: $error',
        'STOP_ERROR',
      );
    } finally {
      _isOperationInProgress = false;
    }
  }

  /// Configuration updates are stored in Flutter until a native update
  /// method is added. The current VoiceChannel has no updateConfiguration
  /// method, so this method does not pretend Android has applied the change.
  Future<BackgroundServiceResult> updateConfiguration(
      BackgroundServiceConfiguration configuration,
      ) async {
    if (!_canOperate) return _unavailableResult();

    if (configuration.assistantName.trim().isEmpty ||
        configuration.wakePhrase.trim().isEmpty) {
      return _failure(
        'Assistant name and wake phrase cannot be empty.',
        'INVALID_CONFIGURATION',
      );
    }

    _configuration = configuration;

    return BackgroundServiceResult.success(
      status: _status,
      message: 'Configuration saved locally. Android applies the assistant '
          'name and wake phrase the next time the service starts.',
    );
  }

  Future<BackgroundServiceResult> refreshStatus() async {
    if (!_canOperate) return _unavailableResult();

    try {
      final nativeStatus = await _readNativeVoiceStatus();
      if (nativeStatus == null) {
        throw PlatformException(
          code: 'INVALID_VOICE_STATUS',
          message: 'Android returned an invalid voice status response.',
        );
      }

      final running = nativeStatus['voiceServiceRunning'] == true;
      _setStatus(
        running
            ? BackgroundServiceStatus.running
            : BackgroundServiceStatus.stopped,
      );
      isListeningNotifier.value = _isWakePipelineReady(nativeStatus);

      return BackgroundServiceResult.success(
        status: _status,
        message: isListeningNotifier.value
            ? 'Sherpa wake-word pipeline is active.'
            : running
            ? 'Foreground service is running, but wake-word audio readiness is not confirmed.'
            : 'Background voice service is stopped.',
      );
    } on MissingPluginException {
      return _failure(
        'The native getVoiceStatus method is not registered.',
        'NATIVE_METHOD_NOT_FOUND',
      );
    } on PlatformException catch (error) {
      return _failure(
        error.message ?? 'Could not retrieve native voice status.',
        error.code,
      );
    } catch (error) {
      return _failure(
        'Unexpected error while checking background listening: $error',
        'STATUS_ERROR',
      );
    }
  }

  Future<Map<String, dynamic>?> _readNativeVoiceStatus() async {
    final raw = await _methodChannel.invokeMethod<Object?>('getVoiceStatus');
    return _asStringKeyedMap(raw);
  }

  /// Requires proof from all three layers:
  /// 1. VoiceForegroundService is running.
  /// 2. WakeWordManager and its detector are initialized/listening.
  /// 3. The microphone is recording and PCM has reached the manager.
  bool _isWakePipelineReady(Map<String, dynamic>? status) {
    if (status == null) return false;

    final manager = _asStringKeyedMap(status['wakeWord']);
    final service = _asStringKeyedMap(status['wakeWordService']);

    return status['voiceServiceRunning'] == true &&
        manager?['initialized'] == true &&
        manager?['listening'] == true &&
        service?['serviceRunning'] == true &&
        service?['foregroundStarted'] == true &&
        service?['microphoneRecording'] == true &&
        service?['firstPcmReceived'] == true &&
        status['wakeWordServiceEnabled'] == true;
  }

  bool _isWakePipelineReadyFromEvent(Map<String, dynamic> data) {
    final manager = _asStringKeyedMap(data['manager']) ??
        _asStringKeyedMap(data['status']);
    final service = _asStringKeyedMap(data['service']);

    return manager?['initialized'] == true &&
        manager?['listening'] == true &&
        service?['serviceRunning'] == true &&
        service?['foregroundStarted'] == true &&
        service?['microphoneRecording'] == true &&
        service?['firstPcmReceived'] == true &&
        service?['wakeWordEnabled'] == true;
  }

  Future<bool> _invokeBool(String method) async {
    final value = await _methodChannel.invokeMethod<Object?>(method);
    if (value is bool) return value;

    final map = _asStringKeyedMap(value);
    if (map != null) {
      if (map['isRunning'] is bool) return map['isRunning'] as bool;
      if (map['running'] is bool) return map['running'] as bool;
      if (map['success'] is bool) return map['success'] as bool;
    }

    throw PlatformException(
      code: 'INVALID_NATIVE_RESPONSE',
      message: 'Native method "$method" returned an unexpected response.',
    );
  }

  Map<String, dynamic>? _asStringKeyedMap(Object? value) {
    if (value is! Map) return null;
    final result = <String, dynamic>{};
    for (final entry in value.entries) {
      result[entry.key.toString()] = entry.value;
    }
    return result;
  }

  void _listenToNativeEvents() {
    if (_nativeEventSubscription != null) return;

    _nativeEventSubscription = _eventChannel
        .receiveBroadcastStream()
        .listen(
      _handleNativeEvent,
      onError: (Object error, StackTrace stackTrace) {
        if (_isDisposed) return;

        final message = error is PlatformException
            ? error.message ?? 'Native voice event error.'
            : 'Unable to receive native voice events: $error';

        errorNotifier.value = message;
        _emitEvent(
          BackgroundServiceEvent(
            type: BackgroundServiceEventType.serviceError,
            message: message,
            timestamp: DateTime.now(),
          ),
        );
      },
    );
  }

  Future<void> _cancelNativeEvents() async {
    await _nativeEventSubscription?.cancel();
    _nativeEventSubscription = null;
  }

  void _handleNativeEvent(dynamic rawEvent) {
    if (_isDisposed || rawEvent is! Map) return;

    final map = <Object?, Object?>{};
    for (final entry in rawEvent.entries) {
      map[entry.key] = entry.value;
    }

    final event = BackgroundServiceEvent.fromMap(map);

    // The shared voice EventChannel also carries TTS and speech-recognition
    // events. Forward all maps to `events`, but only alter service state for
    // known background-service lifecycle event types.
    _applyEventState(event);
    _emitEvent(event);
  }

  void _emitEvent(BackgroundServiceEvent event) {
    if (!_eventController.isClosed) {
      _eventController.add(event);
    }
  }

  void _applyEventState(BackgroundServiceEvent event) {
    switch (event.type) {
      case BackgroundServiceEventType.started:
        _setStatus(BackgroundServiceStatus.running);
        break;
      case BackgroundServiceEventType.stopped:
        _setStatus(BackgroundServiceStatus.stopped);
        isListeningNotifier.value = false;
        break;
      case BackgroundServiceEventType.paused:
        _setStatus(BackgroundServiceStatus.paused);
        isListeningNotifier.value = false;
        break;
      case BackgroundServiceEventType.resumed:
        _setStatus(BackgroundServiceStatus.running);
        // A resumed service event alone does not prove Sherpa has PCM.
        break;
      case BackgroundServiceEventType.wakeWordServiceReady:
        _setStatus(BackgroundServiceStatus.running);
        isListeningNotifier.value =
            _isWakePipelineReadyFromEvent(event.data);
        break;
      case BackgroundServiceEventType.wakeWordStatusChanged:
        final reason = event.data['reason']?.toString();
        if (reason == 'assistantActivated' ||
            reason == 'listeningStopped' ||
            reason == 'startupPending') {
          isListeningNotifier.value = false;
        } else if (_isWakePipelineReadyFromEvent(event.data)) {
          isListeningNotifier.value = true;
          _setStatus(BackgroundServiceStatus.running);
        }
        break;
      case BackgroundServiceEventType.wakeWordListeningStopped:
      case BackgroundServiceEventType.wakeWordDetected:
      case BackgroundServiceEventType.assistantActivated:
      // Manual speech takes over the microphone after activation.
        isListeningNotifier.value = false;
        break;
      case BackgroundServiceEventType.speakerRejected:
      case BackgroundServiceEventType.assistantActivationRejected:
      // Rejection does not necessarily stop the wake-word detector.
        if (_isWakePipelineReadyFromEvent(event.data)) {
          isListeningNotifier.value = true;
        }
        break;
      case BackgroundServiceEventType.listeningStarted:
      // This event belongs to manual speech recognition, not background
      // wake-word listening. Never use it to turn on the background badge.
        break;
      case BackgroundServiceEventType.listeningStopped:
      // The provider is responsible for resuming the wake-word service.
        isListeningNotifier.value = false;
        break;
      case BackgroundServiceEventType.microphoneError:
      case BackgroundServiceEventType.serviceError:
      case BackgroundServiceEventType.permissionRequired:
        isListeningNotifier.value = false;
        errorNotifier.value =
            event.message ?? 'Background listening encountered an error.';
        break;
      case BackgroundServiceEventType.notificationAction:
      case BackgroundServiceEventType.unknown:
        break;
    }
  }

  void _setStatus(BackgroundServiceStatus nextStatus) {
    _status = nextStatus;
    if (statusNotifier.value != nextStatus) {
      statusNotifier.value = nextStatus;
    }

    if (nextStatus == BackgroundServiceStatus.stopped ||
        nextStatus == BackgroundServiceStatus.unavailable ||
        nextStatus == BackgroundServiceStatus.error) {
      isListeningNotifier.value = false;
    }
  }

  BackgroundServiceResult _unsupportedOperation(
      String message,
      String code,
      ) {
    return _failure(message, code);
  }

  BackgroundServiceResult _failure(String message, String errorCode) {
    if (!_isDisposed) errorNotifier.value = message;
    return BackgroundServiceResult.failure(
      status: _status,
      message: message,
      errorCode: errorCode,
    );
  }

  BackgroundServiceResult _operationInProgressResult() {
    return _failure(
      'Please wait for the current background-service operation.',
      'OPERATION_IN_PROGRESS',
    );
  }

  BackgroundServiceResult _unavailableResult() {
    return BackgroundServiceResult.failure(
      status: _status,
      message: 'Background listening is unavailable on this platform.',
      errorCode: 'SERVICE_UNAVAILABLE',
    );
  }

  bool get _canOperate =>
      !_isDisposed && _isAndroid && _isInitialized;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Releases Dart-side listeners and notifiers.
  ///
  /// This deliberately does not stop the Android foreground service.
  Future<void> dispose() async {
    if (_isDisposed) return;

    _isDisposed = true;
    await _cancelNativeEvents();

    if (!_eventController.isClosed) {
      await _eventController.close();
    }

    statusNotifier.dispose();
    isListeningNotifier.dispose();
    errorNotifier.dispose();

    _isInitialized = false;
  }
}
