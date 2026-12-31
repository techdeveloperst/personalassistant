
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../../services/native_bridge_service.dart';

/// ============================================================================
/// TEXT TO SPEECH ENGINE – KUTTY
/// ============================================================================
///
/// Responsibilities:
/// - Convert Kutty's response text into speech.
/// - Load voice preferences from SettingsRepository.
/// - Support male and female voice preferences.
/// - Support language, voice ID, speech speed and volume.
/// - Stop or interrupt ongoing speech.
/// - Queue speech when requested.
/// - Report TTS events and errors.
/// - Respect the user's voice-enabled preference.
///
/// Architecture:
///
/// Command / Assistant Response
///          ↓
/// TextToSpeechEngine
///          ↓
/// SettingsRepository
///          ↓
/// TextToSpeechDriver
///          ↓
/// Android TextToSpeech
///
/// No cloud AI API is used.
///
/// IMPORTANT:
/// TextToSpeechDriver is an adapter contract. The Android implementation
/// must connect it to Android's native TextToSpeech engine.
/// ============================================================================

class TextToSpeechEngine {
  TextToSpeechEngine({
    required SettingsRepository settingsRepository,
    required TextToSpeechDriver driver,
    TextToSpeechEngineConfig config = const TextToSpeechEngineConfig(),
  }) : _settingsRepository = settingsRepository,
        _driver = driver,
        _config = config;

  final SettingsRepository _settingsRepository;
  final TextToSpeechDriver _driver;
  final TextToSpeechEngineConfig _config;

  final StreamController<TextToSpeechEvent> _eventController =
  StreamController<TextToSpeechEvent>.broadcast();

  final List<_SpeechQueueItem> _queue = [];

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isSpeaking = false;
  bool _isPaused = false;
  bool _isProcessingQueue = false;

  int _nextQueueId = 0;
  int? _activeQueueId;
  int _nextDirectRequestId = 0;
  String? _activeDriverQueueId;
  final List<TextToSpeechDriverEvent> _earlyDriverEvents =
  <TextToSpeechDriverEvent>[];

  TextToSpeechStatus _status = TextToSpeechStatus.idle;

  TextToSpeechConfiguration? _configuration;

  String? _lastError;
  String? _lastSpokenText;

  Completer<TextToSpeechResult>? _activeSpeechCompleter;
  String? _activeUtteranceId;

  StreamSubscription<TextToSpeechDriverEvent>? _driverEventSubscription;

  // ==========================================================================
  // GETTERS
  // ==========================================================================

  bool get isInitialized => _isInitialized;

  bool get isDisposed => _isDisposed;

  bool get isSpeaking => _isSpeaking;

  bool get isPaused => _isPaused;

  bool get isProcessingQueue => _isProcessingQueue;

  bool get isVoiceEnabled => _configuration?.voiceEnabled ?? true;

  String? get lastError => _lastError;

  String? get lastSpokenText => _lastSpokenText;

  TextToSpeechStatus get status => _status;

  TextToSpeechConfiguration? get configuration => _configuration;

  int get queuedSpeechCount => _queue.length;

  Stream<TextToSpeechEvent> get events => _eventController.stream;

  // ==========================================================================
  // INITIALIZATION
  // ==========================================================================

  /// Initializes the selected TTS driver and loads saved settings.
  ///
  /// This method does not automatically speak.
  Future<TextToSpeechResult> initialize() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (_isInitialized) {
      return TextToSpeechResult.success(
        message: 'Text-to-speech engine is already initialized.',
      );
    }

    try {
      _setStatus(TextToSpeechStatus.initializing);

      final settingsResult = await _loadConfiguration();

      if (!settingsResult.isSuccess) {
        _setStatus(TextToSpeechStatus.error);

        return settingsResult;
      }

      final config = _configuration!;

      final driverResult = await _driver.initialize(config: config);

      if (!driverResult.isSuccess) {
        _lastError = driverResult.message;

        _setStatus(TextToSpeechStatus.initializationFailed);

        return TextToSpeechResult.failure(
          status: TextToSpeechStatus.initializationFailed,
          message: driverResult.message,
          errorCode: driverResult.errorCode,
        );
      }

      _driverEventSubscription ??= _driver.events.listen(
        _handleDriverEvent,
        onError: (Object error) {
          _lastError = error.toString();

          _setStatus(TextToSpeechStatus.error);

          _emit(
            TextToSpeechEvent.error(
              message: 'The TTS event stream failed.',
              errorCode: 'TTS_EVENT_STREAM_ERROR',
            ),
          );
        },
      );

      _isInitialized = true;

      _setStatus(TextToSpeechStatus.ready);

      return TextToSpeechResult.success(
        message: 'Text-to-speech engine initialized.',
      );
    } catch (_) {
      _setStatus(TextToSpeechStatus.initializationFailed);

      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.initializationFailed,
        message: 'Unable to initialize text-to-speech.',
        errorCode: 'TTS_INITIALIZATION_FAILED',
      );
    }
  }

  // ==========================================================================
  // SETTINGS
  // ==========================================================================

  /// Loads the current user's voice preferences.
  Future<TextToSpeechResult> refreshSettings() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    final result = await _loadConfiguration();

    if (!result.isSuccess) {
      return result;
    }

    if (_isInitialized) {
      final updateResult = await _driver.updateConfiguration(_configuration!);

      if (!updateResult.isSuccess) {
        return TextToSpeechResult.failure(
          status: TextToSpeechStatus.configurationFailed,
          message: updateResult.message,
          errorCode: updateResult.errorCode,
        );
      }
    }

    _emit(
      TextToSpeechEvent.configurationChanged(configuration: _configuration!),
    );

    return TextToSpeechResult.success(message: 'Voice settings refreshed.');
  }

  Future<TextToSpeechResult> _loadConfiguration() async {
    try {
      final settings = await _settingsRepository.getSettings();

      if (settings == null) {
        return TextToSpeechResult.failure(
          status: TextToSpeechStatus.settingsUnavailable,
          message: 'Unable to load the current user voice settings.',
        );
      }

      final gender = settings.voiceGender.trim().toLowerCase();

      if (gender != 'male' && gender != 'female') {
        return TextToSpeechResult.failure(
          status: TextToSpeechStatus.invalidConfiguration,
          message: 'The saved voice gender is invalid.',
        );
      }

      final speed = settings.speechSpeed;
      final volume = settings.speechVolume;

      if (speed < 0.5 || speed > 2.0) {
        return TextToSpeechResult.failure(
          status: TextToSpeechStatus.invalidConfiguration,
          message: 'The saved speech speed is outside the supported range.',
        );
      }

      if (volume < 0.0 || volume > 1.0) {
        return TextToSpeechResult.failure(
          status: TextToSpeechStatus.invalidConfiguration,
          message: 'The saved speech volume is invalid.',
        );
      }

      final language = settings.textToSpeechLanguage.trim();

      if (language.isEmpty) {
        return TextToSpeechResult.failure(
          status: TextToSpeechStatus.invalidConfiguration,
          message: 'Please select a text-to-speech language.',
        );
      }

      _configuration = TextToSpeechConfiguration(
        languageCode: language,
        voiceGender: gender,
        voiceId: settings.voiceId,
        speechSpeed: speed,
        speechVolume: volume,
        voiceEnabled: settings.voiceEnabled,
        interruptibleSpeechEnabled: settings.interruptibleSpeechEnabled,
      );

      return TextToSpeechResult.success(message: 'Voice configuration loaded.');
    } catch (_) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.settingsUnavailable,
        message: 'Unable to read voice settings.',
        errorCode: 'TTS_SETTINGS_LOAD_FAILED',
      );
    }
  }

  // ==========================================================================
  // SPEAK
  // ==========================================================================

  /// Speaks a response immediately.
  ///
  /// If another response is being spoken:
  /// - Interrupts it when [interruptCurrent] is true.
  /// - Otherwise queues the new response.
  ///
  /// [force] is intended for explicit user-requested speech such as
  /// accessibility or preview. It must not bypass privacy restrictions.
  Future<TextToSpeechResult> speak(
      String text, {
        bool interruptCurrent = true,
        bool force = false,
      }) async {
    if (_isDisposed) {
      return _disposedResult();
    }

    final cleanedText = _cleanText(text);

    if (cleanedText.isEmpty) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.emptyText,
        message: 'There is no text to speak.',
      );
    }

    if (cleanedText.length > _config.maximumTextLength) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.textTooLong,
        message: 'The text is too long for a single speech request.',
      );
    }

    if (!_isInitialized) {
      final initialization = await initialize();

      if (!initialization.isSuccess) {
        return initialization;
      }
    }

    if (!isVoiceEnabled && !force) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.voiceDisabled,
        message: 'Voice responses are disabled in Kutty settings.',
      );
    }

    if (_isSpeaking || _isPaused) {
      if (interruptCurrent &&
          (_configuration?.interruptibleSpeechEnabled ?? true)) {
        await stop();
      } else {
        return enqueue(cleanedText);
      }
    }

    final driverQueueId = 'direct_${++_nextDirectRequestId}';
    _activeQueueId = null;
    return _speakNow(cleanedText, driverQueueId: driverQueueId, force: force);
  }

  Future<TextToSpeechResult> _speakNow(
      String text, {
        required String driverQueueId,
        bool force = false,
      }) async {
    if (_isDisposed) {
      return _disposedResult();
    }

    final config = _configuration;

    if (config == null) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.settingsUnavailable,
        message: 'Voice configuration is unavailable.',
      );
    }

    if (!config.voiceEnabled && !force) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.voiceDisabled,
        message: 'Voice responses are disabled.',
      );
    }

    try {
      _setStatus(TextToSpeechStatus.speaking);

      _isSpeaking = true;
      _isPaused = false;

      _lastSpokenText = text;
      _lastError = null;

      final completer = Completer<TextToSpeechResult>();

      _activeSpeechCompleter = completer;
      _activeDriverQueueId = driverQueueId;
      _activeUtteranceId = null;
      _earlyDriverEvents.clear();

      final result = await _driver.speak(
        text,
        queueId: driverQueueId,
      );

      if (!result.isSuccess) {
        _isSpeaking = false;
        _activeUtteranceId = null;
        _activeDriverQueueId = null;
        _activeSpeechCompleter = null;
        _earlyDriverEvents.clear();

        _lastError = result.message;

        _setStatus(TextToSpeechStatus.error);

        final failure = TextToSpeechResult.failure(
          status: TextToSpeechStatus.speechFailed,
          message: result.message,
          errorCode: result.errorCode,
        );

        if (!completer.isCompleted) {
          completer.complete(failure);
        }

        return failure;
      }

      final utteranceId = result.utteranceId?.trim();
      if (utteranceId == null || utteranceId.isEmpty) {
        _isSpeaking = false;
        _activeUtteranceId = null;
        _activeDriverQueueId = null;
        _activeSpeechCompleter = null;
        _earlyDriverEvents.clear();
        final failure = TextToSpeechResult.failure(
          status: TextToSpeechStatus.speechFailed,
          message: 'Android did not return a TTS utterance ID.',
          errorCode: 'TTS_UTTERANCE_ID_MISSING',
        );
        if (!completer.isCompleted) completer.complete(failure);
        _setStatus(TextToSpeechStatus.error);
        return failure;
      }
      _activeUtteranceId = utteranceId;

      // A native callback can arrive between Android accepting the request
      // and this method receiving its utterance ID. Replay only events carrying
      // both IDs for this exact request.
      final earlyEvents = List<TextToSpeechDriverEvent>.of(_earlyDriverEvents);
      _earlyDriverEvents.clear();
      for (final earlyEvent in earlyEvents) {
        if (earlyEvent.queueId == driverQueueId &&
            earlyEvent.utteranceId == utteranceId) {
          _applyDriverEvent(earlyEvent);
        }
      }

      // NativeBridgeService buffers terminal callbacks that arrive before
      // speak() returns, so the matching ID is available before completion
      // events are delivered to this engine.
      // The driver may complete synchronously or asynchronously.
      // If it reports that it has already completed, the event listener
      // may have completed this future before this point.
      return await completer.future;
    } catch (_) {
      _isSpeaking = false;
      _isPaused = false;
      _activeUtteranceId = null;
      _activeDriverQueueId = null;
      _earlyDriverEvents.clear();
      _setStatus(TextToSpeechStatus.error);
      final failure = TextToSpeechResult.failure(
        status: TextToSpeechStatus.speechFailed,
        message: 'Unable to speak the response.',
        errorCode: 'TTS_SPEAK_FAILED',
      );
      _completeActiveSpeech(failure);
      return failure;
    }
  }

  // ==========================================================================
  // SPEECH QUEUE
  // ==========================================================================

  /// Adds speech to the queue.
  ///
  /// Queued speech is processed in FIFO order.
  Future<TextToSpeechResult> enqueue(String text) async {
    if (_isDisposed) {
      return _disposedResult();
    }

    final cleanedText = _cleanText(text);

    if (cleanedText.isEmpty) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.emptyText,
        message: 'There is no text to speak.',
      );
    }

    if (cleanedText.length > _config.maximumTextLength) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.textTooLong,
        message: 'The text is too long.',
      );
    }

    if (!_isInitialized) {
      final result = await initialize();

      if (!result.isSuccess) {
        return result;
      }
    }

    if (!isVoiceEnabled) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.voiceDisabled,
        message: 'Voice responses are disabled.',
      );
    }

    if (_queue.length >= _config.maximumQueueSize) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.queueFull,
        message: 'Kutty speech queue is full.',
      );
    }

    final completer = Completer<TextToSpeechResult>();

    final item = _SpeechQueueItem(
      id: ++_nextQueueId,
      text: cleanedText,
      completer: completer,
    );

    _queue.add(item);

    _emit(TextToSpeechEvent.queued(queueId: item.id, text: cleanedText));

    unawaited(_processQueue());

    return completer.future;
  }

  Future<void> _processQueue() async {
    if (_isDisposed || _isProcessingQueue || _isSpeaking || _isPaused) {
      return;
    }

    _isProcessingQueue = true;

    try {
      while (_queue.isNotEmpty && !_isDisposed) {
        if (_isPaused) break;

        final item = _queue.removeAt(0);

        _activeQueueId = item.id;

        final result = await _speakNow(
          item.text,
          driverQueueId: 'queue_${item.id}',
        );

        if (!item.completer.isCompleted) {
          item.completer.complete(result);
        }

        _activeQueueId = null;

        if (result.isFailure && _config.stopQueueOnFailure) {
          _completePendingQueue(
            TextToSpeechResult.failure(
              status: TextToSpeechStatus.queueCancelled,
              message: 'Speech queue stopped after a failure.',
            ),
          );

          break;
        }
      }
    } finally {
      _isProcessingQueue = false;
    }
  }

  /// Removes all waiting speech without stopping the current speech.
  void clearQueue() {
    _completePendingQueue(
      TextToSpeechResult.failure(
        status: TextToSpeechStatus.cancelled,
        message: 'Queued speech was cancelled.',
      ),
    );
  }

  void _completePendingQueue(TextToSpeechResult result) {
    for (final item in _queue) {
      if (!item.completer.isCompleted) {
        item.completer.complete(result);
      }
    }

    _queue.clear();
  }

  // ==========================================================================
  // STOP / PAUSE / RESUME
  // ==========================================================================

  /// Stops the currently spoken response and clears pending speech.
  Future<TextToSpeechResult> stop({bool clearPendingQueue = true}) async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (clearPendingQueue) {
      clearQueue();
    }

    if (!_isSpeaking && !_isPaused) {
      return TextToSpeechResult.success(
        message: 'No speech is currently active.',
      );
    }

    try {
      _setStatus(TextToSpeechStatus.stopping);
      final stoppingQueueId = _activeDriverQueueId;
      final stoppingUtteranceId = _activeUtteranceId;

      final result = await _driver.stop();

      if (!result.isSuccess) {
        _lastError = result.message;

        return TextToSpeechResult.failure(
          status: TextToSpeechStatus.stopFailed,
          message: result.message,
          errorCode: result.errorCode,
        );
      }

      // The native stopped callback may already have completed this exact
      // request while stopSpeaking() was in flight. Do not emit a second
      // cancellation or touch a newer request in that case.
      if (_activeDriverQueueId == stoppingQueueId &&
          _activeUtteranceId == stoppingUtteranceId) {
        _isSpeaking = false;
        _isPaused = false;
        _activeUtteranceId = null;
        _activeDriverQueueId = null;
        _earlyDriverEvents.clear();

        _completeActiveSpeech(
          TextToSpeechResult.failure(
            status: TextToSpeechStatus.cancelled,
            message: 'Speech was stopped.',
          ),
        );
        _setStatus(TextToSpeechStatus.idle);
        _emit(const TextToSpeechEvent.stopped());
      }

      return TextToSpeechResult.success(message: 'Speech stopped.');
    } catch (_) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.stopFailed,
        message: 'Unable to stop speech.',
      );
    }
  }

  /// Pauses speech if the driver supports it.
  Future<TextToSpeechResult> pause() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (!_isSpeaking || _isPaused) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.notSpeaking,
        message: 'There is no active speech to pause.',
      );
    }

    if (!_driver.supportsPause) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.pauseUnsupported,
        message: 'The installed speech engine does not support pause.',
      );
    }

    final result = await _driver.pause();

    if (!result.isSuccess) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.pauseFailed,
        message: result.message,
        errorCode: result.errorCode,
      );
    }

    _isPaused = true;

    _setStatus(TextToSpeechStatus.paused);

    _emit(const TextToSpeechEvent.paused());

    return TextToSpeechResult.success(message: 'Speech paused.');
  }

  /// Resumes paused speech if the driver supports it.
  Future<TextToSpeechResult> resume() async {
    if (_isDisposed) {
      return _disposedResult();
    }

    if (!_isPaused) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.notPaused,
        message: 'Speech is not paused.',
      );
    }

    if (!_driver.supportsPause) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.pauseUnsupported,
        message: 'The installed speech engine does not support resume.',
      );
    }

    final result = await _driver.resume();

    if (!result.isSuccess) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.resumeFailed,
        message: result.message,
        errorCode: result.errorCode,
      );
    }

    _isPaused = false;
    _isSpeaking = true;

    _setStatus(TextToSpeechStatus.speaking);

    _emit(const TextToSpeechEvent.resumed());

    return TextToSpeechResult.success(message: 'Speech resumed.');
  }

  // ==========================================================================
  // LANGUAGE, VOICE DISCOVERY AND NATIVE STATUS
  // ==========================================================================

  /// Changes the native TTS language and updates the local configuration.
  Future<TextToSpeechResult> setLanguage(String languageCode) async {
    if (_isDisposed) return _disposedResult();
    final language = languageCode.trim();
    if (language.isEmpty) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.invalidConfiguration,
        message: 'A language code is required.',
      );
    }
    if (!_isInitialized) {
      final init = await initialize();
      if (!init.isSuccess) return init;
    }
    final result = await _driver.setLanguage(language);
    if (!result.isSuccess) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.configurationFailed,
        message: result.message,
        errorCode: result.errorCode,
      );
    }
    final old = _configuration!;
    _configuration = TextToSpeechConfiguration(
      languageCode: language,
      voiceGender: old.voiceGender,
      voiceId: old.voiceId,
      speechSpeed: old.speechSpeed,
      speechVolume: old.speechVolume,
      voiceEnabled: old.voiceEnabled,
      interruptibleSpeechEnabled: old.interruptibleSpeechEnabled,
    );
    _emit(
      TextToSpeechEvent.configurationChanged(configuration: _configuration!),
    );
    return TextToSpeechResult.success(message: 'TTS language changed.');
  }

  /// Selects a specific voice installed in Android's TTS engine.
  Future<TextToSpeechResult> selectVoice(String voiceId) async {
    if (_isDisposed) return _disposedResult();
    final id = voiceId.trim();
    if (id.isEmpty) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.invalidConfiguration,
        message: 'A voice ID is required.',
      );
    }
    if (!_isInitialized) {
      final init = await initialize();
      if (!init.isSuccess) return init;
    }
    final result = await _driver.selectVoice(id);
    if (!result.isSuccess) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.configurationFailed,
        message: result.message,
        errorCode: result.errorCode,
      );
    }
    final old = _configuration!;
    _configuration = TextToSpeechConfiguration(
      languageCode: old.languageCode,
      voiceGender: old.voiceGender,
      voiceId: id,
      speechSpeed: old.speechSpeed,
      speechVolume: old.speechVolume,
      voiceEnabled: old.voiceEnabled,
      interruptibleSpeechEnabled: old.interruptibleSpeechEnabled,
    );
    _emit(
      TextToSpeechEvent.configurationChanged(configuration: _configuration!),
    );
    return TextToSpeechResult.success(message: 'TTS voice selected.');
  }

  Future<List<TextToSpeechVoice>> getAvailableVoices({
    String? languageCode,
  }) async {
    if (_isDisposed) return const <TextToSpeechVoice>[];
    if (!_isInitialized) {
      final init = await initialize();
      if (!init.isSuccess) return const <TextToSpeechVoice>[];
    }
    return _driver.getAvailableVoices(languageCode: languageCode);
  }

  /// Returns the live Android TTS readiness/speaking snapshot.
  Future<TextToSpeechResult> refreshNativeStatus() async {
    if (_isDisposed) return _disposedResult();
    if (!_isInitialized) {
      final init = await initialize();
      if (!init.isSuccess) return init;
    }
    final result = await _driver.getStatus();
    if (!result.isSuccess) {
      return TextToSpeechResult.failure(
        status: TextToSpeechStatus.error,
        message: result.message,
        errorCode: result.errorCode,
      );
    }
    return TextToSpeechResult.success(message: result.message);
  }

  // ==========================================================================
  // VOICE PREVIEW
  // ==========================================================================

  /// Speaks a preview using the current saved voice settings.
  ///
  /// Preview uses the same configured voice and does not persist settings.
  Future<TextToSpeechResult> previewVoice({String? previewText}) async {
    final text = previewText?.trim().isNotEmpty == true
        ? previewText!.trim()
        : 'Hello! I am Kutty, your personal assistant.';

    return speak(text, interruptCurrent: true, force: true);
  }

  // ==========================================================================
  // DRIVER EVENT HANDLING
  // ==========================================================================

  void _handleDriverEvent(TextToSpeechDriverEvent event) {
    if (_isDisposed) return;

    final eventQueueId = event.queueId?.trim();
    final eventUtteranceId = event.utteranceId?.trim();
    final activeQueueId = _activeDriverQueueId;
    final activeUtteranceId = _activeUtteranceId;

    // The driver can receive a native callback before speak() has returned its
    // utterance ID. Keep a small bounded buffer and replay only an exact pair.
    if (activeQueueId != null &&
        activeQueueId == eventQueueId &&
        (activeUtteranceId == null || activeUtteranceId.isEmpty) &&
        eventUtteranceId != null && eventUtteranceId.isNotEmpty) {
      if (_earlyDriverEvents.length >= 16) {
        _earlyDriverEvents.removeAt(0);
      }
      _earlyDriverEvents.add(event);
      return;
    }

    if (eventQueueId == null ||
        eventQueueId.isEmpty ||
        eventUtteranceId == null ||
        eventUtteranceId.isEmpty ||
        activeQueueId == null ||
        eventQueueId != activeQueueId ||
        activeUtteranceId == null ||
        eventUtteranceId != activeUtteranceId) {
      debugPrint(
        'Kutty ignored unmatched TTS event: '
            'type=${event.type.name}, eventQueueId=$eventQueueId, '
            'activeQueueId=$activeQueueId, eventUtteranceId=$eventUtteranceId, '
            'activeUtteranceId=$activeUtteranceId',
      );
      return;
    }

    _applyDriverEvent(event);
  }

  void _applyDriverEvent(TextToSpeechDriverEvent event) {
    if (_isDisposed ||
        event.queueId != _activeDriverQueueId ||
        event.utteranceId != _activeUtteranceId) {
      return;
    }

    switch (event.type) {
      case TextToSpeechDriverEventType.started:
        _isSpeaking = true;
        _isPaused = false;
        _setStatus(TextToSpeechStatus.speaking);
        _emit(TextToSpeechEvent.started(queueId: _activeQueueId));
        break;

      case TextToSpeechDriverEventType.completed:
        final completedQueueId = _activeQueueId;
        _isSpeaking = false;
        _isPaused = false;
        _activeUtteranceId = null;
        _activeDriverQueueId = null;
        _setStatus(TextToSpeechStatus.completed);
        _completeActiveSpeech(
          TextToSpeechResult.success(message: 'Speech completed.'),
        );
        _emit(TextToSpeechEvent.completed(queueId: completedQueueId));
        _activeQueueId = null;
        _earlyDriverEvents.clear();
        if (_queue.isNotEmpty) unawaited(_processQueue());
        break;

      case TextToSpeechDriverEventType.cancelled:
        _isSpeaking = false;
        _isPaused = false;
        _activeUtteranceId = null;
        _activeDriverQueueId = null;
        _setStatus(TextToSpeechStatus.idle);
        _completeActiveSpeech(
          TextToSpeechResult.failure(
            status: TextToSpeechStatus.cancelled,
            message: 'Speech was cancelled.',
          ),
        );
        _emit(TextToSpeechEvent.stopped());
        _activeQueueId = null;
        _earlyDriverEvents.clear();
        if (_queue.isNotEmpty) unawaited(_processQueue());
        break;

      case TextToSpeechDriverEventType.error:
        _isSpeaking = false;
        _isPaused = false;
        _activeUtteranceId = null;
        _activeDriverQueueId = null;
        _lastError = event.message;
        _setStatus(TextToSpeechStatus.speechFailed);
        _completeActiveSpeech(
          TextToSpeechResult.failure(
            status: TextToSpeechStatus.speechFailed,
            message: event.message ?? 'Text-to-speech failed.',
            errorCode: event.errorCode,
          ),
        );
        _emit(
          TextToSpeechEvent.error(
            message: event.message ?? 'Text-to-speech failed.',
            errorCode: event.errorCode,
          ),
        );
        _activeQueueId = null;
        _earlyDriverEvents.clear();
        if (_queue.isNotEmpty) unawaited(_processQueue());
        break;
    }
  }

  void _completeActiveSpeech(TextToSpeechResult result) {
    final completer = _activeSpeechCompleter;

    if (completer != null && !completer.isCompleted) {
      completer.complete(result);
    }

    _activeSpeechCompleter = null;
  }

  // ==========================================================================
  // TEXT HELPERS
  // ==========================================================================

  String _cleanText(String text) {
    return text
        .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  /// Stops speech and releases this engine's resources.
  ///
  /// The driver is disposed because this engine owns it.
  /// Do not share one driver instance between multiple engines.
  Future<void> dispose() async {
    if (_isDisposed) return;

    clearQueue();

    try {
      if (_isSpeaking || _isPaused) {
        await _driver.stop();
      }
    } catch (_) {
      // Continue cleanup even if native stop fails.
    }

    _isSpeaking = false;
    _isPaused = false;
    _activeUtteranceId = null;
    _activeDriverQueueId = null;
    _earlyDriverEvents.clear();

    _completeActiveSpeech(
      TextToSpeechResult.failure(
        status: TextToSpeechStatus.cancelled,
        message: 'Speech engine disposed.',
      ),
    );

    await _driverEventSubscription?.cancel();

    _driverEventSubscription = null;

    try {
      await _driver.dispose();
    } catch (_) {
      // Ignore disposal errors.
    }

    _isInitialized = false;
    _isDisposed = true;

    _setStatus(TextToSpeechStatus.disposed);

    await _eventController.close();
  }

  // ==========================================================================
  // INTERNAL HELPERS
  // ==========================================================================

  void _setStatus(TextToSpeechStatus status) {
    _status = status;

    _emit(TextToSpeechEvent.statusChanged(status));
  }

  void _emit(TextToSpeechEvent event) {
    if (!_isDisposed && !_eventController.isClosed) {
      _eventController.add(event);
    }
  }

  TextToSpeechResult _disposedResult() {
    return TextToSpeechResult.failure(
      status: TextToSpeechStatus.disposed,
      message: 'Text-to-speech engine is no longer available.',
    );
  }
}

// ============================================================================
// ANDROID NATIVE DRIVER
// ============================================================================

/// Production adapter for the shared Flutter/Kotlin NativeBridgeService.
/// It does not create another Android TTS instance and uses only the native
/// methods/events exposed by VoiceChannel.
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
  String? _activeQueueId;
  String? _activeUtteranceId;
  final Map<String, List<NativeBridgeEvent>> _earlyNativeEvents =
  <String, List<NativeBridgeEvent>>{};
  int _earlyNativeEventCount = 0;
  static const int _maximumEarlyNativeEvents = 32;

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
    if (_disposed)
      return _failure('TTS driver has been disposed.', 'TTS_DISPOSED');
    if (!nativeBridge.isSupportedPlatform) {
      return _failure(
        'Native Android text-to-speech is unavailable on this platform.',
        'TTS_UNSUPPORTED_PLATFORM',
      );
    }
    try {
      // Subscribe before initialization/configuration so no native events are lost.
      _nativeSubscription ??= nativeBridge.events.listen(_handleNativeEvent);
      final eventsResult = await nativeBridge.startListeningToEvents();
      if (!eventsResult.isSuccess) {
        return _failure(
          eventsResult.message ?? 'Unable to listen to native TTS events.',
          eventsResult.errorCode,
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
      return await updateConfiguration(config);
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
    if (!_initialized && !_disposed) {
      // During initialize, native readiness has already been checked.
      _initialized = true;
    }
    if (_disposed)
      return _failure('TTS driver has been disposed.', 'TTS_DISPOSED');

    final language = await nativeBridge.setTtsLanguage(
      languageCode: config.languageCode,
    );
    if (!language.isSuccess) {
      return _failure(
        language.message ?? 'Selected TTS language is unavailable.',
        language.errorCode,
      );
    }

    final rate = await nativeBridge.setTtsSpeechRate(rate: config.speechSpeed);
    if (!rate.isSuccess) {
      return _failure(
        rate.message ?? 'Unable to apply speech speed.',
        rate.errorCode,
      );
    }

    // Android's current bridge supports explicit installed voice IDs. Gender
    // is handled by the dedicated native method when no exact voice is chosen.
    if (config.voiceId != null && config.voiceId!.trim().isNotEmpty) {
      final voice = await nativeBridge.setTtsVoice(voiceId: config.voiceId!);
      if (!voice.isSuccess) {
        return _failure(
          voice.message ?? 'The selected TTS voice is unavailable.',
          voice.errorCode,
        );
      }
    } else {
      final gender = await nativeBridge.setTtsVoiceGender(
        gender: config.voiceGender,
      );
      if (!gender.isSuccess) {
        return _failure(
          gender.message ?? 'The requested voice gender is unavailable.',
          gender.errorCode,
        );
      }
    }

    _configuration = config;
    // The native implementation currently has no volume API. Do not claim
    // that speechVolume was applied.
    return TextToSpeechDriverResult.success(
      message:
      'Language, voice and speech rate applied. Native volume control is unavailable.',
    );
  }

  @override
  Future<TextToSpeechDriverResult> setLanguage(String languageCode) async {
    final result = await nativeBridge.setTtsLanguage(
      languageCode: languageCode,
    );
    if (!result.isSuccess)
      return _failure(
        result.message ?? 'Language selection failed.',
        result.errorCode,
      );
    return TextToSpeechDriverResult.success(message: 'Language selected.');
  }

  @override
  Future<TextToSpeechDriverResult> selectVoice(String voiceId) async {
    final result = await nativeBridge.setTtsVoice(voiceId: voiceId);
    if (!result.isSuccess)
      return _failure(
        result.message ?? 'Voice selection failed.',
        result.errorCode,
      );
    return TextToSpeechDriverResult.success(message: 'Voice selected.');
  }

  @override
  Future<List<TextToSpeechVoice>> getAvailableVoices({
    String? languageCode,
  }) async {
    final result = await nativeBridge.getAvailableTtsVoices(
      languageCode: languageCode,
    );
    if (!result.isSuccess || result.data == null)
      return const <TextToSpeechVoice>[];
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
    final result = await nativeBridge.getTtsStatus();
    if (!result.isSuccess || result.data == null) {
      return _failure(
        result.message ?? 'Unable to read Android TTS status.',
        result.errorCode,
      );
    }
    final native = result.data!;
    _speaking = native.isSpeaking;
    return TextToSpeechDriverResult.success(
      message:
      'Ready: ${native.isReady}; speaking: ${native.isSpeaking}; '
          'language: ${native.language ?? 'unknown'}; voice: ${native.voiceId ?? 'default'}.',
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
      return _failure('A TTS queue ID is required.', 'TTS_QUEUE_ID_MISSING');
    }
    if (_activeQueueId != null || _activeUtteranceId != null) {
      return _failure(
        'Another native utterance is still active.',
        'TTS_REQUEST_ALREADY_ACTIVE',
      );
    }
    final config = _configuration;
    if (config == null)
      return _failure(
        'TTS configuration is unavailable.',
        'TTS_CONFIG_MISSING',
      );

    final result = await nativeBridge.speak(
      text,
      language: config.languageCode,
      voiceId: config.voiceId,
      speechRate: config.speechSpeed,
      // Native bridge deliberately rejects volume because Kotlin does not
      // implement per-utterance volume. No volume value is passed here.
    );
    if (!result.isSuccess) {
      return _failure(
        result.message ?? 'Android could not start speech.',
        result.errorCode,
      );
    }
    final utteranceId = result.data?['utteranceId']?.toString().trim();
    if (utteranceId == null || utteranceId.isEmpty) {
      return _failure(
        'Android accepted speech without returning its utterance ID.',
        'TTS_UTTERANCE_ID_MISSING',
      );
    }
    _activeQueueId = normalizedQueueId;
    _activeUtteranceId = utteranceId;
    _speaking = true;

    // Replay native events that arrived before the bridge returned its ID.
    final earlyEvents = _earlyNativeEvents.remove(utteranceId) ??
        <NativeBridgeEvent>[];
    _earlyNativeEventCount -= earlyEvents.length;
    for (final earlyEvent in earlyEvents) {
      _emitMatchedNativeEvent(earlyEvent, normalizedQueueId, utteranceId);
    }

    return TextToSpeechDriverResult.success(
      message: 'Speech request accepted.',
      utteranceId: utteranceId,
    );
  }

  @override
  Future<TextToSpeechDriverResult> stop() async {
    final stoppingQueueId = _activeQueueId;
    final stoppingUtteranceId = _activeUtteranceId;
    final result = await nativeBridge.stopSpeaking();
    if (!result.isSuccess) {
      return _failure(
        result.message ?? 'Unable to stop Android speech.',
        result.errorCode,
      );
    }
    _speaking = false;
    if (_activeQueueId == stoppingQueueId &&
        _activeUtteranceId == stoppingUtteranceId) {
      _activeQueueId = null;
      _activeUtteranceId = null;
    }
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
    if (event.type != NativeEventType.ttsStarted &&
        event.type != NativeEventType.ttsCompleted &&
        event.type != NativeEventType.ttsStopped &&
        event.type != NativeEventType.ttsError) {
      return;
    }
    if (event.data['requestMatched'] != true) return;

    final utteranceId = event.data['utteranceId']?.toString().trim();
    if (utteranceId == null || utteranceId.isEmpty) return;

    final queueId = _activeQueueId;
    final activeUtteranceId = _activeUtteranceId;
    if (queueId == null || activeUtteranceId == null) {
      _bufferEarlyNativeEvent(utteranceId, event);
      return;
    }
    if (utteranceId != activeUtteranceId) return;

    _emitMatchedNativeEvent(event, queueId, utteranceId);
  }

  void _bufferEarlyNativeEvent(String utteranceId, NativeBridgeEvent event) {
    if (_earlyNativeEventCount >= _maximumEarlyNativeEvents) {
      final firstKey = _earlyNativeEvents.keys.isEmpty
          ? null
          : _earlyNativeEvents.keys.first;
      if (firstKey != null) {
        _earlyNativeEvents[firstKey]!.removeAt(0);
        _earlyNativeEventCount--;
        if (_earlyNativeEvents[firstKey]!.isEmpty) {
          _earlyNativeEvents.remove(firstKey);
        }
      }
    }
    _earlyNativeEvents.putIfAbsent(utteranceId, () => <NativeBridgeEvent>[])
        .add(event);
    _earlyNativeEventCount++;
  }

  void _emitMatchedNativeEvent(
      NativeBridgeEvent event,
      String queueId,
      String utteranceId,
      ) {
    if (_disposed ||
        _activeQueueId != queueId ||
        _activeUtteranceId != utteranceId) {
      return;
    }

    switch (event.type) {
      case NativeEventType.ttsStarted:
        _speaking = true;
        _add(TextToSpeechDriverEvent.started(
          queueId: queueId,
          utteranceId: utteranceId,
        ));
        break;
      case NativeEventType.ttsCompleted:
        _speaking = false;
        _add(TextToSpeechDriverEvent.completed(
          queueId: queueId,
          utteranceId: utteranceId,
        ));
        _activeQueueId = null;
        _activeUtteranceId = null;
        break;
      case NativeEventType.ttsStopped:
        _speaking = false;
        _add(TextToSpeechDriverEvent.cancelled(
          queueId: queueId,
          utteranceId: utteranceId,
        ));
        _activeQueueId = null;
        _activeUtteranceId = null;
        break;
      case NativeEventType.ttsError:
        _speaking = false;
        _add(TextToSpeechDriverEvent.error(
          queueId: queueId,
          utteranceId: utteranceId,
          message: event.data['message']?.toString() ?? 'Android TTS failed.',
          errorCode: event.data['code']?.toString() ?? 'TTS_NATIVE_ERROR',
        ));
        _activeQueueId = null;
        _activeUtteranceId = null;
        break;
      default:
        break;
    }
  }

  void _add(TextToSpeechDriverEvent event) {
    if (!_disposed && !_events.isClosed) _events.add(event);
  }

  TextToSpeechDriverResult _failure(String message, String? code) =>
      TextToSpeechDriverResult.failure(message: message, errorCode: code);

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    try {
      if (_speaking) await nativeBridge.stopSpeaking();
    } catch (_) {}
    await _nativeSubscription?.cancel();
    _nativeSubscription = null;
    _activeQueueId = null;
    _activeUtteranceId = null;
    _earlyNativeEvents.clear();
    _earlyNativeEventCount = 0;
    _initialized = false;
    _disposed = true;
    await _events.close();
  }
}

// ============================================================================
// CONFIGURATION
// ============================================================================

@immutable
class TextToSpeechEngineConfig {
  const TextToSpeechEngineConfig({
    this.maximumTextLength = 5000,
    this.maximumQueueSize = 30,
    this.stopQueueOnFailure = false,
  });

  final int maximumTextLength;
  final int maximumQueueSize;
  final bool stopQueueOnFailure;
}

@immutable
class TextToSpeechConfiguration {
  const TextToSpeechConfiguration({
    required this.languageCode,
    required this.voiceGender,
    required this.voiceId,
    required this.speechSpeed,
    required this.speechVolume,
    required this.voiceEnabled,
    required this.interruptibleSpeechEnabled,
  });

  final String languageCode;
  final String voiceGender;
  final String? voiceId;

  /// 0.5 = slow, 1.0 = normal, 2.0 = fast.
  final double speechSpeed;

  /// 0.0 = muted, 1.0 = maximum volume.
  final double speechVolume;

  final bool voiceEnabled;
  final bool interruptibleSpeechEnabled;

  Map<String, dynamic> toMap() {
    return {
      'languageCode': languageCode,
      'voiceGender': voiceGender,
      'voiceId': voiceId,
      'speechSpeed': speechSpeed,
      'speechVolume': speechVolume,
      'voiceEnabled': voiceEnabled,
      'interruptibleSpeechEnabled': interruptibleSpeechEnabled,
    };
  }
}

/// A voice actually reported by the installed Android TTS engine.
@immutable
class TextToSpeechVoice {
  const TextToSpeechVoice({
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
}

// ============================================================================
// DRIVER CONTRACT
// ============================================================================

/// Platform adapter for Android TextToSpeech.
///
/// Implement this interface using Android's native TextToSpeech API.
///
/// The driver must:
/// - Initialize the Android TTS engine.
/// - Select a compatible voice.
/// - Apply language, gender preference, speed and volume.
/// - Emit started/completed/cancelled/error events.
/// - Complete a speech request only when Android reports completion.
/// - Return an explicit error when a language or voice is unavailable.
///
/// Never silently claim that a requested male/female voice was selected
/// if the installed TTS engine does not provide a matching voice.
abstract class TextToSpeechDriver {
  Stream<TextToSpeechDriverEvent> get events;

  bool get supportsPause;

  Future<TextToSpeechDriverResult> initialize({
    required TextToSpeechConfiguration config,
  });

  Future<TextToSpeechDriverResult> updateConfiguration(
      TextToSpeechConfiguration config,
      );

  Future<List<TextToSpeechVoice>> getAvailableVoices({String? languageCode});

  Future<TextToSpeechDriverResult> setLanguage(String languageCode);

  Future<TextToSpeechDriverResult> selectVoice(String voiceId);

  Future<TextToSpeechDriverResult> getStatus();

  bool get supportsVolume => false;

  Future<TextToSpeechDriverResult> speak(
      String text, {
        required String queueId,
      });

  Future<TextToSpeechDriverResult> stop();

  Future<TextToSpeechDriverResult> pause();

  Future<TextToSpeechDriverResult> resume();

  Future<void> dispose();
}

// ============================================================================
// DRIVER RESULT
// ============================================================================

@immutable
class TextToSpeechDriverResult {
  const TextToSpeechDriverResult({
    required this.isSuccess,
    required this.message,
    this.errorCode,
    this.utteranceId,
  });

  final bool isSuccess;
  final String message;
  final String? errorCode;
  final String? utteranceId;

  factory TextToSpeechDriverResult.success({
    String message = 'Completed.',
    String? utteranceId,
  }) {
    return TextToSpeechDriverResult(
      isSuccess: true,
      message: message,
      utteranceId: utteranceId,
    );
  }

  factory TextToSpeechDriverResult.failure({
    required String message,
    String? errorCode,
  }) {
    return TextToSpeechDriverResult(
      isSuccess: false,
      message: message,
      errorCode: errorCode,
    );
  }
}

// ============================================================================
// DRIVER EVENTS
// ============================================================================

enum TextToSpeechDriverEventType { started, completed, cancelled, error }

@immutable
class TextToSpeechDriverEvent {
  const TextToSpeechDriverEvent({
    required this.type,
    this.message,
    this.errorCode,
    this.queueId,
    this.utteranceId,
  });

  final TextToSpeechDriverEventType type;
  final String? message;
  final String? errorCode;
  final String? queueId;
  final String? utteranceId;

  const TextToSpeechDriverEvent.started({String? queueId, String? utteranceId})
      : this(
    type: TextToSpeechDriverEventType.started,
    queueId: queueId,
    utteranceId: utteranceId,
  );

  const TextToSpeechDriverEvent.completed({
    String? queueId,
    String? utteranceId,
  }) : this(
    type: TextToSpeechDriverEventType.completed,
    queueId: queueId,
    utteranceId: utteranceId,
  );

  const TextToSpeechDriverEvent.cancelled({
    String? queueId,
    String? utteranceId,
  }) : this(
    type: TextToSpeechDriverEventType.cancelled,
    queueId: queueId,
    utteranceId: utteranceId,
  );

  factory TextToSpeechDriverEvent.error({
    String? queueId,
    required String? utteranceId,
    required String message,
    String? errorCode,
  }) {
    return TextToSpeechDriverEvent(
      type: TextToSpeechDriverEventType.error,
      message: message,
      errorCode: errorCode,
      queueId: queueId,
      utteranceId: utteranceId,
    );
  }
}

// ============================================================================
// ENGINE STATUS
// ============================================================================

enum TextToSpeechStatus {
  idle,
  initializing,
  ready,
  speaking,
  stopping,
  paused,
  completed,
  initializationFailed,
  configurationFailed,
  settingsUnavailable,
  invalidConfiguration,
  emptyText,
  textTooLong,
  voiceDisabled,
  speechFailed,
  stopFailed,
  pauseUnsupported,
  pauseFailed,
  resumeFailed,
  notSpeaking,
  notPaused,
  queueFull,
  queueCancelled,
  cancelled,
  error,
  disposed,
}

// ============================================================================
// ENGINE RESULT
// ============================================================================

@immutable
class TextToSpeechResult {
  const TextToSpeechResult({
    required this.status,
    required this.message,
    this.errorCode,
  });

  final TextToSpeechStatus status;
  final String message;
  final String? errorCode;

  bool get isSuccess =>
      status == TextToSpeechStatus.ready ||
          status == TextToSpeechStatus.completed ||
          status == TextToSpeechStatus.idle;

  bool get isFailure => !isSuccess;

  factory TextToSpeechResult.success({required String message}) {
    return TextToSpeechResult(
      status: TextToSpeechStatus.completed,
      message: message,
    );
  }

  factory TextToSpeechResult.failure({
    required TextToSpeechStatus status,
    required String message,
    String? errorCode,
  }) {
    return TextToSpeechResult(
      status: status,
      message: message,
      errorCode: errorCode,
    );
  }
}

// ============================================================================
// ENGINE EVENTS
// ============================================================================

enum TextToSpeechEventType {
  statusChanged,
  configurationChanged,
  queued,
  started,
  completed,
  stopped,
  paused,
  resumed,
  error,
}

@immutable
class TextToSpeechEvent {
  const TextToSpeechEvent({
    required this.type,
    this.status,
    this.queueId,
    this.text,
    this.message,
    this.errorCode,
    this.configuration,
  });

  final TextToSpeechEventType type;
  final TextToSpeechStatus? status;
  final int? queueId;
  final String? text;
  final String? message;
  final String? errorCode;
  final TextToSpeechConfiguration? configuration;

  factory TextToSpeechEvent.statusChanged(TextToSpeechStatus status) {
    return TextToSpeechEvent(
      type: TextToSpeechEventType.statusChanged,
      status: status,
    );
  }

  factory TextToSpeechEvent.configurationChanged({
    required TextToSpeechConfiguration configuration,
  }) {
    return TextToSpeechEvent(
      type: TextToSpeechEventType.configurationChanged,
      configuration: configuration,
    );
  }

  factory TextToSpeechEvent.queued({
    required int queueId,
    required String text,
  }) {
    return TextToSpeechEvent(
      type: TextToSpeechEventType.queued,
      queueId: queueId,
      text: text,
    );
  }

  factory TextToSpeechEvent.started({int? queueId}) {
    return TextToSpeechEvent(
      type: TextToSpeechEventType.started,
      queueId: queueId,
    );
  }

  factory TextToSpeechEvent.completed({int? queueId}) {
    return TextToSpeechEvent(
      type: TextToSpeechEventType.completed,
      queueId: queueId,
    );
  }

  const TextToSpeechEvent.stopped() : this(type: TextToSpeechEventType.stopped);

  const TextToSpeechEvent.paused() : this(type: TextToSpeechEventType.paused);

  const TextToSpeechEvent.resumed() : this(type: TextToSpeechEventType.resumed);

  factory TextToSpeechEvent.error({
    required String message,
    String? errorCode,
  }) {
    return TextToSpeechEvent(
      type: TextToSpeechEventType.error,
      message: message,
      errorCode: errorCode,
    );
  }
}

// ============================================================================
// INTERNAL QUEUE MODEL
// ============================================================================

class _SpeechQueueItem {
  const _SpeechQueueItem({
    required this.id,
    required this.text,
    required this.completer,
  });

  final int id;
  final String text;
  final Completer<TextToSpeechResult> completer;
}
