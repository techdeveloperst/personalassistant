
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../data/database/app_database.dart';
import '../../../services/native_bridge_service.dart';
import '../models/reminder_model.dart';
import '../providers/reminders_provider.dart';

/// Local SQLite implementation of ReminderDataSource.
///
/// Responsibilities:
/// - Store complete ReminderModel records locally.
/// - Isolate reminders by local user ID.
/// - Preserve repeat configuration and selected weekdays.
/// - Preserve notification, sound and vibration settings.
/// - Preserve snooze configuration and occurrence timestamps.
/// - Preserve linked notes/tasks, tags and metadata.
/// - Implement the existing RemindersProvider data-source contract.
///
/// Important:
/// This service handles reminder persistence.
/// Actual Android notification scheduling must be connected
/// separately through the native notification/alarm bridge.
///
/// No network requests or external AI APIs are used.
class RemindersService implements ReminderDataSource {
  RemindersService({
    required AppDatabase database,
    NativeBridgeService? nativeBridge,
  })  : _database = database,
        _nativeBridge = nativeBridge ?? NativeBridgeService();

  final AppDatabase _database;
  final NativeBridgeService _nativeBridge;
  final Random _secureRandom = Random.secure();

  static const String _tableName = 'kutty_reminder_records';

  bool _isInitialized = false;
  Future<void>? _initializationFuture;

  // ------------------------------------------------------------
  // INITIALIZATION
  // ------------------------------------------------------------

  Future<void> initialize() async {
    if (_isInitialized) return;

    final existingFuture = _initializationFuture;

    if (existingFuture != null) {
      await existingFuture;
      return;
    }

    final future = _createTable();
    _initializationFuture = future;

    try {
      await future;
      _isInitialized = true;
    } catch (_) {
      _initializationFuture = null;
      rethrow;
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
    if (!_isInitialized) {
      await initialize();
    }
  }

  // ------------------------------------------------------------
  // VALIDATION
  // ------------------------------------------------------------

  String _validateUserId(String userId) {
    final normalized = userId.trim();

    if (normalized.isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }

    return normalized;
  }

  void _validateReminder(ReminderModel reminder) {
    if (!reminder.isValid) {
      throw ArgumentError('Invalid reminder details.');
    }

    if (reminder.id.trim().isEmpty) {
      throw ArgumentError('Reminder ID cannot be empty.');
    }

    if (reminder.userId.trim().isEmpty) {
      throw ArgumentError('Reminder user ID cannot be empty.');
    }
  }

  // ------------------------------------------------------------
  // SERIALIZATION
  // ------------------------------------------------------------

  String _encodeReminder(ReminderModel reminder) {
    return jsonEncode(reminder.toJson());
  }

  ReminderModel _decodeReminder(String payload) {
    final decoded = jsonDecode(payload);

    if (decoded is! Map) {
      throw const FormatException(
        'Invalid reminder record format.',
      );
    }

    final reminder = ReminderModel.fromJson(
      Map<String, dynamic>.from(decoded),
    );

    if (!reminder.isValid) {
      throw const FormatException(
        'Stored reminder data failed validation.',
      );
    }

    return reminder;
  }

  // ------------------------------------------------------------
  // GET REMINDERS
  // ------------------------------------------------------------

  @override
  Future<List<ReminderModel>> getReminders({
    required String userId,
  }) async {
    final normalizedUserId = _validateUserId(userId);

    await _ensureInitialized();

    final rows = await _database.customSelect(
      '''
      SELECT payload
      FROM $_tableName
      WHERE user_id = ?
      ORDER BY scheduled_at ASC
      ''',
      variables: [
        Variable<String>(normalizedUserId),
      ],
    ).get();

    final reminders = <ReminderModel>[];

    for (final row in rows) {
      try {
        final payload = row.data['payload'];

        if (payload is! String) continue;

        final reminder = _decodeReminder(payload);

        // Validate ownership again after deserialization.
        if (reminder.userId != normalizedUserId) {
          debugPrint(
            'RemindersService: ignored a reminder '
                'with a mismatched user ID.',
          );
          continue;
        }

        reminders.add(reminder);
      } catch (error) {
        // One malformed record must not prevent the remaining
        // reminders from loading.
        debugPrint(
          'RemindersService: skipped invalid reminder: $error',
        );
      }
    }

    return List<ReminderModel>.unmodifiable(reminders);
  }

  // ------------------------------------------------------------
  // INSERT REMINDER
  // ------------------------------------------------------------

  @override
  Future<void> insertReminder(ReminderModel reminder) async {
    _validateReminder(reminder);

    await _ensureInitialized();

    final userId = reminder.userId.trim();
    final reminderId = reminder.id.trim();

    await _database.transaction(() async {
      final existing = await _database.customSelect(
        '''
        SELECT reminder_id
        FROM $_tableName
        WHERE user_id = ?
          AND reminder_id = ?
        LIMIT 1
        ''',
        variables: [
          Variable<String>(userId),
          Variable<String>(reminderId),
        ],
      ).getSingleOrNull();

      if (existing != null) {
        throw StateError(
          'A reminder with this ID already exists for this user.',
        );
      }

      await _database.customStatement(
        '''
        INSERT INTO $_tableName (
          user_id,
          reminder_id,
          payload,
          scheduled_at,
          created_at,
          updated_at
        )
        VALUES (?, ?, ?, ?, ?, ?)
        ''',
        [
          userId,
          reminderId,
          _encodeReminder(reminder),
          reminder.scheduledAt.toUtc().toIso8601String(),
          reminder.createdAt.toUtc().toIso8601String(),
          reminder.updatedAt.toUtc().toIso8601String(),
        ],
      );
    });
  }

  // ------------------------------------------------------------
  // UPDATE REMINDER
  // ------------------------------------------------------------

  @override
  Future<void> updateReminder(ReminderModel reminder) async {
    _validateReminder(reminder);

    await _ensureInitialized();

    final userId = reminder.userId.trim();
    final reminderId = reminder.id.trim();

    // Preserve the stable Android ID when a UI-created copyWith() update
    // does not explicitly carry platformNotificationId forward.
    var reminderToSave = reminder;
    if (reminder.platformNotificationId == null) {
      final existingRow = await _database.customSelect(
        '''
        SELECT payload
        FROM $_tableName
        WHERE user_id = ?
          AND reminder_id = ?
        LIMIT 1
        ''',
        variables: [
          Variable<String>(userId),
          Variable<String>(reminderId),
        ],
      ).getSingleOrNull();

      final existingPayload = existingRow?.data['payload'];
      if (existingPayload is String) {
        try {
          final existingReminder = _decodeReminder(existingPayload);
          if (existingReminder.platformNotificationId != null) {
            reminderToSave = reminder.copyWith(
              platformNotificationId:
              existingReminder.platformNotificationId,
            );
          }
        } catch (error) {
          debugPrint(
            'RemindersService: could not preserve platform ID: $error',
          );
        }
      }
    }

    final affectedRows = await _database.customUpdate(
      '''
      UPDATE $_tableName
      SET
        payload = ?,
        scheduled_at = ?,
        updated_at = ?
      WHERE user_id = ?
        AND reminder_id = ?
      ''',
      variables: [
        Variable<String>(_encodeReminder(reminderToSave)),
        Variable<String>(
          reminderToSave.scheduledAt.toUtc().toIso8601String(),
        ),
        Variable<String>(
          reminderToSave.updatedAt.toUtc().toIso8601String(),
        ),
        Variable<String>(userId),
        Variable<String>(reminderId),
      ],
      updates: const {},
    );

    if (affectedRows == 0) {
      throw StateError(
        'Reminder not found for the current user.',
      );
    }
  }

  // ------------------------------------------------------------
  // DELETE REMINDER
  // ------------------------------------------------------------

  @override
  Future<void> deleteReminder({
    required String userId,
    required String reminderId,
  }) async {
    final normalizedUserId = _validateUserId(userId);
    final normalizedReminderId = reminderId.trim();

    if (normalizedReminderId.isEmpty) {
      throw ArgumentError('Reminder ID cannot be empty.');
    }

    await _ensureInitialized();

    final affectedRows = await _database.customUpdate(
      '''
      DELETE FROM $_tableName
      WHERE user_id = ?
        AND reminder_id = ?
      ''',
      variables: [
        Variable<String>(normalizedUserId),
        Variable<String>(normalizedReminderId),
      ],
      updates: const {},
    );

    if (affectedRows == 0) {
      throw StateError(
        'Reminder not found for the current user.',
      );
    }
  }

  // ------------------------------------------------------------
  // SCHEDULE REMINDER
  // ------------------------------------------------------------

  @override
  Future<void> scheduleReminder(ReminderModel reminder) async {
    _validateReminder(reminder);

    if (!reminder.notificationEnabled || !reminder.isActive) {
      return;
    }

    await _ensureInitialized();

    if (!_nativeBridge.isAndroid) {
      throw UnsupportedError(
        'Scheduled reminders are currently supported on Android only.',
      );
    }

    // Always read the persisted copy. It may already contain the stable
    // platformNotificationId from an earlier scheduling operation.
    final storedRow = await _database.customSelect(
      '''
      SELECT payload
      FROM $_tableName
      WHERE user_id = ?
        AND reminder_id = ?
      LIMIT 1
      ''',
      variables: [
        Variable<String>(reminder.userId.trim()),
        Variable<String>(reminder.id.trim()),
      ],
    ).getSingleOrNull();

    if (storedRow == null) {
      throw StateError(
        'Reminder must be saved before it can be scheduled.',
      );
    }

    final storedPayload = storedRow.data['payload'];
    if (storedPayload is! String) {
      throw const FormatException(
        'Stored reminder payload is missing.',
      );
    }

    var storedReminder = _decodeReminder(storedPayload);

    if (storedReminder.userId.trim() != reminder.userId.trim() ||
        storedReminder.id.trim() != reminder.id.trim()) {
      throw StateError('Stored reminder ownership does not match.');
    }

    // Do not schedule a deleted, disabled, or inactive stored record.
    if (!storedReminder.notificationEnabled || !storedReminder.isActive) {
      return;
    }

    final now = DateTime.now();
    final nextOccurrence = storedReminder.nextOccurrenceAt != null &&
        storedReminder.nextOccurrenceAt!.isAfter(now)
        ? storedReminder.nextOccurrenceAt
        : storedReminder.calculateNextOccurrence(from: now);

    // A one-time reminder whose scheduled time has passed has no next
    // occurrence. Do not register a notification in the past.
    if (nextOccurrence == null || !nextOccurrence.isAfter(now)) {
      return;
    }

    final notificationId = await _ensurePlatformNotificationId(
      storedReminder,
    );
    storedReminder = storedReminder.copyWith(
      platformNotificationId: notificationId,
    );

    final result = await _nativeBridge.scheduleReminder(
      reminderId: notificationId,
      triggerAtMillis: nextOccurrence.toUtc().millisecondsSinceEpoch,
      title: storedReminder.title,
      message: storedReminder.description.trim().isEmpty
          ? 'Your reminder is due'
          : storedReminder.description.trim(),
      exact: false,
    );

    if (!result.isSuccess) {
      throw StateError(
        result.message ?? 'Android could not schedule this reminder.',
      );
    }

    final nativeData = result.data;
    if (nativeData is Map) {
      final success = nativeData['success'];
      if (success != true) {
        final message = nativeData['message'];
        throw StateError(
          message is String && message.trim().isNotEmpty
              ? message
              : 'Android did not confirm that the reminder was scheduled.',
        );
      }
    } else {
      throw StateError(
        'Android returned an invalid reminder scheduling response.',
      );
    }
  }

  /// Assigns and persists a collision-checked Android notification ID.
  ///
  /// The ID is stored inside ReminderModel JSON, so it survives app restarts
  /// without changing the existing SQLite table or String reminder IDs.
  Future<int> _ensurePlatformNotificationId(
      ReminderModel reminder,
      ) async {
    final existingId = reminder.platformNotificationId;
    if (existingId != null) {
      return existingId;
    }

    return _database.transaction(() async {
      final currentRow = await _database.customSelect(
        '''
        SELECT payload
        FROM $_tableName
        WHERE user_id = ?
          AND reminder_id = ?
        LIMIT 1
        ''',
        variables: [
          Variable<String>(reminder.userId.trim()),
          Variable<String>(reminder.id.trim()),
        ],
      ).getSingleOrNull();

      if (currentRow == null) {
        throw StateError(
          'Reminder was removed before its notification ID was assigned.',
        );
      }

      final currentPayload = currentRow.data['payload'];
      if (currentPayload is! String) {
        throw const FormatException('Stored reminder payload is invalid.');
      }

      final currentReminder = _decodeReminder(currentPayload);
      if (currentReminder.platformNotificationId != null) {
        return currentReminder.platformNotificationId!;
      }

      // Android notification IDs are app-wide, not user-scoped.
      // Check every locally stored reminder to avoid cross-user collisions.
      final rows = await _database.customSelect(
        'SELECT payload FROM $_tableName',
      ).get();

      final usedIds = <int>{};
      for (final row in rows) {
        final payload = row.data['payload'];
        if (payload is! String) continue;
        try {
          final item = _decodeReminder(payload);
          final id = item.platformNotificationId;
          if (id != null) usedIds.add(id);
        } catch (_) {
          // Ignore malformed unrelated rows; normal loading reports them.
        }
      }

      // Android's AlarmScheduler accepts a Long, while Flutter's channel
      // currently passes an int. Keep IDs in the positive 31-bit range.
      int candidate;
      do {
        candidate = _secureRandom.nextInt(0x7ffffffe) + 1;
      } while (usedIds.contains(candidate));

      final updatedReminder = currentReminder.copyWith(
        platformNotificationId: candidate,
      );

      await _database.customStatement(
        '''
        UPDATE $_tableName
        SET payload = ?, updated_at = ?
        WHERE user_id = ? AND reminder_id = ?
        ''',
        [
          _encodeReminder(updatedReminder),
          updatedReminder.updatedAt.toUtc().toIso8601String(),
          reminder.userId.trim(),
          reminder.id.trim(),
        ],
      );

      return candidate;
    });
  }

  // ------------------------------------------------------------
  // CANCEL SCHEDULED REMINDER
  // ------------------------------------------------------------

  @override
  Future<void> cancelScheduledReminder({
    required String userId,
    required String reminderId,
  }) async {
    final normalizedUserId = _validateUserId(userId);
    final normalizedReminderId = reminderId.trim();

    if (normalizedReminderId.isEmpty) {
      throw ArgumentError('Reminder ID cannot be empty.');
    }

    await _ensureInitialized();

    final row = await _database.customSelect(
      '''
      SELECT payload
      FROM $_tableName
      WHERE user_id = ?
        AND reminder_id = ?
      LIMIT 1
      ''',
      variables: [
        Variable<String>(normalizedUserId),
        Variable<String>(normalizedReminderId),
      ],
    ).getSingleOrNull();

    if (row == null) {
      // The reminder may already have been deleted or never scheduled.
      return;
    }

    final payload = row.data['payload'];
    if (payload is! String) return;

    final reminder = _decodeReminder(payload);
    final notificationId = reminder.platformNotificationId;

    if (notificationId == null) {
      // No Android notification ID means this reminder was never scheduled.
      return;
    }

    if (!_nativeBridge.isAndroid) {
      throw UnsupportedError(
        'Scheduled reminder cancellation is currently supported on Android only.',
      );
    }

    final result = await _nativeBridge.cancelReminder(notificationId);

    if (!result.isSuccess) {
      throw StateError(
        result.message ?? 'Android could not cancel this reminder.',
      );
    }

    final nativeData = result.data;
    if (nativeData is Map && nativeData['success'] == false) {
      throw StateError(
        'Android did not confirm that the reminder was cancelled.',
      );
    }
  }

  // ------------------------------------------------------------
  // USER DATA CLEANUP
  // ------------------------------------------------------------

  /// Permanently deletes all reminder data belonging to a local
  /// user. Call this only during explicit account deletion.
  ///
  /// Normal logout must not delete reminders.
  Future<void> deleteAllUserReminders({
    required String userId,
  }) async {
    final normalizedUserId = _validateUserId(userId);

    await _ensureInitialized();

    await _database.customStatement(
      '''
      DELETE FROM $_tableName
      WHERE user_id = ?
      ''',
      [
        normalizedUserId,
      ],
    );
  }

  // ------------------------------------------------------------
  // STORAGE HELPERS
  // ------------------------------------------------------------

  /// Returns the number of reminders stored for a local user.
  Future<int> getReminderCount({
    required String userId,
  }) async {
    final normalizedUserId = _validateUserId(userId);

    await _ensureInitialized();

    final result = await _database.customSelect(
      '''
      SELECT COUNT(*) AS total
      FROM $_tableName
      WHERE user_id = ?
      ''',
      variables: [
        Variable<String>(normalizedUserId),
      ],
    ).getSingle();

    return (result.data['total'] as int?) ?? 0;
  }

  /// Checks whether a reminder exists for a specific user.
  Future<bool> reminderExists({
    required String userId,
    required String reminderId,
  }) async {
    final normalizedUserId = _validateUserId(userId);
    final normalizedReminderId = reminderId.trim();

    if (normalizedReminderId.isEmpty) return false;

    await _ensureInitialized();

    final result = await _database.customSelect(
      '''
      SELECT reminder_id
      FROM $_tableName
      WHERE user_id = ?
        AND reminder_id = ?
      LIMIT 1
      ''',
      variables: [
        Variable<String>(normalizedUserId),
        Variable<String>(normalizedReminderId),
      ],
    ).getSingleOrNull();

    return result != null;
  }

  /// Returns the next active reminder for a local user.
  Future<ReminderModel?> getNextReminder({
    required String userId,
  }) async {
    final normalizedUserId = _validateUserId(userId);

    final reminders = await getReminders(
      userId: normalizedUserId,
    );

    final now = DateTime.now();

    final upcoming = reminders.where((reminder) {
      return reminder.isActive &&
          !reminder.isDeleted &&
          reminder.notificationEnabled &&
          reminder.scheduledAt.isAfter(now);
    }).toList()
      ..sort(
            (a, b) => a.scheduledAt.compareTo(b.scheduledAt),
      );

    if (upcoming.isEmpty) return null;

    return upcoming.first;
  }
}
