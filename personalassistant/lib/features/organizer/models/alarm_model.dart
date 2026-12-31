/// Canonical alarm model for Kutty's Organizer module.
///
/// Keeps the existing model flow and public API:
/// - String database IDs and user IDs
/// - Integer platformAlarmId for Android scheduling
/// - Repeat, snooze, sound, vibration and volume settings
/// - JSON serialization compatible with the existing field names
/// - Immutable state updates through copyWith()
///
/// Android scheduling itself belongs to AlarmService / NativeBridgeService.
enum AlarmStatus {
  active,
  disabled,
  ringing,
  snoozed,
  completed,
  cancelled,
}

enum AlarmRepeatType {
  once,
  daily,
  weekdays,
  weekends,
  custom,
}

class AlarmModel {
  final String id;
  final String userId;

  final String title;
  final String description;

  /// Scheduled local date and time.
  final DateTime scheduledAt;

  /// Repeat configuration.
  final AlarmRepeatType repeatType;

  /// Dart weekday values: Monday = 1 ... Sunday = 7.
  final List<int> repeatDays;

  /// Current alarm state.
  final AlarmStatus status;

  /// Sound and vibration settings.
  final bool soundEnabled;
  final bool vibrationEnabled;
  final String? soundName;

  /// Snooze settings.
  final bool snoozeEnabled;
  final int snoozeDurationMinutes;
  final int maxSnoozeCount;
  final int currentSnoozeCount;

  /// Optional alarm behaviour.
  final bool gradualVolume;
  final int volume;

  /// Stable Android scheduling ID. This is not the database ID.
  final int? platformAlarmId;

  /// Timestamps.
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastTriggeredAt;
  final DateTime? nextOccurrenceAt;

  /// Soft-delete flag.
  final bool isDeleted;

  /// Extensible additional data.
  final Map<String, dynamic> metadata;

  const AlarmModel({
    required this.id,
    required this.userId,
    required this.title,
    this.description = '',
    required this.scheduledAt,
    this.repeatType = AlarmRepeatType.once,
    this.repeatDays = const <int>[],
    this.status = AlarmStatus.active,
    this.soundEnabled = true,
    this.vibrationEnabled = true,
    this.soundName,
    this.snoozeEnabled = true,
    this.snoozeDurationMinutes = 5,
    this.maxSnoozeCount = 3,
    this.currentSnoozeCount = 0,
    this.gradualVolume = false,
    this.volume = 80,
    this.platformAlarmId,
    required this.createdAt,
    required this.updatedAt,
    this.lastTriggeredAt,
    this.nextOccurrenceAt,
    this.isDeleted = false,
    this.metadata = const <String, dynamic>{},
  });

  // ---------------------------------------------------------------------------
  // BASIC GETTERS
  // ---------------------------------------------------------------------------

  bool get isActive => status == AlarmStatus.active && !isDeleted;

  bool get isDisabled => status == AlarmStatus.disabled;

  bool get isRinging => status == AlarmStatus.ringing;

  bool get isSnoozed => status == AlarmStatus.snoozed;

  bool get isCompleted => status == AlarmStatus.completed;

  bool get isCancelled => status == AlarmStatus.cancelled;

  bool get isRepeating => repeatType != AlarmRepeatType.once;

  bool get hasDescription => description.trim().isNotEmpty;

  bool get canSnooze =>
      snoozeEnabled &&
          currentSnoozeCount < maxSnoozeCount &&
          isRinging;

  bool get hasValidRepeatDays =>
      repeatDays.every((day) => day >= DateTime.monday &&
          day <= DateTime.sunday) &&
          repeatDays.toSet().length == repeatDays.length;

  bool get isValid {
    final hasRequiredValues = id.trim().isNotEmpty &&
        userId.trim().isNotEmpty &&
        title.trim().isNotEmpty;

    final hasValidSnoozeSettings = snoozeDurationMinutes >= 1 &&
        maxSnoozeCount >= 0 &&
        currentSnoozeCount >= 0 &&
        currentSnoozeCount <= maxSnoozeCount;

    final hasValidVolume = volume >= 0 && volume <= 100;

    final hasValidRepeatConfiguration =
        hasValidRepeatDays &&
            (repeatType != AlarmRepeatType.custom || repeatDays.isNotEmpty);

    final hasValidPlatformId =
        platformAlarmId == null || platformAlarmId! >= 0;

    return hasRequiredValues &&
        hasValidSnoozeSettings &&
        hasValidVolume &&
        hasValidRepeatConfiguration &&
        hasValidPlatformId;
  }

  // ---------------------------------------------------------------------------
  // DISPLAY HELPERS
  // ---------------------------------------------------------------------------

  String get displayTitle =>
      title.trim().isEmpty ? 'Alarm' : title.trim();

  String get displayDescription => description.trim();

  String get formattedTime {
    final hour = scheduledAt.hour % 12 == 0 ? 12 : scheduledAt.hour % 12;
    final minute = scheduledAt.minute.toString().padLeft(2, '0');
    final period = scheduledAt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  String get formattedDate {
    const months = <String>[
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    return '${scheduledAt.day} ${months[scheduledAt.month - 1]} '
        '${scheduledAt.year}';
  }

  String get repeatLabel {
    switch (repeatType) {
      case AlarmRepeatType.once:
        return 'Once';
      case AlarmRepeatType.daily:
        return 'Every day';
      case AlarmRepeatType.weekdays:
        return 'Weekdays';
      case AlarmRepeatType.weekends:
        return 'Weekends';
      case AlarmRepeatType.custom:
        return _customRepeatLabel;
    }
  }

  String get _customRepeatLabel {
    const dayNames = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];

    final sortedDays = repeatDays
        .where((day) => day >= 1 && day <= 7)
        .toSet()
        .toList()
      ..sort();

    if (sortedDays.isEmpty) return 'Custom';

    return sortedDays.map((day) => dayNames[day - 1]).join(', ');
  }

  // ---------------------------------------------------------------------------
  // OCCURRENCE HELPERS
  // ---------------------------------------------------------------------------

  /// Calculates the next calendar occurrence after [from].
  ///
  /// This does not schedule an Android alarm. AlarmService is responsible
  /// for passing the calculated occurrence to the native scheduling layer.
  DateTime? calculateNextOccurrence({DateTime? from}) {
    final now = from ?? DateTime.now();

    if (isDeleted ||
        status == AlarmStatus.disabled ||
        status == AlarmStatus.completed ||
        status == AlarmStatus.cancelled) {
      return null;
    }

    // A snoozed alarm must use its explicitly stored snooze time.
    if (status == AlarmStatus.snoozed) {
      final snoozeAt = nextOccurrenceAt;
      return snoozeAt != null && snoozeAt.isAfter(now) ? snoozeAt : null;
    }

    if (repeatType == AlarmRepeatType.once) {
      return scheduledAt.isAfter(now) ? scheduledAt : null;
    }

    // Search the next eight calendar dates, including today.
    for (var offset = 0; offset <= 7; offset++) {
      final candidateDate = DateTime(
        now.year,
        now.month,
        now.day + offset,
        scheduledAt.hour,
        scheduledAt.minute,
        scheduledAt.second,
        scheduledAt.millisecond,
        scheduledAt.microsecond,
      );

      if (!candidateDate.isAfter(now)) continue;

      if (_matchesRepeatDay(candidateDate.weekday)) {
        return candidateDate;
      }
    }

    return null;
  }

  bool _matchesRepeatDay(int weekday) {
    switch (repeatType) {
      case AlarmRepeatType.once:
        return false;
      case AlarmRepeatType.daily:
        return true;
      case AlarmRepeatType.weekdays:
        return weekday >= DateTime.monday &&
            weekday <= DateTime.friday;
      case AlarmRepeatType.weekends:
        return weekday == DateTime.saturday ||
            weekday == DateTime.sunday;
      case AlarmRepeatType.custom:
        return repeatDays.contains(weekday);
    }
  }

  // ---------------------------------------------------------------------------
  // STATE UPDATES
  // ---------------------------------------------------------------------------

  /// Creates a copy while preserving nullable fields unless their explicit
  /// clear flag is supplied.
  ///
  /// `description` can be set to an empty string to clear it.
  /// `soundName`, `platformAlarmId` and timestamps have explicit clear flags.
  AlarmModel copyWith({
    String? id,
    String? userId,
    String? title,
    String? description,
    DateTime? scheduledAt,
    AlarmRepeatType? repeatType,
    List<int>? repeatDays,
    AlarmStatus? status,
    bool? soundEnabled,
    bool? vibrationEnabled,
    String? soundName,
    bool clearSoundName = false,
    bool? snoozeEnabled,
    int? snoozeDurationMinutes,
    int? maxSnoozeCount,
    int? currentSnoozeCount,
    bool? gradualVolume,
    int? volume,
    int? platformAlarmId,
    bool clearPlatformAlarmId = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastTriggeredAt,
    bool clearLastTriggeredAt = false,
    DateTime? nextOccurrenceAt,
    bool clearNextOccurrenceAt = false,
    bool? isDeleted,
    Map<String, dynamic>? metadata,
  }) {
    return AlarmModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      description: description ?? this.description,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      repeatType: repeatType ?? this.repeatType,
      repeatDays: repeatDays == null
          ? this.repeatDays
          : List<int>.unmodifiable(repeatDays),
      status: status ?? this.status,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      soundName: clearSoundName ? null : soundName ?? this.soundName,
      snoozeEnabled: snoozeEnabled ?? this.snoozeEnabled,
      snoozeDurationMinutes:
      snoozeDurationMinutes ?? this.snoozeDurationMinutes,
      maxSnoozeCount: maxSnoozeCount ?? this.maxSnoozeCount,
      currentSnoozeCount:
      currentSnoozeCount ?? this.currentSnoozeCount,
      gradualVolume: gradualVolume ?? this.gradualVolume,
      volume: volume ?? this.volume,
      platformAlarmId: clearPlatformAlarmId
          ? null
          : platformAlarmId ?? this.platformAlarmId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastTriggeredAt: clearLastTriggeredAt
          ? null
          : lastTriggeredAt ?? this.lastTriggeredAt,
      nextOccurrenceAt: clearNextOccurrenceAt
          ? null
          : nextOccurrenceAt ?? this.nextOccurrenceAt,
      isDeleted: isDeleted ?? this.isDeleted,
      metadata: metadata == null
          ? this.metadata
          : Map<String, dynamic>.unmodifiable(metadata),
    );
  }

  AlarmModel enable() {
    return copyWith(
      status: AlarmStatus.active,
      updatedAt: DateTime.now(),
      clearNextOccurrenceAt: true,
    );
  }

  AlarmModel disable() {
    return copyWith(
      status: AlarmStatus.disabled,
      updatedAt: DateTime.now(),
      clearNextOccurrenceAt: true,
    );
  }

  AlarmModel startRinging({DateTime? triggeredAt}) {
    final now = triggeredAt ?? DateTime.now();

    return copyWith(
      status: AlarmStatus.ringing,
      lastTriggeredAt: now,
      currentSnoozeCount: 0,
      updatedAt: now,
      clearNextOccurrenceAt: true,
    );
  }

  AlarmModel snooze({DateTime? snoozedAt}) {
    if (!canSnooze) {
      throw StateError('This alarm cannot be snoozed.');
    }

    final now = snoozedAt ?? DateTime.now();

    return copyWith(
      status: AlarmStatus.snoozed,
      currentSnoozeCount: currentSnoozeCount + 1,
      nextOccurrenceAt:
      now.add(Duration(minutes: snoozeDurationMinutes)),
      updatedAt: now,
    );
  }

  AlarmModel complete() {
    return copyWith(
      status: AlarmStatus.completed,
      updatedAt: DateTime.now(),
      clearNextOccurrenceAt: true,
    );
  }

  AlarmModel cancel() {
    return copyWith(
      status: AlarmStatus.cancelled,
      updatedAt: DateTime.now(),
      clearNextOccurrenceAt: true,
    );
  }

  AlarmModel softDelete() {
    return copyWith(
      isDeleted: true,
      updatedAt: DateTime.now(),
      clearNextOccurrenceAt: true,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON SERIALIZATION
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'userId': userId,
      'title': title,
      'description': description,
      'scheduledAt': scheduledAt.toIso8601String(),
      'repeatType': repeatType.name,
      'repeatDays': List<int>.from(repeatDays),
      'status': status.name,
      'soundEnabled': soundEnabled,
      'vibrationEnabled': vibrationEnabled,
      'soundName': soundName,
      'snoozeEnabled': snoozeEnabled,
      'snoozeDurationMinutes': snoozeDurationMinutes,
      'maxSnoozeCount': maxSnoozeCount,
      'currentSnoozeCount': currentSnoozeCount,
      'gradualVolume': gradualVolume,
      'volume': volume,
      'platformAlarmId': platformAlarmId,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'lastTriggeredAt': lastTriggeredAt?.toIso8601String(),
      'nextOccurrenceAt': nextOccurrenceAt?.toIso8601String(),
      'isDeleted': isDeleted,
      'metadata': Map<String, dynamic>.from(metadata),
    };
  }

  factory AlarmModel.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();

    return AlarmModel(
      id: _stringValue(json['id']),
      userId: _stringValue(json['userId']),
      title: _stringValue(json['title'], fallback: 'Alarm'),
      description: _stringValue(json['description']),
      scheduledAt: _dateValue(json['scheduledAt'], fallback: now),
      repeatType: _enumValue(
        AlarmRepeatType.values,
        json['repeatType'],
        AlarmRepeatType.once,
      ),
      repeatDays: _intList(json['repeatDays']),
      status: _enumValue(
        AlarmStatus.values,
        json['status'],
        AlarmStatus.active,
      ),
      soundEnabled: _boolValue(json['soundEnabled'], true),
      vibrationEnabled: _boolValue(json['vibrationEnabled'], true),
      soundName: _nullableStringValue(json['soundName']),
      snoozeEnabled: _boolValue(json['snoozeEnabled'], true),
      snoozeDurationMinutes:
      _intValue(json['snoozeDurationMinutes'], 5),
      maxSnoozeCount: _intValue(json['maxSnoozeCount'], 3),
      currentSnoozeCount: _intValue(json['currentSnoozeCount'], 0),
      gradualVolume: _boolValue(json['gradualVolume'], false),
      volume: _intValue(json['volume'], 80),
      platformAlarmId: json['platformAlarmId'] == null
          ? null
          : _intValue(json['platformAlarmId'], 0),
      createdAt: _dateValue(json['createdAt'], fallback: now),
      updatedAt: _dateValue(json['updatedAt'], fallback: now),
      lastTriggeredAt: _nullableDateValue(json['lastTriggeredAt']),
      nextOccurrenceAt: _nullableDateValue(json['nextOccurrenceAt']),
      isDeleted: _boolValue(json['isDeleted'], false),
      metadata: _mapValue(json['metadata']),
    );
  }

  // ---------------------------------------------------------------------------
  // SAFE JSON PARSING HELPERS
  // ---------------------------------------------------------------------------

  static String _stringValue(
      dynamic value, {
        String fallback = '',
      }) {
    if (value is String) return value;
    if (value is num || value is bool) return value.toString();
    return fallback;
  }

  static String? _nullableStringValue(dynamic value) {
    if (value == null) return null;
    return value is String ? value : value.toString();
  }

  static bool _boolValue(dynamic value, bool fallback) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      switch (value.toLowerCase().trim()) {
        case 'true':
        case '1':
        case 'yes':
          return true;
        case 'false':
        case '0':
        case 'no':
          return false;
      }
    }
    return fallback;
  }

  static int _intValue(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  static List<int> _intList(dynamic value) {
    if (value is! List) return <int>[];

    final days = value
        .map((item) {
      if (item is int) return item;
      if (item is num) return item.toInt();
      if (item is String) return int.tryParse(item);
      return null;
    })
        .whereType<int>()
        .where((day) => day >= DateTime.monday &&
        day <= DateTime.sunday)
        .toSet()
        .toList()
      ..sort();

    return days;
  }

  static DateTime _dateValue(
      dynamic value, {
        required DateTime fallback,
      }) {
    if (value is DateTime) return value;
    if (value is String) {
      return DateTime.tryParse(value) ?? fallback;
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    return fallback;
  }

  static DateTime? _nullableDateValue(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    return null;
  }

  static Map<String, dynamic> _mapValue(dynamic value) {
    if (value is Map<String, dynamic>) {
      return Map<String, dynamic>.from(value);
    }

    if (value is Map) {
      return value.map<String, dynamic>(
            (key, item) => MapEntry(key.toString(), item),
      );
    }

    return <String, dynamic>{};
  }

  static T _enumValue<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    if (value is! String) return fallback;

    for (final item in values) {
      if (item.name == value) return item;
    }

    // Supports legacy enum strings such as "AlarmStatus.active".
    final normalized = value.split('.').last;
    for (final item in values) {
      if (item.name == normalized) return item;
    }

    return fallback;
  }
}
