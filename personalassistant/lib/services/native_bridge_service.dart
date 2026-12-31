import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Status returned by native Android operations.
enum NativeBridgeStatus {
  success,
  unsupportedPlatform,
  notImplemented,
  permissionDenied,
  accessRequired,
  invalidArguments,
  notAvailable,
  cancelled,
  timeout,
  error,
}

/// Events emitted by native Android services.
enum NativeEventType {
  wakeWordDetected,
  wakeWordInitialized,
  wakeWordListeningStarted,
  wakeWordListeningStopped,
  wakeWordStatusChanged,
  wakeWordError,
  wakeWordServiceReady,
  microphoneHandoverCompleted,
  assistantActivated,
  assistantActivationRejected,
  speakerRejected,
  speakerProfileEnrolled,
  speakerProfileDeleted,
  voiceEnrollmentError,
  speakerEnrollmentStarted,
  speakerEnrollmentProgress,
  speakerEnrollmentCompleted,
  speakerEnrollmentCancelled,
  speakerEnrollmentError,
  speakerVerificationPassed,
  speakerVerificationFailed,
  speechStarted,
  speechRecognized,
  speechError,
  ttsStarted,
  ttsProgress,
  ttsCompleted,
  ttsError,
  ttsStopped,
  ttsLanguageChanged,
  ttsVoiceChanged,
  listeningStarted,
  listeningStopped,
  listeningStateChanged,
  foregroundServiceStarted,
  foregroundServiceStopped,
  commandReceived,
  notificationReceived,
  bluetoothStateChanged,
  callStateChanged,
  flashlightStateChanged,
  permissionChanged,
  serviceError,
  unknown,
}

/// Normalized result returned by native bridge methods.
@immutable
class NativeBridgeResult<T> {
  const NativeBridgeResult({
    required this.status,
    this.data,
    this.message,
    this.errorCode,
  });

  final NativeBridgeStatus status;
  final T? data;
  final String? message;
  final String? errorCode;

  bool get isSuccess => status == NativeBridgeStatus.success;

  bool get isFailure => !isSuccess;

  bool get needsPermission =>
      status == NativeBridgeStatus.permissionDenied ||
          status == NativeBridgeStatus.accessRequired;

  factory NativeBridgeResult.success({
    T? data,
    String? message,
  }) {
    return NativeBridgeResult<T>(
      status: NativeBridgeStatus.success,
      data: data,
      message: message,
    );
  }

  factory NativeBridgeResult.failure({
    required NativeBridgeStatus status,
    required String message,
    String? errorCode,
  }) {
    return NativeBridgeResult<T>(
      status: status,
      message: message,
      errorCode: errorCode,
    );
  }
}

/// Installed Android application information.
@immutable
class NativeInstalledApp {
  const NativeInstalledApp({
    required this.packageName,
    required this.appName,
    this.versionName,
    this.versionCode,
    this.isSystemApp = false,
    this.isEnabled = true,
    this.isLaunchable = false,
    this.iconBase64,
    this.installerPackageName,
  });

  final String packageName;
  final String appName;
  final String? versionName;
  final int? versionCode;
  final bool isSystemApp;
  final bool isEnabled;
  final bool isLaunchable;
  final String? iconBase64;
  final String? installerPackageName;

  factory NativeInstalledApp.fromMap(Map<String, dynamic> map) {
    return NativeInstalledApp(
      packageName: map['packageName']?.toString() ?? '',
      appName: map['appName']?.toString() ?? '',
      versionName: map['versionName']?.toString(),
      versionCode: NativeBridgeService.toInt(map['versionCode']),
      isSystemApp: map['isSystemApp'] == true,
      isEnabled: map['isEnabled'] != false,
      isLaunchable: map['isLaunchable'] == true,
      iconBase64: map['iconBase64']?.toString(),
      installerPackageName:
      map['installerPackageName']?.toString(),
    );
  }

  Map<String, dynamic> toMap() => {
    'packageName': packageName,
    'appName': appName,
    'versionName': versionName,
    'versionCode': versionCode,
    'isSystemApp': isSystemApp,
    'isEnabled': isEnabled,
    'isLaunchable': isLaunchable,
    'iconBase64': iconBase64,
    'installerPackageName': installerPackageName,
  };
}

/// Android permission information.
@immutable
class NativePermissionInfo {
  const NativePermissionInfo({
    required this.permissionId,
    required this.isGranted,
    this.isRequired = false,
    this.isSpecialAccess = false,
    this.message,
  });

  final String permissionId;
  final bool isGranted;
  final bool isRequired;
  final bool isSpecialAccess;
  final String? message;

  factory NativePermissionInfo.fromMap(Map<String, dynamic> map) {
    return NativePermissionInfo(
      permissionId: map['permissionId']?.toString() ?? '',
      isGranted: map['isGranted'] == true,
      isRequired: map['isRequired'] == true,
      isSpecialAccess: map['isSpecialAccess'] == true,
      message: map['message']?.toString(),
    );
  }
}

/// Android feature availability.
@immutable
class NativeFeatureInfo {
  const NativeFeatureInfo({
    required this.featureId,
    required this.isSupported,
    required this.isAvailable,
    this.requiresPermission = false,
    this.requiresSpecialAccess = false,
    this.message,
  });

  final String featureId;
  final bool isSupported;
  final bool isAvailable;
  final bool requiresPermission;
  final bool requiresSpecialAccess;
  final String? message;

  factory NativeFeatureInfo.fromMap(Map<String, dynamic> map) {
    return NativeFeatureInfo(
      featureId: map['featureId']?.toString() ?? '',
      isSupported: map['isSupported'] == true,
      isAvailable: map['isAvailable'] == true,
      requiresPermission: map['requiresPermission'] == true,
      requiresSpecialAccess: map['requiresSpecialAccess'] == true,
      message: map['message']?.toString(),
    );
  }
}

/// Native wake-word/listening state.
@immutable
class NativeListeningState {
  const NativeListeningState({
    required this.isServiceRunning,
    required this.isListening,
    required this.isWakeWordEnabled,
    this.assistantName,
    this.wakePhrase,
    this.message,
  });

  final bool isServiceRunning;
  final bool isListening;
  final bool isWakeWordEnabled;
  final String? assistantName;
  final String? wakePhrase;
  final String? message;

  factory NativeListeningState.fromMap(Map<String, dynamic> map) {
    return NativeListeningState(
      isServiceRunning: map['isServiceRunning'] == true,
      isListening: map['isListening'] == true,
      isWakeWordEnabled: map['isWakeWordEnabled'] == true,
      assistantName: map['assistantName']?.toString(),
      wakePhrase: map['wakePhrase']?.toString(),
      message: map['message']?.toString(),
    );
  }
}

/// Native event received from Android.
@immutable
class NativeBridgeEvent {
  const NativeBridgeEvent({
    required this.type,
    required this.timestamp,
    this.data = const {},
  });

  final NativeEventType type;
  final DateTime timestamp;
  final Map<String, dynamic> data;

  factory NativeBridgeEvent.fromMap(Map<String, dynamic> map) {
    final rawType = map['type']?.toString() ?? '';

    final type = NativeEventType.values.firstWhere(
          (value) => value.name == rawType,
      orElse: () => NativeEventType.unknown,
    );

    final rawTimestamp = map['timestamp'];

    final timestamp = rawTimestamp is int
        ? DateTime.fromMillisecondsSinceEpoch(
      rawTimestamp,
      isUtc: true,
    ).toLocal()
        : DateTime.now();

    final rawData = map['data'];

    return NativeBridgeEvent(
      type: type,
      timestamp: timestamp,
      data: rawData is Map
          ? Map<String, dynamic>.from(rawData)
          : const {},
    );
  }
}


/// A voice exposed by Android's installed Text-to-Speech engine.
@immutable
class NativeTtsVoice {
  const NativeTtsVoice({
    required this.id,
    this.name,
    this.language,
    this.country,
    this.variant,
    this.quality,
    this.latency,
    this.isNetworkConnectionRequired = false,
    this.isDefault = false,
    this.features = const <String>[],
  });

  final String id;
  final String? name;
  final String? language;
  final String? country;
  final String? variant;
  final int? quality;
  final int? latency;
  final bool isNetworkConnectionRequired;
  final bool isDefault;
  final List<String> features;

  factory NativeTtsVoice.fromMap(Map<String, dynamic> map) {
    final rawFeatures = map['features'];
    return NativeTtsVoice(
      id: (map['id'] ?? map['voiceId'] ?? map['name'] ?? '').toString(),
      name: map['name']?.toString(),
      language: (map['language'] ?? map['languageCode'])?.toString(),
      country: (map['country'] ?? map['countryCode'])?.toString(),
      variant: map['variant']?.toString(),
      quality: NativeBridgeService.toInt(map['quality']),
      latency: NativeBridgeService.toInt(map['latency']),
      isNetworkConnectionRequired:
      map['isNetworkConnectionRequired'] == true ||
          map['isNetworkRequired'] == true ||
          map['networkRequired'] == true,
      isDefault: map['isDefault'] == true || map['isSelected'] == true,
      features: rawFeatures is List
          ? rawFeatures.map((value) => value.toString()).toList(growable: false)
          : const <String>[],
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'language': language,
    'country': country,
    'variant': variant,
    'quality': quality,
    'latency': latency,
    'isNetworkConnectionRequired': isNetworkConnectionRequired,
    'isDefault': isDefault,
    'features': features,
  };
}

/// Snapshot of the native Android Text-to-Speech engine.
@immutable
class NativeTtsStatus {
  const NativeTtsStatus({
    required this.isReady,
    this.isSpeaking = false,
    this.language,
    this.voiceId,
    this.engine,
    this.message,
  });

  final bool isReady;
  final bool isSpeaking;
  final String? language;
  final String? voiceId;
  final String? engine;
  final String? message;

  factory NativeTtsStatus.fromMap(Map<String, dynamic> map) {
    return NativeTtsStatus(
      isReady: map['isReady'] == true ||
          map['isInitialized'] == true ||
          map['textToSpeechReady'] == true,
      isSpeaking: map['isSpeaking'] == true,
      language: (map['language'] ?? map['currentLanguage'])?.toString(),
      voiceId: (map['voiceId'] ??
          map['currentVoiceId'] ??
          map['voiceName'])?.toString(),
      engine: map['engine']?.toString(),
      message: map['message']?.toString(),
    );
  }

  Map<String, dynamic> toMap() => {
    'isReady': isReady,
    'isSpeaking': isSpeaking,
    'language': language,
    'voiceId': voiceId,
    'engine': engine,
    'message': message,
  };
}

/// Tracks one native TTS utterance until its terminal event arrives.
@immutable
class _PendingTtsRequest {
  const _PendingTtsRequest({
    required this.utteranceId,
    required this.text,
    required this.createdAt,
  });

  final String utteranceId;
  final String text;
  final DateTime createdAt;
}

/// Flutter-to-Android bridge for Personal Assistant – Kutty.
///
/// Channel names must match the names registered in Kotlin.
///
/// Important:
/// - App discovery does not grant user approval.
/// - App approval is stored in Drift.
/// - Native execution must independently enforce AppAccessPolicy.
/// - Android permissions and special access are checked separately.

class NativeBridgeService {
  NativeBridgeService({
    MethodChannel? methodChannel,
    MethodChannel? appsChannel,
    MethodChannel? commandChannel,
    MethodChannel? bluetoothChannel,
    MethodChannel? contactsChannel,
    MethodChannel? deviceChannel,
    MethodChannel? notificationsChannel,
    MethodChannel? remindersChannel,
    MethodChannel? alarmsChannel,
    MethodChannel? voiceChannel,
    EventChannel? voiceEventsChannel,
    this.methodTimeout = const Duration(seconds: 15),
  })  : _appsChannel = appsChannel ??
      const MethodChannel('com.example.personalassistant.kutty/apps'),
        _commandChannel = commandChannel ??
            const MethodChannel('com.example.personalassistant.kutty/custom_commands'),
        _bluetoothChannel = bluetoothChannel ??
            const MethodChannel('com.example.personalassistant.kutty/bluetooth'),
        _contactsChannel = contactsChannel ??
            const MethodChannel('com.example.personalassistant.kutty/contacts'),
        _deviceChannel = deviceChannel ??
            methodChannel ??
            const MethodChannel('com.example.personalassistant.kutty/device'),
        _notificationsChannel = notificationsChannel ??
            const MethodChannel('com.example.personalassistant.kutty/notifications'),
        _remindersChannel = remindersChannel ??
            const MethodChannel('com.example.personalassistant.kutty/reminders'),
        _alarmsChannel = alarmsChannel ??
            const MethodChannel('com.example.personalassistant.kutty/alarms'),
        _voiceChannel = voiceChannel ??
            const MethodChannel('com.example.personalassistant.kutty/voice'),
        _voiceEventsChannel = voiceEventsChannel ??
            const EventChannel('com.example.personalassistant.kutty/voice_events');

  final MethodChannel _appsChannel;
  final MethodChannel _commandChannel;
  final MethodChannel _bluetoothChannel;
  final MethodChannel _contactsChannel;
  final MethodChannel _deviceChannel;
  final MethodChannel _notificationsChannel;
  final MethodChannel _remindersChannel;
  final MethodChannel _alarmsChannel;
  final MethodChannel _voiceChannel;
  final EventChannel _voiceEventsChannel;
  final Duration methodTimeout;

  StreamSubscription<dynamic>? _nativeEventSubscription;

  final StreamController<NativeBridgeEvent> _eventController =
  StreamController<NativeBridgeEvent>.broadcast();

  bool _eventsStarted = false;
  bool _isDisposed = false;
  bool _isListening = false;

  // Keyed by the ID generated by native TextToSpeechEngine. Never correlate
  // terminal callbacks by text: two requests may contain identical text.
  final Map<String, _PendingTtsRequest> _pendingTtsRequests = {};

  // Android may emit onStart/onRangeStart/onDone/onError before the
  // MethodChannel response carrying the utterance ID reaches Flutter. Buffer
  // every event by native ID, then replay it in arrival order after speak()
  // registers that ID. The total buffer is bounded to avoid retaining stale
  // callbacks indefinitely.
  final Map<String, List<Map<String, dynamic>>> _earlyTtsEvents = {};
  final Set<String> _recentlyCompletedTtsIds = <String>{};
  int _bufferedEarlyTtsEventCount = 0;
  static const int _maxBufferedEarlyTtsEvents = 64;
  static const int _maxRememberedCompletedTtsIds = 64;

  int get pendingTtsRequestCount => _pendingTtsRequests.length;

  /// All native voice events. Subscribe before starting wake-word listening.
  Stream<NativeBridgeEvent> get events => _eventController.stream;

  /// Wake-word lifecycle and detection events from Android.
  Stream<NativeBridgeEvent> get wakeWordEvents => events.where((event) =>
  event.type == NativeEventType.wakeWordDetected ||
      event.type == NativeEventType.wakeWordInitialized ||
      event.type == NativeEventType.wakeWordListeningStarted ||
      event.type == NativeEventType.wakeWordListeningStopped ||
      event.type == NativeEventType.wakeWordStatusChanged ||
      event.type == NativeEventType.wakeWordError ||
      event.type == NativeEventType.wakeWordServiceReady);

  /// Speaker verification results. A passed event means native verification
  /// accepted the captured wake-phrase audio against the enrolled profile.
  Stream<NativeBridgeEvent> get speakerVerificationEvents =>
      events.where((event) =>
      event.type == NativeEventType.speakerVerificationPassed ||
          event.type == NativeEventType.speakerVerificationFailed ||
          event.type == NativeEventType.speakerRejected);

  /// Assistant activation decisions after native wake-phrase detection and
  /// microphone handover. Speaker verification events remain available for
  /// optional enrollment/diagnostic features but are not an activation gate.
  Stream<NativeBridgeEvent> get assistantActivationEvents =>
      events.where((event) =>
      event.type == NativeEventType.assistantActivated ||
          event.type == NativeEventType.assistantActivationRejected);

  bool get isDisposed => _isDisposed;
  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get isSupportedPlatform => isAndroid;

  /// Starts the local event stream and subscribes to Android's voice EventChannel.
  ///
  /// The EventChannel must be registered by MainActivity under
  /// `com.example.personalassistant.kutty/voice_events`. If it is not yet
  /// registered, the service keeps its local stream available and reports the
  /// missing native implementation without pretending native events arrived.
  Future<NativeBridgeResult<void>> startListeningToEvents() async {
    if (_isDisposed) return _disposedResult<void>();
    if (!isAndroid) return _unsupportedResult<void>();
    if (_eventsStarted) {
      return NativeBridgeResult<void>.success(
        message: 'Native event subscription is already active.',
      );
    }

    _eventsStarted = true;
    try {
      late final StreamSubscription<dynamic> subscription;
      subscription = _voiceEventsChannel
          .receiveBroadcastStream()
          .listen(
        _handleNativeEvent,
        onError: (Object error, StackTrace stackTrace) {
          // Keep this callback tied to the subscription that created it.
          // An old stream error must never clear a newer retry subscription.
          if (error is PlatformException) {
            _emit(
              NativeEventType.serviceError,
              {
                'message': error.message ?? 'Native voice event stream failed.',
                'errorCode': error.code,
              },
            );
          } else {
            _emit(
              NativeEventType.serviceError,
              {
                'message': 'Native voice event stream failed: $error',
                'errorCode': 'VOICE_EVENT_STREAM_ERROR',
              },
            );
          }

          if (identical(_nativeEventSubscription, subscription)) {
            _eventsStarted = false;
            _nativeEventSubscription = null;
            unawaited(subscription.cancel());
          }
        },
        cancelOnError: false,
      );
      _nativeEventSubscription = subscription;

      return NativeBridgeResult<void>.success(
        message: 'Native event subscription started.',
      );
    } on MissingPluginException {
      _eventsStarted = false;
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notImplemented,
        message: 'Android voice EventChannel is not registered yet.',
        errorCode: 'VOICE_EVENT_CHANNEL_NOT_REGISTERED',
      );
    } catch (error) {
      _eventsStarted = false;
      debugPrint('Kutty native event subscription failed: $error');
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.error,
        message: 'Unable to subscribe to Android voice events.',
        errorCode: 'VOICE_EVENT_STREAM_ERROR',
      );
    }
  }

  Future<void> stopListeningToEvents() async {
    _eventsStarted = false;
    final subscription = _nativeEventSubscription;
    _nativeEventSubscription = null;
    await subscription?.cancel();
  }

  void _handleNativeEvent(dynamic rawEvent) {
    if (rawEvent is! Map) {
      _emit(
        NativeEventType.serviceError,
        const {
          'message': 'Android sent an invalid voice event.',
          'errorCode': 'INVALID_NATIVE_EVENT',
        },
      );
      return;
    }

    final eventMap = Map<String, dynamic>.from(rawEvent);
    final rawData = eventMap['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : <String, dynamic>{};

    // Support both {type, data:{...}} and flat {type, text, isFinal} payloads.
    for (final entry in eventMap.entries) {
      if (entry.key != 'type' &&
          entry.key != 'timestamp' &&
          entry.key != 'data') {
        data.putIfAbsent(entry.key, () => entry.value);
      }
    }

    final typeName = eventMap['type']?.toString() ?? '';
    final normalizedType = switch (typeName) {
      'speechPartial' || 'partialResult' || 'speech_partial' =>
      NativeEventType.speechRecognized,
      'speechFinal' || 'finalResult' || 'speech_final' =>
      NativeEventType.speechRecognized,
    // Current Kotlin emits ttsInitialized, but the shared event enum
    // intentionally has no dedicated value; retain the payload as unknown.
      'ttsInitialized' || 'tts_init' => NativeEventType.unknown,
      'ttsStart' || 'ttsStarted' || 'onStart' =>
      NativeEventType.ttsStarted,
      'ttsRangeStart' || 'ttsProgress' || 'onRangeStart' =>
      NativeEventType.ttsProgress,
      'ttsDone' || 'ttsCompleted' || 'onDone' =>
      NativeEventType.ttsCompleted,
      'ttsFailure' || 'ttsError' || 'onError' =>
      NativeEventType.ttsError,
      'ttsStopped' || 'onStop' => NativeEventType.ttsStopped,
      'languageChanged' || 'ttsLanguageChanged' =>
      NativeEventType.ttsLanguageChanged,
      'voiceChanged' || 'ttsVoiceChanged' =>
      NativeEventType.ttsVoiceChanged,
    // Wake-word aliases emitted by supported native bridge versions.
      'wake_word_detected' || 'wakeWordMatched' =>
      NativeEventType.wakeWordDetected,
      'wake_word_initialized' => NativeEventType.wakeWordInitialized,
      'wake_word_listening_started' =>
      NativeEventType.wakeWordListeningStarted,
      'wake_word_listening_stopped' =>
      NativeEventType.wakeWordListeningStopped,
      'wake_word_status_changed' => NativeEventType.wakeWordStatusChanged,
      'wake_word_error' => NativeEventType.wakeWordError,
      'wake_word_service_ready' => NativeEventType.wakeWordServiceReady,
      'listening_started' => NativeEventType.listeningStarted,
      'listening_stopped' => NativeEventType.listeningStopped,
      'listening_state_changed' => NativeEventType.listeningStateChanged,
      'wakeWordStatusChanged' => NativeEventType.wakeWordStatusChanged,
      'wakeWordServiceReady' => NativeEventType.wakeWordServiceReady,
      'microphoneHandoverCompleted' ||
      'microphone_handover_completed' =>
      NativeEventType.microphoneHandoverCompleted,
      'foregroundServiceStarted' || 'foreground_service_started' =>
      NativeEventType.foregroundServiceStarted,
      'foregroundServiceStopped' || 'foreground_service_stopped' =>
      NativeEventType.foregroundServiceStopped,
      'assistantActivated' || 'assistant_activated' =>
      NativeEventType.assistantActivated,
      'assistantActivationRejected' || 'assistant_activation_rejected' =>
      NativeEventType.assistantActivationRejected,
      'speakerRejected' || 'speaker_rejected' =>
      NativeEventType.speakerRejected,
      'speakerVerified' || 'speaker_verified' ||
      'speakerVerificationPassed' || 'speaker_verification_passed' =>
      NativeEventType.speakerVerificationPassed,
      'speakerVerificationFailed' || 'speaker_verification_failed' =>
      NativeEventType.speakerVerificationFailed,
      'speakerProfileEnrolled' => NativeEventType.speakerEnrollmentCompleted,
      'speakerProfileDeleted' => NativeEventType.unknown,
      'voiceEnrollmentError' => NativeEventType.speakerEnrollmentError,
      _ => NativeEventType.values.firstWhere(
            (value) => value.name == typeName,
        orElse: () => NativeEventType.unknown,
      ),
    };

    if (typeName == 'speechPartial' ||
        typeName == 'partialResult' ||
        typeName == 'speech_partial') {
      data['isFinal'] = false;
    } else if (typeName == 'speechFinal' ||
        typeName == 'finalResult' ||
        typeName == 'speech_final') {
      data['isFinal'] = true;
    }

    final timestampValue = eventMap['timestamp'];
    final timestampMillis = timestampValue is int
        ? timestampValue
        : int.tryParse(timestampValue?.toString() ?? '');
    final timestamp = timestampMillis != null
        ? DateTime.fromMillisecondsSinceEpoch(
      timestampMillis,
      isUtc: true,
    ).toLocal()
        : DateTime.now();

    if (normalizedType == NativeEventType.listeningStarted ||
        normalizedType == NativeEventType.wakeWordListeningStarted) {
      _isListening = true;
    } else if (normalizedType == NativeEventType.listeningStopped ||
        normalizedType == NativeEventType.wakeWordListeningStopped ||
        normalizedType == NativeEventType.speechError) {
      _isListening = false;
    } else if (normalizedType == NativeEventType.speechStarted) {
      _isListening = true;
    } else if (normalizedType == NativeEventType.listeningStateChanged ||
        normalizedType == NativeEventType.wakeWordStatusChanged) {
      final reportedListening = data['isListening'] ??
          data['listening'] ??
          data['wakeWordListening'];
      if (reportedListening is bool) {
        _isListening = reportedListening;
      }
    } else if (normalizedType == NativeEventType.speechRecognized &&
        data['isFinal'] != false) {
      _isListening = false;
    } else if (normalizedType == NativeEventType.assistantActivated) {
      // Native activation is emitted only after the wake-word recorder has
      // released the microphone. Command recognition may now take ownership.
      _isListening = false;
    }

    // Normalize native microphone lifecycle signals. The foreground service
    // owns the continuous microphone; these events must not be confused with
    // the legacy one-shot recorder or command speech-recognition session.
    if (normalizedType == NativeEventType.microphoneHandoverCompleted) {
      final released = data['microphoneReleased'];
      if (released == true) _isListening = false;
      data['microphoneReleased'] = released == true;
    } else if (normalizedType == NativeEventType.foregroundServiceStopped) {
      _isListening = false;
      data['serviceRunning'] = false;
    } else if (normalizedType == NativeEventType.foregroundServiceStarted) {
      data['serviceRunning'] = true;
    }

    // Preserve native verification details while providing stable aliases.
    // Never infer verification success from wake-word detection alone.
    if (data.containsKey('speakerVerified') &&
        !data.containsKey('verified')) {
      data['verified'] = data['speakerVerified'];
    }
    if (data.containsKey('similarity') &&
        !data.containsKey('speakerSimilarity')) {
      data['speakerSimilarity'] = data['similarity'];
    }
    if (data.containsKey('threshold') &&
        !data.containsKey('verificationThreshold')) {
      data['verificationThreshold'] = data['threshold'];
    }

    // Wake-word activation currently depends on the configured phrase only.
    // Speaker verification fields are preserved for compatibility/diagnostics,
    // but they must never block wake-word detection or assistant activation.
    if (normalizedType == NativeEventType.wakeWordDetected) {
      // The native event type itself represents a successful Sherpa phrase
      // detection. Preserve the event and expose stable aliases to listeners.
      data['wakeWordMatched'] = true;
      data['wakePhraseMatched'] = true;
    } else if (normalizedType == NativeEventType.assistantActivated) {
      final wakeMatched = data['wakeWordMatched'] == true ||
          data['wakePhraseMatched'] == true ||
          data['matched'] == true;
      final microphoneReleased = data['microphoneReleased'] == true ||
          data['micReleased'] == true;

      // Flutter accepts activation only after native code confirms both the
      // exact wake phrase match and release of the wake detector microphone.
      // Do not require speakerVerified or verificationStatus.
      if (!wakeMatched || !microphoneReleased) {
        debugPrint(
          'Kutty rejected native activation payload: '
              'wakeMatched=$wakeMatched, microphoneReleased=$microphoneReleased',
        );
        _emit(
          NativeEventType.assistantActivationRejected,
          {
            ...data,
            'accepted': false,
            'wakeWordMatched': wakeMatched,
            'wakePhraseMatched': wakeMatched,
            'microphoneReleased': microphoneReleased,
            'reason': !wakeMatched
                ? 'Wake phrase match was not confirmed.'
                : 'Wake-word microphone release was not confirmed.',
          },
        );
        return;
      }

      data['wakeWordMatched'] = true;
      data['wakePhraseMatched'] = true;
      data['microphoneReleased'] = true;
    }

    final correlatedData = _correlateTtsEvent(normalizedType, {
      ...data,
      '_eventType': normalizedType.name,
      '_nativeTimestamp': timestamp.toIso8601String(),
    });

    // Any TTS callback can beat the MethodChannel response from speak().
    // Unmatched callbacks are buffered by utterance ID and replayed after the
    // request is registered, rather than leaking an unmatched event upstream.
    if (correlatedData == null) return;

    _emit(normalizedType, correlatedData);
  }

  /// Adds request metadata only when the native event ID matches a request.
  /// Events arriving before speak() returns its ID are buffered and replayed.
  void _rememberCompletedTtsId(String utteranceId) {
    _recentlyCompletedTtsIds.add(utteranceId);
    while (_recentlyCompletedTtsIds.length > _maxRememberedCompletedTtsIds) {
      _recentlyCompletedTtsIds.remove(_recentlyCompletedTtsIds.first);
    }
  }

  Map<String, dynamic>? _correlateTtsEvent(
      NativeEventType type,
      Map<String, dynamic> data,
      ) {
    if (type != NativeEventType.ttsStarted &&
        type != NativeEventType.ttsProgress &&
        type != NativeEventType.ttsCompleted &&
        type != NativeEventType.ttsError &&
        type != NativeEventType.ttsStopped) {
      return data;
    }

    final utteranceId = data['utteranceId']?.toString().trim() ?? '';
    if (utteranceId.isEmpty) {
      debugPrint('Kutty ignored TTS event without utteranceId: ${type.name}');
      return {
        ...data,
        'requestMatched': false,
        'correlationError': 'MISSING_UTTERANCE_ID',
      };
    }

    final pending = _pendingTtsRequests[utteranceId];
    if (pending == null) {
      // Ignore duplicate callbacks for an utterance already completed.
      if (_recentlyCompletedTtsIds.contains(utteranceId)) {
        debugPrint('Kutty ignored stale TTS callback: $utteranceId');
        return null;
      }

      if (_bufferedEarlyTtsEventCount >= _maxBufferedEarlyTtsEvents) {
        final oldestId = _earlyTtsEvents.keys.first;
        final oldestEvents = _earlyTtsEvents[oldestId]!;
        oldestEvents.removeAt(0);
        _bufferedEarlyTtsEventCount--;
        if (oldestEvents.isEmpty) _earlyTtsEvents.remove(oldestId);
      }

      _earlyTtsEvents.putIfAbsent(utteranceId, () => <Map<String, dynamic>>[])
          .add(Map<String, dynamic>.from(data));
      _bufferedEarlyTtsEventCount++;
      debugPrint('Kutty buffered early TTS event ${type.name}: $utteranceId');
      return null;
    }

    final correlated = <String, dynamic>{
      ...data,
      'requestMatched': true,
      'requestText': pending.text,
      'requestCreatedAt': pending.createdAt.toIso8601String(),
    };

    if (type == NativeEventType.ttsCompleted ||
        type == NativeEventType.ttsError ||
        type == NativeEventType.ttsStopped) {
      _pendingTtsRequests.remove(utteranceId);
      _rememberCompletedTtsId(utteranceId);
    }

    return correlated;
  }

  void _emit(NativeEventType type, [Map<String, dynamic> data = const {}]) {
    if (!_eventsStarted || _isDisposed || _eventController.isClosed) return;
    _eventController.add(NativeBridgeEvent(
      type: type,
      timestamp: DateTime.now(),
      data: data,
    ));
  }

  Future<NativeBridgeResult<Object?>> _call(
      MethodChannel channel,
      String method, [
        Map<String, dynamic>? arguments,
      ]) async {
    if (_isDisposed) return _disposedResult<Object?>();
    if (!isAndroid) return _unsupportedResult<Object?>();
    try {
      final value = await channel
          .invokeMethod<Object?>(method, arguments)
          .timeout(methodTimeout);
      return NativeBridgeResult<Object?>.success(data: value);
    } on PlatformException catch (e) {
      return _platformFailure<Object?>(e);
    } on MissingPluginException {
      return _notImplementedResult<Object?>();
    } on TimeoutException {
      return NativeBridgeResult<Object?>.failure(
        status: NativeBridgeStatus.timeout,
        message: 'Android did not respond in time.',
        errorCode: 'NATIVE_METHOD_TIMEOUT',
      );
    } catch (e) {
      debugPrint('Kutty native method $method failed: $e');
      return NativeBridgeResult<Object?>.failure(
        status: NativeBridgeStatus.error,
        message: 'Unable to communicate with Android.',
        errorCode: 'NATIVE_BRIDGE_ERROR',
      );
    }
  }

  NativeBridgeResult<T> _castFailure<T>(NativeBridgeResult<Object?> r) =>
      NativeBridgeResult<T>.failure(
        status: r.status,
        message: r.message ?? 'Native operation failed.',
        errorCode: r.errorCode,
      );

  NativeBridgeResult<void> _voidResult(NativeBridgeResult<Object?> r) {
    if (!r.isSuccess) return _castFailure<void>(r);
    return NativeBridgeResult<void>.success(message: 'Operation completed.');
  }

  Map<String, dynamic>? _map(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  List<Map<String, dynamic>>? _mapList(Object? value) {
    if (value is! List) return null;
    return value.whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e)).toList(growable: false);
  }

  NativeBridgeResult<T> _model<T>(
      NativeBridgeResult<Object?> r,
      T Function(Map<String, dynamic>) parser,
      String code,
      ) {
    if (!r.isSuccess) return _castFailure<T>(r);
    final map = _map(r.data);
    if (map == null) {
      return NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.error,
        message: 'Android returned an unexpected response.',
        errorCode: code,
      );
    }
    try {
      return NativeBridgeResult<T>.success(data: parser(map));
    } catch (_) {
      return NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.error,
        message: 'Unable to parse Android response.',
        errorCode: code,
      );
    }
  }

  NativeBridgeResult<T> _boolResult<T>(
      NativeBridgeResult<Object?> r,
      T Function(bool) convert,
      ) {
    if (!r.isSuccess) return _castFailure<T>(r);
    if (r.data is! bool) {
      return NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.error,
        message: 'Android returned an unexpected boolean response.',
        errorCode: 'INVALID_NATIVE_BOOLEAN',
      );
    }
    return NativeBridgeResult<T>.success(data: convert(r.data as bool));
  }

  // ---------------------------------------------------------------------------
  // INSTALLED APPS — AppChannel
  // ---------------------------------------------------------------------------

  Future<NativeBridgeResult<List<NativeInstalledApp>>> getInstalledApps({
    bool includeSystemApps = false,
  }) async {
    final method = includeSystemApps ? 'getInstalledApps' : 'getLaunchableApps';
    final r = await _call(_appsChannel, method);
    if (!r.isSuccess) return _castFailure<List<NativeInstalledApp>>(r);
    final apps = _mapList(r.data);
    if (apps == null) {
      return NativeBridgeResult.failure(
        status: NativeBridgeStatus.error,
        message: 'Android returned an invalid application list.',
        errorCode: 'INVALID_APP_LIST',
      );
    }
    return NativeBridgeResult.success(
      data: apps.map(NativeInstalledApp.fromMap).toList(growable: false),
    );
  }

  Future<NativeBridgeResult<List<NativeInstalledApp>>> searchInstalledApps(
      String query,
      ) async {
    if (query.trim().isEmpty) return _invalidArguments('Search query is required.');
    final r = await _call(_appsChannel, 'searchApps', {'query': query.trim()});
    if (!r.isSuccess) return _castFailure<List<NativeInstalledApp>>(r);
    final apps = _mapList(r.data);
    if (apps == null) return _invalidListFailure<List<NativeInstalledApp>>();
    return NativeBridgeResult.success(
      data: apps.map(NativeInstalledApp.fromMap).toList(growable: false),
    );
  }

  Future<NativeBridgeResult<NativeInstalledApp>> getAppInfo({
    required String packageName,
  }) async {
    final p = packageName.trim();
    if (p.isEmpty) return _invalidArguments('Package name is required.');
    final r = await _call(_appsChannel, 'getAppInfo', {'packageName': p});
    return _model(r, NativeInstalledApp.fromMap, 'INVALID_APP_INFO');
  }

  Future<NativeBridgeResult<bool>> isAppInstalled({
    required String packageName,
  }) async {
    final p = packageName.trim();
    if (p.isEmpty) return _invalidArguments('Package name is required.');
    final r = await _call(_commandChannel, 'isAppInstalled', {'packageName': p});
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<bool>> isAppLaunchable({
    required String packageName,
  }) async {
    final p = packageName.trim();
    if (p.isEmpty) return _invalidArguments('Package name is required.');
    final r = await _call(_appsChannel, 'isLaunchable', {'packageName': p});
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<void>> launchApprovedApp({
    required String packageName,
  }) async {
    final p = packageName.trim();
    if (p.isEmpty) return _invalidArguments('Package name is required.');
    // Native CustomCommandChannel checks AppAccessPolicy. Current MainActivity
    // intentionally denies all apps until the local approval repository is wired.
    final r = await _call(_commandChannel, 'launchApprovedApp', {'packageName': p});
    return _voidResult(r);
  }

  Future<NativeBridgeResult<Map<String, dynamic>>> executeAppCommand({
    required String packageName,
    required String action,
    String? commandName,
    String? uri,
    String? phoneNumber,
    String? message,
    String? mimeType,
  }) async {
    final p = packageName.trim();
    final a = action.trim();
    if (p.isEmpty || a.isEmpty) {
      return _invalidArguments('Package name and action are required.');
    }
    final r = await _call(_commandChannel, 'executeCommand', {
      'command': {
        'packageName': p,
        'action': a,
        'commandName': commandName,
        'uri': uri,
        'phoneNumber': phoneNumber,
        'message': message,
        'mimeType': mimeType,
      }
    });
    if (!r.isSuccess) return _castFailure<Map<String, dynamic>>(r);
    final map = _map(r.data);
    if (map == null) return _invalidMapFailure<Map<String, dynamic>>();
    return NativeBridgeResult.success(data: Map.unmodifiable(map));
  }

  // The native CustomCommandChannel exposes these checks. They report native
  // policy state; they do not grant approval.
  Future<NativeBridgeResult<bool>> isAppApproved({
    required String packageName,
  }) async {
    final p = packageName.trim();
    if (p.isEmpty) return _invalidArguments('Package name is required.');
    final r = await _call(_commandChannel, 'isAppApproved', {'packageName': p});
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<bool>> isCapabilityApproved({
    required String packageName,
    required String capability,
  }) async {
    final p = packageName.trim();
    final c = capability.trim();
    if (p.isEmpty || c.isEmpty) {
      return _invalidArguments('Package name and capability are required.');
    }
    final r = await _call(_commandChannel, 'isCapabilityApproved', {
      'packageName': p,
      'capability': c,
    });
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<List<dynamic>>> getSupportedAppActions() async {
    final r = await _call(_commandChannel, 'getSupportedActions');
    if (!r.isSuccess) return _castFailure<List<dynamic>>(r);
    if (r.data is! List) return _invalidListFailure<List<dynamic>>();
    return NativeBridgeResult.success(data: List.unmodifiable(r.data as List));
  }

  // ---------------------------------------------------------------------------
  // VOICE — VoiceChannel + voice_events EventChannel
  // ---------------------------------------------------------------------------

  Future<NativeBridgeResult<bool>> checkMicrophonePermission() async {
    final r = await _call(_voiceChannel, 'checkMicrophonePermission');
    return _boolResult(r, (v) => v);
  }

  /// Starts the legacy, short-lived raw recorder exposed by VoiceChannel.
  /// Do not use this while VoiceForegroundService owns the microphone for
  /// continuous wake-word detection; use startWakeWordListening() instead.
  Future<NativeBridgeResult<void>> startListening() async {
    final r = await _call(_voiceChannel, 'startListening');
    final result = _boolResult(r, (value) => value);
    if (!result.isSuccess) return _castFailure<void>(r);
    if (result.data != true) {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: 'Android did not start microphone recording.',
        errorCode: 'AUDIO_START_FAILED',
      );
    }
    _isListening = true;
    _emit(NativeEventType.listeningStarted);
    return NativeBridgeResult<void>.success(
      message: 'Raw microphone recording started.',
    );
  }

  /// Stops the legacy raw recorder. This does not stop the foreground
  /// wake-word service or its service-owned microphone.
  Future<NativeBridgeResult<void>> stopListening() async {
    final r = await _call(_voiceChannel, 'stopListening');
    final result = _boolResult(r, (value) => value);
    if (!result.isSuccess) return _castFailure<void>(r);
    if (result.data != true) {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: 'Android did not confirm that raw recording stopped.',
        errorCode: 'AUDIO_STOP_FAILED',
      );
    }
    _isListening = false;
    _emit(NativeEventType.listeningStopped);
    return NativeBridgeResult<void>.success(
      message: 'Raw microphone recording stopped.',
    );
  }

  /// Starts the Android foreground service using the legacy service-only API.
  /// For actual Sherpa detection use initializeWakeWordDetector() followed by
  /// startWakeWordListening(); that path also attaches WakeWordManager.
  Future<NativeBridgeResult<void>> startWakeWordService({
    required String assistantName,
    required String wakePhrase,
    required String languageCode,
  }) async {
    final r = await _call(_voiceChannel, 'startBackgroundService', {
      'assistantName': assistantName.trim(),
      'wakePhrase': wakePhrase.trim(),
    });
    if (!r.isSuccess) return _castFailure<void>(r);
    _emit(NativeEventType.foregroundServiceStarted);
    return NativeBridgeResult<void>.success();
  }

  Future<NativeBridgeResult<void>> stopWakeWordService() async {
    final r = await _call(_voiceChannel, 'stopBackgroundService');
    if (!r.isSuccess) return _castFailure<void>(r);

    // Kotlin returns a structured acknowledgement only after the foreground
    // service confirms that AudioRecord and its read thread have been released.
    // Do not report a successful stop for an unconfirmed microphone handoff.
    final response = _map(r.data);
    final microphoneReleased = response?['microphoneReleased'];
    if (microphoneReleased != true) {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: 'Android did not confirm that the wake-word microphone was released.',
        errorCode: 'MICROPHONE_RELEASE_NOT_CONFIRMED',
      );
    }

    _isListening = false;
    _emit(
      NativeEventType.foregroundServiceStopped,
      response ?? const <String, dynamic>{},
    );
    return NativeBridgeResult<void>.success(
      message: 'Wake-word foreground service stopped and microphone released.',
    );
  }

  /// The current Kotlin bridge has no pause-only operation for the
  /// foreground wake-word pipeline. Do not map pause to stopListening(),
  /// because that controls a separate legacy raw recorder.
  Future<NativeBridgeResult<void>> pauseWakeWordListening() async =>
      NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notImplemented,
        message: 'Pause is not supported. Stop and restart wake-word detection instead.',
        errorCode: 'WAKE_WORD_PAUSE_NOT_IMPLEMENTED',
      );

  Future<NativeBridgeResult<void>> resumeWakeWordListening() async =>
      NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notImplemented,
        message: 'Resume is not supported as a separate operation. Start wake-word detection again.',
        errorCode: 'WAKE_WORD_RESUME_NOT_IMPLEMENTED',
      );

  Future<NativeBridgeResult<NativeListeningState>> getListeningState() async {
    final r = await _call(_voiceChannel, 'getVoiceStatus');
    if (!r.isSuccess) return _castFailure<NativeListeningState>(r);
    final map = _map(r.data);
    if (map == null) return _invalidMapFailure<NativeListeningState>();

    // Kotlin's getVoiceStatus nests detector information under `wakeWord`.
    // Read that map instead of reporting wake-word detection as always false.
    final nestedWakeWord = _map(map['wakeWord']) ?? const <String, dynamic>{};
    bool readBool(Map<String, dynamic> source, List<String> keys,
        {bool fallback = false}) {
      for (final key in keys) {
        final value = source[key];
        if (value is bool) return value;
        if (value is num) return value != 0;
        if (value is String) {
          final normalized = value.toLowerCase().trim();
          if (normalized == 'true') return true;
          if (normalized == 'false') return false;
        }
      }
      return fallback;
    }

    final wakeStatus = <String, dynamic>{...nestedWakeWord};
    final serviceSnapshot = _map(map['wakeWordService']) ?? const <String, dynamic>{};
    final serviceRunning = readBool(
      map,
      const ['voiceServiceRunning', 'isServiceRunning'],
      fallback: readBool(serviceSnapshot, const ['isRunning', 'serviceRunning'], fallback: false),
    );
    final detectorListening = readBool(
      wakeStatus,
      const ['listening', 'isListening', 'wakeWordListening'],
      // This snapshot describes the wake-word detector, not command STT or
      // the legacy raw recorder. Never fall back to the shared `_isListening`
      // flag, which may be true for a different microphone owner.
      fallback: readBool(map, const ['wakeWordListening'], fallback: false),
    );
    final wakeEnabled = readBool(
      wakeStatus,
      const ['activationEnabled', 'isWakeWordEnabled', 'wakeWordEnabled', 'enabled'],
      fallback: readBool(map, const ['wakeWordServiceEnabled'], fallback: false),
    );

    final state = NativeListeningState(
      isServiceRunning: serviceRunning,
      isListening: detectorListening,
      isWakeWordEnabled: wakeEnabled,
      assistantName: wakeStatus['assistantName']?.toString(),
      wakePhrase: (wakeStatus['wakePhrase'] ?? wakeStatus['wakeWord'])?.toString(),
      message: wakeStatus['lastError']?.toString() ??
          (serviceRunning ? 'Voice foreground service status retrieved.' :
          'Voice foreground service is not running.'),
    );
    return NativeBridgeResult.success(data: state);
  }

  /// Initializes the local Sherpa-ONNX keyword spotter.
  /// Kotlin must implement `initializeWakeWord` and load its model/assets.
  Future<NativeBridgeResult<Map<String, dynamic>>> initializeWakeWordDetector({
    required String assistantName,
    required String wakePhrase,
    String languageCode = 'en',
  }) async {
    final name = assistantName.trim();
    final phrase = wakePhrase.trim();
    final language = languageCode.trim();
    if (name.isEmpty || phrase.isEmpty || language.isEmpty) {
      return _invalidArguments('Assistant name, wake phrase and language are required.');
    }
    return _mapCall(_voiceChannel, 'initializeWakeWord', {
      'assistantName': name,
      'wakePhrase': phrase,
      'languageCode': language,
    });
  }

  /// Starts detection using the microphone stream owned by VoiceForegroundService.
  /// Native code must not create a second microphone recorder.
  Future<NativeBridgeResult<void>> startWakeWordListening() async {
    final eventResult = await startListeningToEvents();
    if (!eventResult.isSuccess) return _castFailure<void>(eventResult);

    final r = await _call(_voiceChannel, 'startWakeWordListening');
    if (!r.isSuccess) return _castFailure<void>(r);

    // VoiceChannel.startWakeWordListening delegates to Kotlin's
    // startWakeWordDetection(), whose success response is a Map containing
    // {success: true, status: ...}, not a bare boolean. Accept both shapes
    // for compatibility with older native builds, but reject false/missing
    // acknowledgements rather than reporting a start that never happened.
    final response = _map(r.data);
    final acknowledged = r.data == true || response?['success'] == true;
    if (!acknowledged) {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: response?['message']?.toString() ??
            'Android did not confirm that wake-word detection started.',
        errorCode: 'WAKE_WORD_START_NOT_CONFIRMED',
      );
    }
    return NativeBridgeResult<void>.success(
      message: response?['message']?.toString() ??
          'Native wake-word detection started.',
    );
  }

  /// Stops Sherpa detection and requires an explicit native acknowledgement.
  ///
  /// A successful MethodChannel round-trip alone is not proof that Android
  /// stopped the detector. Accept the response shapes currently used by
  /// VoiceChannel: `true`, `{success: true}`, `{stopped: true}`, or a
  /// structured microphone-release acknowledgement.
  Future<NativeBridgeResult<void>> stopWakeWordListening() async {
    final r = await _call(_voiceChannel, 'stopWakeWordListening');
    if (!r.isSuccess) return _castFailure<void>(r);

    final response = _map(r.data);
    final acknowledged = r.data == true ||
        response?['success'] == true ||
        response?['stopped'] == true ||
        response?['microphoneReleased'] == true;

    if (!acknowledged) {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: response?['message']?.toString() ??
            'Android did not confirm that wake-word detection stopped.',
        errorCode: 'WAKE_WORD_STOP_NOT_CONFIRMED',
      );
    }

    _isListening = false;
    return NativeBridgeResult<void>.success(
      message: response?['message']?.toString() ??
          'Android confirmed that wake-word detection stopped.',
    );
  }


  /// Restarts Sherpa wake-word standby after the assistant has finished
  /// speaking its goodbye response.
  ///
  /// Call this only after:
  /// 1. Command speech recognition has stopped.
  /// 2. The goodbye TTS utterance has emitted `ttsCompleted`.
  ///
  /// Android checks that speech recognition and TTS no longer own the
  /// microphone/audio session before starting wake-word detection again.
  /// This does not stop the foreground service permanently.
  Future<NativeBridgeResult<void>> returnToWakeWordStandby() async {
    final r = await _call(
      _voiceChannel,
      'returnToWakeWordStandby',
    );
    if (!r.isSuccess) return _castFailure<void>(r);

    // VoiceChannel may return either a boolean acknowledgement or a map.
    // Accept only an explicit success; never claim standby resumed otherwise.
    final response = _map(r.data);
    final acknowledged = r.data == true || response?['success'] == true;
    if (!acknowledged) {
      final message = response?['message']?.toString();
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: message?.isNotEmpty == true
            ? message!
            : 'Android did not confirm that wake-word standby restarted.',
        errorCode: 'WAKE_WORD_STANDBY_NOT_CONFIRMED',
      );
    }

    // The method acknowledgement confirms that Android accepted standby.
    // The listening flag is set only when the native detector reports that it
    // has actually resumed (wakeWordListeningStarted/listeningStateChanged).
    _isListening = false;
    return NativeBridgeResult<void>.success(
      message: response?['message']?.toString() ??
          'Android accepted the request to return Kutty to wake-word standby.',
    );
  }

  /// Starts a one-shot, manually requested wake-word session.
  ///
  /// Unlike startWakeWordListening(), this mode must not depend on the
  /// Background Listening preference or keep the foreground service running
  /// after activation. Android runs Sherpa keyword detection for the configured
  /// wake phrase. Speaker verification is not required for activation.
  /// Android must release the wake-word microphone before emitting
  /// assistantActivated, with wakePhraseMatched and microphoneReleased true.
  ///
  /// VoiceChannel.kt must implement the matching
  /// `startManualWakeWordListening` MethodChannel method. The native method
  /// should return {success: true} only after the one-shot detector is ready.
  Future<NativeBridgeResult<void>> startManualWakeWordListening() async {
    final eventResult = await startListeningToEvents();
    if (!eventResult.isSuccess) return _castFailure<void>(eventResult);

    final r = await _call(_voiceChannel, 'startManualWakeWordListening');
    if (!r.isSuccess) return _castFailure<void>(r);

    final response = _map(r.data);
    final acknowledged = r.data == true || response?['success'] == true;
    if (!acknowledged) {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: response?['message']?.toString() ??
            'Android did not confirm that manual wake-word detection started.',
        errorCode: 'MANUAL_WAKE_WORD_START_NOT_CONFIRMED',
      );
    }

    return NativeBridgeResult<void>.success(
      message: response?['message']?.toString() ??
          'Manual wake-word detection started; waiting for the configured wake phrase.',
    );
  }

  Future<NativeBridgeResult<Map<String, dynamic>>> getWakeWordStatus() async {
    final result = await _mapCall(_voiceChannel, 'getWakeWordStatus');
    if (!result.isSuccess || result.data == null) return result;

    final status = Map<String, dynamic>.from(result.data!);

    bool? readBool(List<String> keys) {
      for (final key in keys) {
        final value = status[key];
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

    // Normalize native aliases while preserving all original diagnostic fields.
    final initialized = readBool(const ['initialized', 'isInitialized']);
    final listening = readBool(const ['listening', 'isListening']);
    final serviceRunning = readBool(
      const ['isServiceRunning', 'serviceRunning', 'voiceServiceRunning'],
    );
    final enabled = readBool(
      const ['activationEnabled', 'isWakeWordEnabled', 'wakeWordEnabled', 'enabled'],
    );
    if (initialized != null) status['initialized'] = initialized;
    if (listening != null) status['listening'] = listening;
    if (serviceRunning != null) status['isServiceRunning'] = serviceRunning;
    if (enabled != null) status['isWakeWordEnabled'] = enabled;

    return NativeBridgeResult<Map<String, dynamic>>.success(
      data: Map.unmodifiable(status),
      message: result.message,
    );
  }

  /// Kotlin must verify that the new phrase is present in its tokenized keywords asset.
  Future<NativeBridgeResult<void>> updateWakeWordConfiguration({
    required String assistantName,
    required String wakePhrase,
    required String languageCode,
  }) async {
    final name = assistantName.trim();
    final phrase = wakePhrase.trim();
    final language = languageCode.trim();
    if (name.isEmpty || phrase.isEmpty || language.isEmpty) {
      return _invalidArguments('Assistant name, wake phrase and language are required.');
    }
    return _voidResult(await _call(_voiceChannel, 'updateWakeWordConfiguration', {
      'assistantName': name,
      'wakePhrase': phrase,
      'languageCode': language,
    }));
  }

  // ---------------------------------------------------------------------------
  // SPEAKER ENROLLMENT — local voice-profile enrollment
  // ---------------------------------------------------------------------------

  /// Native code captures samples and extracts embeddings locally.
  /// Raw recordings should not be persisted.
  Future<NativeBridgeResult<Map<String, dynamic>>> startVoiceEnrollment({
    int minimumRecordings = 3,
    int maximumRecordings = 5,
  }) async {
    // Kutty enrollment is intentionally limited to 3–5 samples.
    if (minimumRecordings < 3 ||
        minimumRecordings > 5 ||
        maximumRecordings < minimumRecordings ||
        maximumRecordings > 5) {
      return _invalidArguments(
        'Enrollment must use between 3 and 5 recordings, with maximum >= minimum.',
      );
    }
    return _mapCall(_voiceChannel, 'startVoiceEnrollment', {
      'minimumRecordings': minimumRecordings,
      'maximumRecordings': maximumRecordings,
    });
  }

  /// Requests one enrollment sample; microphone capture remains native.
  Future<NativeBridgeResult<Map<String, dynamic>>> captureEnrollmentSample() =>
      _mapCall(_voiceChannel, 'captureEnrollmentSample');

  /// Completes enrollment and stores the encrypted speaker embedding natively.
  Future<NativeBridgeResult<Map<String, dynamic>>> completeVoiceEnrollment() =>
      _mapCall(_voiceChannel, 'completeVoiceEnrollment');

  Future<NativeBridgeResult<void>> cancelVoiceEnrollment() async =>
      _voidResult(await _call(_voiceChannel, 'cancelVoiceEnrollment'));

  Future<NativeBridgeResult<Map<String, dynamic>>> getVoiceEnrollmentStatus() =>
      _mapCall(_voiceChannel, 'getVoiceEnrollmentStatus');

  Future<NativeBridgeResult<bool>> hasEnrolledVoiceProfile() async =>
      _boolResult(await _call(_voiceChannel, 'hasEnrolledVoiceProfile'), (v) => v);

  Future<NativeBridgeResult<void>> deleteEnrolledVoiceProfile() async =>
      _voidResult(await _call(_voiceChannel, 'deleteEnrolledVoiceProfile'));

  /// Starts one-shot Android SpeechRecognizer recognition.
  ///
  /// `requireOffline` is passed to Kotlin. Native code must use
  /// SpeechRecognizer.createOnDeviceSpeechRecognizer when true and must fail
  /// rather than silently falling back to an online recognizer.
  Future<NativeBridgeResult<void>> startSpeechRecognition({
    required String languageCode,
    bool requireOffline = true,
  }) async {
    final language = languageCode.trim();
    if (language.isEmpty) {
      return _invalidArguments('A speech recognition language is required.');
    }
    if (_isDisposed) return _disposedResult<void>();
    if (!isAndroid) return _unsupportedResult<void>();

    // Ensure the event listener is attached before native recognition starts.
    final eventResult = await startListeningToEvents();
    if (!eventResult.isSuccess &&
        eventResult.errorCode != 'VOICE_EVENT_CHANNEL_NOT_REGISTERED') {
      return _castFailure<void>(eventResult);
    }
    if (eventResult.errorCode == 'VOICE_EVENT_CHANNEL_NOT_REGISTERED') {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notImplemented,
        message: 'Speech recognition events cannot be received until MainActivity registers the voice EventChannel.',
        errorCode: 'VOICE_EVENT_CHANNEL_NOT_REGISTERED',
      );
    }

    final r = await _call(_voiceChannel, 'startSpeechRecognition', {
      'languageCode': language,
      'requireOffline': requireOffline,
    });
    if (!r.isSuccess) return _castFailure<void>(r);

    // The supplied Kotlin VoiceChannel returns true only after recognition
    // has accepted the start request. Treat any other payload as failure.
    if (r.data != true) {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: 'Android could not start speech recognition.',
        errorCode: 'SPEECH_RECOGNITION_START_FAILED',
      );
    }
    _isListening = true;
    _emit(
      NativeEventType.speechStarted,
      {'languageCode': language, 'requireOffline': requireOffline},
    );
    return NativeBridgeResult<void>.success();
  }

  Future<NativeBridgeResult<void>> stopSpeechRecognition() async {
    final r = await _call(_voiceChannel, 'stopSpeechRecognition');
    if (!r.isSuccess) return _castFailure<void>(r);

    // Kotlin returns an explicit stop acknowledgement. Do not report that the
    // recognizer released the microphone merely because the MethodChannel call
    // itself completed without throwing.
    final response = _map(r.data);
    final acknowledged = r.data == true || response?['success'] == true ||
        response?['stopped'] == true;
    if (!acknowledged) {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: response?['message']?.toString() ??
            'Android did not confirm that speech recognition stopped.',
        errorCode: 'SPEECH_RECOGNITION_STOP_NOT_CONFIRMED',
      );
    }

    _isListening = false;
    _emit(NativeEventType.listeningStopped, {'source': 'speechRecognition'});
    return NativeBridgeResult<void>.success(
      message: 'Android confirmed that speech recognition stopped.',
    );
  }

  Future<NativeBridgeResult<void>> cancelSpeechRecognition() async {
    final r = await _call(_voiceChannel, 'cancelSpeechRecognition');
    if (!r.isSuccess) return _castFailure<void>(r);

    final response = _map(r.data);
    final acknowledged = r.data == true ||
        response?['success'] == true ||
        response?['stopped'] == true ||
        response?['cancelled'] == true;
    if (!acknowledged) {
      return NativeBridgeResult<void>.failure(
        status: NativeBridgeStatus.notAvailable,
        message: response?['message']?.toString() ??
            'Android did not confirm that speech recognition was cancelled.',
        errorCode: 'SPEECH_RECOGNITION_CANCEL_NOT_CONFIRMED',
      );
    }

    _isListening = false;
    _emit(NativeEventType.listeningStopped, {
      'source': 'speechRecognition',
      'cancelled': true,
    });
    return NativeBridgeResult<void>.success(
      message: 'Android confirmed that speech recognition was cancelled.',
    );
  }

  /// Speaks text using Android TextToSpeech.
  ///
  /// Voice and tuning arguments use the exact keys accepted by VoiceChannel.
  /// Per-utterance volume is rejected because the current Kotlin engine has no
  /// volume parameter; this avoids silently pretending the setting was applied.
  Future<NativeBridgeResult<Map<String, dynamic>>> speak(
      String text, {
        String language = 'en',
        String? voiceId,
        double? speechRate,
        double? pitch,
        double? volume,
      }) async {
    if (text.trim().isEmpty) {
      return _invalidArguments<Map<String, dynamic>>('Text cannot be empty.');
    }
    if (language.trim().isEmpty) {
      return _invalidArguments<Map<String, dynamic>>('A TTS language is required.');
    }
    if (speechRate != null && speechRate <= 0) {
      return _invalidArguments<Map<String, dynamic>>('Speech rate must be greater than zero.');
    }
    if (pitch != null && pitch <= 0) {
      return _invalidArguments<Map<String, dynamic>>('Speech pitch must be greater than zero.');
    }
    if (volume != null) {
      return NativeBridgeResult<Map<String, dynamic>>.failure(
        status: NativeBridgeStatus.notImplemented,
        message: 'The current Android TTS implementation does not support per-utterance volume.',
        errorCode: 'TTS_VOLUME_NOT_SUPPORTED',
      );
    }

    final arguments = <String, dynamic>{
      'text': text,
      'language': language.trim(),
    };
    if (voiceId != null && voiceId.trim().isNotEmpty) {
      arguments['voiceName'] = voiceId.trim();
    }
    if (speechRate != null) arguments['speechRate'] = speechRate;
    if (pitch != null) arguments['speechPitch'] = pitch;

    final r = await _call(_voiceChannel, 'speak', arguments);
    if (!r.isSuccess) return _castFailure<Map<String, dynamic>>(r);

    // VoiceChannel must return the UUID created by TextToSpeechEngine:
    // either {utteranceId: "..."} or the ID string itself. A boolean success
    // value is insufficient because later callbacks could not be correlated
    // safely when multiple utterances overlap.
    final responseMap = _map(r.data);
    final utteranceId = (responseMap?['utteranceId'] ??
        responseMap?['id'] ??
        (r.data is String ? r.data : null))
        ?.toString()
        .trim();

    if (utteranceId == null || utteranceId.isEmpty) {
      return NativeBridgeResult<Map<String, dynamic>>.failure(
        status: NativeBridgeStatus.error,
        message: 'Android accepted speech but did not return its utterance ID. '
            'Update VoiceChannel.speak to return the TextToSpeechEngine utteranceId.',
        errorCode: 'TTS_UTTERANCE_ID_MISSING',
      );
    }

    if (_pendingTtsRequests.containsKey(utteranceId)) {
      return NativeBridgeResult<Map<String, dynamic>>.failure(
        status: NativeBridgeStatus.error,
        message: 'Android returned a duplicate TTS utterance ID.',
        errorCode: 'TTS_DUPLICATE_UTTERANCE_ID',
      );
    }

    _pendingTtsRequests[utteranceId] = _PendingTtsRequest(
      utteranceId: utteranceId,
      text: text,
      createdAt: DateTime.now(),
    );

    debugPrint('Kutty TTS request registered: $utteranceId');

    // A native TTS callback can occasionally be lost (service restart,
    // platform-channel interruption, or engine failure). Bound the lifetime
    // of each pending request so Flutter cannot wait forever.
    final registeredRequest = _pendingTtsRequests[utteranceId];
    Future<void>.delayed(const Duration(seconds: 60), () {
      if (_isDisposed || registeredRequest == null) return;
      if (!identical(_pendingTtsRequests[utteranceId], registeredRequest)) {
        return;
      }

      _pendingTtsRequests.remove(utteranceId);
      _rememberCompletedTtsId(utteranceId);
      _emit(
        NativeEventType.ttsError,
        {
          'utteranceId': utteranceId,
          'text': registeredRequest.text,
          'message': 'Text-to-speech timed out waiting for Android completion.',
          'errorCode': 'TTS_COMPLETION_TIMEOUT',
          'timedOut': true,
        },
      );
      debugPrint('Kutty TTS request timed out: $utteranceId');
    });

    final earlyEvents = _earlyTtsEvents.remove(utteranceId);
    if (earlyEvents != null) {
      _bufferedEarlyTtsEventCount -= earlyEvents.length;
      for (final earlyEvent in earlyEvents) {
        final rawType = earlyEvent['_eventType']?.toString();
        final eventType = NativeEventType.values.firstWhere(
              (value) => value.name == rawType,
          orElse: () => NativeEventType.unknown,
        );
        final correlated = _correlateTtsEvent(eventType, earlyEvent);
        if (correlated != null) _emit(eventType, correlated);
      }
    }

    return NativeBridgeResult<Map<String, dynamic>>.success(
      data: Map<String, dynamic>.unmodifiable({
        'utteranceId': utteranceId,
        'text': text,
      }),
      message: 'Speech request sent to Android (utterance: $utteranceId).',
    );
  }

  /// Stops the current Android TTS utterance.
  Future<NativeBridgeResult<void>> stopSpeaking() async {
    final r = await _call(_voiceChannel, 'stopSpeaking');
    return _voidResult(r);
  }

  /// Selects the language used by the native TextToSpeech engine.
  /// Kotlin accepts setLanguage({languageCode: ...}).
  Future<NativeBridgeResult<void>> setTtsLanguage({
    required String languageCode,
  }) async {
    final language = languageCode.trim();
    if (language.isEmpty) {
      return _invalidArguments('A TTS language code is required.');
    }
    final r = await _call(
      _voiceChannel,
      'setLanguage',
      {'languageCode': language},
    );
    if (!r.isSuccess) return _castFailure<void>(r);
    return NativeBridgeResult<void>.success(
      message: 'TTS language selection sent to Android.',
    );
  }

  /// Selects an installed Android TTS voice by its native voice identifier.
  /// Kotlin accepts selectVoice({voiceName: ...}).
  Future<NativeBridgeResult<void>> setTtsVoice({
    required String voiceId,
  }) async {
    final id = voiceId.trim();
    if (id.isEmpty) {
      return _invalidArguments('A TTS voice ID is required.');
    }
    final r = await _call(
      _voiceChannel,
      'selectVoice',
      {'voiceName': id},
    );
    if (!r.isSuccess) return _castFailure<void>(r);
    return NativeBridgeResult<void>.success(
      message: 'TTS voice selection sent to Android.',
    );
  }

  /// Selects a male/female voice preference using Android's native TTS engine.
  /// Kotlin VoiceChannel handles the `setVoiceGender` method with a `gender`
  /// argument. Android may reject the preference if no matching voice exists.
  Future<NativeBridgeResult<void>> setTtsVoiceGender({
    required String gender,
  }) async {
    final value = gender.trim().toLowerCase();
    if (value != 'male' && value != 'female' && value != 'default') {
      return _invalidArguments(
        'TTS voice gender must be male, female or default.',
      );
    }

    final r = await _call(
      _voiceChannel,
      'setVoiceGender',
      {'gender': value},
    );
    if (!r.isSuccess) return _castFailure<void>(r);
    return NativeBridgeResult<void>.success(
      message: 'TTS voice gender preference sent to Android.',
    );
  }

  /// Returns voices installed and exposed by Android's TTS engine.
  /// Kotlin exposes getAvailableVoices() without arguments; language filtering is local.
  Future<NativeBridgeResult<List<NativeTtsVoice>>> getAvailableTtsVoices({
    String? languageCode,
  }) async {
    final language = languageCode?.trim();

    final r = await _call(
      _voiceChannel,
      'getAvailableVoices',
    );
    if (!r.isSuccess) return _castFailure<List<NativeTtsVoice>>(r);

    final list = _mapList(r.data);
    if (list == null) return _invalidListFailure<List<NativeTtsVoice>>();

    return NativeBridgeResult<List<NativeTtsVoice>>.success(
      data: list
          .map(NativeTtsVoice.fromMap)
          .where((voice) => voice.id.trim().isNotEmpty)
          .where((voice) => language == null || language.isEmpty ||
          (voice.language ?? '').toLowerCase().startsWith(language.toLowerCase()))
          .toList(growable: false),
    );
  }

  /// Reads the current native TTS status.
  ///
  /// Uses the actual getTextToSpeechStatus method exposed by VoiceChannel.
  Future<NativeBridgeResult<NativeTtsStatus>> getTtsStatus() async {
    final r = await _call(_voiceChannel, 'getTextToSpeechStatus');
    if (!r.isSuccess) return _castFailure<NativeTtsStatus>(r);
    final map = _map(r.data);
    if (map == null) return _invalidMapFailure<NativeTtsStatus>();

    return NativeBridgeResult<NativeTtsStatus>.success(
      data: NativeTtsStatus.fromMap(map),
    );
  }

  /// Returns installed Android TTS languages from the native engine.
  Future<NativeBridgeResult<List<Map<String, dynamic>>>>
  getAvailableTtsLanguages() async {
    final r = await _call(_voiceChannel, 'getAvailableLanguages');
    if (!r.isSuccess) {
      return _castFailure<List<Map<String, dynamic>>>(r);
    }
    final list = _mapList(r.data);
    if (list == null) {
      return _invalidListFailure<List<Map<String, dynamic>>>();
    }
    return NativeBridgeResult.success(data: List.unmodifiable(list));
  }

  Future<NativeBridgeResult<void>> setTtsSpeechRate({
    required double rate,
  }) async {
    if (!rate.isFinite || rate <= 0) {
      return _invalidArguments('Speech rate must be a positive number.');
    }
    return _voidResult(await _call(
      _voiceChannel,
      'setSpeechRate',
      {'rate': rate},
    ));
  }

  Future<NativeBridgeResult<void>> setTtsSpeechPitch({
    required double pitch,
  }) async {
    if (!pitch.isFinite || pitch <= 0) {
      return _invalidArguments('Speech pitch must be a positive number.');
    }
    return _voidResult(await _call(
      _voiceChannel,
      'setSpeechPitch',
      {'pitch': pitch},
    ));
  }

  Future<NativeBridgeResult<bool>> isTtsSpeaking() async {
    final r = await _call(_voiceChannel, 'isSpeaking');
    return _boolResult(r, (value) => value);
  }

  Future<NativeBridgeResult<bool>> isTtsReady() async {
    final r = await _call(_voiceChannel, 'isTextToSpeechReady');
    return _boolResult(r, (value) => value);
  }

  Future<NativeBridgeResult<bool>> isVoiceServiceRunning() async {
    final r = await _call(_voiceChannel, 'isVoiceServiceRunning');
    return _boolResult(r, (value) => value);
  }

  // ---------------------------------------------------------------------------
  // BLUETOOTH — BluetoothChannel
  // ---------------------------------------------------------------------------

  Future<NativeBridgeResult<Map<String, dynamic>>> getBluetoothState() async {
    final r = await _call(_bluetoothChannel, 'getBluetoothStatus');
    if (!r.isSuccess) return _castFailure<Map<String, dynamic>>(r);
    final map = _map(r.data);
    if (map == null) return _invalidMapFailure<Map<String, dynamic>>();
    return NativeBridgeResult.success(data: Map.unmodifiable(map));
  }

  Future<NativeBridgeResult<bool>> isBluetoothAvailable() async {
    final r = await _call(_bluetoothChannel, 'isBluetoothAvailable');
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<bool>> isBluetoothEnabled() async {
    final r = await _call(_bluetoothChannel, 'isBluetoothEnabled');
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<bool>> checkBluetoothPermission() async {
    final r = await _call(_bluetoothChannel, 'checkBluetoothPermission');
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<void>> requestBluetoothEnable() async =>
      _voidResult(await _call(_bluetoothChannel, 'requestBluetoothEnable'));

  Future<NativeBridgeResult<void>> requestBluetoothDisable() async =>
      _voidResult(await _call(_bluetoothChannel, 'requestBluetoothDisable'));

  Future<NativeBridgeResult<void>> openBluetoothSettings() async =>
      _voidResult(await _call(_bluetoothChannel, 'openBluetoothSettings'));

  Future<NativeBridgeResult<void>> openPairingSettings() async =>
      _voidResult(await _call(_bluetoothChannel, 'openPairingSettings'));

  // ---------------------------------------------------------------------------
  // CONTACTS — ContactChannel
  // ---------------------------------------------------------------------------

  Future<NativeBridgeResult<bool>> checkContactPermission() async {
    final r = await _call(_contactsChannel, 'checkContactPermission');
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<List<Map<String, dynamic>>>> getContacts({
    int limit = 500,
  }) async {
    final r = await _call(_contactsChannel, 'getContacts', {'limit': limit});
    if (!r.isSuccess) return _castFailure<List<Map<String, dynamic>>>(r);
    final list = _mapList(r.data);
    if (list == null) return _invalidListFailure<List<Map<String, dynamic>>>();
    return NativeBridgeResult.success(data: List.unmodifiable(list));
  }

  Future<NativeBridgeResult<List<Map<String, dynamic>>>> searchContacts(
      String query,
      ) async {
    if (query.trim().isEmpty) return _invalidArguments('Search query is required.');
    final r = await _call(_contactsChannel, 'searchContacts', {'query': query.trim()});
    if (!r.isSuccess) return _castFailure<List<Map<String, dynamic>>>(r);
    final list = _mapList(r.data);
    if (list == null) return _invalidListFailure<List<Map<String, dynamic>>>();
    return NativeBridgeResult.success(data: List.unmodifiable(list));
  }

  Future<NativeBridgeResult<Map<String, dynamic>>> getContact(
      String contactId,
      ) async {
    final r = await _call(_contactsChannel, 'getContact', {'contactId': contactId});
    if (!r.isSuccess) return _castFailure<Map<String, dynamic>>(r);
    final map = _map(r.data);
    if (map == null) return _invalidMapFailure<Map<String, dynamic>>();
    return NativeBridgeResult.success(data: Map.unmodifiable(map));
  }

  Future<NativeBridgeResult<Map<String, dynamic>>> findContactByNumber(
      String number,
      ) async {
    final r = await _call(_contactsChannel, 'findContactByNumber', {'number': number});
    if (!r.isSuccess) return _castFailure<Map<String, dynamic>>(r);
    final map = _map(r.data);
    if (map == null) return _invalidMapFailure<Map<String, dynamic>>();
    return NativeBridgeResult.success(data: Map.unmodifiable(map));
  }

  // ---------------------------------------------------------------------------
  // DEVICE — DeviceChannel
  // ---------------------------------------------------------------------------

  Future<NativeBridgeResult<Map<String, dynamic>>> getDeviceInfo() async =>
      _mapCall(_deviceChannel, 'getDeviceInfo');
  Future<NativeBridgeResult<Map<String, dynamic>>> getBatteryInfo() async =>
      _mapCall(_deviceChannel, 'getBatteryInfo');
  Future<NativeBridgeResult<Map<String, dynamic>>> getNetworkStatus() async =>
      _mapCall(_deviceChannel, 'getNetworkStatus');
  Future<NativeBridgeResult<Map<String, dynamic>>> getDeviceStatus() async =>
      _mapCall(_deviceChannel, 'getDeviceStatus');
  Future<NativeBridgeResult<Map<String, dynamic>>> getFlashlightStatus() async =>
      _mapCall(_deviceChannel, 'getFlashlightStatus');
  Future<NativeBridgeResult<Map<String, dynamic>>> getDeviceCapabilities() async =>
      _mapCall(_deviceChannel, 'getDeviceCapabilities');

  Future<NativeBridgeResult<Map<String, dynamic>>> getVolume({
    String stream = 'media',
  }) async => _mapCall(_deviceChannel, 'getVolume', {'stream': stream});

  Future<NativeBridgeResult<void>> setVolume({
    required String stream,
    required int volume,
  }) async => _voidResult(await _call(
      _deviceChannel, 'setVolume', {'stream': stream, 'volume': volume}));

  Future<NativeBridgeResult<void>> setFlashlight({
    required bool enabled,
  }) async => _voidResult(await _call(
      _deviceChannel, 'setFlashlight', {'enabled': enabled}));

  Future<NativeBridgeResult<void>> openDeviceSettings({
    String type = 'general',
  }) async => _voidResult(await _call(
      _deviceChannel, 'openSettings', {'type': type}));

  Future<NativeBridgeResult<Map<String, dynamic>>> _mapCall(
      MethodChannel channel,
      String method, [
        Map<String, dynamic>? args,
      ]) async {
    final r = await _call(channel, method, args);
    if (!r.isSuccess) return _castFailure<Map<String, dynamic>>(r);
    final map = _map(r.data);
    if (map == null) return _invalidMapFailure<Map<String, dynamic>>();
    return NativeBridgeResult.success(data: Map.unmodifiable(map));
  }

  // ---------------------------------------------------------------------------
  // NOTIFICATIONS — NotificationChannel
  // ---------------------------------------------------------------------------

  Future<NativeBridgeResult<bool>> checkNotificationPermission() async {
    final r = await _call(_notificationsChannel, 'checkNotificationPermission');
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<bool>> areNotificationsEnabled() async {
    final r = await _call(_notificationsChannel, 'areNotificationsEnabled');
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<bool>> showNotification({
    required int id,
    required String title,
    required String message,
    String? channelId,
  }) async {
    final r = await _call(_notificationsChannel, 'showNotification', {
      'id': id, 'title': title, 'message': message, 'channelId': channelId,
    });
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<bool>> showReminderNotification({
    required int id,
    required String title,
    required String message,
  }) async {
    final r = await _call(_notificationsChannel, 'showReminder', {
      'id': id, 'title': title, 'message': message,
    });
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<bool>> cancelNotification(int id) async {
    final r = await _call(_notificationsChannel, 'cancelNotification', {'id': id});
    return _boolResult(r, (v) => v);
  }

  Future<NativeBridgeResult<bool>> cancelAllNotifications() async {
    final r = await _call(_notificationsChannel, 'cancelAllNotifications');
    return _boolResult(r, (v) => v);
  }

  // ---------------------------------------------------------------------------
  // ALARMS / REMINDERS — actual methods supported by Kotlin channels
  // ---------------------------------------------------------------------------

  Future<NativeBridgeResult<Object?>> scheduleAlarm({
    required int alarmId,
    required int triggerAtMillis,
    required String title,
    String? message,
  }) => _call(_alarmsChannel, 'scheduleExactAlarm', {
    'alarmId': alarmId,
    'triggerAtMillis': triggerAtMillis,
    'title': title,
    'message': message ?? '',
  });

  Future<NativeBridgeResult<Object?>> scheduleReminder({
    required int reminderId,
    required int triggerAtMillis,
    required String title,
    String? message,
    bool exact = false,
  }) => _call(_remindersChannel, 'scheduleReminder', {
    'reminderId': reminderId,
    'triggerAtMillis': triggerAtMillis,
    'title': title,
    'message': message ?? 'Your reminder is due',
    'exact': exact,
  });

  Future<NativeBridgeResult<Object?>> cancelAlarm(int alarmId) =>
      _call(_alarmsChannel, 'cancelAlarm', {'alarmId': alarmId});

  Future<NativeBridgeResult<Object?>> cancelReminder(int reminderId) =>
      _call(_remindersChannel, 'cancelReminder', {'reminderId': reminderId});

  /// Checks whether Android permits exact reminder alarms.
  /// This is a status query only; it does not grant special access.
  Future<NativeBridgeResult<bool>> canScheduleExactAlarms() async {
    final r = await _call(_remindersChannel, 'canScheduleExactAlarms');
    return _boolResult(r, (value) => value);
  }

  /// Opens Android's exact-alarm special-access settings.
  Future<NativeBridgeResult<bool>> openExactAlarmSettings() async {
    final r = await _call(_remindersChannel, 'openExactAlarmSettings');
    return _boolResult(r, (value) => value);
  }

  /// Checks whether a reminder's PendingIntent is currently scheduled.
  Future<NativeBridgeResult<bool>> isReminderScheduled({
    required int reminderId,
  }) async {
    if (reminderId <= 0) {
      return _invalidArguments('A positive reminder ID is required.');
    }
    final r = await _call(
      _remindersChannel,
      'isReminderScheduled',
      {'reminderId': reminderId},
    );
    return _boolResult(r, (value) => value);
  }

  /// Returns the combined reminder, exact-alarm and notification status map.
  Future<NativeBridgeResult<Map<String, dynamic>>> getReminderStatus() =>
      _mapCall(_remindersChannel, 'getReminderStatus');

  /// Returns Android notification permission and app/channel status details.
  Future<NativeBridgeResult<Map<String, dynamic>>> getNotificationStatus() =>
      _mapCall(_remindersChannel, 'getNotificationStatus');

  // ---------------------------------------------------------------------------
  // Features not currently implemented by the supplied Kotlin channels.
  // Return explicit notImplemented rather than calling a non-existent generic
  // channel/method and presenting a false success.
  // ---------------------------------------------------------------------------

  Future<NativeBridgeResult<T>> _notAvailable<T>(String feature) async =>
      NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.notImplemented,
        message: '$feature is not implemented by the current Android MethodChannels.',
        errorCode: 'NATIVE_METHOD_NOT_IMPLEMENTED',
      );

  Future<NativeBridgeResult<NativePermissionInfo>> checkPermission({
    required String permissionId,
  }) async {
    final normalized = permissionId.trim().toLowerCase();
    if (normalized != 'microphone' && normalized != 'record_audio') {
      return _notAvailable('Permission check ($permissionId)');
    }

    final r = await _call(_voiceChannel, 'checkMicrophonePermission');
    if (!r.isSuccess) return _castFailure<NativePermissionInfo>(r);
    if (r.data is! bool) {
      return NativeBridgeResult<NativePermissionInfo>.failure(
        status: NativeBridgeStatus.error,
        message: 'Android returned an unexpected microphone permission status.',
        errorCode: 'INVALID_NATIVE_BOOLEAN',
      );
    }

    final granted = r.data as bool;
    return NativeBridgeResult<NativePermissionInfo>.success(
      data: NativePermissionInfo(
        permissionId: 'microphone',
        isGranted: granted,
        isRequired: true,
        message: granted
            ? 'Microphone permission is granted.'
            : 'Microphone permission is required.',
      ),
    );
  }

  Future<NativeBridgeResult<NativePermissionInfo>> requestPermission({
    required String permissionId,
  }) async {
    final normalized = permissionId.trim().toLowerCase();
    if (normalized != 'microphone' && normalized != 'record_audio') {
      return _notAvailable('Permission request ($permissionId)');
    }

    final r = await _call(_voiceChannel, 'requestMicrophonePermission');
    return _model<NativePermissionInfo>(
      r,
      NativePermissionInfo.fromMap,
      'INVALID_MICROPHONE_PERMISSION_RESPONSE',
    );
  }

  Future<NativeBridgeResult<NativePermissionInfo>> checkSpecialAccess({
    required String accessId,
  }) => _notAvailable('Special access check ($accessId)');

  Future<NativeBridgeResult<void>> openSpecialAccessSettings({
    required String accessId,
  }) => _notAvailable('Special access settings ($accessId)');

  Future<NativeBridgeResult<void>> openAppSettings() =>
      _notAvailable('Open app settings');

  Future<NativeBridgeResult<NativeFeatureInfo>> checkFeatureAvailability({
    required String featureId,
  }) => _notAvailable('Feature availability ($featureId)');

  Future<NativeBridgeResult<void>> openDialer({String? phoneNumber}) =>
      _notAvailable('Open dialer');

  Future<NativeBridgeResult<void>> makePhoneCall({
    required String phoneNumber,
    required bool confirmed,
  }) => _notAvailable('Direct phone call');

  Future<NativeBridgeResult<void>> openWhatsApp() =>
      _notAvailable('Open WhatsApp');

  Future<NativeBridgeResult<void>> openWhatsAppChat({
    required String phoneNumber,
  }) => _notAvailable('Open WhatsApp chat');

  Future<NativeBridgeResult<void>> prepareWhatsAppMessage({
    required String phoneNumber,
    required String message,
    required bool confirmed,
  }) => _notAvailable('Prepare WhatsApp message');

  Future<NativeBridgeResult<List<Map<String, dynamic>>>> getPairedBluetoothDevices() =>
      _notAvailable('Paired Bluetooth devices');

  Future<NativeBridgeResult<void>> connectBluetoothDevice({
    required String deviceAddress,
    required String profileId,
  }) => _notAvailable('Connect Bluetooth device');

  Future<NativeBridgeResult<void>> setDoNotDisturb({required bool enabled}) =>
      _notAvailable('Do Not Disturb control');

  Future<NativeBridgeResult<void>> openNotificationPolicySettings() =>
      _notAvailable('Notification policy settings');

  Future<NativeBridgeResult<void>> setSilentMode({required bool enabled}) =>
      _notAvailable('Silent mode');

  Future<NativeBridgeResult<bool>> isDeviceLocked() =>
      _notAvailable('Device lock state');

  Future<NativeBridgeResult<bool>> hasNotificationListenerAccess() =>
      _notAvailable('Notification listener access status');

  Future<NativeBridgeResult<void>> openNotificationListenerSettings() =>
      _notAvailable('Notification listener settings');

  Future<NativeBridgeResult<List<Map<String, dynamic>>>> getRecentNotifications({
    int limit = 20,
  }) => _notAvailable('Recent notifications');

  NativeBridgeResult<T> _invalidArguments<T>(String message) =>
      NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.invalidArguments,
        message: message,
        errorCode: 'INVALID_ARGUMENTS',
      );

  NativeBridgeResult<T> _invalidMapFailure<T>() =>
      NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.error,
        message: 'Android returned an invalid map response.',
        errorCode: 'INVALID_NATIVE_MAP',
      );

  NativeBridgeResult<T> _invalidListFailure<T>() =>
      NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.error,
        message: 'Android returned an invalid list response.',
        errorCode: 'INVALID_NATIVE_LIST',
      );

  NativeBridgeResult<T> _unsupportedResult<T>() =>
      NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.unsupportedPlatform,
        message: 'This feature is available only on Android.',
        errorCode: 'UNSUPPORTED_PLATFORM',
      );

  NativeBridgeResult<T> _notImplementedResult<T>() =>
      NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.notImplemented,
        message: 'The corresponding Android MethodChannel method is not registered.',
        errorCode: 'NATIVE_METHOD_NOT_IMPLEMENTED',
      );

  NativeBridgeResult<T> _disposedResult<T>() =>
      NativeBridgeResult<T>.failure(
        status: NativeBridgeStatus.error,
        message: 'Native bridge service has been disposed.',
        errorCode: 'NATIVE_BRIDGE_DISPOSED',
      );

  NativeBridgeResult<T> _platformFailure<T>(PlatformException e) {
    final status = switch (e.code) {
      'PERMISSION_DENIED' || 'MIC_PERMISSION_DENIED' ||
      'CONTACT_PERMISSION_DENIED' || 'CONTACT_PERMISSION_REQUIRED' ||
      'BLUETOOTH_PERMISSION_DENIED' => NativeBridgeStatus.permissionDenied,
      'ACCESS_REQUIRED' => NativeBridgeStatus.accessRequired,
      'INVALID_ARGUMENT' || 'INVALID_ARGUMENTS' || 'INVALID_COMMAND' ||
      'INVALID_LANGUAGE' || 'INVALID_VOICE' || 'INVALID_SPEECH_RATE' ||
      'INVALID_SPEECH_PITCH' =>
      NativeBridgeStatus.invalidArguments,
      'NOT_AVAILABLE' || 'OFFLINE_RECOGNITION_UNAVAILABLE' ||
      'RECOGNIZER_BUSY' || 'TTS_NOT_READY' => NativeBridgeStatus.notAvailable,
      'CANCELLED' => NativeBridgeStatus.cancelled,
      'NOT_IMPLEMENTED' => NativeBridgeStatus.notImplemented,
      _ => NativeBridgeStatus.error,
    };
    return NativeBridgeResult<T>.failure(
      status: status,
      message: e.message ?? 'Android operation failed.',
      errorCode: e.code,
    );
  }

  static int? toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _eventsStarted = false;
    _pendingTtsRequests.clear();
    _earlyTtsEvents.clear();
    _recentlyCompletedTtsIds.clear();
    _bufferedEarlyTtsEventCount = 0;
    final subscription = _nativeEventSubscription;
    _nativeEventSubscription = null;
    await subscription?.cancel();
    if (!_eventController.isClosed) {
      await _eventController.close();
    }
  }
}