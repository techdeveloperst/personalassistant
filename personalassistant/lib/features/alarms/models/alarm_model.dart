/// Local alarm domain model for the Kutty Personal Assistant.
///
/// This model contains alarm data, validation, repeat calculations and
/// state-transition helpers only. It does not schedule Android alarms.
/// Native AlarmManager scheduling belongs in AlarmService / the Kotlin bridge.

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

  final AlarmRepeatType repeatType;

  /// Dart weekday values: Monday = 1 ... Sunday = 7.
  final List<int> repeatDays;

  final AlarmStatus status;

  final bool soundEnabled;
  final bool vibrationEnabled;
  final String? soundName;

  final bool snoozeEnabled;
  final int snoozeDurationMinutes;
  final int maxSnoozeCount;
  final int currentSnoozeCount;

  final bool gradualVolume;

  /// Volume percentage from 0 through 100.
  final int volume;

  /// Android/native scheduling identifier. This is not [id].
  final int? platformAlarmId;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastTriggeredAt;
  final DateTime? nextOccurrenceAt;

  /// Local soft-delete marker.
  final bool isDeleted;

  /// Extra JSON-compatible values owned by the application.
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
      !isDeleted &&
          snoozeEnabled &&
          currentSnoozeCount < maxSnoozeCount &&
          (isRinging || isSnoozed);

  bool get hasValidRepeatDays =>
      repeatDays.every((day) => day >= DateTime.monday &&
          day <= DateTime.sunday) &&
          repeatDays.toSet().length == repeatDays.length;

  bool get isValid {
    if (id.trim().isEmpty ||
        userId.trim().isEmpty ||
        title.trim().isEmpty) {
      return false;
    }

    if (snoozeDurationMinutes < 1 ||
        maxSnoozeCount < 0 ||
        currentSnoozeCount < 0 ||
        currentSnoozeCount > maxSnoozeCount ||
        volume < 0 ||
        volume > 100) {
      return false;
    }

    if (!hasValidRepeatDays) return false;

    if (repeatType == AlarmRepeatType.custom && repeatDays.isEmpty) {
      return false;
    }

    if (platformAlarmId != null && platformAlarmId! < 0) {
      return false;
    }

    return true;
  }

  // ---------------------------------------------------------------------------
  // DISPLAY HELPERS
  // ---------------------------------------------------------------------------

  String get displayTitle =>
      title.trim().isEmpty ? 'Alarm' : title.trim();

  String get displayDescription => description.trim();

  String get formattedTime {
    final hour = scheduledAt.hour % 12 == 0
        ? 12
        : scheduledAt.hour % 12;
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

    return '${scheduledAt.day} '
        '${months[scheduledAt.month - 1]} '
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

    final days = repeatDays.toSet().toList()..sort();
    return days.map((day) => dayNames[day - 1]).join(', ');
  }

  // ---------------------------------------------------------------------------
  // NEXT OCCURRENCE
  // ---------------------------------------------------------------------------

  /// Calculates the next calendar occurrence after [from].
  ///
  /// This is calculation only. It does not create an Android alarm.
  DateTime? calculateNextOccurrence({DateTime? from}) {
    final now = from ?? DateTime.now();

    if (isDeleted ||
        status == AlarmStatus.disabled ||
        status == AlarmStatus.completed ||
        status == AlarmStatus.cancelled) {
      return null;
    }

    if (status == AlarmStatus.snoozed) {
      final snoozeTime = nextOccurrenceAt;
      if (snoozeTime == null || !snoozeTime.isAfter(now)) {
        return null;
      }
      return snoozeTime;
    }

    if (repeatType == AlarmRepeatType.once) {
      return scheduledAt.isAfter(now) ? scheduledAt : null;
    }

    // Search today and the following seven days. The next valid repeat day
    // is selected using the local calendar and the stored time of day.
    for (var offset = 0; offset <= 7; offset++) {
      final candidate = DateTime(
        now.year,
        now.month,
        now.day + offset,
        scheduledAt.hour,
        scheduledAt.minute,
      );

      if (!candidate.isAfter(now)) continue;

      if (_matchesRepeatDay(candidate.weekday)) {
        return candidate;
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
  // COPY / UPDATE
  // ---------------------------------------------------------------------------

  /// Creates a modified copy.
  ///
  /// Use the clear* flags when a nullable field must explicitly be reset to
  /// null. This avoids the common copyWith problem where null means "keep old".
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
      repeatDays: List<int>.unmodifiable(
        repeatDays ?? this.repeatDays,
      ),
      status: status ?? this.status,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      soundName: clearSoundName ? null : soundName ?? this.soundName,
      snoozeEnabled: snoozeEnabled ?? this.snoozeEnabled,
      snoozeDurationMinutes:
      snoozeDurationMinutes ?? this.snoozeDurationMinutes,
      maxSnoozeCount: maxSnoozeCount ?? this.maxSnoozeCount,
      currentSnoozeCount: currentSnoozeCount ?? this.currentSnoozeCount,
      gradualVolume: gradualVolume ?? this.gradualVolume,
      volume: volume ?? this.volume,
      platformAlarmId: clearPlatformAlarmId
          ? null
          : platformAlarmId ?? this.platformAlarmId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastTriggeredAt:
      clearLastTriggeredAt ? null : lastTriggeredAt ?? this.lastTriggeredAt,
      nextOccurrenceAt:
      clearNextOccurrenceAt ? null : nextOccurrenceAt ?? this.nextOccurrenceAt,
      isDeleted: isDeleted ?? this.isDeleted,
      metadata: metadata == null
          ? this.metadata
          : Map<String, dynamic>.unmodifiable(metadata),
    );
  }

  AlarmModel enable() {
    final now = DateTime.now();
    final updated = copyWith(
      status: AlarmStatus.active,
      updatedAt: now,
      clearNextOccurrenceAt: true,
    );
    return updated.copyWith(
      nextOccurrenceAt: updated.calculateNextOccurrence(from: now),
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
      nextOccurrenceAt: now.add(
        Duration(minutes: snoozeDurationMinutes),
      ),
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
      status: AlarmStatus.cancelled,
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
      userId: _stringValue(json['userId'] ?? json['user_id']),
      title: _stringValue(json['title'], fallback: 'Alarm'),
      description: _stringValue(json['description']),
      scheduledAt: _dateValue(
        json['scheduledAt'] ?? json['scheduled_at'],
        fallback: now,
      ),
      repeatType: _enumValue(
        AlarmRepeatType.values,
        json['repeatType'] ?? json['repeat_type'],
        AlarmRepeatType.once,
      ),
      repeatDays: _intList(json['repeatDays'] ?? json['repeat_days']),
      status: _enumValue(
        AlarmStatus.values,
        json['status'],
        AlarmStatus.active,
      ),
      soundEnabled: _boolValue(json['soundEnabled'], true),
      vibrationEnabled: _boolValue(json['vibrationEnabled'], true),
      soundName: _nullableString(json['soundName']),
      snoozeEnabled: _boolValue(json['snoozeEnabled'], true),
      snoozeDurationMinutes: _intValue(
        json['snoozeDurationMinutes'],
        5,
      ),
      maxSnoozeCount: _intValue(json['maxSnoozeCount'], 3),
      currentSnoozeCount: _intValue(json['currentSnoozeCount'], 0),
      gradualVolume: _boolValue(json['gradualVolume'], false),
      volume: _intValue(json['volume'], 80),
      platformAlarmId: _nullableInt(json['platformAlarmId']),
      createdAt: _dateValue(json['createdAt'], fallback: now),
      updatedAt: _dateValue(json['updatedAt'], fallback: now),
      lastTriggeredAt: _nullableDateValue(json['lastTriggeredAt']),
      nextOccurrenceAt: _nullableDateValue(json['nextOccurrenceAt']),
      isDeleted: _boolValue(json['isDeleted'], false),
      metadata: _mapValue(json['metadata']),
    );
  }

  // ---------------------------------------------------------------------------
  // SAFE PARSING HELPERS
  // ---------------------------------------------------------------------------

  static String _stringValue(
      dynamic value, {
        String fallback = '',
      }) {
    if (value is String) return value;
    if (value == null) return fallback;
    return value.toString();
  }

  static String? _nullableString(dynamic value) {
    if (value == null) return null;
    final result = value.toString();
    return result.trim().isEmpty ? null : result;
  }

  static bool _boolValue(dynamic value, bool fallback) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      switch (value.trim().toLowerCase()) {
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
    if (value is String) return int.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  static int? _nullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static List<int> _intList(dynamic value) {
    if (value is! List) return <int>[];

    final days = value
        .map((item) {
      if (item is int) return item;
      if (item is num) return item.toInt();
      if (item is String) return int.tryParse(item.trim());
      return null;
    })
        .whereType<int>()
        .where((day) => day >= DateTime.monday && day <= DateTime.sunday)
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
      // Accept epoch milliseconds for compatibility with local records.
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }
    return fallback;
  }

  static DateTime? _nullableDateValue(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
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
    if (value is T) return value;
    if (value is! String) return fallback;

    final normalized = value.trim();
    for (final item in values) {
      if (item.name == normalized) return item;
    }

    // Also accept enum values serialized as "AlarmStatus.active".
    final shortName = normalized.split('.').last;
    for (final item in values) {
      if (item.name == shortName) return item;
    }

    return fallback;
  }
}
