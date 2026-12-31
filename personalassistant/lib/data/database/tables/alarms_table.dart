import 'package:drift/drift.dart';

/// Drift table for locally stored Kutty alarms.
///
/// This table keeps the existing `organizer_alarms` storage format so the
/// current AlarmService can continue reading and writing the same records.
///
/// Stored columns:
/// - `id`: stable String ID from AlarmModel.
/// - `user_id`: local user ID represented as a String.
/// - `payload`: the complete serialized AlarmModel JSON.
/// - `created_at`: ISO-8601 creation timestamp.
/// - `updated_at`: ISO-8601 last-update timestamp.
///
/// The complete model is stored in `payload` to preserve compatibility when
/// AlarmModel gains fields. AlarmService remains responsible for JSON
/// validation, decoding, and checking ownership against the active user.
///
/// Android alarm scheduling is handled separately by the native alarm bridge;
/// this table only represents local persistence.
@DataClassName('StoredAlarm')
class AlarmsTable extends Table {
  /// Stable alarm identifier. AlarmModel currently uses a String ID.
  TextColumn get id => text()();

  /// Local owner ID.
  ///
  /// AlarmModel stores this value as a String, whereas UsersTable currently
  /// uses an integer ID. Keep this as text and do not add a foreign key here;
  /// the service validates ownership using the active local user ID.
  TextColumn get userId => text().named('user_id')();

  /// Complete serialized AlarmModel JSON document.
  TextColumn get payload => text()();

  /// Alarm creation timestamp in ISO-8601 format.
  TextColumn get createdAt => text().named('created_at')();

  /// Last update timestamp in ISO-8601 format.
  TextColumn get updatedAt => text().named('updated_at')();

  @override
  String get tableName => 'organizer_alarms';

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// Supports the AlarmService query pattern:
  /// filter by `user_id`, then order by `updated_at` descending.
  List<Set<Column<Object>>> get indexes => [
    {userId, updatedAt},
  ];
}
