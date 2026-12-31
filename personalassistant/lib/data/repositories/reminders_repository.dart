import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart';

import '../database/app_database.dart';

/// Lifecycle states stored in the reminders table.
abstract final class ReminderStatus {
  static const String scheduled = 'scheduled';
  static const String snoozed = 'snoozed';
  static const String triggered = 'triggered';
  static const String completed = 'completed';
  static const String dismissed = 'dismissed';
  static const String cancelled = 'cancelled';
}

/// Recurrence types supported by Kutty.
abstract final class ReminderRecurrence {
  static const String once = 'none';
  static const String daily = 'daily';
  static const String weekly = 'weekly';
  static const String monthly = 'monthly';
  static const String yearly = 'yearly';
  static const String custom = 'custom';
}

/// Reminder priorities.
abstract final class ReminderPriority {
  static const String low = 'low';
  static const String normal = 'normal';
  static const String high = 'high';
  static const String urgent = 'urgent';
}

/// Source of reminder creation.
abstract final class ReminderSource {
  static const String manual = 'manual';
  static const String voice = 'voice';
  static const String note = 'note';
  static const String todo = 'todo';
  static const String routine = 'routine';
  static const String system = 'system';
}

/// Result statuses returned by the repository.
enum RemindersRepositoryStatus {
  success,
  invalidInput,
  notAuthenticated,
  reminderNotFound,
  alreadyCompleted,
  alreadyDismissed,
  snoozeLimitReached,
  linkedItemNotFound,
  error,
}

/// Generic result wrapper.
class RemindersRepositoryResult<T> {
  const RemindersRepositoryResult({
    required this.status,
    this.data,
    this.message,
  });

  final RemindersRepositoryStatus status;
  final T? data;
  final String? message;

  bool get isSuccess => status == RemindersRepositoryStatus.success;

  bool get isFailure => !isSuccess;

  factory RemindersRepositoryResult.success(T data, {String? message}) {
    return RemindersRepositoryResult<T>(
      status: RemindersRepositoryStatus.success,
      data: data,
      message: message ?? 'Operation completed successfully.',
    );
  }

  factory RemindersRepositoryResult.failure(
      RemindersRepositoryStatus status,
      String message,
      ) {
    return RemindersRepositoryResult<T>(status: status, message: message);
  }
}

/// Local-first repository for Kutty reminders.
///
/// This repository:
/// - Creates and updates reminders.
/// - Retrieves reminders for the logged-in user.
/// - Supports recurring reminders.
/// - Supports snooze, complete, dismiss and cancel.
/// - Tracks Android notification scheduling state.
/// - Links reminders to notes and todo items.
/// - Maintains reminder lifecycle timestamps.
///
/// IMPORTANT:
/// This repository does not directly schedule Android
/// notifications. That is handled by the notification
/// scheduling service.
class RemindersRepository {
  RemindersRepository({
    required this._database,
    required this._currentUserId,
    MethodChannel? reminderChannel,
    @Deprecated('Use reminderChannel instead.') MethodChannel? alarmChannel,
  }) : _reminderChannel =
      reminderChannel ?? alarmChannel ?? _defaultReminderChannel;

  final AppDatabase _database;
  final int? Function() _currentUserId;

  /// Dedicated native channel for reminders.
  ///
  /// Reminders intentionally use a separate channel, receiver, scheduler,
  /// PendingIntent identity and notification channel from ordinary alarms.
  final MethodChannel _reminderChannel;

  static const MethodChannel _defaultReminderChannel = MethodChannel(
    'com.example.personalassistant.kutty/reminders',
  );

  // ==========================================================
  // CONFIGURATION
  // ==========================================================

  static const int maximumTitleLength = 150;
  static const int maximumDescriptionLength = 5000;
  static const int maximumSnoozeMinutes = 10080;
  static const int defaultSnoozeMinutes = 10;
  static const int maximumRecurrenceConfigLength = 10000;


  static const Set<String> _validRecurrenceTypes = {
    ReminderRecurrence.once,
    ReminderRecurrence.daily,
    ReminderRecurrence.weekly,
    ReminderRecurrence.monthly,
    ReminderRecurrence.yearly,
    ReminderRecurrence.custom,
  };

  static const Set<String> _validPriorities = {
    ReminderPriority.low,
    ReminderPriority.normal,
    ReminderPriority.high,
    ReminderPriority.urgent,
  };

  static const Set<String> _validSources = {
    ReminderSource.manual,
    ReminderSource.voice,
    ReminderSource.note,
    ReminderSource.todo,
    ReminderSource.routine,
    ReminderSource.system,
  };

  // ==========================================================
  // AUTHENTICATION
  // ==========================================================

  int? get _userId {
    final id = _currentUserId();

    if (id == null || id <= 0) {
      return null;
    }

    return id;
  }


  // ==========================================================
  // ANDROID NOTIFICATION / EXACT-ALARM BRIDGE
  // ==========================================================

  /// Schedules the reminder through the dedicated Kotlin ReminderChannel.
  ///
  /// The local Drift row is always saved first. A scheduling failure is
  /// recorded against that row and never deletes the user's reminder.
  Future<void> _scheduleSavedReminder(Reminder reminder) async {
    if (!reminder.isEnabled ||
        reminder.deletedAt != null ||
        reminder.status == ReminderStatus.completed ||
        reminder.status == ReminderStatus.dismissed ||
        reminder.status == ReminderStatus.cancelled) {
      return;
    }

    final triggerAtMillis = reminder.scheduledAt;
    if (triggerAtMillis <= DateTime.now().millisecondsSinceEpoch) {
      await markNotificationSchedulingFailed(
        reminderId: reminder.id,
        errorCode: 'REMINDER_TIME_NOT_IN_FUTURE',
      );
      return;
    }

    try {
      final exactAllowed = await _reminderChannel.invokeMethod<bool>(
        'canScheduleExactAlarms',
      ) ?? false;

      if (!exactAllowed) {
        throw UnsupportedError(
          'Exact alarm access is not enabled. Open Android Settings > '
              'Apps > Special app access > Alarms & reminders and allow Kutty.',
        );
      }

      // The Drift reminder row ID is a positive, stable integer and is used
      // as the native reminder PendingIntent identity. Alarm and reminder
      // PendingIntents remain separate because they use different receivers,
      // actions and URI namespaces on Android.
      final platformReminderId = reminder.id;
      if (platformReminderId <= 0) {
        throw ArgumentError.value(
          platformReminderId,
          'platformReminderId',
          'A positive reminder ID is required by Android.',
        );
      }

      final response = await _reminderChannel.invokeMethod<dynamic>(
        'scheduleExactReminder',
        <String, Object?>{
          'reminderId': platformReminderId,
          'triggerAtMillis': triggerAtMillis,
          'title': reminder.title,
          'message': (reminder.description ?? '').trim().isEmpty
              ? 'Your reminder is due'
              : reminder.description!.trim(),
        },
      );

      if (response is! Map) {
        throw PlatformException(
          code: 'INVALID_REMINDER_SCHEDULE_RESPONSE',
          message: 'Android returned an invalid reminder scheduling response.',
          details: response,
        );
      }

      if (response['success'] != true) {
        final message = response['message']?.toString();
        throw PlatformException(
          code: 'REMINDER_SCHEDULE_FAILED',
          message: message == null || message.isEmpty
              ? 'Android could not schedule this reminder.'
              : message,
          details: response,
        );
      }

      // Keep the same stable ID in Drift so later cancellation targets
      // precisely the PendingIntent that was created above.
      await markNotificationScheduled(
        reminderId: reminder.id,
        notificationId: platformReminderId,
        scheduledTime: DateTime.fromMillisecondsSinceEpoch(triggerAtMillis),
      );
    } on MissingPluginException {
      await markNotificationSchedulingFailed(
        reminderId: reminder.id,
        errorCode: 'REMINDER_CHANNEL_NOT_REGISTERED',
      );
    } catch (error) {
      await markNotificationSchedulingFailed(
        reminderId: reminder.id,
        errorCode: _schedulingErrorCode(error),
      );
    }
  }

  Future<void> _cancelReminderNotification(Reminder reminder) async {
    final notificationId = reminder.notificationId;
    if (notificationId == null || notificationId <= 0) return;

    try {
      await _reminderChannel.invokeMethod<dynamic>(
        'cancelReminder',
        <String, Object?>{'reminderId': notificationId},
      );
    } on MissingPluginException {
      // Keep the persisted scheduling state unchanged if Android is not
      // connected; callers can retry cancellation after native registration.
      rethrow;
    }
  }

  String _schedulingErrorCode(Object error) {
    if (error is PlatformException) {
      return error.code.isEmpty ? 'PLATFORM_SCHEDULING_FAILED' : error.code;
    }
    if (error is UnsupportedError) return 'EXACT_ALARM_PERMISSION_REQUIRED';
    return error.runtimeType.toString().toUpperCase();
  }

  // ==========================================================
  // CREATE REMINDER
  // ==========================================================

  Future<RemindersRepositoryResult<Reminder>> createReminder({
    required String title,
    required DateTime scheduledAt,
    String? description,
    String category = 'General',
    String priority = ReminderPriority.normal,
    String recurrenceType = ReminderRecurrence.once,
    Map<String, dynamic>? recurrenceConfig,
    DateTime? endsAt,
    required String timezoneId,
    bool isEnabled = true,
    bool soundEnabled = true,
    bool vibrationEnabled = true,
    bool readAloudEnabled = false,
    bool isSensitive = false,
    String source = ReminderSource.manual,
    int? linkedNoteId,
    int? linkedTodoId,
    int snoozeDurationMinutes = defaultSnoozeMinutes,
    int maxSnoozeCount = 3,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in before creating a reminder.',
      );
    }

    try {
      final cleanTitle = title.trim();
      final cleanDescription = description?.trim();
      final cleanCategory = category.trim();
      final cleanPriority = priority.trim().toLowerCase();
      final cleanRecurrence = recurrenceType.trim().toLowerCase();
      final cleanTimezone = timezoneId.trim();
      final cleanSource = source.trim().toLowerCase();

      final config = recurrenceConfig ?? <String, dynamic>{};

      final validationError = _validateReminder(
        title: cleanTitle,
        description: cleanDescription,
        category: cleanCategory,
        priority: cleanPriority,
        recurrenceType: cleanRecurrence,
        recurrenceConfig: config,
        scheduledAt: scheduledAt,
        endsAt: endsAt,
        timezoneId: cleanTimezone,
        source: cleanSource,
        snoozeDurationMinutes: snoozeDurationMinutes,
        maxSnoozeCount: maxSnoozeCount,
      );

      if (validationError != null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.invalidInput,
          validationError,
        );
      }

      final linkedItemError = await _validateLinkedItems(
        userId: userId,
        linkedNoteId: linkedNoteId,
        linkedTodoId: linkedTodoId,
      );

      if (linkedItemError != null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.linkedItemNotFound,
          linkedItemError,
        );
      }

      final now = DateTime.now().millisecondsSinceEpoch;

      final recurring = cleanRecurrence != ReminderRecurrence.once;

      final reminderId = await _database
          .into(_database.remindersTable)
          .insert(
        RemindersTableCompanion.insert(
          userId: userId,
          title: cleanTitle,
          scheduledAt: scheduledAt.millisecondsSinceEpoch,
          description: Value(cleanDescription),
          category: Value(
            cleanCategory.isEmpty ? 'General' : cleanCategory,
          ),
          recurrenceType: Value(cleanRecurrence),
          recurrenceConfigJson: Value(jsonEncode(config)),
          recurrenceEndsAt: Value(endsAt?.millisecondsSinceEpoch),
          isRecurring: Value(recurring),
          isEnabled: Value(isEnabled),
          status: Value(
            isEnabled ? ReminderStatus.scheduled : ReminderStatus.cancelled,
          ),
          priority: Value(cleanPriority),
          notificationId: const Value(null),
          isNotificationScheduled: const Value(false),
          notificationScheduledAt: const Value(null),
          triggeredAt: const Value(null),
          snoozeCount: const Value(0),
          snoozeDurationMinutes: Value(snoozeDurationMinutes),
          snoozedUntil: const Value(null),
          maxSnoozeCount: Value(maxSnoozeCount),
          soundEnabled: Value(soundEnabled),
          vibrationEnabled: Value(vibrationEnabled),
          readAloudEnabled: Value(isSensitive ? false : readAloudEnabled),
          isSensitive: Value(isSensitive),
          source: Value(cleanSource),
          linkedNoteId: Value(linkedNoteId),
          linkedTodoId: Value(linkedTodoId),
          schedulingErrorCode: const Value(null),
          schedulingRetryCount: const Value(0),
          completedAt: const Value(null),
          dismissedAt: const Value(null),
          createdAt: now,
          updatedAt: now,
          deletedAt: const Value(null),
          timezoneId: Value(cleanTimezone.isEmpty ? null : cleanTimezone),
        ),
      );

      final created = await getReminderById(reminderId);

      if (created != null && created.isEnabled) {
        await _scheduleSavedReminder(created);
      }

      final savedReminder = await getReminderById(reminderId);

      if (savedReminder == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.error,
          'Reminder was saved but could not be retrieved.',
        );
      }

      final schedulingMessage = savedReminder.isEnabled &&
          !savedReminder.isNotificationScheduled
          ? 'Reminder saved, but notification scheduling needs attention.'
          : 'Reminder created and scheduled successfully.';

      return RemindersRepositoryResult.success(
        savedReminder,
        message: schedulingMessage,
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to create the reminder.',
      );
    }
  }

  // ==========================================================
  // GET REMINDER BY ID
  // ==========================================================

  Future<Reminder?> getReminderById(int reminderId) async {
    final userId = _userId;

    if (userId == null || reminderId <= 0) {
      return null;
    }

    return (_database.select(_database.remindersTable)..where((table) {
      return table.id.equals(reminderId) &
      table.userId.equals(userId) &
      table.deletedAt.isNull();
    }))
        .getSingleOrNull();
  }

  // ==========================================================
  // GET ALL REMINDERS
  // ==========================================================

  Future<List<Reminder>> getReminders({
    bool includeCompleted = false,
    bool includeDismissed = false,
    bool includeCancelled = false,
    bool includeDisabled = true,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return [];
    }

    final query = _database.select(_database.remindersTable)
      ..where((table) {
        var condition =
        table.userId.equals(userId) & table.deletedAt.isNull();

        if (!includeCompleted) {
          condition =
          condition & table.status.isNotIn([ReminderStatus.completed]);
        }

        if (!includeDismissed) {
          condition =
          condition & table.status.isNotIn([ReminderStatus.dismissed]);
        }

        if (!includeCancelled) {
          condition =
          condition & table.status.isNotIn([ReminderStatus.cancelled]);
        }

        if (!includeDisabled) {
          condition = condition & table.isEnabled.equals(true);
        }

        return condition;
      });

    query.orderBy([
          (table) =>
          OrderingTerm(expression: table.scheduledAt, mode: OrderingMode.asc),
    ]);

    return query.get();
  }

  // ==========================================================
  // UPCOMING REMINDERS
  // ==========================================================

  Future<List<Reminder>> getUpcomingReminders({int limit = 50}) async {
    final userId = _userId;

    if (userId == null || limit <= 0) {
      return [];
    }

    final now = DateTime.now().millisecondsSinceEpoch;

    final query = _database.select(_database.remindersTable)
      ..where((table) {
        return table.userId.equals(userId) &
        table.isEnabled.equals(true) &
        table.deletedAt.isNull() &
        table.status.isIn([
          ReminderStatus.scheduled,
          ReminderStatus.snoozed,
        ]) &
        table.scheduledAt.isBiggerOrEqualValue(now);
      });

    query
      ..orderBy([
            (table) =>
            OrderingTerm(expression: table.scheduledAt, mode: OrderingMode.asc),
      ])
      ..limit(limit);

    return query.get();
  }

  // ==========================================================
  // DUE REMINDERS
  // ==========================================================

  /// Returns reminders whose next scheduled time has arrived.
  ///
  /// The scheduler should claim/process these reminders
  /// carefully to avoid duplicate notifications.
  Future<List<Reminder>> getDueReminders({int limit = 100}) async {
    final userId = _userId;

    if (userId == null || limit <= 0) {
      return [];
    }

    final now = DateTime.now().millisecondsSinceEpoch;

    final query = _database.select(_database.remindersTable)
      ..where((table) {
        return table.userId.equals(userId) &
        table.isEnabled.equals(true) &
        table.deletedAt.isNull() &
        table.status.isIn([
          ReminderStatus.scheduled,
          ReminderStatus.snoozed,
        ]) &
        table.scheduledAt.isSmallerOrEqualValue(now);
      });

    query
      ..orderBy([
            (table) =>
            OrderingTerm(expression: table.scheduledAt, mode: OrderingMode.asc),
      ])
      ..limit(limit);

    return query.get();
  }

  // ==========================================================
  // TODAY'S REMINDERS
  // ==========================================================

  Future<List<Reminder>> getTodayReminders() async {
    final userId = _userId;

    if (userId == null) {
      return [];
    }

    final localNow = DateTime.now();
    final start = DateTime(
      localNow.year,
      localNow.month,
      localNow.day,
    ).millisecondsSinceEpoch;
    final end = DateTime.fromMillisecondsSinceEpoch(
      start,
    ).add(const Duration(days: 1)).millisecondsSinceEpoch;

    return (_database.select(_database.remindersTable)
      ..where((table) {
        return table.userId.equals(userId) &
        table.isEnabled.equals(true) &
        table.deletedAt.isNull() &
        table.scheduledAt.isBiggerOrEqualValue(start) &
        table.scheduledAt.isSmallerThanValue(end) &
        table.status.isIn([
          ReminderStatus.scheduled,
          ReminderStatus.snoozed,
        ]);
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.scheduledAt,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  // ==========================================================
  // UPDATE REMINDER
  // ==========================================================

  Future<RemindersRepositoryResult<Reminder>> updateReminder({
    required int reminderId,
    required String title,
    required DateTime scheduledAt,
    String? description,
    String? category,
    String? priority,
    String? recurrenceType,
    Map<String, dynamic>? recurrenceConfig,
    DateTime? endsAt,
    String? timezoneId,
    bool? soundEnabled,
    bool? vibrationEnabled,
    bool? readAloudEnabled,
    bool? isSensitive,
    int? snoozeDurationMinutes,
    int? maxSnoozeCount,
    bool clearEndsAt = false,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getReminderById(reminderId);

      if (existing == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.reminderNotFound,
          'Reminder not found.',
        );
      }

      if (existing.status == ReminderStatus.completed ||
          existing.status == ReminderStatus.dismissed ||
          existing.status == ReminderStatus.cancelled) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.invalidInput,
          'A finished reminder cannot be edited. Create a new reminder instead.',
        );
      }

      final cleanTitle = title.trim();
      final cleanDescription = description ?? existing.description;
      final cleanCategory = (category ?? existing.category).trim();
      final cleanPriority = (priority ?? existing.priority)
          .trim()
          .toLowerCase();
      final cleanRecurrence = (recurrenceType ?? existing.recurrenceType)
          .trim()
          .toLowerCase();
      final cleanTimezone = (timezoneId ?? existing.timezoneId ?? '').trim();

      final config =
          recurrenceConfig ??
              _decodeRecurrenceConfig(existing.recurrenceConfigJson);

      final finalEndsAt = clearEndsAt
          ? null
          : endsAt ??
          (existing.recurrenceEndsAt == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(
            existing.recurrenceEndsAt!,
          ));

      final finalSnoozeDuration =
          snoozeDurationMinutes ?? existing.snoozeDurationMinutes;

      final finalMaxSnooze = maxSnoozeCount ?? existing.maxSnoozeCount ?? 3;

      final validationError = _validateReminder(
        title: cleanTitle,
        description: cleanDescription,
        category: cleanCategory,
        priority: cleanPriority,
        recurrenceType: cleanRecurrence,
        recurrenceConfig: config,
        scheduledAt: scheduledAt,
        endsAt: finalEndsAt,
        timezoneId: cleanTimezone,
        source: existing.source,
        snoozeDurationMinutes: finalSnoozeDuration,
        maxSnoozeCount: finalMaxSnooze,
      );

      if (validationError != null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.invalidInput,
          validationError,
        );
      }

      final newSensitive = isSensitive ?? existing.isSensitive;

      final finalReadAloud = newSensitive
          ? false
          : readAloudEnabled ?? existing.readAloudEnabled;

      // Remove the previous Android PendingIntent before changing its time.
      await _cancelReminderNotification(existing);

      final now = DateTime.now().millisecondsSinceEpoch;

      await (_database.update(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RemindersTableCompanion(
          title: Value(cleanTitle),
          description: Value(cleanDescription),
          scheduledAt: Value(scheduledAt.millisecondsSinceEpoch),
          category: Value(cleanCategory),
          priority: Value(cleanPriority),
          recurrenceType: Value(cleanRecurrence),
          recurrenceConfigJson: Value(jsonEncode(config)),
          recurrenceEndsAt: Value(finalEndsAt?.millisecondsSinceEpoch),
          isRecurring: Value(cleanRecurrence != ReminderRecurrence.once),
          timezoneId: Value(cleanTimezone.isEmpty ? null : cleanTimezone),
          soundEnabled: Value(soundEnabled ?? existing.soundEnabled),
          vibrationEnabled: Value(
            vibrationEnabled ?? existing.vibrationEnabled,
          ),
          readAloudEnabled: Value(finalReadAloud),
          isSensitive: Value(newSensitive),
          snoozeDurationMinutes: Value(finalSnoozeDuration),
          maxSnoozeCount: Value(finalMaxSnooze),
          status: Value(ReminderStatus.scheduled),
          snoozedUntil: const Value(null),
          snoozeCount: const Value(0),
          triggeredAt: const Value(null),
          isNotificationScheduled: const Value(false),
          notificationScheduledAt: const Value(null),
          schedulingErrorCode: const Value(null),
          schedulingRetryCount: const Value(0),
          updatedAt: Value(now),
        ),
      );

      final updated = await getReminderById(reminderId);

      if (updated != null && updated.isEnabled) {
        await _scheduleSavedReminder(updated);
      }

      final savedUpdated = await getReminderById(reminderId);

      if (savedUpdated == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.error,
          'Unable to retrieve the updated reminder.',
        );
      }

      return RemindersRepositoryResult.success(
        savedUpdated,
        message: savedUpdated.isNotificationScheduled
            ? 'Reminder updated and rescheduled successfully.'
            : 'Reminder updated, but notification scheduling needs attention.',
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to update the reminder.',
      );
    }
  }

  // ==========================================================
  // ENABLE / DISABLE
  // ==========================================================

  Future<RemindersRepositoryResult<Reminder>> setReminderEnabled({
    required int reminderId,
    required bool enabled,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getReminderById(reminderId);

      if (existing == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.reminderNotFound,
          'Reminder not found.',
        );
      }

      if (existing.status == ReminderStatus.completed ||
          existing.status == ReminderStatus.dismissed) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.invalidInput,
          'A completed or dismissed reminder cannot be enabled.',
        );
      }

      if (!enabled) {
        await _cancelReminderNotification(existing);
      }

      await (_database.update(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RemindersTableCompanion(
          isEnabled: Value(enabled),
          status: Value(
            enabled ? ReminderStatus.scheduled : ReminderStatus.cancelled,
          ),
          snoozedUntil: const Value(null),
          isNotificationScheduled: const Value(false),
          notificationScheduledAt: const Value(null),
          schedulingErrorCode: const Value(null),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getReminderById(reminderId);

      if (enabled && updated != null) {
        await _scheduleSavedReminder(updated);
      }

      final savedUpdated = await getReminderById(reminderId);

      if (savedUpdated == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.error,
          'Unable to retrieve the updated reminder.',
        );
      }

      return RemindersRepositoryResult.success(
        savedUpdated,
        message: enabled
            ? (savedUpdated.isNotificationScheduled
            ? 'Reminder enabled and scheduled.'
            : 'Reminder enabled, but notification scheduling needs attention.')
            : 'Reminder disabled and its notification cancelled.',
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to change reminder status.',
      );
    }
  }

  // ==========================================================
  // SNOOZE
  // ==========================================================

  Future<RemindersRepositoryResult<Reminder>> snoozeReminder({
    required int reminderId,
    int? minutes,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    final existing = await getReminderById(reminderId);

    if (existing == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.reminderNotFound,
        'Reminder not found.',
      );
    }

    if (existing.status == ReminderStatus.completed ||
        existing.status == ReminderStatus.dismissed ||
        existing.status == ReminderStatus.cancelled) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.invalidInput,
        'This reminder cannot be snoozed.',
      );
    }

    if (existing.snoozeCount >= (existing.maxSnoozeCount ?? 0)) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.snoozeLimitReached,
        'Maximum snooze limit reached.',
      );
    }

    final snoozeMinutes = minutes ?? existing.snoozeDurationMinutes;

    if (snoozeMinutes <= 0 || snoozeMinutes > maximumSnoozeMinutes) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.invalidInput,
        'Invalid snooze duration.',
      );
    }

    try {
      final snoozedUntil = DateTime.now()
          .add(Duration(minutes: snoozeMinutes))
          .millisecondsSinceEpoch;

      await _cancelReminderNotification(existing);

      await (_database.update(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RemindersTableCompanion(
          scheduledAt: Value(snoozedUntil),
          snoozedUntil: Value(snoozedUntil),
          snoozeCount: Value(existing.snoozeCount + 1),
          status: Value(ReminderStatus.snoozed),
          isEnabled: const Value(true),
          isNotificationScheduled: const Value(false),
          notificationScheduledAt: const Value(null),
          schedulingErrorCode: const Value(null),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getReminderById(reminderId);

      if (updated != null) {
        await _scheduleSavedReminder(updated);
      }

      final savedUpdated = await getReminderById(reminderId);

      if (savedUpdated == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.error,
          'Unable to retrieve the snoozed reminder.',
        );
      }

      return RemindersRepositoryResult.success(
        savedUpdated,
        message: savedUpdated.isNotificationScheduled
            ? 'Reminder snoozed and rescheduled for $snoozeMinutes minutes.'
            : 'Reminder snoozed, but notification scheduling needs attention.',
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to snooze the reminder.',
      );
    }
  }

  // ==========================================================
  // MARK AS TRIGGERED
  // ==========================================================

  /// Called by the notification/alarm service when the
  /// reminder notification is actually triggered.
  Future<RemindersRepositoryResult<Reminder>> markTriggered(
      int reminderId,
      ) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getReminderById(reminderId);

      if (existing == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.reminderNotFound,
          'Reminder not found.',
        );
      }

      if (!existing.isEnabled ||
          existing.status == ReminderStatus.completed ||
          existing.status == ReminderStatus.dismissed ||
          existing.status == ReminderStatus.cancelled) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.invalidInput,
          'Reminder is not active.',
        );
      }

      await (_database.update(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RemindersTableCompanion(
          status: Value(ReminderStatus.triggered),
          triggeredAt: Value(DateTime.now().millisecondsSinceEpoch),
          isNotificationScheduled: const Value(false),
          notificationScheduledAt: const Value(null),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getReminderById(reminderId);

      if (updated == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.error,
          'Unable to retrieve the triggered reminder.',
        );
      }

      return RemindersRepositoryResult.success(updated);
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to mark the reminder as triggered.',
      );
    }
  }

  // ==========================================================
  // COMPLETE
  // ==========================================================

  Future<RemindersRepositoryResult<Reminder>> completeReminder(
      int reminderId,
      ) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getReminderById(reminderId);

      if (existing == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.reminderNotFound,
          'Reminder not found.',
        );
      }

      if (existing.status == ReminderStatus.completed) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.alreadyCompleted,
          'Reminder is already completed.',
        );
      }

      if (existing.status == ReminderStatus.dismissed ||
          existing.status == ReminderStatus.cancelled) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.invalidInput,
          'This reminder cannot be completed.',
        );
      }

      await _cancelReminderNotification(existing);

      final now = DateTime.now().millisecondsSinceEpoch;

      await (_database.update(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RemindersTableCompanion(
          status: Value(ReminderStatus.completed),
          isEnabled: const Value(false),
          completedAt: Value(now),
          isNotificationScheduled: const Value(false),
          notificationScheduledAt: const Value(null),
          snoozedUntil: const Value(null),
          updatedAt: Value(now),
        ),
      );

      final updated = await getReminderById(reminderId);

      if (updated == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.error,
          'Unable to retrieve the completed reminder.',
        );
      }

      return RemindersRepositoryResult.success(
        updated,
        message: 'Reminder completed.',
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to complete the reminder.',
      );
    }
  }

  // ==========================================================
  // DISMISS
  // ==========================================================

  Future<RemindersRepositoryResult<Reminder>> dismissReminder(
      int reminderId,
      ) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getReminderById(reminderId);

      if (existing == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.reminderNotFound,
          'Reminder not found.',
        );
      }

      if (existing.status == ReminderStatus.dismissed) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.alreadyDismissed,
          'Reminder is already dismissed.',
        );
      }

      await _cancelReminderNotification(existing);

      final now = DateTime.now().millisecondsSinceEpoch;

      await (_database.update(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RemindersTableCompanion(
          status: Value(ReminderStatus.dismissed),
          isEnabled: const Value(false),
          dismissedAt: Value(now),
          isNotificationScheduled: const Value(false),
          notificationScheduledAt: const Value(null),
          snoozedUntil: const Value(null),
          updatedAt: Value(now),
        ),
      );

      final updated = await getReminderById(reminderId);

      if (updated == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.error,
          'Unable to retrieve the dismissed reminder.',
        );
      }

      return RemindersRepositoryResult.success(
        updated,
        message: 'Reminder dismissed.',
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to dismiss the reminder.',
      );
    }
  }

  // ==========================================================
  // CANCEL
  // ==========================================================

  Future<RemindersRepositoryResult<Reminder>> cancelReminder(
      int reminderId,
      ) async {
    return setReminderEnabled(reminderId: reminderId, enabled: false);
  }

  // ==========================================================
  // DELETE
  // ==========================================================

  /// Soft-delete a reminder.
  ///
  /// The scheduler must also cancel its associated notification.
  Future<RemindersRepositoryResult<bool>> deleteReminder(int reminderId) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getReminderById(reminderId);

      if (existing == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.reminderNotFound,
          'Reminder not found.',
        );
      }

      await _cancelReminderNotification(existing);

      final now = DateTime.now().millisecondsSinceEpoch;

      await (_database.update(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RemindersTableCompanion(
          deletedAt: Value(now),
          status: Value(ReminderStatus.cancelled),
          isEnabled: const Value(false),
          isNotificationScheduled: const Value(false),
          notificationScheduledAt: const Value(null),
          snoozedUntil: const Value(null),
          updatedAt: Value(now),
        ),
      );

      return RemindersRepositoryResult.success(
        true,
        message: 'Reminder deleted.',
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to delete the reminder.',
      );
    }
  }

  // ==========================================================
  // PERMANENT DELETE
  // ==========================================================

  Future<RemindersRepositoryResult<bool>> permanentlyDeleteReminder(
      int reminderId, {
        required bool confirmed,
      }) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    if (!confirmed) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.invalidInput,
        'Please confirm permanent deletion.',
      );
    }

    try {
      final reminder =
      await (_database.select(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId);
      }))
          .getSingleOrNull();

      if (reminder == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.reminderNotFound,
          'Reminder not found.',
        );
      }

      await _cancelReminderNotification(reminder);

      await (_database.delete(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId);
      }))
          .go();

      return RemindersRepositoryResult.success(
        true,
        message: 'Reminder permanently deleted.',
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to permanently delete the reminder.',
      );
    }
  }

  // ==========================================================
  // LINKED NOTE / TODO REMINDERS
  // ==========================================================

  Future<List<Reminder>> getRemindersForNote(int noteId) async {
    final userId = _userId;

    if (userId == null || noteId <= 0) {
      return [];
    }

    return (_database.select(_database.remindersTable)
      ..where((table) {
        return table.userId.equals(userId) &
        table.linkedNoteId.equals(noteId) &
        table.deletedAt.isNull();
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.scheduledAt,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  Future<List<Reminder>> getRemindersForTodo(int todoId) async {
    final userId = _userId;

    if (userId == null || todoId <= 0) {
      return [];
    }

    return (_database.select(_database.remindersTable)
      ..where((table) {
        return table.userId.equals(userId) &
        table.linkedTodoId.equals(todoId) &
        table.deletedAt.isNull();
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.scheduledAt,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  // ==========================================================
  // NOTIFICATION SCHEDULING STATUS
  // ==========================================================

  /// Called after the notification scheduler successfully
  /// creates the Android/local notification.
  Future<RemindersRepositoryResult<Reminder>> markNotificationScheduled({
    required int reminderId,
    required int notificationId,
    DateTime? scheduledTime,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    if (notificationId <= 0) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.invalidInput,
        'Invalid notification ID.',
      );
    }

    try {
      final existing = await getReminderById(reminderId);

      if (existing == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.reminderNotFound,
          'Reminder not found.',
        );
      }

      if (!existing.isEnabled ||
          existing.status == ReminderStatus.completed ||
          existing.status == ReminderStatus.dismissed ||
          existing.status == ReminderStatus.cancelled) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.invalidInput,
          'This reminder is not eligible for scheduling.',
        );
      }

      await (_database.update(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RemindersTableCompanion(
          notificationId: Value(notificationId),
          isNotificationScheduled: const Value(true),
          notificationScheduledAt: Value(
            scheduledTime?.millisecondsSinceEpoch ?? existing.scheduledAt,
          ),
          schedulingErrorCode: const Value(null),
          schedulingRetryCount: const Value(0),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getReminderById(reminderId);

      if (updated == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.error,
          'Unable to retrieve the reminder.',
        );
      }

      return RemindersRepositoryResult.success(
        updated,
        message: 'Notification scheduling recorded.',
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to update notification scheduling status.',
      );
    }
  }

  /// Called when scheduling fails.
  Future<RemindersRepositoryResult<Reminder>> markNotificationSchedulingFailed({
    required int reminderId,
    required String errorCode,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getReminderById(reminderId);

      if (existing == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.reminderNotFound,
          'Reminder not found.',
        );
      }

      await (_database.update(_database.remindersTable)..where((table) {
        return table.id.equals(reminderId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RemindersTableCompanion(
          isNotificationScheduled: const Value(false),
          notificationScheduledAt: const Value(null),
          schedulingErrorCode: Value(errorCode.trim()),
          schedulingRetryCount: Value(existing.schedulingRetryCount + 1),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getReminderById(reminderId);

      if (updated == null) {
        return RemindersRepositoryResult.failure(
          RemindersRepositoryStatus.error,
          'Unable to retrieve the reminder.',
        );
      }

      return RemindersRepositoryResult.success(
        updated,
        message: 'Scheduling failure recorded.',
      );
    } catch (_) {
      return RemindersRepositoryResult.failure(
        RemindersRepositoryStatus.error,
        'Unable to record scheduling failure.',
      );
    }
  }

  /// Reminders that still need to be scheduled.
  Future<List<Reminder>> getRemindersPendingScheduling() async {
    final userId = _userId;

    if (userId == null) {
      return [];
    }

    return (_database.select(_database.remindersTable)
      ..where((table) {
        return table.userId.equals(userId) &
        table.isEnabled.equals(true) &
        table.isNotificationScheduled.equals(false) &
        table.deletedAt.isNull() &
        table.status.isIn([
          ReminderStatus.scheduled,
          ReminderStatus.snoozed,
        ]);
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.scheduledAt,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  // ==========================================================
  // RESET SCHEDULING STATE
  // ==========================================================

  /// Used during boot recovery, timezone changes or a full
  /// notification resynchronisation.
  Future<int> resetNotificationSchedulingState() async {
    final userId = _userId;

    if (userId == null) {
      return 0;
    }

    return (_database.update(_database.remindersTable)..where((table) {
      return table.userId.equals(userId) &
      table.isEnabled.equals(true) &
      table.deletedAt.isNull() &
      table.status.isIn([
        ReminderStatus.scheduled,
        ReminderStatus.snoozed,
      ]);
    }))
        .write(
      RemindersTableCompanion(
        isNotificationScheduled: const Value(false),
        notificationScheduledAt: const Value(null),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  // ==========================================================
  // COUNTS
  // ==========================================================

  Future<int> getReminderCount({bool includeDeleted = false}) async {
    final userId = _userId;

    if (userId == null) {
      return 0;
    }

    final countExpression = _database.remindersTable.id.count();

    final query = _database.selectOnly(_database.remindersTable)
      ..addColumns([countExpression])
      ..where(_database.remindersTable.userId.equals(userId));

    if (!includeDeleted) {
      query.where(_database.remindersTable.deletedAt.isNull());
    }

    final result = await query.getSingle();

    return result.read(countExpression) ?? 0;
  }

  Future<int> getPendingReminderCount() async {
    final userId = _userId;

    if (userId == null) {
      return 0;
    }

    final countExpression = _database.remindersTable.id.count();

    final query = _database.selectOnly(_database.remindersTable)
      ..addColumns([countExpression])
      ..where(
        _database.remindersTable.userId.equals(userId) &
        _database.remindersTable.isEnabled.equals(true) &
        _database.remindersTable.deletedAt.isNull() &
        _database.remindersTable.status.isIn([
          ReminderStatus.scheduled,
          ReminderStatus.snoozed,
        ]),
      );

    final result = await query.getSingle();

    return result.read(countExpression) ?? 0;
  }

  Future<int> getCompletedReminderCount() async {
    final userId = _userId;

    if (userId == null) {
      return 0;
    }

    final countExpression = _database.remindersTable.id.count();

    final query = _database.selectOnly(_database.remindersTable)
      ..addColumns([countExpression])
      ..where(
        _database.remindersTable.userId.equals(userId) &
        _database.remindersTable.status.equals(ReminderStatus.completed) &
        _database.remindersTable.deletedAt.isNull(),
      );

    final result = await query.getSingle();

    return result.read(countExpression) ?? 0;
  }

  // ==========================================================
  // VALIDATE LINKED ITEMS
  // ==========================================================

  /// Verifies linked notes. Task linking is rejected until a
  /// todo-items table is registered in AppDatabase.
  Future<String?> _validateLinkedItems({
    required int userId,
    int? linkedNoteId,
    int? linkedTodoId,
  }) async {
    if (linkedNoteId != null) {
      // NotesTable stores note IDs and user IDs as strings. The complete
      // NoteModel is stored in the JSON payload, so deletedAt must be checked
      // from that payload rather than through a Drift column.
      final noteRecord =
      await (_database.select(_database.notesTable)..where((table) {
        return table.noteId.equals(linkedNoteId.toString()) &
        table.userId.equals(userId.toString());
      })).getSingleOrNull();

      if (noteRecord == null) {
        return 'The linked note was not found.';
      }

      try {
        final payload = jsonDecode(noteRecord.payload);
        if (payload is! Map<String, dynamic>) {
          return 'The linked note was not found.';
        }

        final isDeleted = payload['deletedAt'] != null ||
            payload['status'] == 'deleted';

        if (isDeleted) {
          return 'The linked note was not found.';
        }
      } on FormatException {
        // Invalid stored JSON is not considered a valid link target.
        return 'The linked note could not be verified.';
      }
    }

    // The current AppDatabase does not register a todo-items table,
    // so ownership and existence cannot be verified safely.
    if (linkedTodoId != null) {
      return 'Task linking is unavailable because this database '
          'does not yet include a todo-items table.';
    }

    return null;
  }

  // ==========================================================
  // VALIDATION
  // ==========================================================

  String? _validateReminder({
    required String title,
    required String? description,
    required String category,
    required String priority,
    required String recurrenceType,
    required Map<String, dynamic> recurrenceConfig,
    required DateTime scheduledAt,
    required DateTime? endsAt,
    required String timezoneId,
    required String source,
    required int snoozeDurationMinutes,
    required int maxSnoozeCount,
  }) {
    if (title.isEmpty) {
      return 'Please enter a reminder title.';
    }

    if (title.length > maximumTitleLength) {
      return 'Reminder title is too long.';
    }

    if ((description?.length ?? 0) > maximumDescriptionLength) {
      return 'Reminder description is too long.';
    }

    if (category.isEmpty) {
      return 'Please select a reminder category.';
    }

    if (!_validPriorities.contains(priority)) {
      return 'Invalid reminder priority.';
    }

    if (!_validRecurrenceTypes.contains(recurrenceType)) {
      return 'Invalid recurrence type.';
    }

    if (!_validSources.contains(source)) {
      return 'Invalid reminder source.';
    }

    if (endsAt != null && endsAt.isBefore(scheduledAt)) {
      return 'Recurrence end date cannot be before the start date.';
    }

    if (recurrenceType == ReminderRecurrence.once &&
        recurrenceConfig.isNotEmpty) {
      return 'A one-time reminder cannot have recurrence settings.';
    }

    if (recurrenceType == ReminderRecurrence.custom &&
        recurrenceConfig.isEmpty) {
      return 'Custom recurrence requires configuration.';
    }

    if (jsonEncode(recurrenceConfig).length > maximumRecurrenceConfigLength) {
      return 'Recurrence configuration is too large.';
    }

    if (snoozeDurationMinutes <= 0 ||
        snoozeDurationMinutes > maximumSnoozeMinutes) {
      return 'Invalid snooze duration.';
    }

    if (maxSnoozeCount < 0 || maxSnoozeCount > 100) {
      return 'Invalid maximum snooze count.';
    }

    return null;
  }

  // ==========================================================
  // RECURRENCE JSON
  // ==========================================================

  Map<String, dynamic> _decodeRecurrenceConfig(String json) {
    try {
      final decoded = jsonDecode(json);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  // ==========================================================
  // USER DATA CLEANUP
  // ==========================================================

  /// Permanently deletes all reminders belonging to the
  /// current local user.
  ///
  /// Use this as part of the authenticated account deletion
  /// workflow, after cancelling app-managed notifications.
  Future<int> deleteAllUserReminders({required bool confirmed}) async {
    final userId = _userId;

    if (userId == null || !confirmed) {
      return 0;
    }

    final reminders = await (_database.select(_database.remindersTable)
      ..where((table) => table.userId.equals(userId))).get();

    for (final reminder in reminders) {
      await _cancelReminderNotification(reminder);
    }

    return (_database.delete(_database.remindersTable)..where((table) {
      return table.userId.equals(userId);
    }))
        .go();
  }
}
