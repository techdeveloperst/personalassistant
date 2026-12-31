
import 'package:drift/drift.dart';

import 'users_table.dart';

/// Stores tasks created by each local Kutty user.
///
/// All timestamps are UTC Unix epoch milliseconds. Convert them to the
/// device's local timezone when displaying dates in the UI.
///
/// Task records are soft-deleted using deletedAt.
@DataClassName('Task')
class TasksTable extends Table {
  /// Unique local task ID.
  IntColumn get id => integer().autoIncrement()();

  /// Owner of this task.
  IntColumn get userId => integer()
      .named('user_id')
      .references(
    UsersTable,
    #id,
    onDelete: KeyAction.cascade,
  )();

  /// Short task title.
  TextColumn get title => text()();

  /// Optional task details.
  TextColumn get description => text().nullable()();

  /// Priority: low, medium, or high.
  TextColumn get priority =>
      text().withDefault(const Constant('medium'))();

  /// Status: pending, in_progress, or completed.
  TextColumn get status =>
      text().withDefault(const Constant('pending'))();

  /// Optional due date/time in UTC epoch milliseconds.
  IntColumn get dueAt =>
      integer().named('due_at').nullable()();

  /// Completion timestamp in UTC epoch milliseconds.
  IntColumn get completedAt =>
      integer().named('completed_at').nullable()();

  /// Creation timestamp in UTC epoch milliseconds.
  IntColumn get createdAt => integer().named('created_at')();

  /// Last update timestamp in UTC epoch milliseconds.
  IntColumn get updatedAt => integer().named('updated_at')();

  /// Optional soft-deletion timestamp.
  IntColumn get deletedAt =>
      integer().named('deleted_at').nullable()();

  @override
  String get tableName => 'tasks';

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// Indexes for user-specific task queries and filtering.
  @override
  List<Set<Column<Object>>> get indexes => [
    {userId, status},
    {userId, dueAt},
    {userId, deletedAt},
  ];
}
