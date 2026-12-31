import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../services/native_bridge_service.dart';
import 'text_to_speech_engine.dart';

/// Android implementation of [TextToSpeechDriver].
///
/// This driver maps the engine's queue ID to the utterance ID returned by
/// Android. Every event emitted to [events] contains both IDs, so an event
/// from an older utterance cannot complete a newer queue item.
///
/// This class uses the existing NativeBridgeService. It does not create a
/// second Android TextToSpeech instance.
class NativeTextToSpeechDriver implements TextToSpeechDriver {
  NativeTextToSpeechDriver({required this.nativeBridge});

  final NativeBridgeService nativeBridge;

  final StreamController<TextToSpeechDriverEvent> _events =
  StreamController<TextToSpeechDriverEvent>.broadcast();

  StreamSubscription<NativeBridgeEvent>? _nativeSubscription;

  bool _initialized = false;
  bool _disposed = false;
  bool _speaking = false;

  TextToSpeechConfiguration? _configuration;

  // The queue ID is known before calling the bridge. Android's utterance ID
  // is only known after nativeBridge.speak() returns.
  String? _startingQueueId;
  String? _activeQueueId;
  String? _activeUtteranceId;

  // Native callbacks may arrive before speak() returns its utterance ID.
  // Buffer only events belonging to the request currently being started.
  final Map<String, List<NativeBridgeEvent>> _earlyNativeEvents =
  <String, List<NativeBridgeEvent>>{};

  static const int _maximumEarlyEvents = 32;
  int _earlyNativeEventCount = 0;

  @override
  Stream<TextToSpeechDriverEvent> get events => _events.stream;

  @override
  bool get supportsPause => false;

  @override
  bool get supportsVolume => false;

  @override
  Future<TextToSpeechDriverResult> initialize({
    required TextToSpeechConfiguration config,
  }) async {
    if (_disposed) {
      return _failure('TTS driver has been disposed.', 'TTS_DISPOSED');
    }

    if (!nativeBridge.isSupportedPlatform) {
      return _failure(
        'Native Android text-to-speech is unavailable on this platform.',
        'TTS_UNSUPPORTED_PLATFORM',
      );
    }

    try {
      // Subscribe before requesting readiness/configuration so callbacks
      // cannot be missed during initialization.
      _nativeSubscription ??= nativeBridge.events.listen(
        _handleNativeEvent,
        onError: (Object error, StackTrace stackTrace) {
          _emitDriverError(
            queueId: _activeQueueId,
            utteranceId: _activeUtteranceId,
            message: 'Native TTS event stream failed: $error',
            errorCode: 'TTS_EVENT_STREAM_ERROR',
          );
        },
      );

      final eventsResult = await nativeBridge.startListeningToEvents();
      if (!eventsResult.isSuccess) {
        return _failure(
          eventsResult.message ?? 'Unable to listen to native TTS events.',
          eventsResult.errorCode ?? 'TTS_EVENT_LISTENER_FAILED',
        );
      }

      final ready = await nativeBridge.isTtsReady();
      if (!ready.isSuccess || ready.data != true) {
        return _failure(
          ready.message ?? 'Android TTS is not ready.',
          ready.errorCode ?? 'TTS_NOT_READY',
        );
      }

      _initialized = true;
      return updateConfiguration(config);
    } catch (error) {
      return _failure(
        'Unable to initialize Android TTS: $error',
        'TTS_INITIALIZATION_FAILED',
      );
    }
  }

  @override
  Future<TextToSpeechDriverResult> updateConfiguration(
      TextToSpeechConfiguration config,
      ) async {
    if (_disposed) {
      return _failure('TTS driver has been disposed.', 'TTS_DISPOSED');
    }

    final language = await nativeBridge.setTtsLanguage(
      languageCode: config.languageCode,
    );
    if (!language.isSuccess) {
      return _failure(
        language.message ?? 'Selected TTS language is unavailable.',
        language.errorCode ?? 'TTS_LANGUAGE_FAILED',
      );
    }

    final rate = await nativeBridge.setTtsSpeechRate(
      rate: config.speechSpeed,
    );
    if (!rate.isSuccess) {
      return _failure(
        rate.message ?? 'Unable to apply speech speed.',
        rate.errorCode ?? 'TTS_RATE_FAILED',
      );
    }

    if (config.voiceId != null && config.voiceId!.trim().isNotEmpty) {
      final voice = await nativeBridge.setTtsVoice(
        voiceId: config.voiceId!.trim(),
      );
      if (!voice.isSuccess) {
        return _failure(
          voice.message ?? 'The selected TTS voice is unavailable.',
          voice.errorCode ?? 'TTS_VOICE_FAILED',
        );
      }
    } else {
      final gender = await nativeBridge.setTtsVoiceGender(
        gender: config.voiceGender,
      );
      if (!gender.isSuccess) {
        return _failure(
          gender.message ?? 'The requested voice gender is unavailable.',
          gender.errorCode ?? 'TTS_GENDER_FAILED',
        );
      }
    }

    _configuration = config;
    return TextToSpeechDriverResult.success(
      message:
      'Language, voice and speech rate applied. Native volume control is unavailable.',
    );
  }

  @override
  Future<TextToSpeechDriverResult> setLanguage(String languageCode) async {
    if (_disposed) {
      return _failure('TTS driver has been disposed.', 'TTS_DISPOSED');
    }

    final language = languageCode.trim();
    if (language.isEmpty) {
      return _failure('A language code is required.', 'TTS_LANGUAGE_EMPTY');
    }

    final result = await nativeBridge.setTtsLanguage(
      languageCode: language,
    );
    if (!result.isSuccess) {
      return _failure(
        result.message ?? 'Language selection failed.',
        result.errorCode ?? 'TTS_LANGUAGE_FAILED',
      );
    }

    final old = _configuration;
    if (old != null) {
      _configuration = TextToSpeechConfiguration(
        languageCode: language,
        voiceGender: old.voiceGender,
        voiceId: old.voiceId,
        speechSpeed: old.speechSpeed,
        speechVolume: old.speechVolume,
        voiceEnabled: old.voiceEnabled,
        interruptibleSpeechEnabled: old.interruptibleSpeechEnabled,
      );
    }

    return TextToSpeechDriverResult.success(message: 'Language selected.');
  }

  @override
  Future<TextToSpeechDriverResult> selectVoice(String voiceId) async {
    if (_disposed) {
      return _failure('TTS driver has been disposed.', 'TTS_DISPOSED');
    }

    final id = voiceId.trim();
    if (id.isEmpty) {
      return _failure('A voice ID is required.', 'TTS_VOICE_ID_EMPTY');
    }

    final result = await nativeBridge.setTtsVoice(voiceId: id);
    if (!result.isSuccess) {
      return _failure(
        result.message ?? 'Voice selection failed.',
        result.errorCode ?? 'TTS_VOICE_FAILED',
      );
    }

    final old = _configuration;
    if (old != null) {
      _configuration = TextToSpeechConfiguration(
        languageCode: old.languageCode,
        voiceGender: old.voiceGender,
        voiceId: id,
        speechSpeed: old.speechSpeed,
        speechVolume: old.speechVolume,
        voiceEnabled: old.voiceEnabled,
        interruptibleSpeechEnabled: old.interruptibleSpeechEnabled,
      );
    }

    return TextToSpeechDriverResult.success(message: 'Voice selected.');
  }

  @override
  Future<List<TextToSpeechVoice>> getAvailableVoices({
    String? languageCode,
  }) async {
    if (_disposed) return const <TextToSpeechVoice>[];

    final result = await nativeBridge.getAvailableTtsVoices(
      languageCode: languageCode,
    );
    if (!result.isSuccess || result.data == null) {
      return const <TextToSpeechVoice>[];
    }

    return result.data!
        .map(
          (voice) => TextToSpeechVoice(
        id: voice.id,
        name: voice.name,
        language: voice.language,
        country: voice.country,
        variant: voice.variant,
        quality: voice.quality,
        latency: voice.latency,
        isNetworkConnectionRequired: voice.isNetworkConnectionRequired,
        isDefault: voice.isDefault,
        features: voice.features,
      ),
    )
        .toList(growable: false);
  }

  @override
  Future<TextToSpeechDriverResult> getStatus() async {
    if (_disposed) {
      return _failure('TTS driver has been disposed.', 'TTS_DISPOSED');
    }

    final result = await nativeBridge.getTtsStatus();
    if (!result.isSuccess || result.data == null) {
      return _failure(
        result.message ?? 'Unable to read Android TTS status.',
        result.errorCode ?? 'TTS_STATUS_FAILED',
      );
    }

    final native = result.data!;
    _speaking = native.isSpeaking;

    return TextToSpeechDriverResult.success(
      message:
      'Ready: ${native.isReady}; speaking: ${native.isSpeaking}; '
          'language: ${native.language ?? 'unknown'}; '
          'voice: ${native.voiceId ?? 'default'}.',
    );
  }

  @override
  Future<TextToSpeechDriverResult> speak(
      String text, {
        required String queueId,
      }) async {
    if (_disposed || !_initialized) {
      return _failure('Android TTS is not initialized.', 'TTS_NOT_READY');
    }

    final normalizedQueueId = queueId.trim();
    if (normalizedQueueId.isEmpty) {
      return _failure('A queue ID is required.', 'TTS_QUEUE_ID_EMPTY');
    }

    if (text.trim().isEmpty) {
      return _failure('There is no text to speak.', 'TTS_EMPTY_TEXT');
    }

    if (_startingQueueId != null ||
        _activeQueueId != null ||
        _activeUtteranceId != null) {
      return _failure(
        'Another native speech request is still active.',
        'TTS_REQUEST_ALREADY_ACTIVE',
      );
    }

    final config = _configuration;
    if (config == null) {
      return _failure(
        'TTS configuration is unavailable.',
        'TTS_CONFIG_MISSING',
      );
    }

    // Reserve the queue before awaiting the platform call. Events received
    // while the method-channel response is pending can now be buffered.
    _startingQueueId = normalizedQueueId;

    try {
      final result = await nativeBridge.speak(
        text,
        language: config.languageCode,
        voiceId: config.voiceId,
        speechRate: config.speechSpeed,
      );

      if (_disposed) {
        _startingQueueId = null;
        return _failure('TTS driver has been disposed.', 'TTS_DISPOSED');
      }

      if (!result.isSuccess) {
        _discardStartingRequest(normalizedQueueId);
        return _failure(
          result.message ?? 'Android could not start speech.',
          result.errorCode ?? 'TTS_SPEAK_FAILED',
        );
      }

      final utteranceId = result.data?['utteranceId']?.toString().trim();
      if (utteranceId == null || utteranceId.isEmpty) {
        _discardStartingRequest(normalizedQueueId);
        return _failure(
          'Android accepted speech without returning its utterance ID.',
          'TTS_UTTERANCE_ID_MISSING',
        );
      }

      // Do not allow a native ID to be associated with two queue requests.
      if (_activeUtteranceId == utteranceId) {
        _discardStartingRequest(normalizedQueueId);
        return _failure(
          'Android returned an utterance ID that is already active.',
          'TTS_DUPLICATE_UTTERANCE_ID',
        );
      }

      _activeQueueId = normalizedQueueId;
      _activeUtteranceId = utteranceId;
      _startingQueueId = null;
      _speaking = true;

      // Replay callbacks which arrived before the bridge returned the ID.
      final earlyEvents =
          _earlyNativeEvents.remove(utteranceId) ??
              const <NativeBridgeEvent>[];
      _earlyNativeEventCount -= earlyEvents.length;
      for (final event in earlyEvents) {
        _dispatchMatchedNativeEvent(
          event,
          expectedQueueId: normalizedQueueId,
          expectedUtteranceId: utteranceId,
        );
      }

      return TextToSpeechDriverResult.success(
        message: 'Speech request accepted.',
        utteranceId: utteranceId,
      );
    } catch (error) {
      _discardStartingRequest(normalizedQueueId);
      return _failure(
        'Unable to start Android speech: $error',
        'TTS_SPEAK_EXCEPTION',
      );
    }
  }

  @override
  Future<TextToSpeechDriverResult> stop() async {
    if (_disposed) {
      return _failure('TTS driver has been disposed.', 'TTS_DISPOSED');
    }

    final queueIdAtStop = _activeQueueId;
    final utteranceIdAtStop = _activeUtteranceId;

    final result = await nativeBridge.stopSpeaking();
    if (!result.isSuccess) {
      return _failure(
        result.message ?? 'Unable to stop Android speech.',
        result.errorCode ?? 'TTS_STOP_FAILED',
      );
    }

    // A native stopped callback may already have cleared these values while
    // stopSpeaking() was awaiting its platform response.
    if (_activeQueueId == queueIdAtStop &&
        _activeUtteranceId == utteranceIdAtStop) {
      _emit(
        TextToSpeechDriverEvent.cancelled(
          queueId: queueIdAtStop,
          utteranceId: utteranceIdAtStop,
        ),
      );
      _clearActiveRequest();
    }

    _speaking = false;
    _startingQueueId = null;
    _earlyNativeEvents.clear();
    _earlyNativeEventCount = 0;

    return TextToSpeechDriverResult.success(message: 'Speech stopped.');
  }

  @override
  Future<TextToSpeechDriverResult> pause() async => _failure(
    'Pause is not supported by the current Android TTS bridge.',
    'TTS_PAUSE_UNSUPPORTED',
  );

  @override
  Future<TextToSpeechDriverResult> resume() async => _failure(
    'Resume is not supported by the current Android TTS bridge.',
    'TTS_RESUME_UNSUPPORTED',
  );

  void _handleNativeEvent(NativeBridgeEvent event) {
    if (_disposed) return;

    final nativeId = event.data['utteranceId']?.toString().trim();
    if (nativeId == null || nativeId.isEmpty) return;

    // NativeBridgeService marks an event as matched only after correlating it
    // with the exact speak() call. Never accept uncorrelated native callbacks.
    if (event.data['requestMatched'] != true) return;

    final activeId = _activeUtteranceId;
    final activeQueue = _activeQueueId;

    if (activeId != null && activeQueue != null && nativeId == activeId) {
      _dispatchMatchedNativeEvent(
        event,
        expectedQueueId: activeQueue,
        expectedUtteranceId: activeId,
      );
      return;
    }

    // The native event can beat the MethodChannel response. Buffer it only
    // while a request is known to be starting; otherwise it is stale/unknown.
    if (_startingQueueId != null) {
      _bufferEarlyNativeEvent(nativeId, event);
    }
  }

  void _bufferEarlyNativeEvent(String utteranceId, NativeBridgeEvent event) {
    if (_earlyNativeEventCount >= _maximumEarlyEvents) {
      _removeOldestEarlyEvent();
    }

    final eventsForId =
    _earlyNativeEvents.putIfAbsent(utteranceId, () => <NativeBridgeEvent>[]);
    eventsForId.add(event);
    _earlyNativeEventCount++;
  }

  void _removeOldestEarlyEvent() {
    if (_earlyNativeEvents.isEmpty) {
      _earlyNativeEventCount = 0;
      return;
    }

    final firstId = _earlyNativeEvents.keys.first;
    final firstList = _earlyNativeEvents[firstId];
    if (firstList == null || firstList.isEmpty) {
      _earlyNativeEvents.remove(firstId);
      return;
    }

    firstList.removeAt(0);
    _earlyNativeEventCount--;
    if (firstList.isEmpty) {
      _earlyNativeEvents.remove(firstId);
    }
  }

  void _dispatchMatchedNativeEvent(
      NativeBridgeEvent event, {
        required String expectedQueueId,
        required String expectedUtteranceId,
      }) {
    if (_disposed) return;

    final eventId = event.data['utteranceId']?.toString().trim();
    if (eventId == null || eventId != expectedUtteranceId) return;

    // A terminal event may have cleared the active request while replaying an
    // earlier callback. Reject any later event for that same completed item.
    if (_activeQueueId != expectedQueueId ||
        _activeUtteranceId != expectedUtteranceId) {
      return;
    }

    switch (event.type) {
      case NativeEventType.ttsStarted:
        _speaking = true;
        _emit(
          TextToSpeechDriverEvent.started(
            queueId: expectedQueueId,
            utteranceId: expectedUtteranceId,
          ),
        );
        break;

      case NativeEventType.ttsCompleted:
        _speaking = false;
        _emit(
          TextToSpeechDriverEvent.completed(
            queueId: expectedQueueId,
            utteranceId: expectedUtteranceId,
          ),
        );
        _clearActiveRequest();
        break;

      case NativeEventType.ttsStopped:
        _speaking = false;
        _emit(
          TextToSpeechDriverEvent.cancelled(
            queueId: expectedQueueId,
            utteranceId: expectedUtteranceId,
          ),
        );
        _clearActiveRequest();
        break;

      case NativeEventType.ttsError:
        _speaking = false;
        _emit(
          TextToSpeechDriverEvent.error(
            queueId: expectedQueueId,
            utteranceId: expectedUtteranceId,
            message:
            event.data['message']?.toString() ?? 'Android TTS failed.',
            errorCode:
            event.data['code']?.toString() ?? 'TTS_NATIVE_ERROR',
          ),
        );
        _clearActiveRequest();
        break;

      default:
        break;
    }
  }

  void _emitDriverError({
    required String? queueId,
    required String? utteranceId,
    required String message,
    required String errorCode,
  }) {
    if (queueId == null || utteranceId == null) return;
    _emit(
      TextToSpeechDriverEvent.error(
        queueId: queueId,
        utteranceId: utteranceId,
        message: message,
        errorCode: errorCode,
      ),
    );
  }

  void _discardStartingRequest(String queueId) {
    if (_startingQueueId == queueId) {
      _startingQueueId = null;
    }
    _earlyNativeEvents.clear();
    _earlyNativeEventCount = 0;
  }

  void _clearActiveRequest() {
    _activeQueueId = null;
    _activeUtteranceId = null;
  }

  void _emit(TextToSpeechDriverEvent event) {
    if (!_disposed && !_events.isClosed) {
      _events.add(event);
    }
  }

  TextToSpeechDriverResult _failure(String message, String? code) {
    return TextToSpeechDriverResult.failure(
      message: message,
      errorCode: code,
    );
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;

    try {
      if (_speaking || _startingQueueId != null) {
        await nativeBridge.stopSpeaking();
      }
    } catch (_) {
      // Continue cleanup even if Android cannot stop the current utterance.
    }

    await _nativeSubscription?.cancel();
    _nativeSubscription = null;

    _speaking = false;
    _startingQueueId = null;
    _clearActiveRequest();
    _earlyNativeEvents.clear();
    _earlyNativeEventCount = 0;

    _initialized = false;
    _disposed = true;

    await _events.close();
  }
}
