/// Voice-enrollment lifecycle and progress models for Kutty.
///
/// This model contains UI/state data only. Audio capture, speaker embedding
/// extraction, verification and encrypted profile storage remain native-side.
enum VoiceEnrollmentStatus {
  idle,
  ready,
  recording,
  processing,
  completed,
  cancelled,
  failed,
}

class VoiceEnrollmentModel {
  const VoiceEnrollmentModel({
    this.status = VoiceEnrollmentStatus.idle,
    this.minimumRecordings = 3,
    this.maximumRecordings = 5,
    this.completedRecordings = 0,
    this.currentRecording = 0,
    this.hasEnrolledProfile = false,
    this.message,
    this.errorCode,
    this.startedAt,
    this.completedAt,
  });

  final VoiceEnrollmentStatus status;
  final int minimumRecordings;
  final int maximumRecordings;
  final int completedRecordings;
  final int currentRecording;
  final bool hasEnrolledProfile;
  final String? message;
  final String? errorCode;
  final DateTime? startedAt;
  final DateTime? completedAt;

  bool get isInProgress =>
      status == VoiceEnrollmentStatus.ready ||
          status == VoiceEnrollmentStatus.recording ||
          status == VoiceEnrollmentStatus.processing;

  bool get canComplete =>
      isInProgress && completedRecordings >= minimumRecordings;

  bool get canCaptureMore =>
      isInProgress && completedRecordings < maximumRecordings;

  bool get hasMinimumRecordings =>
      completedRecordings >= minimumRecordings;

  bool get hasReachedMaximum =>
      completedRecordings >= maximumRecordings;

  double get progress {
    if (maximumRecordings <= 0) return 0;
    return (completedRecordings / maximumRecordings)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  String get progressLabel =>
      '$completedRecordings / $maximumRecordings recordings';

  String get statusLabel {
    switch (status) {
      case VoiceEnrollmentStatus.idle:
        return 'Not started';
      case VoiceEnrollmentStatus.ready:
        return 'Ready to record';
      case VoiceEnrollmentStatus.recording:
        return 'Recording';
      case VoiceEnrollmentStatus.processing:
        return 'Processing voice sample';
      case VoiceEnrollmentStatus.completed:
        return 'Enrollment completed';
      case VoiceEnrollmentStatus.cancelled:
        return 'Enrollment cancelled';
      case VoiceEnrollmentStatus.failed:
        return 'Enrollment failed';
    }
  }

  VoiceEnrollmentModel copyWith({
    VoiceEnrollmentStatus? status,
    int? minimumRecordings,
    int? maximumRecordings,
    int? completedRecordings,
    int? currentRecording,
    bool? hasEnrolledProfile,
    String? message,
    String? errorCode,
    DateTime? startedAt,
    DateTime? completedAt,
    bool clearMessage = false,
    bool clearErrorCode = false,
    bool clearStartedAt = false,
    bool clearCompletedAt = false,
  }) {
    return VoiceEnrollmentModel(
      status: status ?? this.status,
      minimumRecordings: minimumRecordings ?? this.minimumRecordings,
      maximumRecordings: maximumRecordings ?? this.maximumRecordings,
      completedRecordings: completedRecordings ?? this.completedRecordings,
      currentRecording: currentRecording ?? this.currentRecording,
      hasEnrolledProfile: hasEnrolledProfile ?? this.hasEnrolledProfile,
      message: clearMessage ? null : (message ?? this.message),
      errorCode: clearErrorCode ? null : (errorCode ?? this.errorCode),
      startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
      completedAt:
      clearCompletedAt ? null : (completedAt ?? this.completedAt),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'status': status.name,
      'minimumRecordings': minimumRecordings,
      'maximumRecordings': maximumRecordings,
      'completedRecordings': completedRecordings,
      'currentRecording': currentRecording,
      'hasEnrolledProfile': hasEnrolledProfile,
      'message': message,
      'errorCode': errorCode,
      'startedAt': startedAt?.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
    };
  }

  factory VoiceEnrollmentModel.fromMap(Map<String, dynamic> map) {
    final minimum = _readInt(map['minimumRecordings'], fallback: 3);
    final maximum = _readInt(map['maximumRecordings'], fallback: 5);
    final safeMinimum = minimum.clamp(1, 10);
    final safeMaximum = maximum.clamp(safeMinimum, 10);
    final completed = _readInt(map['completedRecordings'], fallback: 0)
        .clamp(0, safeMaximum);

    return VoiceEnrollmentModel(
      status: _readStatus(map['status']),
      minimumRecordings: safeMinimum,
      maximumRecordings: safeMaximum,
      completedRecordings: completed,
      currentRecording: _readInt(map['currentRecording'], fallback: 0)
          .clamp(0, safeMaximum),
      hasEnrolledProfile: map['hasEnrolledProfile'] == true,
      message: map['message']?.toString(),
      errorCode: map['errorCode']?.toString(),
      startedAt: _readDateTime(map['startedAt']),
      completedAt: _readDateTime(map['completedAt']),
    );
  }

  static VoiceEnrollmentStatus _readStatus(Object? value) {
    if (value is VoiceEnrollmentStatus) return value;
    final name = value?.toString().split('.').last;
    for (final status in VoiceEnrollmentStatus.values) {
      if (status.name == name) return status;
    }
    return VoiceEnrollmentStatus.idle;
  }

  static int _readInt(Object? value, {required int fallback}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  static DateTime? _readDateTime(Object? value) {
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
