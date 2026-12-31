import 'dart:convert';

/// Lifecycle state of a reminder.
enum ReminderStatus {
  active,
  completed,
  snoozed,
  cancelled,
  expired,
}

/// Recurrence options supported by Kutty reminders.
enum ReminderRepeatType {
  once,
  daily,
  weekly,
  monthly,
  yearly,
  weekdays,
  weekends,
  custom,
}

/// Reminder importance.
enum ReminderPriority {
  low,
  normal,
  high,
  urgent,
}

/// Built-in reminder categories.
enum ReminderCategory {
  personal,
  work,
  study,
  health,
  shopping,
  finance,
  birthday,
  appointment,
  medication,
  other,
}

/// Local-first reminder data model for Kutty's Organizer module.
///
/// This model contains reminder configuration and state only. It does not
/// schedule Android notifications itself; [RemindersService] and the native
/// notification integration are responsible for scheduling and cancellation.
class ReminderModel {
  final String id;
  final String userId;

  final String title;
  final String description;

  final ReminderCategory category;
  final ReminderPriority priority;
  final ReminderStatus status;

  /// Scheduled local date and time.
  final DateTime scheduledAt;

  /// Repeat configuration.
  ///
  /// Dart weekday values are used: Monday = 1 through Sunday = 7.
  final ReminderRepeatType repeatType;
  final List<int> repeatDays;

  /// Notification configuration.
  final bool notificationEnabled;
  final bool soundEnabled;
  final bool vibrationEnabled;
  final String? soundName;

  /// Snooze configuration.
  final bool snoozeEnabled;
  final int snoozeDurationMinutes;
  final int maxSnoozeCount;
  final int currentSnoozeCount;

  /// Optional location and linked Organizer records.
  final String? location;
  final String? linkedNoteId;
  final String? linkedTaskId;

  /// Stable positive identifier assigned by the platform notification scheduler.
  /// It is persisted so the same native notification can be cancelled after restart.
  final int? platformNotificationId;

  /// Timestamps.
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  final DateTime? lastTriggeredAt;
  final DateTime? nextOccurrenceAt;

  /// Soft deletion.
  final bool isDeleted;
  final DateTime? deletedAt;

  final List<String> tags;
  final Map<String, dynamic> metadata;

  const ReminderModel({
    required this.id,
    required this.userId,
    required this.title,
    this.description = '',
    this.category = ReminderCategory.personal,
    this.priority = ReminderPriority.normal,
    this.status = ReminderStatus.active,
    required this.scheduledAt,
    this.repeatType = ReminderRepeatType.once,
    this.repeatDays = const [],
    this.notificationEnabled = true,
    this.soundEnabled = true,
    this.vibrationEnabled = true,
    this.soundName,
    this.snoozeEnabled = true,
    this.snoozeDurationMinutes = 5,
    this.maxSnoozeCount = 3,
    this.currentSnoozeCount = 0,
    this.location,
    this.linkedNoteId,
    this.linkedTaskId,
    this.platformNotificationId,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.lastTriggeredAt,
    this.nextOccurrenceAt,
    this.isDeleted = false,
    this.deletedAt,
    this.tags = const [],
    this.metadata = const {},
  });

  // ---------------------------------------------------------------------------
  // BASIC GETTERS
  // ---------------------------------------------------------------------------

  bool get isActive =>
      status == ReminderStatus.active && !isDeleted;

  bool get isCompleted => status == ReminderStatus.completed;

  bool get isSnoozed => status == ReminderStatus.snoozed;

  bool get isCancelled => status == ReminderStatus.cancelled;

  bool get isExpired => status == ReminderStatus.expired;

  bool get isRepeating => repeatType != ReminderRepeatType.once;

  bool get hasDescription => description.trim().isNotEmpty;

  bool get hasLocation =>
      location != null && location!.trim().isNotEmpty;

  bool get hasLinkedNote =>
      linkedNoteId != null && linkedNoteId!.trim().isNotEmpty;

  bool get hasLinkedTask =>
      linkedTaskId != null && linkedTaskId!.trim().isNotEmpty;

  bool get hasTags => tags.isNotEmpty;

  bool get hasValidRepeatDays =>
      repeatDays.every((day) => day >= DateTime.monday &&
          day <= DateTime.sunday) &&
          repeatDays.toSet().length == repeatDays.length;

  bool get canSnooze =>
      snoozeEnabled &&
          (isActive || isSnoozed) &&
          currentSnoozeCount < maxSnoozeCount;

  bool get isOverdue =>
      isActive && scheduledAt.isBefore(DateTime.now());

  bool get isDue {
    if (isDeleted || isCompleted || isCancelled || isExpired) return false;

    final dueAt = isSnoozed ? nextOccurrenceAt : scheduledAt;
    return dueAt != null && !dueAt.isAfter(DateTime.now());
  }

  bool get isDueToday {
    if (!isActive) return false;
    final now = DateTime.now();
    return scheduledAt.year == now.year &&
        scheduledAt.month == now.month &&
        scheduledAt.day == now.day;
  }

  bool get isScheduledForFuture =>
      isActive && scheduledAt.isAfter(DateTime.now());

  bool get isValid {
    final cleanTitle = title.trim();
    return id.trim().isNotEmpty &&
        userId.trim().isNotEmpty &&
        cleanTitle.isNotEmpty &&
        cleanTitle.length <= 200 &&
        description.length <= 10000 &&
        snoozeDurationMinutes >= 1 &&
        maxSnoozeCount >= 0 &&
        currentSnoozeCount >= 0 &&
        currentSnoozeCount <= maxSnoozeCount &&
        hasValidRepeatDays &&
        (repeatType != ReminderRepeatType.custom || repeatDays.isNotEmpty) &&
        (status != ReminderStatus.completed || completedAt != null) &&
        (platformNotificationId == null || platformNotificationId! > 0) &&
        tags.every((tag) => tag.trim().isNotEmpty);
  }

  // ---------------------------------------------------------------------------
  // DISPLAY HELPERS
  // ---------------------------------------------------------------------------

  String get displayTitle =>
      title.trim().isEmpty ? 'Untitled reminder' : title.trim();

  String get displayDescription => description.trim();

  String get categoryLabel {
    switch (category) {
      case ReminderCategory.personal:
        return 'Personal';
      case ReminderCategory.work:
        return 'Work';
      case ReminderCategory.study:
        return 'Study';
      case ReminderCategory.health:
        return 'Health';
      case ReminderCategory.shopping:
        return 'Shopping';
      case ReminderCategory.finance:
        return 'Finance';
      case ReminderCategory.birthday:
        return 'Birthday';
      case ReminderCategory.appointment:
        return 'Appointment';
      case ReminderCategory.medication:
        return 'Medication';
      case ReminderCategory.other:
        return 'Other';
    }
  }

  String get priorityLabel {
    switch (priority) {
      case ReminderPriority.low:
        return 'Low';
      case ReminderPriority.normal:
        return 'Normal';
      case ReminderPriority.high:
        return 'High';
      case ReminderPriority.urgent:
        return 'Urgent';
    }
  }

  String get statusLabel {
    switch (status) {
      case ReminderStatus.active:
        return 'Active';
      case ReminderStatus.completed:
        return 'Completed';
      case ReminderStatus.snoozed:
        return 'Snoozed';
      case ReminderStatus.cancelled:
        return 'Cancelled';
      case ReminderStatus.expired:
        return 'Expired';
    }
  }

  String get repeatLabel {
    switch (repeatType) {
      case ReminderRepeatType.once:
        return 'Once';
      case ReminderRepeatType.daily:
        return 'Every day';
      case ReminderRepeatType.weekly:
        return 'Every week';
      case ReminderRepeatType.monthly:
        return 'Every month';
      case ReminderRepeatType.yearly:
        return 'Every year';
      case ReminderRepeatType.weekdays:
        return 'Weekdays';
      case ReminderRepeatType.weekends:
        return 'Weekends';
      case ReminderRepeatType.custom:
        return _customRepeatLabel;
    }
  }

  String get _customRepeatLabel {
    const days = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];

    final sortedDays = repeatDays.toSet().toList()..sort();
    return sortedDays.map((day) => days[day - 1]).join(', ');
  }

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

    return '${scheduledAt.day} '
        '${months[scheduledAt.month - 1]} '
        '${scheduledAt.year}';
  }

  // ---------------------------------------------------------------------------
  // NEXT OCCURRENCE
  // ---------------------------------------------------------------------------

  /// Calculates the next local-calendar occurrence after [from].
  ///
  /// The ReminderService must schedule the returned time with Android. This
  /// method only calculates a DateTime; it does not create notifications.
  DateTime? calculateNextOccurrence({DateTime? from}) {
    final now = from ?? DateTime.now();

    if (isDeleted ||
        status == ReminderStatus.cancelled ||
        status == ReminderStatus.completed ||
        status == ReminderStatus.expired) {
      return null;
    }

    if (status == ReminderStatus.snoozed) {
      final snoozeAt = nextOccurrenceAt;
      return snoozeAt != null && snoozeAt.isAfter(now) ? snoozeAt : snoozeAt;
    }

    if (repeatType == ReminderRepeatType.once) {
      return scheduledAt.isAfter(now) ? scheduledAt : null;
    }

    switch (repeatType) {
      case ReminderRepeatType.once:
        return scheduledAt.isAfter(now) ? scheduledAt : null;

      case ReminderRepeatType.daily:
      case ReminderRepeatType.weekly:
      case ReminderRepeatType.weekdays:
      case ReminderRepeatType.weekends:
      case ReminderRepeatType.custom:
      // Two weeks covers every weekday/custom-day pattern.
        for (var offset = 0; offset <= 14; offset++) {
          final candidate = DateTime(
            now.year,
            now.month,
            now.day + offset,
            scheduledAt.hour,
            scheduledAt.minute,
            scheduledAt.second,
          );

          if (candidate.isAfter(now) && _matchesRepeatDay(candidate.weekday)) {
            return candidate;
          }
        }
        return null;

      case ReminderRepeatType.monthly:
        for (var offset = 0; offset <= 24; offset++) {
          final candidate = _monthlyOccurrence(now, offset);
          if (candidate != null && candidate.isAfter(now)) return candidate;
        }
        return null;

      case ReminderRepeatType.yearly:
        for (var offset = 0; offset <= 8; offset++) {
          final candidate = _yearlyOccurrence(now.year + offset);
          if (candidate != null && candidate.isAfter(now)) return candidate;
        }
        return null;
    }
  }

  bool _matchesRepeatDay(int weekday) {
    switch (repeatType) {
      case ReminderRepeatType.once:
      case ReminderRepeatType.monthly:
      case ReminderRepeatType.yearly:
        return false;
      case ReminderRepeatType.daily:
        return true;
      case ReminderRepeatType.weekly:
        return weekday == scheduledAt.weekday;
      case ReminderRepeatType.weekdays:
        return weekday >= DateTime.monday && weekday <= DateTime.friday;
      case ReminderRepeatType.weekends:
        return weekday == DateTime.saturday || weekday == DateTime.sunday;
      case ReminderRepeatType.custom:
        return repeatDays.contains(weekday);
    }
  }

  DateTime _monthlyOccurrence(DateTime now, int monthOffset) {
    final monthIndex = now.month - 1 + monthOffset;
    final year = now.year + monthIndex ~/ 12;
    final month = monthIndex % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = scheduledAt.day > lastDay ? lastDay : scheduledAt.day;

    return DateTime(
      year,
      month,
      day,
      scheduledAt.hour,
      scheduledAt.minute,
      scheduledAt.second,
    );
  }

  DateTime _yearlyOccurrence(int year) {
    final lastDay = DateTime(year, scheduledAt.month + 1, 0).day;
    final day = scheduledAt.day > lastDay ? lastDay : scheduledAt.day;

    return DateTime(
      year,
      scheduledAt.month,
      day,
      scheduledAt.hour,
      scheduledAt.minute,
      scheduledAt.second,
    );
  }

  // ---------------------------------------------------------------------------
  // STATE UPDATES
  // ---------------------------------------------------------------------------

  ReminderModel complete() {
    final now = DateTime.now();
    return copyWith(
      status: ReminderStatus.completed,
      completedAt: now,
      updatedAt: now,
      clearNextOccurrenceAt: true,
    );
  }

  ReminderModel snooze({DateTime? snoozedAt}) {
    if (!canSnooze) {
      throw StateError('This reminder cannot be snoozed.');
    }

    final now = snoozedAt ?? DateTime.now();
    return copyWith(
      status: ReminderStatus.snoozed,
      currentSnoozeCount: currentSnoozeCount + 1,
      nextOccurrenceAt: now.add(Duration(minutes: snoozeDurationMinutes)),
      updatedAt: now,
    );
  }

  ReminderModel cancel() {
    return copyWith(
      status: ReminderStatus.cancelled,
      updatedAt: DateTime.now(),
      clearNextOccurrenceAt: true,
    );
  }

  ReminderModel reactivate() {
    return copyWith(
      status: ReminderStatus.active,
      currentSnoozeCount: 0,
      updatedAt: DateTime.now(),
      clearCompletedAt: true,
      clearNextOccurrenceAt: true,
    );
  }

  ReminderModel markTriggered({DateTime? triggeredAt}) {
    final now = triggeredAt ?? DateTime.now();
    return copyWith(lastTriggeredAt: now, updatedAt: now);
  }

  ReminderModel moveToTrash() {
    final now = DateTime.now();
    return copyWith(
      isDeleted: true,
      deletedAt: now,
      updatedAt: now,
      clearNextOccurrenceAt: true,
    );
  }

  ReminderModel restoreFromTrash() {
    return copyWith(
      isDeleted: false,
      updatedAt: DateTime.now(),
      clearDeletedAt: true,
    );
  }

  // ---------------------------------------------------------------------------
  // COPY WITH
  // ---------------------------------------------------------------------------

  ReminderModel copyWith({
    String? id,
    String? userId,
    String? title,
    String? description,
    ReminderCategory? category,
    ReminderPriority? priority,
    ReminderStatus? status,
    DateTime? scheduledAt,
    ReminderRepeatType? repeatType,
    List<int>? repeatDays,
    bool? notificationEnabled,
    bool? soundEnabled,
    bool? vibrationEnabled,
    String? soundName,
    bool clearSoundName = false,
    bool? snoozeEnabled,
    int? snoozeDurationMinutes,
    int? maxSnoozeCount,
    int? currentSnoozeCount,
    String? location,
    bool clearLocation = false,
    String? linkedNoteId,
    bool clearLinkedNoteId = false,
    String? linkedTaskId,
    bool clearLinkedTaskId = false,
    int? platformNotificationId,
    bool clearPlatformNotificationId = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? lastTriggeredAt,
    bool clearLastTriggeredAt = false,
    DateTime? nextOccurrenceAt,
    bool clearNextOccurrenceAt = false,
    bool? isDeleted,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    List<String>? tags,
    Map<String, dynamic>? metadata,
  }) {
    return ReminderModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      repeatType: repeatType ?? this.repeatType,
      repeatDays: List<int>.unmodifiable(repeatDays ?? this.repeatDays),
      notificationEnabled: notificationEnabled ?? this.notificationEnabled,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      soundName: clearSoundName ? null : (soundName ?? this.soundName),
      snoozeEnabled: snoozeEnabled ?? this.snoozeEnabled,
      snoozeDurationMinutes:
      snoozeDurationMinutes ?? this.snoozeDurationMinutes,
      maxSnoozeCount: maxSnoozeCount ?? this.maxSnoozeCount,
      currentSnoozeCount: currentSnoozeCount ?? this.currentSnoozeCount,
      location: clearLocation ? null : (location ?? this.location),
      linkedNoteId:
      clearLinkedNoteId ? null : (linkedNoteId ?? this.linkedNoteId),
      linkedTaskId:
      clearLinkedTaskId ? null : (linkedTaskId ?? this.linkedTaskId),
      platformNotificationId: clearPlatformNotificationId
          ? null
          : (platformNotificationId ?? this.platformNotificationId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt:
      clearCompletedAt ? null : (completedAt ?? this.completedAt),
      lastTriggeredAt:
      clearLastTriggeredAt ? null : (lastTriggeredAt ?? this.lastTriggeredAt),
      nextOccurrenceAt:
      clearNextOccurrenceAt ? null : (nextOccurrenceAt ?? this.nextOccurrenceAt),
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      tags: List<String>.unmodifiable(tags ?? this.tags),
      metadata: Map<String, dynamic>.unmodifiable(metadata ?? this.metadata),
    );
  }

  // ---------------------------------------------------------------------------
  // JSON SERIALIZATION
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'title': title,
      'description': description,
      'category': category.name,
      'priority': priority.name,
      'status': status.name,
      'scheduledAt': scheduledAt.toIso8601String(),
      'repeatType': repeatType.name,
      'repeatDays': List<int>.from(repeatDays),
      'notificationEnabled': notificationEnabled,
      'soundEnabled': soundEnabled,
      'vibrationEnabled': vibrationEnabled,
      'soundName': soundName,
      'snoozeEnabled': snoozeEnabled,
      'snoozeDurationMinutes': snoozeDurationMinutes,
      'maxSnoozeCount': maxSnoozeCount,
      'currentSnoozeCount': currentSnoozeCount,
      'location': location,
      'linkedNoteId': linkedNoteId,
      'linkedTaskId': linkedTaskId,
      'platformNotificationId': platformNotificationId,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'lastTriggeredAt': lastTriggeredAt?.toIso8601String(),
      'nextOccurrenceAt': nextOccurrenceAt?.toIso8601String(),
      'isDeleted': isDeleted,
      'deletedAt': deletedAt?.toIso8601String(),
      'tags': List<String>.from(tags),
      'metadata': Map<String, dynamic>.from(metadata),
    };
  }

  factory ReminderModel.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();

    return ReminderModel(
      id: _stringValue(_read(json, 'id', 'reminder_id')),
      userId: _stringValue(_read(json, 'userId', 'user_id')),
      title: _stringValue(json['title']),
      description: _stringValue(json['description']),
      category: _enumValue(
        ReminderCategory.values,
        _read(json, 'category'),
        ReminderCategory.personal,
      ),
      priority: _enumValue(
        ReminderPriority.values,
        _read(json, 'priority'),
        ReminderPriority.normal,
      ),
      status: _enumValue(
        ReminderStatus.values,
        _read(json, 'status'),
        ReminderStatus.active,
      ),
      scheduledAt: _dateValue(
        _read(json, 'scheduledAt', 'scheduled_at'),
        fallback: now,
      ),
      repeatType: _enumValue(
        ReminderRepeatType.values,
        _read(json, 'repeatType', 'repeat_type'),
        ReminderRepeatType.once,
      ),
      repeatDays: _intList(_read(json, 'repeatDays', 'repeat_days')),
      notificationEnabled: _boolValue(
        _read(json, 'notificationEnabled', 'notification_enabled'),
        true,
      ),
      soundEnabled: _boolValue(
        _read(json, 'soundEnabled', 'sound_enabled'),
        true,
      ),
      vibrationEnabled: _boolValue(
        _read(json, 'vibrationEnabled', 'vibration_enabled'),
        true,
      ),
      soundName: _nullableString(_read(json, 'soundName', 'sound_name')),
      snoozeEnabled: _boolValue(
        _read(json, 'snoozeEnabled', 'snooze_enabled'),
        true,
      ),
      snoozeDurationMinutes: _intValue(
        _read(json, 'snoozeDurationMinutes', 'snooze_duration_minutes'),
        5,
      ),
      maxSnoozeCount: _intValue(
        _read(json, 'maxSnoozeCount', 'max_snooze_count'),
        3,
      ),
      currentSnoozeCount: _intValue(
        _read(json, 'currentSnoozeCount', 'current_snooze_count'),
        0,
      ),
      location: _nullableString(_read(json, 'location')),
      linkedNoteId: _nullableString(_read(json, 'linkedNoteId', 'linked_note_id')),
      linkedTaskId: _nullableString(_read(json, 'linkedTaskId', 'linked_task_id')),
      platformNotificationId: _nullableInt(
        _read(json, 'platformNotificationId', 'platform_notification_id'),
      ),
      createdAt: _dateValue(
        _read(json, 'createdAt', 'created_at'),
        fallback: now,
      ),
      updatedAt: _dateValue(
        _read(json, 'updatedAt', 'updated_at'),
        fallback: now,
      ),
      completedAt: _dateOrNull(_read(json, 'completedAt', 'completed_at')),
      lastTriggeredAt:
      _dateOrNull(_read(json, 'lastTriggeredAt', 'last_triggered_at')),
      nextOccurrenceAt:
      _dateOrNull(_read(json, 'nextOccurrenceAt', 'next_occurrence_at')),
      isDeleted: _boolValue(_read(json, 'isDeleted', 'is_deleted'), false),
      deletedAt: _dateOrNull(_read(json, 'deletedAt', 'deleted_at')),
      tags: _stringList(_read(json, 'tags')),
      metadata: _mapValue(_read(json, 'metadata')),
    );
  }

  // ---------------------------------------------------------------------------
  // SAFE PARSING HELPERS
  // ---------------------------------------------------------------------------

  static dynamic _read(
      Map<String, dynamic> json,
      String key, [
        String? alternate,
      ]) {
    if (json.containsKey(key)) return json[key];
    if (alternate != null && json.containsKey(alternate)) {
      return json[alternate];
    }
    return null;
  }

  static String _stringValue(dynamic value) =>
      value is String ? value : '';

  static String? _nullableString(dynamic value) {
    if (value is! String || value.trim().isEmpty) return null;
    return value;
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
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  static int? _nullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static List<int> _intList(dynamic value) {
    dynamic decoded = value;
    if (value is String) {
      try {
        decoded = jsonDecode(value);
      } catch (_) {
        return [];
      }
    }
    if (decoded is! List) return [];

    final days = decoded
        .whereType<num>()
        .map((item) => item.toInt())
        .where((day) => day >= DateTime.monday && day <= DateTime.sunday)
        .toSet()
        .toList()
      ..sort();
    return days;
  }

  static List<String> _stringList(dynamic value) {
    dynamic decoded = value;
    if (value is String) {
      try {
        decoded = jsonDecode(value);
      } catch (_) {
        decoded = value.split(',');
      }
    }
    if (decoded is! List) return [];

    final result = <String>[];
    final seen = <String>{};
    for (final item in decoded) {
      if (item is! String) continue;
      final tag = item.trim();
      if (tag.isNotEmpty && seen.add(tag.toLowerCase())) result.add(tag);
    }
    return result;
  }

  static DateTime _dateValue(
      dynamic value, {
        required DateTime fallback,
      }) {
    return _dateOrNull(value) ?? fallback;
  }

  static DateTime? _dateOrNull(dynamic value) {
    if (value is DateTime) return value;

    if (value is num) {
      final raw = value.toInt();
      final milliseconds =
      raw.abs() < 100000000000 ? raw * 1000 : raw;
      try {
        return DateTime.fromMillisecondsSinceEpoch(milliseconds);
      } catch (_) {
        return null;
      }
    }

    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
      final numeric = int.tryParse(value);
      if (numeric != null) return _dateOrNull(numeric);
    }

    return null;
  }

  static Map<String, dynamic> _mapValue(dynamic value) {
    dynamic decoded = value;
    if (value is String) {
      try {
        decoded = jsonDecode(value);
      } catch (_) {
        return {};
      }
    }

    if (decoded is Map<String, dynamic>) {
      return Map<String, dynamic>.from(decoded);
    }
    if (decoded is Map) {
      return decoded.map(
            (key, item) => MapEntry(key.toString(), item),
      );
    }
    return {};
  }

  static T _enumValue<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    if (value is! String) return fallback;

    final normalized = value.trim().split('.').last.toLowerCase();
    for (final item in values) {
      if (item.name.toLowerCase() == normalized) return item;
    }
    return fallback;
  }
}
