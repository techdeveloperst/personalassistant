


import 'dart:async';

import 'package:flutter/foundation.dart';

import '../engine/speech_engine.dart';
import 'wake_word_service.dart';
import 'text_to_speech_engine.dart';

/// High-level states for Kutty's wake-word → speech-recognition flow.
enum VoiceActivationPhase {
  idle,
  waitingForWakeWord,
  verifyingAndActivating,
  startingRecognition,
  listeningForCommand,
  processingCommand,
  stopping,
  error,
  disposed,
}

/// State exposed to the UI/provider.
@immutable
class VoiceActivationState {
  const VoiceActivationState({
    this.phase = VoiceActivationPhase.idle,
    this.isActive = false,
    this.isListeningForCommand = false,
    this.lastCommand,
    this.message,
    this.errorCode,
    this.lastActivatedAt,
  });

  final VoiceActivationPhase phase;
  final bool isActive;
  final bool isListeningForCommand;
  final String? lastCommand;
  final String? message;
  final String? errorCode;
  final DateTime? lastActivatedAt;

  bool get hasError => errorCode != null;

  VoiceActivationState copyWith({
    VoiceActivationPhase? phase,
    bool? isActive,
    bool? isListeningForCommand,
    String? lastCommand,
    String? message,
    String? errorCode,
    DateTime? lastActivatedAt,
    bool clearCommand = false,
    bool clearMessage = false,
    bool clearError = false,
  }) {
    return VoiceActivationState(
      phase: phase ?? this.phase,
      isActive: isActive ?? this.isActive,
      isListeningForCommand:
      isListeningForCommand ?? this.isListeningForCommand,
      lastCommand: clearCommand ? null : (lastCommand ?? this.lastCommand),
      message: clearMessage ? null : (message ?? this.message),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      lastActivatedAt: lastActivatedAt ?? this.lastActivatedAt,
    );
  }
}

/// Coordinates the already-existing wake-word and speech engines.
///
/// Integration contract:
/// - A raw wake-word match is informational only.
/// - Manual and background wake sessions may both emit assistantActivated.
/// - Activation is accepted only when Android confirms the wake phrase,
///   enrolled-speaker verification, and wake-recorder microphone release.
/// - A raw wake-word match or transcript never starts command recognition.
/// - This coordinator owns only the wake-word activation lifecycle; the
///   application provider may independently own manual command listening.
class VoiceActivationCoordinator extends ChangeNotifier {
  VoiceActivationCoordinator({
    required this.speechEngine,
    required this.wakeWordService,
    this.textToSpeechEngine,
    this.activationGreeting = 'Hello! How can I help you?',
    this.activationTimeout = const Duration(seconds: 8),
    this.commandListeningTimeout = const Duration(seconds: 12),
    this.duplicateActivationWindow = const Duration(seconds: 2),
  });

  final SpeechEngine speechEngine;
  final WakeWordService wakeWordService;
  final TextToSpeechEngine? textToSpeechEngine;
  final String activationGreeting;

  final Duration activationTimeout;
  final Duration commandListeningTimeout;
  final Duration duplicateActivationWindow;

  VoiceActivationState _state = const VoiceActivationState();
  VoiceActivationState get state => _state;

  StreamSubscription<SpeechEngineEvent>? _speechSubscription;
  Timer? _activationTimer;
  Timer? _commandTimer;

  bool _initialized = false;
  bool _disposed = false;
  bool _transitionInProgress = false;
  bool _resumeWakeWordAfterCommand = false;
  DateTime? _lastActivationEventAt;
  int _activationGeneration = 0;

  /// Attach to the speech event stream. Does not start microphone capture.
  Future<bool> initialize() async {
    if (_disposed) return false;
    if (_initialized) return true;

    final speechResult = await speechEngine.initialize();
    if (!speechResult.isSuccess) {
      _setError(
        speechResult.message,
        speechResult.errorCode ?? 'SPEECH_ENGINE_INITIALIZATION_FAILED',
      );
      return false;
    }

    await wakeWordService.initialize();
    if (_disposed) return false;

    _speechSubscription ??= speechEngine.events.listen(
      _handleSpeechEvent,
      onError: (Object error, StackTrace stackTrace) {
        _setError(
          'Voice activation event stream failed: $error',
          'VOICE_ACTIVATION_STREAM_ERROR',
          preserveWakeWordResume: true,
        );
      },
    );

    _initialized = true;
    _setState(_state.copyWith(
      phase: wakeWordService.state.isListening
          ? VoiceActivationPhase.waitingForWakeWord
          : VoiceActivationPhase.idle,
      message: 'Kutty voice activation is ready.',
      clearError: true,
    ));
    return true;
  }

  /// Begin waiting for the verified wake-word activation event.
  ///
  /// Wake-word preferences and microphone permission are checked by the
  /// existing WakeWordService/SpeechEngine implementations.
  Future<bool> start() async {
    if (_disposed) return false;
    if (!_initialized && !await initialize()) return false;
    if (_transitionInProgress) return false;

    if (wakeWordService.state.isListening) {
      _setState(_state.copyWith(
        phase: VoiceActivationPhase.waitingForWakeWord,
        message: 'Kutty is waiting for “Hey Kutty”.',
        clearError: true,
      ));
      return true;
    }

    _transitionInProgress = true;
    try {
      final started = await wakeWordService.startListening();
      if (!started || _disposed) {
        _setError(
          wakeWordService.state.message ?? 'Unable to start wake-word listening.',
          wakeWordService.state.errorCode ?? 'WAKE_WORD_START_FAILED',
        );
        return false;
      }

      // startListening() requests native startup; the service's event/status
      // remains the source of truth for the actual listening state.
      await wakeWordService.refreshStatus();
      if (!wakeWordService.state.isListening) {
        _setError(
          'Android accepted the request, but wake-word listening was not confirmed.',
          'WAKE_WORD_LISTENING_UNCONFIRMED',
        );
        return false;
      }

      _setState(_state.copyWith(
        phase: VoiceActivationPhase.waitingForWakeWord,
        message: 'Kutty is waiting for “Hey Kutty”.',
        clearError: true,
      ));
      return true;
    } finally {
      _transitionInProgress = false;
    }
  }

  /// Stop both command recognition and wake-word listening.
  Future<void> stop() async {
    if (_disposed) return;
    _cancelTimers();
    ++_activationGeneration;
    _resumeWakeWordAfterCommand = false;

    _setState(_state.copyWith(
      phase: VoiceActivationPhase.stopping,
      isActive: false,
      isListeningForCommand: false,
      message: 'Stopping voice activation…',
      clearError: true,
    ));

    if (speechEngine.isRecognizing) {
      await speechEngine.stopListening();
    }
    await wakeWordService.stopListening();

    if (_disposed) return;
    _setState(_state.copyWith(
      phase: VoiceActivationPhase.idle,
      isActive: false,
      isListeningForCommand: false,
      message: 'Voice activation stopped.',
    ));
  }

  /// Call when the command executor has finished handling the final transcript.
  /// Recognition itself is one-shot; wake-word listening resumes only when the
  /// saved preferences allow it.
  Future<void> completeCommand() async {
    if (_disposed) return;
    _cancelCommandTimer();

    if (speechEngine.isRecognizing) {
      await speechEngine.stopListening();
    }

    _setState(_state.copyWith(
      phase: VoiceActivationPhase.processingCommand,
      isActive: false,
      isListeningForCommand: false,
      message: 'Command processing completed.',
    ));

    await _resumeWakeWordIfAllowed();
  }

  /// Cancel the current activation/command session without disposing engines.
  Future<void> cancelCurrentActivation() async {
    if (_disposed) return;
    _cancelTimers();
    ++_activationGeneration;
    _resumeWakeWordAfterCommand = false;

    if (speechEngine.isRecognizing) {
      await speechEngine.stopListening();
    }

    _setState(_state.copyWith(
      phase: VoiceActivationPhase.idle,
      isActive: false,
      isListeningForCommand: false,
      message: 'Voice activation cancelled.',
      clearError: true,
    ));

    await _resumeWakeWordIfAllowed();
  }

  bool _readPayloadBool(
      Map<String, dynamic>? payload,
      List<String> keys,
      ) {
    if (payload == null) return false;
    for (final key in keys) {
      final value = payload[key];
      if (value is bool) return value;
      if (value is String) {
        final normalized = value.trim().toLowerCase();
        if (normalized == 'true') return true;
        if (normalized == 'false') return false;
      }
    }
    return false;
  }

  bool _hasBothNativeVerificationChecks(SpeechEngineEvent event) {
    final payload = event.data;
    final wakeWordMatched = _readPayloadBool(
      payload,
      const ['wakeWordMatched', 'wakePhraseMatched'],
    );
    final speakerVerified = event.speakerVerified == true ||
        _readPayloadBool(
          payload,
          const ['speakerVerified', 'isSpeakerVerified', 'verified'],
        );
    final verificationStatus =
    payload?['verificationStatus']?.toString().trim().toLowerCase();
    final microphoneReleased = _readPayloadBool(
      payload,
      const ['microphoneReleased', 'micReleased', 'recorderReleased'],
    );

    // Native activation must prove all three gates: the configured wake phrase
    // matched, the enrolled speaker passed verification, and Android released
    // the wake-word recorder. Without confirmed release, do not acknowledge or
    // start Android SpeechRecognizer because both engines could contend for
    // the microphone.
    return wakeWordMatched &&
        speakerVerified &&
        verificationStatus == 'verified' &&
        microphoneReleased;
  }

  void _handleSpeechEvent(SpeechEngineEvent event) {
    if (_disposed) return;

    switch (event.type) {
      case SpeechEngineEventType.wakeWordDetected:
      // A keyword match is informational only. Speaker verification must
      // complete before command recognition can start.
        break;

      case SpeechEngineEventType.assistantActivated:
      // Authoritative activation requires both independent native checks.
        if (_hasBothNativeVerificationChecks(event)) {
          unawaited(_handleVerifiedActivation(event));
        } else {
          _handleRejectedActivation(
            'Native activation did not confirm the wake phrase, enrolled speaker, and microphone release.',
            'WAKE_WORD_OR_SPEAKER_VERIFICATION_FAILED',
          );
        }
        break;

      case SpeechEngineEventType.assistantActivationRejected:
        _cancelTimers();
        _setState(_state.copyWith(
          phase: wakeWordService.state.isListening
              ? VoiceActivationPhase.waitingForWakeWord
              : VoiceActivationPhase.idle,
          isActive: false,
          isListeningForCommand: false,
          message: event.message ?? 'Speaker verification failed. Kutty remains inactive.',
          errorCode: event.errorCode ?? 'SPEAKER_VERIFICATION_REJECTED',
        ));
        break;

      case SpeechEngineEventType.listeningStarted:
        if (_state.phase == VoiceActivationPhase.startingRecognition ||
            _state.phase == VoiceActivationPhase.listeningForCommand) {
          _cancelActivationTimer();
          _setState(_state.copyWith(
            phase: VoiceActivationPhase.listeningForCommand,
            isActive: true,
            isListeningForCommand: true,
            message: 'Kutty is listening. Speak your command.',
            clearError: true,
          ));
          _startCommandTimer();
        }
        break;

      case SpeechEngineEventType.speechRecognized:
        if (event.isFinal == false) {
          _setState(_state.copyWith(
            phase: VoiceActivationPhase.listeningForCommand,
            isActive: true,
            isListeningForCommand: true,
            lastCommand: event.text,
            message: 'Recognizing your command…',
          ));
        } else {
          _cancelCommandTimer();
          _setState(_state.copyWith(
            phase: VoiceActivationPhase.processingCommand,
            isActive: false,
            isListeningForCommand: false,
            lastCommand: event.text,
            message: 'Command received.',
          ));
          // Deliberately do not resume wake-word listening here. The command
          // executor should call completeCommand() after the action finishes.
        }
        break;

      case SpeechEngineEventType.listeningStopped:
        _cancelCommandTimer();
        if (_state.phase == VoiceActivationPhase.listeningForCommand) {
          _setState(_state.copyWith(
            phase: VoiceActivationPhase.processingCommand,
            isActive: false,
            isListeningForCommand: false,
            message: 'Speech capture ended.',
          ));
        }
        break;

      case SpeechEngineEventType.error:
        _cancelTimers();
        _setState(_state.copyWith(
          phase: VoiceActivationPhase.error,
          isActive: false,
          isListeningForCommand: false,
          message: event.message ?? 'Voice recognition failed.',
          errorCode: event.errorCode ?? 'VOICE_RECOGNITION_ERROR',
        ));
        unawaited(_resumeWakeWordIfAllowed());
        break;

      case SpeechEngineEventType.statusChanged:
      case SpeechEngineEventType.wakeWordServiceStarted:
      case SpeechEngineEventType.wakeWordServiceStopped:
      case SpeechEngineEventType.wakeWordServicePaused:
      case SpeechEngineEventType.wakeWordServiceResumed:
      case SpeechEngineEventType.listeningStateChanged:
        break;
    }
  }

  void _handleRejectedActivation(String message, String code) {
    if (_disposed) return;
    _cancelTimers();
    ++_activationGeneration;
    _transitionInProgress = false;
    _setState(_state.copyWith(
      phase: wakeWordService.state.isListening
          ? VoiceActivationPhase.waitingForWakeWord
          : VoiceActivationPhase.idle,
      isActive: false,
      isListeningForCommand: false,
      message: message,
      errorCode: code,
    ));
  }

  Future<void> _handleVerifiedActivation(SpeechEngineEvent event) async {
    if (!_hasBothNativeVerificationChecks(event)) {
      _handleRejectedActivation(
        'Activation requires both wake-word detection and speaker verification.',
        'WAKE_WORD_OR_SPEAKER_VERIFICATION_FAILED',
      );
      return;
    }
    if (_disposed ||
        _transitionInProgress ||
        _state.phase == VoiceActivationPhase.startingRecognition ||
        _state.phase == VoiceActivationPhase.listeningForCommand ||
        _state.phase == VoiceActivationPhase.processingCommand) {
      return;
    }

    final now = DateTime.now();
    final previous = _lastActivationEventAt;
    if (previous != null &&
        now.difference(previous) < duplicateActivationWindow) {
      return;
    }
    _lastActivationEventAt = now;

    final generation = ++_activationGeneration;
    _cancelTimers();
    _resumeWakeWordAfterCommand = wakeWordService.state.isListening ||
        wakeWordService.state.isWakeWordEnabled;

    _setState(_state.copyWith(
      phase: VoiceActivationPhase.verifyingAndActivating,
      isActive: true,
      isListeningForCommand: false,
      lastActivatedAt: now,
      message: 'Wake phrase and speaker verified. Activating Kutty…',
      clearError: true,
    ));

    _activationTimer = Timer(activationTimeout, () {
      if (_disposed || generation != _activationGeneration) return;
      unawaited(_handleActivationTimeout());
    });

    _transitionInProgress = true;
    try {
      // Android SpeechRecognizer and the foreground wake-word recorder must
      // not compete for the microphone. Stop wake-word listening first. The
      // native activation payload has already confirmed microphoneReleased;
      // this stop call is an additional lifecycle confirmation before TTS.
      final wakeStopped = await wakeWordService.stopListening();
      if (_disposed || generation != _activationGeneration) return;
      if (!wakeStopped) {
        _setError(
          wakeWordService.state.message ??
              'Unable to release the microphone for speech recognition.',
          wakeWordService.state.errorCode ?? 'WAKE_WORD_STOP_FAILED',
          preserveWakeWordResume: true,
        );
        await _resumeWakeWordIfAllowed();
        return;
      }

      // The wake-word recorder has released the microphone. Kutty can now
      // greet the user through Android TTS before SpeechRecognizer takes over.
      // Await speak() so TTS finishes before command capture begins.
      _cancelActivationTimer();
      final tts = textToSpeechEngine;
      if (tts != null && activationGreeting.trim().isNotEmpty) {
        // TextToSpeechEngine.speak() returns Future<void>, not bool.
        // Await completion before starting SpeechRecognizer.
        try {
          await tts.speak(activationGreeting.trim());
        } catch (error) {
          if (_disposed || generation != _activationGeneration) return;
          _setError(
            'Kutty could not complete the acknowledgement: $error',
            'VOICE_ACTIVATION_ACKNOWLEDGEMENT_FAILED',
            preserveWakeWordResume: true,
          );
          await _resumeWakeWordIfAllowed();
          return;
        }
        if (_disposed || generation != _activationGeneration) return;
      }
      if (_disposed || generation != _activationGeneration) return;

      _setState(_state.copyWith(
        phase: VoiceActivationPhase.startingRecognition,
        message: 'Kutty is starting speech recognition…',
      ));

      // Give Android the full readiness timeout after the greeting.
      _activationTimer = Timer(activationTimeout, () {
        if (_disposed || generation != _activationGeneration) return;
        unawaited(_handleActivationTimeout());
      });

      final result = await speechEngine.startListening();
      if (_disposed || generation != _activationGeneration) return;
      if (!result.isSuccess) {
        _setError(
          result.message,
          result.errorCode ?? 'SPEECH_RECOGNITION_START_FAILED',
          preserveWakeWordResume: true,
        );
        await _resumeWakeWordIfAllowed();
        return;
      }

      // Android may send listeningStarted asynchronously. Keep a bounded
      // activation timer until that event confirms recognition is active.
    } finally {
      _transitionInProgress = false;
    }
  }

  Future<void> _handleActivationTimeout() async {
    if (_disposed) return;
    if (_state.phase != VoiceActivationPhase.startingRecognition &&
        _state.phase != VoiceActivationPhase.verifyingAndActivating &&
        _state.phase != VoiceActivationPhase.listeningForCommand) {
      return;
    }

    // Invalidate any in-flight startListening() continuation so it cannot
    // start recognition after this timeout has already fired.
    ++_activationGeneration;
    _transitionInProgress = false;

    if (speechEngine.isRecognizing) {
      await speechEngine.stopListening();
    }

    _setError(
      'Kutty did not receive a command before the listening timeout.',
      'VOICE_ACTIVATION_TIMEOUT',
      preserveWakeWordResume: true,
    );
    await _resumeWakeWordIfAllowed();
  }

  void _startCommandTimer() {
    _cancelCommandTimer();
    final generation = _activationGeneration;
    _commandTimer = Timer(commandListeningTimeout, () {
      if (_disposed || generation != _activationGeneration) return;
      unawaited(_handleCommandTimeout());
    });
  }

  Future<void> _handleCommandTimeout() async {
    if (_disposed) return;
    // Invalidate late recognition callbacks and pending activation work.
    ++_activationGeneration;
    if (speechEngine.isRecognizing) {
      await speechEngine.stopListening();
    }
    _setError(
      'I did not hear a command. Please say “Hey Kutty” when you are ready.',
      'COMMAND_LISTENING_TIMEOUT',
      preserveWakeWordResume: true,
    );
    await _resumeWakeWordIfAllowed();
  }

  Future<void> _resumeWakeWordIfAllowed() async {
    if (_disposed || !_resumeWakeWordAfterCommand) return;

    final configuration = await speechEngine.getConfiguration();
    if (_disposed || configuration == null) return;
    if (!configuration.wakeWordEnabled ||
        !configuration.backgroundListeningEnabled) {
      _resumeWakeWordAfterCommand = false;
      return;
    }

    _resumeWakeWordAfterCommand = false;
    final started = await wakeWordService.startListening();
    if (_disposed) return;

    if (started) {
      await wakeWordService.refreshStatus();
      _setState(_state.copyWith(
        phase: wakeWordService.state.isListening
            ? VoiceActivationPhase.waitingForWakeWord
            : VoiceActivationPhase.idle,
        isActive: false,
        isListeningForCommand: false,
        message: wakeWordService.state.isListening
            ? 'Kutty is ready for the next wake phrase.'
            : 'Wake-word listening could not be confirmed.',
        clearError: !wakeWordService.state.isListening,
      ));
    } else {
      _setError(
        wakeWordService.state.message ?? 'Unable to resume wake-word listening.',
        wakeWordService.state.errorCode ?? 'WAKE_WORD_RESUME_FAILED',
      );
    }
  }

  void _setError(
      String message,
      String code, {
        bool preserveWakeWordResume = false,
      }) {
    if (_disposed) return;
    _cancelTimers();
    if (!preserveWakeWordResume) {
      _resumeWakeWordAfterCommand = false;
    }
    _setState(_state.copyWith(
      phase: VoiceActivationPhase.error,
      isActive: false,
      isListeningForCommand: false,
      message: message,
      errorCode: code,
    ));
  }

  void _setState(VoiceActivationState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  void _cancelActivationTimer() {
    _activationTimer?.cancel();
    _activationTimer = null;
  }

  void _cancelCommandTimer() {
    _commandTimer?.cancel();
    _commandTimer = null;
  }

  void _cancelTimers() {
    _cancelActivationTimer();
    _cancelCommandTimer();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancelTimers();
    ++_activationGeneration;
    final subscription = _speechSubscription;
    _speechSubscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
    }
    _state = _state.copyWith(
      phase: VoiceActivationPhase.disposed,
      isActive: false,
      isListeningForCommand: false,
    );
    super.dispose();
  }
}
