/// Canonical reminder model for Kutty's Organizer module.
///
/// This keeps the existing Organizer flow and public API intact:
/// - String database/user IDs
/// - Existing reminder status, repeat, priority and category enums
/// - Local date/time scheduling and repeat calculations
/// - Notification, snooze, linked-note/task and soft-delete fields
/// - Existing JSON keys for stored reminder compatibility
///
/// Actual notification scheduling is handled by ReminderService and the
/// native bridge, not by this model.
enum ReminderStatus {
  active,
  completed,
  snoozed,
  cancelled,
  expired,
}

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

enum ReminderPriority {
  low,
  normal,
  high,
  urgent,
}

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
  /// Dart weekday values: Monday = 1, Sunday = 7.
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

  /// Optional location metadata.
  final String? location;

  /// Optional linked note or task.
  final String? linkedNoteId;
  final String? linkedTaskId;

  /// Stable Android notification identifier.
  /// This is not the reminder's string database ID.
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
    this.repeatDays = const <int>[],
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
    this.tags = const <String>[],
    this.metadata = const <String, dynamic>{},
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
      repeatDays.every((day) =>
      day >= DateTime.monday && day <= DateTime.sunday) &&
          repeatDays.toSet().length == repeatDays.length;

  bool get canSnooze =>
      snoozeEnabled &&
          (isActive || isSnoozed) &&
          currentSnoozeCount < maxSnoozeCount;

  bool get isOverdue =>
      isActive && scheduledAt.isBefore(DateTime.now());

  bool get isDue {
    final now = DateTime.now();
    return isActive && !scheduledAt.isAfter(now);
  }

  bool get isDueToday {
    final now = DateTime.now();
    return isActive &&
        scheduledAt.year == now.year &&
        scheduledAt.month == now.month &&
        scheduledAt.day == now.day;
  }

  bool get isScheduledForFuture =>
      scheduledAt.isAfter(DateTime.now()) && isActive;

  bool get isValid {
    final hasRequiredValues = id.trim().isNotEmpty &&
        userId.trim().isNotEmpty &&
        title.trim().isNotEmpty &&
        title.trim().length <= 200;

    final hasValidSnoozeSettings = snoozeDurationMinutes >= 1 &&
        maxSnoozeCount >= 0 &&
        currentSnoozeCount >= 0 &&
        currentSnoozeCount <= maxSnoozeCount;

    final hasValidRepeatConfiguration = hasValidRepeatDays &&
        (repeatType != ReminderRepeatType.custom || repeatDays.isNotEmpty);

    final hasValidCompletionState =
        status != ReminderStatus.completed || completedAt != null;

    final hasValidNotificationId =
        platformNotificationId == null || platformNotificationId! >= 0;

    return hasRequiredValues &&
        hasValidSnoozeSettings &&
        hasValidRepeatConfiguration &&
        hasValidCompletionState &&
        hasValidNotificationId;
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

    final sortedDays = repeatDays
        .where((day) => day >= 1 && day <= 7)
        .toSet()
        .toList()
      ..sort();

    if (sortedDays.isEmpty) return 'Custom';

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

    return '${scheduledAt.day} ${months[scheduledAt.month - 1]} '
        '${scheduledAt.year}';
  }

  // ---------------------------------------------------------------------------
  // NEXT OCCURRENCE CALCULATION
  // ---------------------------------------------------------------------------

  /// Calculates the next calendar occurrence.
  ///
  /// ReminderService is responsible for scheduling the Android notification.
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
      return snoozeAt != null && snoozeAt.isAfter(now) ? snoozeAt : null;
    }

    if (repeatType == ReminderRepeatType.once) {
      return scheduledAt.isAfter(now) ? scheduledAt : null;
    }

    switch (repeatType) {
      case ReminderRepeatType.daily:
      case ReminderRepeatType.weekdays:
      case ReminderRepeatType.weekends:
      case ReminderRepeatType.custom:
        for (var offset = 0; offset <= 14; offset++) {
          final candidate = _dateAtOffset(now, offset);
          if (candidate.isAfter(now) &&
              _matchesRepeatDay(candidate.weekday)) {
            return candidate;
          }
        }
        return null;

      case ReminderRepeatType.weekly:
      // Weekly reminders recur on the weekday of their original schedule.
        for (var offset = 0; offset <= 14; offset++) {
          final candidate = _dateAtOffset(now, offset);
          if (candidate.isAfter(now) &&
              candidate.weekday == scheduledAt.weekday) {
            return candidate;
          }
        }
        return null;

      case ReminderRepeatType.monthly:
        for (var offset = 0; offset <= 24; offset++) {
          final candidate = _monthlyOccurrence(now, offset);
          if (candidate != null && candidate.isAfter(now)) {
            return candidate;
          }
        }
        return null;

      case ReminderRepeatType.yearly:
        for (var offset = 0; offset <= 8; offset++) {
          final candidate = _yearlyOccurrence(now.year + offset);
          if (candidate != null && candidate.isAfter(now)) {
            return candidate;
          }
        }
        return null;

      case ReminderRepeatType.once:
        return null;
    }
  }

  DateTime _dateAtOffset(DateTime now, int offset) {
    return DateTime(
      now.year,
      now.month,
      now.day + offset,
      scheduledAt.hour,
      scheduledAt.minute,
      scheduledAt.second,
      scheduledAt.millisecond,
      scheduledAt.microsecond,
    );
  }

  bool _matchesRepeatDay(int weekday) {
    switch (repeatType) {
      case ReminderRepeatType.once:
      case ReminderRepeatType.weekly:
      case ReminderRepeatType.monthly:
      case ReminderRepeatType.yearly:
        return false;
      case ReminderRepeatType.daily:
        return true;
      case ReminderRepeatType.weekdays:
        return weekday >= DateTime.monday &&
            weekday <= DateTime.friday;
      case ReminderRepeatType.weekends:
        return weekday == DateTime.saturday ||
            weekday == DateTime.sunday;
      case ReminderRepeatType.custom:
        return repeatDays.contains(weekday);
    }
  }

  DateTime? _monthlyOccurrence(DateTime now, int monthOffset) {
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
      scheduledAt.millisecond,
      scheduledAt.microsecond,
    );
  }

  DateTime? _yearlyOccurrence(int year) {
    final lastDay = DateTime(year, scheduledAt.month + 1, 0).day;
    final day = scheduledAt.day > lastDay ? lastDay : scheduledAt.day;

    return DateTime(
      year,
      scheduledAt.month,
      day,
      scheduledAt.hour,
      scheduledAt.minute,
      scheduledAt.second,
      scheduledAt.millisecond,
      scheduledAt.microsecond,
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
      nextOccurrenceAt:
      now.add(Duration(minutes: snoozeDurationMinutes)),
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

    return copyWith(
      lastTriggeredAt: now,
      updatedAt: now,
    );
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
      repeatDays: repeatDays == null
          ? this.repeatDays
          : List<int>.unmodifiable(repeatDays),
      notificationEnabled:
      notificationEnabled ?? this.notificationEnabled,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      soundName: clearSoundName ? null : soundName ?? this.soundName,
      snoozeEnabled: snoozeEnabled ?? this.snoozeEnabled,
      snoozeDurationMinutes:
      snoozeDurationMinutes ?? this.snoozeDurationMinutes,
      maxSnoozeCount: maxSnoozeCount ?? this.maxSnoozeCount,
      currentSnoozeCount:
      currentSnoozeCount ?? this.currentSnoozeCount,
      location: clearLocation ? null : location ?? this.location,
      linkedNoteId:
      clearLinkedNoteId ? null : linkedNoteId ?? this.linkedNoteId,
      linkedTaskId:
      clearLinkedTaskId ? null : linkedTaskId ?? this.linkedTaskId,
      platformNotificationId: clearPlatformNotificationId
          ? null
          : platformNotificationId ?? this.platformNotificationId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt:
      clearCompletedAt ? null : completedAt ?? this.completedAt,
      lastTriggeredAt: clearLastTriggeredAt
          ? null
          : lastTriggeredAt ?? this.lastTriggeredAt,
      nextOccurrenceAt: clearNextOccurrenceAt
          ? null
          : nextOccurrenceAt ?? this.nextOccurrenceAt,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
      tags: tags == null
          ? this.tags
          : List<String>.unmodifiable(tags),
      metadata: metadata == null
          ? this.metadata
          : Map<String, dynamic>.unmodifiable(metadata),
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
      id: _stringValue(json['id']),
      userId: _stringValue(json['userId']),
      title: _stringValue(json['title']),
      description: _stringValue(json['description']),
      category: _enumValue(
        ReminderCategory.values,
        json['category'],
        ReminderCategory.personal,
      ),
      priority: _enumValue(
        ReminderPriority.values,
        json['priority'],
        ReminderPriority.normal,
      ),
      status: _enumValue(
        ReminderStatus.values,
        json['status'],
        ReminderStatus.active,
      ),
      scheduledAt: _dateValue(json['scheduledAt'], fallback: now),
      repeatType: _enumValue(
        ReminderRepeatType.values,
        json['repeatType'],
        ReminderRepeatType.once,
      ),
      repeatDays: _intList(json['repeatDays']),
      notificationEnabled:
      _boolValue(json['notificationEnabled'], true),
      soundEnabled: _boolValue(json['soundEnabled'], true),
      vibrationEnabled: _boolValue(json['vibrationEnabled'], true),
      soundName: _nullableStringValue(json['soundName']),
      snoozeEnabled: _boolValue(json['snoozeEnabled'], true),
      snoozeDurationMinutes:
      _intValue(json['snoozeDurationMinutes'], 5),
      maxSnoozeCount: _intValue(json['maxSnoozeCount'], 3),
      currentSnoozeCount:
      _intValue(json['currentSnoozeCount'], 0),
      location: _nullableStringValue(json['location']),
      linkedNoteId: _nullableStringValue(json['linkedNoteId']),
      linkedTaskId: _nullableStringValue(json['linkedTaskId']),
      platformNotificationId: json['platformNotificationId'] == null
          ? null
          : _intValue(json['platformNotificationId'], 0),
      createdAt: _dateValue(json['createdAt'], fallback: now),
      updatedAt: _dateValue(json['updatedAt'], fallback: now),
      completedAt: _nullableDateValue(json['completedAt']),
      lastTriggeredAt: _nullableDateValue(json['lastTriggeredAt']),
      nextOccurrenceAt: _nullableDateValue(json['nextOccurrenceAt']),
      isDeleted: _boolValue(json['isDeleted'], false),
      deletedAt: _nullableDateValue(json['deletedAt']),
      tags: _stringList(json['tags']),
      metadata: _mapValue(json['metadata']),
    );
  }

  // ---------------------------------------------------------------------------
  // SAFE PARSING HELPERS
  // ---------------------------------------------------------------------------

  static String _stringValue(dynamic value) {
    if (value is String) return value;
    if (value is num || value is bool) return value.toString();
    return '';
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
        .where((day) => day >= 1 && day <= 7)
        .toSet()
        .toList()
      ..sort();

    return days;
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) return <String>[];

    return value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList();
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

    // Also accepts older serialized enum values such as "ReminderStatus.active".
    final normalized = value.split('.').last;

    for (final item in values) {
      if (item.name == normalized) return item;
    }

    return fallback;
  }
}
