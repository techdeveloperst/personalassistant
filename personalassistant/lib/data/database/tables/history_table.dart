import 'package:drift/drift.dart';

import 'users_table.dart';

/// Stores local activity and command history for Kutty.
///
/// Each record belongs to one locally registered user. The table name
/// intentionally remains `command_history`; do not create a second history
/// table elsewhere in the database.
@DataClassName('HistoryEntry')
class HistoryTable extends Table {
  /// Unique history record ID.
  IntColumn get id => integer().autoIncrement()();

  /// Local owner of this record.
  ///
  /// UsersTable.id is an INTEGER primary key, so this column must also be
  /// INTEGER. Deleting a local user cascades to that user's history records.
  IntColumn get userId => integer()
      .named('user_id')
      .references(UsersTable, #id, onDelete: KeyAction.cascade)();

  /// Type of history event, for example voice_command or action_execution.
  TextColumn get eventType => text()
      .named('event_type')
      .withDefault(const Constant('text_command'))();

  /// Original command text, only when transcript storage is permitted.
  TextColumn get commandText =>
      text().named('command_text').nullable()();

  /// Normalized command text, only when transcript storage is permitted.
  TextColumn get normalizedCommandText =>
      text().named('normalized_command_text').nullable()();

  /// Assistant response, excluding sensitive/private content.
  TextColumn get assistantResponse =>
      text().named('assistant_response').nullable()();

  /// Registered action identifier, such as app.launch or alarm.create.
  TextColumn get actionId => text().named('action_id').nullable()();

  /// Optional ID of a saved custom command.
  IntColumn get customCommandId =>
      integer().named('custom_command_id').nullable()();

  /// Execution status: received, processing, success, failed, etc.
  TextColumn get status =>
      text().withDefault(const Constant('received'))();

  /// Input source: voice, text, quick_action, routine, notification.
  TextColumn get inputSource =>
      text().named('input_source').withDefault(const Constant('voice'))();

  /// Whether execution required user confirmation.
  BoolColumn get confirmationRequired => boolean()
      .named('confirmation_required')
      .withDefault(const Constant(false))();

  /// Whether the user granted the required confirmation.
  BoolColumn get confirmationGranted => boolean()
      .named('confirmation_granted')
      .withDefault(const Constant(false))();

  /// Whether the device was offline when this event occurred.
  BoolColumn get wasOffline =>
      boolean().named('was_offline').withDefault(const Constant(false))();

  /// Safe error code; do not store raw private exception data.
  TextColumn get errorCode => text().named('error_code').nullable()();

  /// Short, user-friendly error description.
  TextColumn get errorMessage =>
      text().named('error_message').nullable()();

  /// Execution duration in milliseconds, when available.
  IntColumn get executionDurationMs =>
      integer().named('execution_duration_ms').nullable()();

  /// Category used by History filters.
  TextColumn get category =>
      text().withDefault(const Constant('general'))();

  /// Whether this record is marked as a favourite.
  BoolColumn get isFavourite =>
      boolean().named('is_favourite').withDefault(const Constant(false))();

  /// Whether this record contains sensitive information.
  BoolColumn get isSensitive =>
      boolean().named('is_sensitive').withDefault(const Constant(false))();

  /// Whether this record is hidden from the normal History list.
  BoolColumn get isHidden =>
      boolean().named('is_hidden').withDefault(const Constant(false))();

  /// UTC epoch timestamp in milliseconds.
  IntColumn get createdAt => integer().named('created_at')();

  /// UTC epoch timestamp in milliseconds.
  IntColumn get updatedAt => integer().named('updated_at')();

  /// Optional soft-deletion timestamp in UTC epoch milliseconds.
  IntColumn get deletedAt =>
      integer().named('deleted_at').nullable()();

  @override
  String get tableName => 'command_history';

  @override
  Set<Column> get primaryKey => {id};

  /// Indexes support user-scoped history queries and common filters.
  @override
  List<Set<Column>> get indexes => [
    {userId, createdAt},
    {userId, eventType, createdAt},
    {userId, status, createdAt},
    {userId, category, createdAt},
    {userId, isFavourite},
  ];
}
