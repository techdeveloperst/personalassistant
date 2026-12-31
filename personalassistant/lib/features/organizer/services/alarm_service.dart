
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart';

import '../../../data/database/app_database.dart';
import '../../../data/database/tables/alarms_table.dart';
import '../models/alarm_model.dart';
import '../providers/alarms_provider.dart';

/// Local Drift persistence and Android AlarmManager integration for Kutty.
///
/// Keeps the existing [AlarmDataSource] contract used by [AlarmsProvider].
/// Alarm records are stored in the registered `organizer_alarms` Drift table;
/// actual Android scheduling is delegated to the existing Kotlin AlarmChannel.
class AlarmService implements AlarmDataSource {
  AlarmService({
    required AppDatabase database,
    MethodChannel? alarmChannel,
  })  : _database = database,
        _alarmChannel = alarmChannel ?? _defaultAlarmChannel;

  final AppDatabase _database;
  final MethodChannel _alarmChannel;

  static const MethodChannel _defaultAlarmChannel = MethodChannel(
    'com.example.personalassistant.kutty/alarms',
  );

  bool _initialized = false;
  Future<void>? _initialization;

  /// Checks that the shared application database is ready.
  /// Table creation and upgrades belong to Drift migrations.
  Future<void> initialize() async {
    if (_initialized) return;

    final pending = _initialization;
    if (pending != null) {
      await pending;
      return;
    }

    final operation = _database.checkDatabaseConnection();
    _initialization = operation;

    try {
      final connected = await operation;
      if (!connected) {
        throw StateError('Kutty local database is unavailable.');
      }
      _initialized = true;
    } finally {
      if (identical(_initialization, operation)) {
        _initialization = null;
      }
    }
  }

  Future<void> _ensureInitialized() async {
    if (!_initialized) await initialize();
  }

  // ---------------------------------------------------------------------------
  // LOCAL DRIFT STORAGE
  // ---------------------------------------------------------------------------

  @override
  Future<List<AlarmModel>> getAlarms({required String userId}) async {
    final ownerId = _requireText(userId, 'User ID');
    await _ensureInitialized();

    final query = _database.select(_database.alarmsTable)
      ..where((table) => table.userId.equals(ownerId))
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.updatedAt,
          mode: OrderingMode.desc,
        ),
      ]);

    final rows = await query.get();
    final alarms = <AlarmModel>[];

    for (final row in rows) {
      try {
        final decoded = jsonDecode(row.payload);
        if (decoded is! Map) continue;

        final alarm = AlarmModel.fromJson(
          Map<String, dynamic>.from(decoded),
        );

        if (alarm.userId != ownerId || !alarm.isValid || alarm.isDeleted) {
          continue;
        }
        alarms.add(alarm);
      } catch (_) {
        // One damaged payload must not prevent other alarms from loading.
      }
    }

    return alarms;
  }

  @override
  Future<void> insertAlarm(AlarmModel alarm) async {
    _validateAlarm(alarm);
    await _ensureInitialized();

    final existing = await (_database.select(_database.alarmsTable)
      ..where((table) => table.id.equals(alarm.id)))
        .getSingleOrNull();

    if (existing != null) {
      throw StateError('An alarm with this ID already exists.');
    }

    await _database.into(_database.alarmsTable).insert(
      AlarmsTableCompanion.insert(
        id: alarm.id,
        userId: alarm.userId,
        payload: jsonEncode(alarm.toJson()),
        createdAt: alarm.createdAt.toIso8601String(),
        updatedAt: alarm.updatedAt.toIso8601String(),
      ),
    );
  }

  @override
  Future<void> updateAlarm(AlarmModel alarm) async {
    _validateAlarm(alarm);
    await _ensureInitialized();

    final affectedRows = await (_database.update(_database.alarmsTable)
      ..where(
            (table) =>
        table.id.equals(alarm.id) &
        table.userId.equals(alarm.userId),
      ))
        .write(
      AlarmsTableCompanion(
        payload: Value(jsonEncode(alarm.toJson())),
        updatedAt: Value(alarm.updatedAt.toIso8601String()),
      ),
    );

    if (affectedRows == 0) {
      throw StateError('Alarm not found for the current user.');
    }
  }

  @override
  Future<void> deleteAlarm({
    required String userId,
    required String alarmId,
  }) async {
    final ownerId = _requireText(userId, 'User ID');
    final id = _requireText(alarmId, 'Alarm ID');
    await _ensureInitialized();

    final deletedRows = await (_database.delete(_database.alarmsTable)
      ..where(
            (table) => table.id.equals(id) & table.userId.equals(ownerId),
      ))
        .go();

    if (deletedRows == 0) {
      throw StateError('Alarm not found for the current user.');
    }
  }

  Future<AlarmModel?> _getStoredAlarm({
    required String userId,
    required String alarmId,
  }) async {
    await _ensureInitialized();

    final row = await (_database.select(_database.alarmsTable)
      ..where(
            (table) =>
        table.id.equals(alarmId) & table.userId.equals(userId),
      )
      ..limit(1))
        .getSingleOrNull();

    if (row == null || row.payload.isEmpty) return null;

    try {
      final decoded = jsonDecode(row.payload);
      if (decoded is! Map) return null;

      final alarm = AlarmModel.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      if (alarm.id != alarmId || alarm.userId != userId || !alarm.isValid) {
        return null;
      }
      return alarm;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // ANDROID PERMISSION AND STATUS
  // ---------------------------------------------------------------------------

  /// Whether Android currently allows exact alarm scheduling.
  Future<bool> canScheduleExactAlarms() async {
    return await _invoke<bool>('canScheduleExactAlarms') ?? false;
  }

  /// Opens Android's Alarms & reminders special-access settings.
  Future<bool> openExactAlarmSettings() async {
    return await _invoke<bool>('openExactAlarmSettings') ?? false;
  }

  Future<Map<String, dynamic>> getAlarmStatus() {
    return _invokeMap('getAlarmStatus');
  }

  Future<Map<String, dynamic>> getNotificationStatus() {
    return _invokeMap('getNotificationStatus');
  }

  // ---------------------------------------------------------------------------
  // SCHEDULE AND CANCEL
  // ---------------------------------------------------------------------------

  @override
  Future<void> scheduleAlarm(AlarmModel alarm) async {
    _validateAlarm(alarm);
    await _ensureInitialized();

    if (alarm.status != AlarmStatus.active &&
        alarm.status != AlarmStatus.snoozed) {
      throw ArgumentError('Only active or snoozed alarms can be scheduled.');
    }

    final occurrence = alarm.calculateNextOccurrence();
    if (occurrence == null) {
      throw UnsupportedError('This alarm has no future occurrence.');
    }

    final triggerAtMillis = occurrence.millisecondsSinceEpoch;
    if (triggerAtMillis <= DateTime.now().millisecondsSinceEpoch) {
      throw ArgumentError('Alarm time must be in the future.');
    }

    // Alarms are time-critical: do not silently replace exact scheduling
    // with inexact scheduling when Android permission has not been granted.
    if (!await canScheduleExactAlarms()) {
      throw UnsupportedError(
        'Exact alarm access is not enabled. Open Android Settings > '
            'Apps > Special app access > Alarms & reminders, allow Kutty, '
            'then try again.',
      );
    }

    final response = await _invokeMap(
      'scheduleExactAlarm',
      arguments: <String, Object?>{
        'alarmId': _nativeAlarmId(alarm),
        'triggerAtMillis': triggerAtMillis,
        'title': alarm.displayTitle,
        'message': alarm.description.trim().isEmpty
            ? 'Your alarm is ringing'
            : alarm.description.trim(),
      },
    );

    if (response['success'] == true) return;

    final message = _responseMessage(
      response,
      fallback: 'Android could not schedule this alarm.',
    );

    if (response['requiresExactAlarmPermission'] == true) {
      throw UnsupportedError(
        '$message Open Android exact-alarm settings and grant access.',
      );
    }

    throw PlatformException(
      code: 'ALARM_SCHEDULE_FAILED',
      message: message,
      details: response,
    );
  }

  @override
  Future<void> cancelScheduledAlarm({
    required String userId,
    required String alarmId,
  }) async {
    final ownerId = _requireText(userId, 'User ID');
    final id = _requireText(alarmId, 'Alarm ID');

    // The provider calls cancellation before deleting the database row.
    // Read the stored platformAlarmId before invoking the native channel.
    final storedAlarm = await _getStoredAlarm(
      userId: ownerId,
      alarmId: id,
    );

    final nativeId = storedAlarm == null
        ? _nativeAlarmIdFromString(id)
        : _nativeAlarmId(storedAlarm);

    final response = await _invokeMap(
      'cancelAlarm',
      arguments: <String, Object?>{'alarmId': nativeId},
    );

    // Android's AlarmChannel returns success=false if no PendingIntent was
    // cancelled. Treat this as an idempotent cancellation rather than failing
    // a delete/update operation for an alarm that was already absent.
    if (response['success'] == false) return;
  }

  Future<bool> isAlarmScheduled(AlarmModel alarm) async {
    _validateAlarm(alarm);
    return await _invoke<bool>(
      'isAlarmScheduled',
      arguments: <String, Object?>{'alarmId': _nativeAlarmId(alarm)},
    ) ??
        false;
  }

  // ---------------------------------------------------------------------------
  // ALARM NOTIFICATIONS
  // ---------------------------------------------------------------------------

  Future<bool> showAlarmNotification({
    required AlarmModel alarm,
    String? message,
  }) async {
    _validateAlarm(alarm);
    return await _invoke<bool>(
      'showAlarmNotification',
      arguments: <String, Object?>{
        'alarmId': _nativeAlarmId(alarm),
        'title': alarm.displayTitle,
        'message': message ??
            (alarm.description.trim().isEmpty
                ? 'Your alarm is ringing'
                : alarm.description.trim()),
      },
    ) ??
        false;
  }

  Future<bool> updateAlarmNotification({
    required AlarmModel alarm,
    required String message,
  }) async {
    _validateAlarm(alarm);
    return await _invoke<bool>(
      'updateAlarmNotification',
      arguments: <String, Object?>{
        'alarmId': _nativeAlarmId(alarm),
        'title': alarm.displayTitle,
        'message': message,
      },
    ) ??
        false;
  }

  Future<bool> cancelAlarmNotification(AlarmModel alarm) async {
    _validateAlarm(alarm);
    return await _invoke<bool>(
      'cancelAlarmNotification',
      arguments: <String, Object?>{'alarmId': _nativeAlarmId(alarm)},
    ) ??
        false;
  }

  // ---------------------------------------------------------------------------
  // METHOD CHANNEL HELPERS
  // ---------------------------------------------------------------------------

  Future<T?> _invoke<T>(
      String method, {
        Map<String, Object?>? arguments,
      }) async {
    try {
      return await _alarmChannel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      throw UnsupportedError(
        'Kutty AlarmChannel is not registered. Register AlarmChannel in '
            'MainActivity.configureFlutterEngine() before using alarm operations.',
      );
    }
  }

  Future<Map<String, dynamic>> _invokeMap(
      String method, {
        Map<String, Object?>? arguments,
      }) async {
    try {
      final result = await _alarmChannel.invokeMethod<dynamic>(
        method,
        arguments,
      );

      if (result == null) return <String, dynamic>{};
      if (result is Map) {
        return result.map<String, dynamic>(
              (key, value) => MapEntry(key.toString(), value),
        );
      }

      throw PlatformException(
        code: 'INVALID_ALARM_RESPONSE',
        message: 'Android returned an invalid response for $method.',
      );
    } on MissingPluginException {
      throw UnsupportedError(
        'Kutty AlarmChannel is not registered. Register AlarmChannel in '
            'MainActivity.configureFlutterEngine() before using alarm operations.',
      );
    }
  }

  String _responseMessage(
      Map<String, dynamic> response, {
        required String fallback,
      }) {
    final message = response['message'];
    return message is String && message.trim().isNotEmpty
        ? message.trim()
        : fallback;
  }

  // ---------------------------------------------------------------------------
  // STABLE NATIVE ID
  // ---------------------------------------------------------------------------

  /// Kotlin's AlarmScheduler accepts a positive Long. Prefer the persisted
  /// platformAlarmId. If absent, derive a stable positive ID from the model ID.
  ///
  /// A persisted platformAlarmId is preferable for large installations because
  /// any fixed-width hash has a theoretical collision possibility.
  int _nativeAlarmId(AlarmModel alarm) {
    final storedId = alarm.platformAlarmId;
    if (storedId != null && storedId > 0) return storedId;
    return _nativeAlarmIdFromString(alarm.id);
  }

  int _nativeAlarmIdFromString(String value) {
    var hash = 0x811C9DC5;
    for (final byte in utf8.encode(value)) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  void _validateAlarm(AlarmModel alarm) {
    if (!alarm.isValid) {
      throw ArgumentError('Invalid alarm details.');
    }
    _requireText(alarm.userId, 'User ID');
    _requireText(alarm.id, 'Alarm ID');
  }

  String _requireText(String value, String label) {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      throw ArgumentError('$label cannot be empty.');
    }
    return normalized;
  }
}


