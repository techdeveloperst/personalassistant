import 'package:drift/drift.dart';

import 'users_table.dart';

/// Stores custom commands created by individual local users.
///
/// Examples:
/// - "Open my videos" -> registered action: app.launch
/// - "Start study mode" -> registered action: routine.start
/// - "Call my mother" -> registered action: communication.call_contact
///
/// Security rules:
/// - Every command belongs to one local user.
/// - [actionId] must identify a trusted action in the action registry.
/// - Never execute arbitrary code stored in this table.
/// - Validate [argumentsJson] against the registered action schema.
/// - Re-check app approval, capabilities, Android permissions and
///   confirmation requirements every time a command is executed.
/// - Disabled or soft-deleted commands must not be matched or executed.
@DataClassName('CustomCommand')
class CustomCommandsTable extends Table {
  /// Unique local database ID.
  IntColumn get id => integer().autoIncrement()();

  /// Local account that owns this command.
  ///
  /// UsersTable.id is an integer, so this foreign key must also be
  /// an integer. ON DELETE CASCADE removes commands with their owner.
  IntColumn get userId => integer()
      .named('user_id')
      .references(UsersTable, #id, onDelete: KeyAction.cascade)();

  /// User-visible command name.
  TextColumn get commandName =>
      text().named('command_name').withLength(min: 1, max: 100)();

  /// Original phrase spoken or typed by the user.
  TextColumn get triggerPhrase =>
      text().named('trigger_phrase').withLength(min: 1, max: 200)();

  /// Canonical phrase used for matching.
  ///
  /// Store a trimmed, lowercase, consistently normalized value.
  TextColumn get normalizedTriggerPhrase => text()
      .named('normalized_trigger_phrase')
      .withLength(min: 1, max: 200)();

  /// Identifier of a trusted registered action, not executable code.
  ///
  /// Examples: app.launch, routine.start, communication.call_contact.
  TextColumn get actionId =>
      text().named('action_id').withLength(min: 1, max: 120)();

  /// JSON arguments for the registered action handler.
  ///
  /// Validate this JSON against that action's argument schema before use.
  /// Never store passwords, tokens or other secrets here.
  TextColumn get argumentsJson =>
      text().named('arguments_json').withDefault(const Constant('{}'))();

  /// Optional user-written description.
  TextColumn get description =>
      text().named('description').nullable()();

  /// Optional grouping label.
  TextColumn get category =>
      text().named('category').withDefault(const Constant('general'))();

  /// Whether this command can be selected for matching.
  BoolColumn get isEnabled =>
      boolean().named('is_enabled').withDefault(const Constant(true))();

  /// Whether this command asks for confirmation before execution.
  ///
  /// The action's risk policy and user settings may require confirmation
  /// even when this value is false.
  BoolColumn get requiresConfirmation => boolean()
      .named('requires_confirmation')
      .withDefault(const Constant(false))();

  /// Whether this command may be included in a routine.
  ///
  /// The action registry must independently permit routine execution.
  BoolColumn get allowInRoutines =>
      boolean().named('allow_in_routines').withDefault(const Constant(true))();

  /// Number of successful executions.
  IntColumn get usageCount =>
      integer().named('usage_count').withDefault(const Constant(0))();

  /// UTC epoch milliseconds of the last successful execution.
  IntColumn get lastUsedAt =>
      integer().named('last_used_at').nullable()();

  /// Last execution result: never_used, success, failed or cancelled.
  TextColumn get lastExecutionStatus => text()
      .named('last_execution_status')
      .withDefault(const Constant('never_used'))();

  /// Optional non-sensitive error code from the last execution.
  TextColumn get lastExecutionErrorCode =>
      text().named('last_execution_error_code').nullable()();

  /// Creation time in UTC epoch milliseconds.
  IntColumn get createdAt => integer().named('created_at')();

  /// Last update time in UTC epoch milliseconds.
  IntColumn get updatedAt => integer().named('updated_at')();

  /// Soft-deletion time in UTC epoch milliseconds.
  ///
  /// Matching queries must always filter deletedAt IS NULL.
  IntColumn get deletedAt =>
      integer().named('deleted_at').nullable()();

  @override
  String get tableName => 'custom_commands';

  @override
  Set<Column> get primaryKey => {id};

  /// A normalized phrase can be registered only once per user.
  ///
  /// Drift's table-level unique key applies to all rows, including
  /// soft-deleted rows. If deleted phrases should be reusable, replace
  /// this with a SQLite partial unique index (WHERE deleted_at IS NULL)
  /// created and maintained through an explicit database migration.
  @override
  List<Set<Column>> get uniqueKeys => [
    {userId, normalizedTriggerPhrase},
  ];

  /// Indexes for the common per-user command lookups.
  @override
  List<Set<Column>> get indexes => [
    {userId, isEnabled},
    {userId, category},
    {userId, updatedAt},
    {userId, deletedAt},
    {userId, lastUsedAt},
  ];
}
