import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../data/database/app_database.dart';
import '../../organizer/models/reminder_model.dart';
import '../../organizer/providers/reminders_provider.dart';

/// Platform scheduling contract.
///
/// Native adapter contract. The Android implementation below uses the
/// dedicated reminders MethodChannel, never the alarms channel.
abstract class ReminderNotificationScheduler {
  Future<int?> schedule(ReminderModel reminder);
  Future<void> cancel(int platformNotificationId);
}

/// Android implementation matching ReminderChannel.kt exactly.
/// The reminder ID is converted to a stable positive 31-bit integer because
/// the native AlarmManager bridge accepts a Long rather than a String.
class MethodChannelReminderNotificationScheduler
    implements ReminderNotificationScheduler {
  const MethodChannelReminderNotificationScheduler({
    this.channel = const MethodChannel(
      'com.example.personalassistant.kutty/reminders',
    ),
  });

  final MethodChannel channel;

  int _nativeIdFor(ReminderModel reminder) {
    final rawId = reminder.id.trim();
    final parsed = int.tryParse(rawId);
    if (parsed != null && parsed > 0) return parsed;

    // Stable FNV-1a hash (not String.hashCode, which is not a persistence ID).
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode('${reminder.userId.trim()}::$rawId')) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  @override
  Future<int?> schedule(ReminderModel reminder) async {
    final triggerAt = reminder.nextOccurrenceAt ?? reminder.scheduledAt;
    final triggerAtMillis = triggerAt.millisecondsSinceEpoch;
    if (triggerAtMillis <= DateTime.now().millisecondsSinceEpoch) {
      throw ArgumentError('Reminder time must be in the future.');
    }

    final nativeId = _nativeIdFor(reminder);
    final arguments = <String, Object>{
      'reminderId': nativeId,
      'triggerAtMillis': triggerAtMillis,
      'title': reminder.title.trim(),
      'message': reminder.description.trim().isEmpty
          ? 'Your reminder is due'
          : reminder.description.trim(),
    };

    final canUseExact =
        await channel.invokeMethod<bool>('canScheduleExactAlarms') ?? false;
    final method = canUseExact
        ? 'scheduleExactReminder'
        : 'scheduleInexactReminder';

    var result = await channel.invokeMapMethod<Object?, Object?>(
      method,
      arguments,
    );

    // If exact-alarm access was revoked between the capability check and
    // scheduling, safely retry as an inexact reminder instead of losing it.
    if (method == 'scheduleExactReminder' &&
        (result == null || result['success'] != true) &&
        result?['requiresExactAlarmPermission'] == true) {
      result = await channel.invokeMapMethod<Object?, Object?>(
        'scheduleInexactReminder',
        arguments,
      );
    }

    if (result == null || result['success'] != true) {
      final message = result?['message']?.toString() ??
          'Android could not schedule this reminder.';
      throw StateError(message);
    }

    final returnedId = result['reminderId'];
    final platformId = returnedId is num
        ? returnedId.toInt()
        : int.tryParse(returnedId?.toString() ?? '');
    if (platformId == null || platformId <= 0) {
      throw StateError('Android returned an invalid reminder ID.');
    }
    return platformId;
  }

  @override
  Future<void> cancel(int platformNotificationId) async {
    if (platformNotificationId <= 0) {
      throw ArgumentError.value(
        platformNotificationId,
        'platformNotificationId',
        'Must be a positive reminder ID.',
      );
    }

    final result = await channel.invokeMethod<dynamic>(
      'cancelReminder',
      <String, Object>{'reminderId': platformNotificationId},
    );

    // The native method may return bool or a result map. A false result means
    // the cancellation was not confirmed; null is accepted for Unit methods.
    if (result == false ||
        (result is Map && result['success'] == false)) {
      throw StateError('Android could not cancel the reminder.');
    }
  }
}

/// Local-first SQLite implementation of [ReminderDataSource].
///
/// Complete reminder data is stored in the local Drift database. All database
/// operations are scoped to a local user ID. Android notification scheduling
/// is delegated to an optional platform adapter; without that adapter this
/// service saves reminders but clearly reports that scheduling is unavailable.
///
/// `kutty_reminder_records` is a compatibility table created with Drift custom
/// SQL because the current AppDatabase does not expose a generated Reminder
/// table. It is still stored in the same local SQLite database.
class RemindersService implements ReminderDataSource {
  RemindersService({
    required this._database,
    ReminderNotificationScheduler? notificationScheduler,
  }) : _notificationScheduler = notificationScheduler ??
      const MethodChannelReminderNotificationScheduler();

  final AppDatabase _database;
  final ReminderNotificationScheduler _notificationScheduler;

  static const String _tableName = 'kutty_reminder_records';

  bool _isInitialized = false;
  Future<void>? _initializationFuture;

  // ---------------------------------------------------------------------------
  // INITIALIZATION
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    if (_isInitialized) return;

    final pending = _initializationFuture;
    if (pending != null) {
      await pending;
      return;
    }

    final future = _createTable();
    _initializationFuture = future;

    try {
      await future;
      _isInitialized = true;
    } finally {
      // Only clear the future created by this invocation. This lets a later
      // call retry initialization after a failure without racing another call.
      if (identical(_initializationFuture, future)) {
        _initializationFuture = null;
      }
    }
  }

  Future<void> _createTable() async {
    await _database.customStatement('''
      CREATE TABLE IF NOT EXISTS $_tableName (
        user_id TEXT NOT NULL,
        reminder_id TEXT NOT NULL,
        payload TEXT NOT NULL,
        scheduled_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        PRIMARY KEY (user_id, reminder_id)
      )
    ''');

    await _database.customStatement('''
      CREATE INDEX IF NOT EXISTS idx_kutty_reminders_user_schedule
      ON $_tableName (user_id, scheduled_at)
    ''');

    await _database.customStatement('''
      CREATE INDEX IF NOT EXISTS idx_kutty_reminders_user_updated
      ON $_tableName (user_id, updated_at)
    ''');
  }

  Future<void> _ensureInitialized() async {
    if (!_isInitialized) await initialize();
  }

  // ---------------------------------------------------------------------------
  // VALIDATION AND SERIALIZATION
  // ---------------------------------------------------------------------------

  String _normalizeUserId(String userId) {
    final value = userId.trim();
    if (value.isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'User ID cannot be empty.');
    }
    return value;
  }

  String _normalizeReminderId(String reminderId) {
    final value = reminderId.trim();
    if (value.isEmpty) {
      throw ArgumentError.value(
        reminderId,
        'reminderId',
        'Reminder ID cannot be empty.',
      );
    }
    return value;
  }

  void _validateReminder(ReminderModel reminder) {
    if (!reminder.isValid) {
      throw ArgumentError('Invalid reminder details.');
    }
    _normalizeReminderId(reminder.id);
    _normalizeUserId(reminder.userId);
  }

  String _encode(ReminderModel reminder) => jsonEncode(reminder.toJson());

  ReminderModel _decode(String payload) {
    final decoded = jsonDecode(payload);
    if (decoded is! Map) {
      throw const FormatException('Invalid reminder record format.');
    }

    final reminder = ReminderModel.fromJson(
      Map<String, dynamic>.from(decoded),
    );

    if (!reminder.isValid) {
      throw const FormatException('Stored reminder data is invalid.');
    }
    return reminder;
  }

  String _utc(DateTime value) => value.toUtc().toIso8601String();

  Future<ReminderModel?> _readReminder({
    required String userId,
    required String reminderId,
  }) async {
    await _ensureInitialized();

    final row = await _database.customSelect(
      '''
      SELECT payload
      FROM $_tableName
      WHERE user_id = ? AND reminder_id = ?
      LIMIT 1
      ''',
      variables: [
        Variable<String>(userId),
        Variable<String>(reminderId),
      ],
    ).getSingleOrNull();

    if (row == null) return null;
    final payload = row.data['payload'];
    if (payload is! String) return null;

    final reminder = _decode(payload);
    if (reminder.userId != userId || reminder.id != reminderId) return null;
    return reminder;
  }

  // ---------------------------------------------------------------------------
  // READ
  // ---------------------------------------------------------------------------

  @override
  Future<List<ReminderModel>> getReminders({
    required String userId,
  }) async {
    final ownerId = _normalizeUserId(userId);
    await _ensureInitialized();

    final rows = await _database.customSelect(
      '''
      SELECT payload
      FROM $_tableName
      WHERE user_id = ?
      ORDER BY scheduled_at ASC, created_at DESC
      ''',
      variables: [Variable<String>(ownerId)],
    ).get();

    final result = <ReminderModel>[];
    for (final row in rows) {
      try {
        final payload = row.data['payload'];
        if (payload is! String) continue;

        final reminder = _decode(payload);
        if (reminder.userId != ownerId) {
          debugPrint(
            'RemindersService: ignored a record with mismatched ownership.',
          );
          continue;
        }

        // Keep deleted records in SQLite for recovery, but do not show them
        // in the normal reminders list.
        if (!reminder.isDeleted) result.add(reminder);
      } catch (error, stackTrace) {
        // One corrupt row must not block all other reminders.
        debugPrint('RemindersService: skipped invalid row: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    return List<ReminderModel>.unmodifiable(result);
  }

  Future<ReminderModel?> getReminderById({
    required String userId,
    required String reminderId,
  }) {
    return _readReminder(
      userId: _normalizeUserId(userId),
      reminderId: _normalizeReminderId(reminderId),
    );
  }

  // ---------------------------------------------------------------------------
  // INSERT
  // ---------------------------------------------------------------------------

  @override
  Future<void> insertReminder(ReminderModel reminder) async {
    _validateReminder(reminder);
    await _ensureInitialized();

    final ownerId = _normalizeUserId(reminder.userId);
    final id = _normalizeReminderId(reminder.id);

    await _database.transaction(() async {
      final existing = await _database.customSelect(
        '''
        SELECT reminder_id
        FROM $_tableName
        WHERE user_id = ? AND reminder_id = ?
        LIMIT 1
        ''',
        variables: [
          Variable<String>(ownerId),
          Variable<String>(id),
        ],
      ).getSingleOrNull();

      if (existing != null) {
        throw StateError('A reminder with this ID already exists.');
      }

      await _database.customStatement(
        '''
        INSERT INTO $_tableName (
          user_id, reminder_id, payload, scheduled_at, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?)
        ''',
        [
          ownerId,
          id,
          _encode(reminder),
          _utc(reminder.scheduledAt),
          _utc(reminder.createdAt),
          _utc(reminder.updatedAt),
        ],
      );
    });
  }

  // ---------------------------------------------------------------------------
  // UPDATE
  // ---------------------------------------------------------------------------

  @override
  Future<void> updateReminder(ReminderModel reminder) async {
    _validateReminder(reminder);
    await _ensureInitialized();

    final ownerId = _normalizeUserId(reminder.userId);
    final id = _normalizeReminderId(reminder.id);

    final affectedRows = await _database.customUpdate(
      '''
      UPDATE $_tableName
      SET payload = ?, scheduled_at = ?, updated_at = ?
      WHERE user_id = ? AND reminder_id = ?
      ''',
      variables: [
        Variable<String>(_encode(reminder)),
        Variable<String>(_utc(reminder.scheduledAt)),
        Variable<String>(_utc(reminder.updatedAt)),
        Variable<String>(ownerId),
        Variable<String>(id),
      ],
      updates: const {},
    );

    if (affectedRows == 0) {
      throw StateError('Reminder was not found for this user.');
    }
  }

  // ---------------------------------------------------------------------------
  // DELETE
  // ---------------------------------------------------------------------------

  @override
  Future<void> deleteReminder({
    required String userId,
    required String reminderId,
  }) async {
    final ownerId = _normalizeUserId(userId);
    final id = _normalizeReminderId(reminderId);
    await _ensureInitialized();

    // Cancel the native alarm before deleting its only persisted ID.
    await cancelScheduledReminder(userId: ownerId, reminderId: id);

    final affectedRows = await _database.customUpdate(
      '''
      DELETE FROM $_tableName
      WHERE user_id = ? AND reminder_id = ?
      ''',
      variables: [
        Variable<String>(ownerId),
        Variable<String>(id),
      ],
      updates: const {},
    );

    if (affectedRows == 0) {
      throw StateError('Reminder was not found for this user.');
    }
  }

  // ---------------------------------------------------------------------------
  // NOTIFICATION SCHEDULING
  // ---------------------------------------------------------------------------

  @override
  Future<void> scheduleReminder(ReminderModel reminder) async {
    _validateReminder(reminder);
    await _ensureInitialized();

    if (!reminder.notificationEnabled || !reminder.isActive) {
      await cancelScheduledReminder(
        userId: reminder.userId,
        reminderId: reminder.id,
      );
      return;
    }

    final scheduler = _notificationScheduler;

    // Read the persisted record because the provider's in-memory model can
    // predate a platform ID returned by an earlier scheduling operation.
    final persisted = await _readReminder(
      userId: reminder.userId.trim(),
      reminderId: reminder.id.trim(),
    );
    if (persisted == null) {
      throw StateError(
        'Reminder must be saved locally before it can be scheduled.',
      );
    }

    final oldId = persisted.platformNotificationId;

    // Schedule the replacement first. This avoids losing the existing
    // notification if the new schedule operation fails.
    // Schedule the latest requested reminder details, using nextOccurrenceAt
    // for snoozed/repeating reminders when the model has calculated it.
    final newPlatformId = await scheduler.schedule(reminder);
    if (newPlatformId == null) {
      throw StateError(
        'The native scheduler did not return a notification ID.',
      );
    }

    final scheduled = reminder.copyWith(
      platformNotificationId: newPlatformId,
      updatedAt: DateTime.now(),
    );

    try {
      // Persist the new native ID so it remains cancellable after app restart.
      await updateReminder(scheduled);
    } catch (_) {
      // Do not leave an untracked native notification if local persistence
      // fails after scheduling succeeded.
      try {
        await scheduler.cancel(newPlatformId);
      } catch (cancelError) {
        debugPrint(
          'RemindersService: could not roll back an untracked notification: '
              '$cancelError',
        );
      }
      rethrow;
    }

    // Cancel the previous notification only after the replacement is safely
    // persisted. If cancellation fails, the new reminder remains valid and
    // the error is surfaced to the provider as a scheduling warning.
    if (oldId != null && oldId != newPlatformId) {
      await scheduler.cancel(oldId);
    }
  }

  @override
  Future<void> cancelScheduledReminder({
    required String userId,
    required String reminderId,
  }) async {
    final ownerId = _normalizeUserId(userId);
    final id = _normalizeReminderId(reminderId);

    final reminder = await _readReminder(
      userId: ownerId,
      reminderId: id,
    );
    if (reminder == null) return;

    final platformId = reminder.platformNotificationId;
    if (platformId == null) return;

    final scheduler = _notificationScheduler;
    await scheduler.cancel(platformId);

    // Clear the ID only after native cancellation succeeds.
    await updateReminder(
      reminder.copyWith(
        clearPlatformNotificationId: true,
        updatedAt: DateTime.now(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // USER DATA CLEANUP AND DIAGNOSTICS
  // ---------------------------------------------------------------------------

  /// Permanently removes reminder data for one local user.
  ///
  /// Call only during explicit local-account deletion. Logging out or
  /// switching users must not delete reminders.
  Future<void> deleteAllUserReminders({
    required String userId,
  }) async {
    final ownerId = _normalizeUserId(userId);
    await _ensureInitialized();

    // Include soft-deleted records too: they may still own a scheduled
    // notification ID even though they are hidden from the normal list.
    final rows = await _database.customSelect(
      'SELECT payload FROM $_tableName WHERE user_id = ?',
      variables: [Variable<String>(ownerId)],
    ).get();

    for (final row in rows) {
      final payload = row.data['payload'];
      if (payload is! String) continue;

      try {
        final reminder = _decode(payload);
        if (reminder.userId != ownerId ||
            reminder.platformNotificationId == null) {
          continue;
        }

        await _notificationScheduler.cancel(
          reminder.platformNotificationId!,
        );
      } catch (error) {
        // Do not delete local records if a notification could remain active.
        rethrow;
      }
    }

    await _database.customStatement(
      'DELETE FROM $_tableName WHERE user_id = ?',
      [ownerId],
    );
  }

  Future<int> getReminderCount({required String userId}) async {
    final ownerId = _normalizeUserId(userId);
    await _ensureInitialized();

    final row = await _database.customSelect(
      'SELECT COUNT(*) AS total FROM $_tableName WHERE user_id = ?',
      variables: [Variable<String>(ownerId)],
    ).getSingle();

    return (row.data['total'] as int?) ?? 0;
  }

  Future<bool> reminderExists({
    required String userId,
    required String reminderId,
  }) async {
    final ownerId = _normalizeUserId(userId);
    final id = _normalizeReminderId(reminderId);
    await _ensureInitialized();

    final row = await _database.customSelect(
      '''
      SELECT reminder_id
      FROM $_tableName
      WHERE user_id = ? AND reminder_id = ?
      LIMIT 1
      ''',
      variables: [
        Variable<String>(ownerId),
        Variable<String>(id),
      ],
    ).getSingleOrNull();

    return row != null;
  }

  Future<ReminderModel?> getNextReminder({required String userId}) async {
    final ownerId = _normalizeUserId(userId);
    final reminders = await getReminders(userId: ownerId);
    final now = DateTime.now();

    DateTime effectiveTime(ReminderModel reminder) =>
        reminder.nextOccurrenceAt ?? reminder.scheduledAt;

    final upcoming = reminders.where((reminder) {
      return reminder.isActive &&
          !reminder.isDeleted &&
          reminder.notificationEnabled &&
          effectiveTime(reminder).isAfter(now);
    }).toList()
      ..sort(
            (a, b) => effectiveTime(a).compareTo(effectiveTime(b)),
      );

    return upcoming.isEmpty ? null : upcoming.first;
  }
}
