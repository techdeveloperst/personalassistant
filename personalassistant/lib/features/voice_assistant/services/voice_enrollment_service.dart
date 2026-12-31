import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/voice_enrollment_model.dart';
import '../../../services/native_bridge_service.dart';

/// Coordinates voice enrollment between Flutter and the native Android layer.
///
/// Android owns microphone capture, speaker-embedding extraction, verification,
/// and encrypted voice-profile storage. This service manages requests, events,
/// and UI state only.
class VoiceEnrollmentService extends ChangeNotifier {
  VoiceEnrollmentService({required this.nativeBridge});

  /// Enrollment policy shared by the Flutter enrollment flow.
  ///
  /// Native Android must enforce the same limits independently.
  static const int minimumAllowedRecordings = 3;
  static const int maximumAllowedRecordings = 5;

  /// Share the same instance used by the rest of the voice assistant.
  final NativeBridgeService nativeBridge;

  VoiceEnrollmentModel _state = const VoiceEnrollmentModel();
  VoiceEnrollmentModel get state => _state;

  bool _isBusy = false;
  bool get isBusy => _isBusy;

  bool _isDisposed = false;
  StreamSubscription<NativeBridgeEvent>? _eventSubscription;

  String? _lastError;
  String? get lastError => _lastError;

  /// Attaches to the shared native event stream and retrieves current status.
  Future<void> initialize() async {
    if (_isDisposed || _eventSubscription != null) return;

    final eventResult = await nativeBridge.startListeningToEvents();
    if (!eventResult.isSuccess) {
      _setError(
        eventResult.message ?? 'Unable to listen for native enrollment events.',
        eventResult.errorCode,
      );
      return;
    }

    _eventSubscription = nativeBridge.events.listen(
      _handleNativeEvent,
      onError: (Object error, StackTrace stackTrace) {
        _setError('Native enrollment event stream failed: $error');
      },
    );

    await refreshStatus();
  }

  /// Retrieves native enrollment progress and saved-profile status.
  Future<bool> refreshStatus() async {
    if (_isDisposed || _isBusy) return false;

    _setBusy(true);
    try {
      return await _refreshStatusInternal();
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> _refreshStatusInternal() async {
    try {
      final statusResult = await nativeBridge.getVoiceEnrollmentStatus();
      if (!statusResult.isSuccess) {
        _setError(
          statusResult.message ?? 'Unable to retrieve enrollment status.',
          statusResult.errorCode,
        );
        return false;
      }

      final profileResult = await nativeBridge.hasEnrolledVoiceProfile();
      final nativeState = VoiceEnrollmentModel.fromMap(
        statusResult.data ?? const <String, dynamic>{},
      );

      _setState(
        nativeState.copyWith(
          hasEnrolledProfile: profileResult.isSuccess
              ? profileResult.data ?? nativeState.hasEnrolledProfile
              : nativeState.hasEnrolledProfile,
        ),
      );
      _lastError = null;
      return true;
    } catch (error) {
      _setError('Unable to refresh voice enrollment status: $error');
      return false;
    }
  }

  /// Begins enrollment. Native Android captures the requested samples.
  Future<bool> startEnrollment({
    int minimumRecordings = 3,
    int maximumRecordings = 5,
  }) async {
    if (_isDisposed || _isBusy) return false;

    if (minimumRecordings < minimumAllowedRecordings ||
        minimumRecordings > maximumAllowedRecordings ||
        maximumRecordings < minimumRecordings ||
        maximumRecordings > maximumAllowedRecordings) {
      _setError(
        'Enrollment must use between 3 and 5 recordings. '
            'The minimum cannot be below 3 and the maximum cannot exceed 5.',
      );
      return false;
    }

    _setBusy(true);
    try {
      final result = await nativeBridge.startVoiceEnrollment(
        minimumRecordings: minimumRecordings,
        maximumRecordings: maximumRecordings,
      );

      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to start voice enrollment.',
          result.errorCode,
        );
        return false;
      }

      _applyNativeData(
        result.data,
        fallbackStatus: VoiceEnrollmentStatus.ready,
        minimumRecordings: minimumRecordings,
        maximumRecordings: maximumRecordings,
        fallbackMessage: 'Voice enrollment is ready.',
      );
      _lastError = null;
      return true;
    } finally {
      _setBusy(false);
    }
  }

  /// Requests one sample capture from the native enrollment pipeline.
  Future<bool> captureSample() async {
    if (_isDisposed || _isBusy) return false;

    if (!_state.canCaptureMore) {
      _setError('Enrollment is not ready for another recording.');
      return false;
    }

    _setBusy(true);
    _setState(
      _state.copyWith(
        status: VoiceEnrollmentStatus.recording,
        clearMessage: true,
        clearErrorCode: true,
      ),
    );

    try {
      final result = await nativeBridge.captureEnrollmentSample();
      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to capture the voice sample.',
          result.errorCode,
        );
        // Do not change the busy flag during this nested status refresh.
        await _refreshStatusInternal();
        return false;
      }

      _applyNativeData(
        result.data,
        fallbackStatus: VoiceEnrollmentStatus.ready,
        fallbackMessage: 'Voice sample captured.',
        incrementRecordingWhenMissing: true,
      );
      _lastError = null;
      return true;
    } finally {
      _setBusy(false);
    }
  }

  /// Completes enrollment after the minimum number of samples is reached.
  Future<bool> completeEnrollment() async {
    if (_isDisposed || _isBusy) return false;

    if (!_state.canComplete) {
      _setError(
        'Record at least ${_state.minimumRecordings} samples before finishing.',
      );
      return false;
    }

    _setBusy(true);
    _setState(
      _state.copyWith(
        status: VoiceEnrollmentStatus.processing,
        clearMessage: true,
        clearErrorCode: true,
      ),
    );

    try {
      final result = await nativeBridge.completeVoiceEnrollment();
      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to complete voice enrollment.',
          result.errorCode,
        );
        await _refreshStatusInternal();
        return false;
      }

      _applyNativeData(
        result.data,
        fallbackStatus: VoiceEnrollmentStatus.completed,
        fallbackMessage: 'Voice profile saved on this device.',
      );
      _setState(
        _state.copyWith(
          status: VoiceEnrollmentStatus.completed,
          hasEnrolledProfile: true,
          completedAt: DateTime.now(),
        ),
      );
      _lastError = null;
      return true;
    } finally {
      _setBusy(false);
    }
  }

  /// Cancels the current enrollment without deleting an existing saved profile.
  Future<bool> cancelEnrollment() async {
    if (_isDisposed || _isBusy) return false;

    _setBusy(true);
    try {
      final result = await nativeBridge.cancelVoiceEnrollment();
      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to cancel voice enrollment.',
          result.errorCode,
        );
        return false;
      }

      _setState(
        _state.copyWith(
          status: VoiceEnrollmentStatus.cancelled,
          message: result.message ?? 'Enrollment cancelled.',
          clearErrorCode: true,
          clearStartedAt: true,
        ),
      );
      _lastError = null;
      return true;
    } finally {
      _setBusy(false);
    }
  }

  /// Deletes the locally stored speaker profile only.
  Future<bool> deleteVoiceProfile() async {
    if (_isDisposed || _isBusy) return false;

    _setBusy(true);
    try {
      final result = await nativeBridge.deleteEnrolledVoiceProfile();
      if (!result.isSuccess) {
        _setError(
          result.message ?? 'Unable to delete the saved voice profile.',
          result.errorCode,
        );
        return false;
      }

      _setState(
        const VoiceEnrollmentModel(
          status: VoiceEnrollmentStatus.idle,
          hasEnrolledProfile: false,
        ),
      );
      _lastError = null;
      return true;
    } finally {
      _setBusy(false);
    }
  }

  void _handleNativeEvent(NativeBridgeEvent event) {
    if (_isDisposed) return;

    switch (event.type) {
      case NativeEventType.speakerEnrollmentStarted:
        _applyNativeData(
          event.data,
          fallbackStatus: VoiceEnrollmentStatus.ready,
          fallbackMessage: 'Voice enrollment started.',
        );
        break;

      case NativeEventType.speakerEnrollmentProgress:
        _applyNativeData(
          event.data,
          fallbackStatus: VoiceEnrollmentStatus.recording,
        );
        break;

      case NativeEventType.speakerEnrollmentCompleted:
        _applyNativeData(
          event.data,
          fallbackStatus: VoiceEnrollmentStatus.completed,
          fallbackMessage: 'Voice profile saved on this device.',
        );
        _setState(
          _state.copyWith(
            status: VoiceEnrollmentStatus.completed,
            hasEnrolledProfile: true,
            completedAt: event.timestamp,
          ),
        );
        break;

      case NativeEventType.speakerEnrollmentCancelled:
        _applyNativeData(
          event.data,
          fallbackStatus: VoiceEnrollmentStatus.cancelled,
          fallbackMessage: 'Voice enrollment cancelled.',
        );
        break;

      case NativeEventType.speakerEnrollmentError:
        final message =
            _readString(event.data, const ['message', 'error']) ??
                'Voice enrollment failed.';
        _setError(
          message,
          _readString(event.data, const ['errorCode', 'code']),
        );
        break;

      default:
      // Wake-word, speech-recognition and TTS events are handled elsewhere.
        break;
    }
  }

  void _applyNativeData(
      Map<String, dynamic>? data, {
        required VoiceEnrollmentStatus fallbackStatus,
        int? minimumRecordings,
        int? maximumRecordings,
        String? fallbackMessage,
        bool incrementRecordingWhenMissing = false,
      }) {
    final map = data ?? const <String, dynamic>{};

    final completedFromNative = _readInt(map, const [
      'completedRecordings',
      'recordingCount',
      'samplesRecorded',
      'count',
    ]);

    var completed = completedFromNative ?? _state.completedRecordings;
    if (incrementRecordingWhenMissing && completedFromNative == null) {
      completed++;
    }

    final minValue =
        _readInt(map, const ['minimumRecordings', 'minRecordings']) ??
            minimumRecordings ??
            _state.minimumRecordings;

    final maxValue =
        _readInt(map, const ['maximumRecordings', 'maxRecordings']) ??
            maximumRecordings ??
            _state.maximumRecordings;

    // Native status is not trusted to define the policy. Normalize it here
    // as a second guard so the UI can never offer more than five recordings.
    final safeMinimum = minValue
        .clamp(minimumAllowedRecordings, maximumAllowedRecordings)
        .toInt();
    final safeMaximum = maxValue
        .clamp(safeMinimum, maximumAllowedRecordings)
        .toInt();
    final safeCompleted = completed.clamp(0, safeMaximum).toInt();
    final nativeCurrentRecording =
    _readInt(map, const ['currentRecording', 'recordingIndex']);
    final currentRecording =
    (nativeCurrentRecording ??
        (safeCompleted > 0
            ? safeCompleted
            : _state.currentRecording))
        .clamp(0, safeMaximum)
        .toInt();

    _setState(
      _state.copyWith(
        status: _readStatus(map['status']) ?? fallbackStatus,
        minimumRecordings: safeMinimum,
        maximumRecordings: safeMaximum,
        completedRecordings: safeCompleted,
        currentRecording: currentRecording,
        hasEnrolledProfile: map['hasEnrolledProfile'] is bool
            ? map['hasEnrolledProfile'] as bool
            : _state.hasEnrolledProfile,
        message:
        _readString(map, const ['message', 'statusMessage']) ??
            fallbackMessage,
        errorCode: _readString(map, const ['errorCode', 'code']),
        startedAt: _readDateTime(map['startedAt']) ?? _state.startedAt,
        completedAt: _readDateTime(map['completedAt']) ?? _state.completedAt,
      ),
    );
  }

  void _setError(String message, [String? code]) {
    _lastError = message;
    _setState(
      _state.copyWith(
        status: VoiceEnrollmentStatus.failed,
        message: message,
        errorCode: code,
      ),
    );
  }

  void _setBusy(bool value) {
    if (_isDisposed || _isBusy == value) return;
    _isBusy = value;
    notifyListeners();
  }

  void _setState(VoiceEnrollmentModel value) {
    if (_isDisposed) return;
    _state = value;
    notifyListeners();
  }

  static int? _readInt(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value != null) {
        final parsed = int.tryParse(value.toString());
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static String? _readString(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return null;
  }

  static DateTime? _readDateTime(Object? value) {
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }

  static VoiceEnrollmentStatus? _readStatus(Object? value) {
    if (value == null) return null;

    final name = value.toString().split('.').last;
    for (final status in VoiceEnrollmentStatus.values) {
      if (status.name == name) return status;
    }

    switch (name.toLowerCase()) {
      case 'started':
      case 'initialized':
        return VoiceEnrollmentStatus.ready;
      case 'capturing':
      case 'listening':
        return VoiceEnrollmentStatus.recording;
      case 'processing':
        return VoiceEnrollmentStatus.processing;
      case 'success':
      case 'complete':
        return VoiceEnrollmentStatus.completed;
      case 'canceled':
        return VoiceEnrollmentStatus.cancelled;
      case 'error':
        return VoiceEnrollmentStatus.failed;
    }
    return null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _eventSubscription?.cancel();
    _eventSubscription = null;
    super.dispose();
  }
}

