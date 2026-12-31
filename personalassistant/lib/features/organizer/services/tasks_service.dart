

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/database_constants.dart';
import '../../../data/database/app_database.dart';
import '../models/task_model.dart';

/// Local SQLite service for Kutty's Tasks module.
///
/// Responsibilities:
/// - Create and retrieve tasks.
/// - Update task details and status.
/// - Complete and reopen tasks.
/// - Soft-delete and restore tasks.
/// - Keep all operations scoped to the owning local user.
///
/// The tasks table must be registered in AppDatabase and created
/// through its database migration before this service is used.
class TasksService {
  TasksService({required this._database});

  final AppDatabase _database;

  bool _isInitialized = false;
  Future<void>? _initializationFuture;

  String get _tableName => DatabaseTasks.table;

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

    final future = _verifyTable();
    _initializationFuture = future;

    try {
      await future;
      _isInitialized = true;
    } catch (_) {
      _initializationFuture = null;
      rethrow;
    }
  }

  Future<void> _verifyTable() async {
    await _database.customSelect(
      'SELECT ${DatabaseTasks.id} FROM $_tableName LIMIT 1',
    ).get();
  }

  Future<void> _ensureInitialized() async {
    if (!_isInitialized) {
      await initialize();
    }
  }

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  int _validateUserId(int userId) {
    if (userId <= 0) {
      throw ArgumentError('User ID must be greater than zero.');
    }

    return userId;
  }

  int _validateTaskId(int taskId) {
    if (taskId <= 0) {
      throw ArgumentError('Task ID must be greater than zero.');
    }

    return taskId;
  }

  void _validateTask(TaskModel task) {
    if (!task.isValid) {
      throw ArgumentError('The supplied task is invalid.');
    }

    if (task.title.trim().isEmpty) {
      throw ArgumentError('Task title cannot be empty.');
    }
  }

  void _ensureTaskBelongsToUser(
      TaskModel task,
      int userId,
      ) {
    if (task.userId != userId) {
      throw StateError(
        'Cannot access or modify a task belonging to another user.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // DATABASE ROW CONVERSION
  // ---------------------------------------------------------------------------

  TaskModel _taskFromRow(QueryRow row) {
    return TaskModel.fromMap(row.data);
  }

  List<Object?> _taskValues(TaskModel task) {
    return [
      task.userId,
      task.title.trim(),
      task.description,
      TaskModel.priorityToString(task.priority),
      TaskModel.statusToString(task.status),
      task.dueAt?.toUtc().millisecondsSinceEpoch,
      task.completedAt?.toUtc().millisecondsSinceEpoch,
      task.createdAt.toUtc().millisecondsSinceEpoch,
      task.updatedAt.toUtc().millisecondsSinceEpoch,
      task.deletedAt?.toUtc().millisecondsSinceEpoch,
    ];
  }

  // ---------------------------------------------------------------------------
  // CREATE
  // ---------------------------------------------------------------------------

  /// Inserts a new task and returns the task with its generated ID.
  ///
  /// The database generates the task ID. Any ID supplied in [task]
  /// is ignored during insertion.
  Future<TaskModel> insertTask(TaskModel task) async {
    _validateTask(task);

    final ownerId = _validateUserId(task.userId);
    _ensureTaskBelongsToUser(task, ownerId);

    await _ensureInitialized();

    final now = DateTime.now();

    final normalizedTask = task.copyWith(
      title: task.title.trim(),
      createdAt: now,
      updatedAt: now,
      clearDeletedAt: true,
      clearCompletedAt: task.status != TaskStatus.completed,
      completedAt: task.status == TaskStatus.completed
          ? task.completedAt ?? now
          : null,
    );

    _validateTask(normalizedTask);

    return _database.transaction(() async {
      await _database.customStatement(
        '''
        INSERT INTO $_tableName (
          ${DatabaseTasks.userId},
          ${DatabaseTasks.title},
          ${DatabaseTasks.description},
          ${DatabaseTasks.priority},
          ${DatabaseTasks.status},
          ${DatabaseTasks.dueAt},
          ${DatabaseTasks.completedAt},
          ${DatabaseTasks.createdAt},
          ${DatabaseTasks.updatedAt},
          ${DatabaseTasks.deletedAt}
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        _taskValues(normalizedTask),
      );

      final idRow = await _database.customSelect(
        'SELECT last_insert_rowid() AS id',
      ).getSingle();

      final insertedId = idRow.read<int>('id');

      final insertedTask = await getTask(
        userId: ownerId,
        taskId: insertedId,
      );

      if (insertedTask == null) {
        throw StateError('Task was inserted but could not be retrieved.');
      }

      return insertedTask;
    });
  }

  // ---------------------------------------------------------------------------
  // READ
  // ---------------------------------------------------------------------------

  /// Gets one task belonging to a particular user.
  ///
  /// Soft-deleted tasks are excluded unless [includeDeleted] is true.
  Future<TaskModel?> getTask({
    required int userId,
    required int taskId,
    bool includeDeleted = false,
  }) async {
    final ownerId = _validateUserId(userId);
    final id = _validateTaskId(taskId);

    await _ensureInitialized();

    final deletedCondition = includeDeleted
        ? ''
        : 'AND ${DatabaseTasks.deletedAt} IS NULL';

    final row = await _database.customSelect(
      '''
      SELECT *
      FROM $_tableName
      WHERE ${DatabaseTasks.userId} = ?
        AND ${DatabaseTasks.id} = ?
        $deletedCondition
      LIMIT 1
      ''',
      variables: [
        Variable<int>(ownerId),
        Variable<int>(id),
      ],
    ).getSingleOrNull();

    if (row == null) return null;

    return _taskFromRow(row);
  }

  /// Gets all tasks belonging to a user.
  ///
  /// Optional filters:
  /// - [status]
  /// - [priority]
  /// - [searchQuery]
  /// - [includeDeleted]
  ///
  /// Tasks are sorted by due date first, followed by creation date.
  Future<List<TaskModel>> getTasks({
    required int userId,
    TaskStatus? status,
    TaskPriority? priority,
    String? searchQuery,
    bool includeDeleted = false,
  }) async {
    final ownerId = _validateUserId(userId);

    await _ensureInitialized();

    final conditions = <String>[
      '${DatabaseTasks.userId} = ?',
    ];

    final variables = <Variable>[
      Variable<int>(ownerId),
    ];

    if (!includeDeleted) {
      conditions.add('${DatabaseTasks.deletedAt} IS NULL');
    }

    if (status != null) {
      conditions.add('${DatabaseTasks.status} = ?');
      variables.add(
        Variable<String>(TaskModel.statusToString(status)),
      );
    }

    if (priority != null) {
      conditions.add('${DatabaseTasks.priority} = ?');
      variables.add(
        Variable<String>(TaskModel.priorityToString(priority)),
      );
    }

    final query = searchQuery?.trim();

    if (query != null && query.isNotEmpty) {
      conditions.add(
        '(${DatabaseTasks.title} LIKE ? '
            'OR ${DatabaseTasks.description} LIKE ?)',
      );

      final pattern = '%$query%';

      variables
        ..add(Variable<String>(pattern))
        ..add(Variable<String>(pattern));
    }

    final rows = await _database.customSelect(
      '''
      SELECT *
      FROM $_tableName
      WHERE ${conditions.join(' AND ')}
      ORDER BY
        CASE
          WHEN ${DatabaseTasks.dueAt} IS NULL THEN 1
          ELSE 0
        END ASC,
        ${DatabaseTasks.dueAt} ASC,
        ${DatabaseTasks.createdAt} DESC
      ''',
      variables: variables,
    ).get();

    final tasks = <TaskModel>[];

    for (final row in rows) {
      try {
        final task = _taskFromRow(row);

        if (task.userId != ownerId) {
          debugPrint(
            'TasksService: ignored a task with mismatched user ownership.',
          );
          continue;
        }

        tasks.add(task);
      } catch (error) {
        debugPrint(
          'TasksService: skipped an invalid task record: $error',
        );
      }
    }

    return List<TaskModel>.unmodifiable(tasks);
  }

  /// Gets pending tasks for a user.
  Future<List<TaskModel>> getPendingTasks({
    required int userId,
  }) {
    return getTasks(
      userId: userId,
      status: TaskStatus.pending,
    );
  }

  /// Gets tasks currently in progress.
  Future<List<TaskModel>> getInProgressTasks({
    required int userId,
  }) {
    return getTasks(
      userId: userId,
      status: TaskStatus.inProgress,
    );
  }

  /// Gets completed tasks.
  Future<List<TaskModel>> getCompletedTasks({
    required int userId,
  }) {
    return getTasks(
      userId: userId,
      status: TaskStatus.completed,
    );
  }

  /// Gets overdue tasks.
  Future<List<TaskModel>> getOverdueTasks({
    required int userId,
  }) async {
    final tasks = await getTasks(userId: userId);

    return List<TaskModel>.unmodifiable(
      tasks.where((task) => task.isOverdue),
    );
  }

  // ---------------------------------------------------------------------------
  // UPDATE
  // ---------------------------------------------------------------------------

  /// Updates an existing task.
  ///
  /// Returns false if the task does not exist for this user.
  Future<bool> updateTask(TaskModel task) async {
    _validateTask(task);

    final taskId = task.id;

    if (taskId == null) {
      throw ArgumentError(
        'Task ID is required when updating a task.',
      );
    }

    final ownerId = _validateUserId(task.userId);
    _validateTaskId(taskId);
    _ensureTaskBelongsToUser(task, ownerId);

    await _ensureInitialized();

    final existing = await getTask(
      userId: ownerId,
      taskId: taskId,
    );

    if (existing == null) return false;

    final now = DateTime.now();

    final normalizedTask = task.copyWith(
      title: task.title.trim(),
      updatedAt: now,
      completedAt: task.status == TaskStatus.completed
          ? task.completedAt ?? now
          : null,
      clearCompletedAt: task.status != TaskStatus.completed,
    );

    _validateTask(normalizedTask);

    await _database.customStatement(
      '''
      UPDATE $_tableName
      SET
        ${DatabaseTasks.title} = ?,
        ${DatabaseTasks.description} = ?,
        ${DatabaseTasks.priority} = ?,
        ${DatabaseTasks.status} = ?,
        ${DatabaseTasks.dueAt} = ?,
        ${DatabaseTasks.completedAt} = ?,
        ${DatabaseTasks.updatedAt} = ?
      WHERE ${DatabaseTasks.id} = ?
        AND ${DatabaseTasks.userId} = ?
        AND ${DatabaseTasks.deletedAt} IS NULL
      ''',
      [
        normalizedTask.title,
        normalizedTask.description,
        TaskModel.priorityToString(normalizedTask.priority),
        TaskModel.statusToString(normalizedTask.status),
        normalizedTask.dueAt?.toUtc().millisecondsSinceEpoch,
        normalizedTask.completedAt?.toUtc().millisecondsSinceEpoch,
        normalizedTask.updatedAt.toUtc().millisecondsSinceEpoch,
        taskId,
        ownerId,
      ],
    );

    return await getTask(
      userId: ownerId,
      taskId: taskId,
    ) !=
        null;
  }

  // ---------------------------------------------------------------------------
  // STATUS OPERATIONS
  // ---------------------------------------------------------------------------

  /// Marks a task as completed.
  Future<bool> completeTask({
    required int userId,
    required int taskId,
  }) async {
    return _updateTaskStatus(
      userId: userId,
      taskId: taskId,
      status: TaskStatus.completed,
    );
  }

  /// Reopens a completed task.
  Future<bool> reopenTask({
    required int userId,
    required int taskId,
  }) async {
    return _updateTaskStatus(
      userId: userId,
      taskId: taskId,
      status: TaskStatus.pending,
    );
  }

  /// Moves a task into progress.
  Future<bool> startTask({
    required int userId,
    required int taskId,
  }) async {
    return _updateTaskStatus(
      userId: userId,
      taskId: taskId,
      status: TaskStatus.inProgress,
    );
  }

  Future<bool> _updateTaskStatus({
    required int userId,
    required int taskId,
    required TaskStatus status,
  }) async {
    final ownerId = _validateUserId(userId);
    final id = _validateTaskId(taskId);

    await _ensureInitialized();

    final existing = await getTask(
      userId: ownerId,
      taskId: id,
    );

    if (existing == null) return false;

    final now = DateTime.now();

    final completedAt = status == TaskStatus.completed
        ? now.millisecondsSinceEpoch
        : null;

    await _database.customStatement(
      '''
      UPDATE $_tableName
      SET
        ${DatabaseTasks.status} = ?,
        ${DatabaseTasks.completedAt} = ?,
        ${DatabaseTasks.updatedAt} = ?
      WHERE ${DatabaseTasks.id} = ?
        AND ${DatabaseTasks.userId} = ?
        AND ${DatabaseTasks.deletedAt} IS NULL
      ''',
      [
        TaskModel.statusToString(status),
        completedAt,
        now.toUtc().millisecondsSinceEpoch,
        id,
        ownerId,
      ],
    );

    return await getTask(
      userId: ownerId,
      taskId: id,
    ) !=
        null;
  }

  // ---------------------------------------------------------------------------
  // DELETE AND RESTORE
  // ---------------------------------------------------------------------------

  /// Soft-deletes a task.
  ///
  /// The task remains in SQLite and can be restored later.
  Future<bool> deleteTask({
    required int userId,
    required int taskId,
  }) async {
    final ownerId = _validateUserId(userId);
    final id = _validateTaskId(taskId);

    await _ensureInitialized();

    final now = DateTime.now().toUtc().millisecondsSinceEpoch;

    await _database.customStatement(
      '''
      UPDATE $_tableName
      SET
        ${DatabaseTasks.deletedAt} = ?,
        ${DatabaseTasks.updatedAt} = ?
      WHERE ${DatabaseTasks.id} = ?
        AND ${DatabaseTasks.userId} = ?
        AND ${DatabaseTasks.deletedAt} IS NULL
      ''',
      [
        now,
        now,
        id,
        ownerId,
      ],
    );

    return await getTask(
      userId: ownerId,
      taskId: id,
      includeDeleted: true,
    )
        .then((task) => task?.isDeleted ?? false);
  }

  /// Restores a previously soft-deleted task.
  Future<bool> restoreTask({
    required int userId,
    required int taskId,
  }) async {
    final ownerId = _validateUserId(userId);
    final id = _validateTaskId(taskId);

    await _ensureInitialized();

    final now = DateTime.now().toUtc().millisecondsSinceEpoch;

    await _database.customStatement(
      '''
      UPDATE $_tableName
      SET
        ${DatabaseTasks.deletedAt} = NULL,
        ${DatabaseTasks.updatedAt} = ?
      WHERE ${DatabaseTasks.id} = ?
        AND ${DatabaseTasks.userId} = ?
        AND ${DatabaseTasks.deletedAt} IS NOT NULL
      ''',
      [
        now,
        id,
        ownerId,
      ],
    );

    final restored = await getTask(
      userId: ownerId,
      taskId: id,
    );

    return restored != null;
  }

  /// Permanently deletes all tasks belonging to one user.
  ///
  /// Use only during local account deletion.
  /// Logging out must not call this method.
  Future<int> deleteAllUserTasks({
    required int userId,
  }) async {
    final ownerId = _validateUserId(userId);

    await _ensureInitialized();

    final rows = await _database.customSelect(
      '''
      SELECT COUNT(*) AS total
      FROM $_tableName
      WHERE ${DatabaseTasks.userId} = ?
      ''',
      variables: [Variable<int>(ownerId)],
    ).getSingle();

    final count = rows.read<int>('total');

    await _database.customStatement(
      '''
      DELETE FROM $_tableName
      WHERE ${DatabaseTasks.userId} = ?
      ''',
      [ownerId],
    );

    return count;
  }

  // ---------------------------------------------------------------------------
  // COUNTS AND SUMMARY
  // ---------------------------------------------------------------------------

  /// Returns task counts for the dashboard.
  ///
  /// Result keys:
  /// total, pending, inProgress, completed, overdue.
  Future<Map<String, int>> getTaskCounts({
    required int userId,
  }) async {
    final ownerId = _validateUserId(userId);

    await _ensureInitialized();

    final rows = await _database.customSelect(
      '''
      SELECT
        COUNT(*) AS total,
        SUM(CASE
          WHEN ${DatabaseTasks.status} = 'pending'
          THEN 1 ELSE 0
        END) AS pending,
        SUM(CASE
          WHEN ${DatabaseTasks.status} = 'in_progress'
          THEN 1 ELSE 0
        END) AS in_progress,
        SUM(CASE
          WHEN ${DatabaseTasks.status} = 'completed'
          THEN 1 ELSE 0
        END) AS completed,
        SUM(CASE
          WHEN ${DatabaseTasks.dueAt} IS NOT NULL
            AND ${DatabaseTasks.dueAt} < ?
            AND ${DatabaseTasks.status} != 'completed'
          THEN 1 ELSE 0
        END) AS overdue
      FROM $_tableName
      WHERE ${DatabaseTasks.userId} = ?
        AND ${DatabaseTasks.deletedAt} IS NULL
      ''',
      variables: [
        Variable<int>(
          DateTime.now().toUtc().millisecondsSinceEpoch,
        ),
        Variable<int>(ownerId),
      ],
    ).getSingle();

    return {
      'total': rows.read<int>('total'),
      'pending': rows.read<int>('pending'),
      'inProgress': rows.read<int>('in_progress'),
      'completed': rows.read<int>('completed'),
      'overdue': rows.read<int>('overdue'),
    };
  }

  /// Returns the number of active tasks for a user.
  Future<int> getTaskCount({
    required int userId,
  }) async {
    final counts = await getTaskCounts(userId: userId);
    return counts['total'] ?? 0;
  }

  /// Checks whether a task exists for the given user.
  Future<bool> taskExists({
    required int userId,
    required int taskId,
  }) async {
    final task = await getTask(
      userId: userId,
      taskId: taskId,
    );

    return task != null;
  }

  // ---------------------------------------------------------------------------
  // CLOSE
  // ---------------------------------------------------------------------------

  /// This service does not own the shared AppDatabase instance.
  /// Do not close the database here.
  void resetInitialization() {
    _isInitialized = false;
    _initializationFuture = null;
  }
}
