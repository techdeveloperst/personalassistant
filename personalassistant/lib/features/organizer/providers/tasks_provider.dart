
import 'package:flutter/foundation.dart';

import '../models/task_model.dart';
import '../services/tasks_service.dart';

// -----------------------------------------------------------------------------
// TASK LOADING STATUS
// -----------------------------------------------------------------------------

enum TasksLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

// -----------------------------------------------------------------------------
// TASK FILTERS
// -----------------------------------------------------------------------------

enum TasksFilter {
  all,
  pending,
  inProgress,
  completed,
  overdue,
  today,
  highPriority,
}

// -----------------------------------------------------------------------------
// TASK PROVIDER
// -----------------------------------------------------------------------------

/// Manages tasks for the currently authenticated local Kutty user.
///
/// Uses TasksService for all database operations.
/// The provider does not own or close the shared AppDatabase instance.
class TasksProvider extends ChangeNotifier {
  TasksProvider({
    required TasksService service,
    required int userId,
  })  : _service = service,
        _userId = userId {
    if (_userId <= 0) {
      throw ArgumentError('User ID must be greater than zero.');
    }
  }

  final TasksService _service;

  int _userId;

  final List<TaskModel> _tasks = [];

  TasksLoadStatus _loadStatus = TasksLoadStatus.initial;
  TasksFilter _selectedFilter = TasksFilter.all;

  String _searchQuery = '';

  String? _errorMessage;

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isSaving = false;

  int _loadGeneration = 0;

  final Set<int> _updatingTaskIds = {};

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  int get userId => _userId;

  TasksLoadStatus get loadStatus => _loadStatus;

  TasksFilter get selectedFilter => _selectedFilter;

  String get searchQuery => _searchQuery;

  String? get errorMessage => _errorMessage;

  bool get isInitialized => _isInitialized;

  bool get isLoading => _loadStatus == TasksLoadStatus.loading;

  bool get isRefreshing => _loadStatus == TasksLoadStatus.refreshing;

  bool get isSaving => _isSaving;

  bool get isUpdating => _updatingTaskIds.isNotEmpty;

  bool get hasError => _errorMessage != null;

  bool get hasTasks => _tasks.isNotEmpty;

  bool get hasSearchQuery => _searchQuery.trim().isNotEmpty;

  List<TaskModel> get tasks => List.unmodifiable(_tasks);

  int get totalTasks => _tasks.length;

  int get pendingCount =>
      _tasks.where((task) => task.isPending).length;

  int get inProgressCount =>
      _tasks.where((task) => task.isInProgress).length;

  int get completedCount =>
      _tasks.where((task) => task.isCompleted).length;

  int get overdueCount =>
      _tasks.where((task) => task.isOverdue).length;

  int get todayCount =>
      _tasks.where((task) => task.isDueToday).length;

  int get highPriorityCount => _tasks.where(
        (task) => task.priority == TaskPriority.high,
  ).length;

  bool get hasPendingTasks => pendingCount > 0;

  bool get hasCompletedTasks => completedCount > 0;

  bool get hasOverdueTasks => overdueCount > 0;

  // ---------------------------------------------------------------------------
  // FILTERED TASKS
  // ---------------------------------------------------------------------------

  List<TaskModel> get filteredTasks {
    final query = _searchQuery.trim().toLowerCase();

    final result = _tasks.where((task) {
      if (!_matchesFilter(task)) return false;

      if (query.isEmpty) return true;

      final titleMatches = task.title.toLowerCase().contains(query);

      final descriptionMatches =
          task.description?.toLowerCase().contains(query) ?? false;

      final priorityMatches =
      task.priorityLabel.toLowerCase().contains(query);

      final statusMatches =
      task.statusLabel.toLowerCase().contains(query);

      return titleMatches ||
          descriptionMatches ||
          priorityMatches ||
          statusMatches;
    }).toList();

    result.sort(_compareTasks);

    return List.unmodifiable(result);
  }

  bool get hasFilteredTasks => filteredTasks.isNotEmpty;

  bool _matchesFilter(TaskModel task) {
    switch (_selectedFilter) {
      case TasksFilter.all:
        return true;

      case TasksFilter.pending:
        return task.isPending;

      case TasksFilter.inProgress:
        return task.isInProgress;

      case TasksFilter.completed:
        return task.isCompleted;

      case TasksFilter.overdue:
        return task.isOverdue;

      case TasksFilter.today:
        return task.isDueToday;

      case TasksFilter.highPriority:
        return task.priority == TaskPriority.high;
    }
  }

  // ---------------------------------------------------------------------------
  // SORTING
  // ---------------------------------------------------------------------------

  int _compareTasks(TaskModel first, TaskModel second) {
    // Pending and in-progress tasks appear before completed tasks.
    if (first.isCompleted != second.isCompleted) {
      return first.isCompleted ? 1 : -1;
    }

    // Overdue tasks appear first.
    if (first.isOverdue != second.isOverdue) {
      return first.isOverdue ? -1 : 1;
    }

    // Higher priority appears first.
    final priorityComparison =
    _priorityRank(second.priority).compareTo(
      _priorityRank(first.priority),
    );

    if (priorityComparison != 0) {
      return priorityComparison;
    }

    // Tasks with due dates appear before tasks without due dates.
    if (first.dueAt == null && second.dueAt != null) {
      return 1;
    }

    if (first.dueAt != null && second.dueAt == null) {
      return -1;
    }

    if (first.dueAt != null && second.dueAt != null) {
      final dueComparison = first.dueAt!.compareTo(second.dueAt!);

      if (dueComparison != 0) {
        return dueComparison;
      }
    }

    return second.createdAt.compareTo(first.createdAt);
  }

  int _priorityRank(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.low:
        return 1;
      case TaskPriority.medium:
        return 2;
      case TaskPriority.high:
        return 3;
    }
  }

  // ---------------------------------------------------------------------------
  // INITIALIZATION
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    if (_isInitialized || _isDisposed) return;

    await loadTasks();
  }

  // ---------------------------------------------------------------------------
  // LOAD TASKS
  // ---------------------------------------------------------------------------

  Future<void> loadTasks({bool refresh = false}) async {
    if (_isDisposed) return;

    if (isLoading || isRefreshing) return;

    final generation = ++_loadGeneration;
    final requestedUserId = _userId;

    _loadStatus = refresh
        ? TasksLoadStatus.refreshing
        : TasksLoadStatus.loading;

    _errorMessage = null;
    _notify();

    try {
      final result = await _service.getTasks(
        userId: requestedUserId,
      );

      if (!_isCurrentRequest(generation, requestedUserId)) {
        return;
      }

      _tasks
        ..clear()
        ..addAll(
          result.where(
                (task) =>
            task.userId == requestedUserId &&
                task.isValid &&
                !task.isDeleted,
          ),
        );

      _tasks.sort(_compareTasks);

      _isInitialized = true;
      _loadStatus = TasksLoadStatus.loaded;
      _errorMessage = null;
    } catch (error, stackTrace) {
      if (!_isCurrentRequest(generation, requestedUserId)) {
        return;
      }

      _errorMessage = 'Unable to load tasks: $error';

      _loadStatus = _tasks.isEmpty
          ? TasksLoadStatus.error
          : TasksLoadStatus.loaded;

      debugPrint('TasksProvider load error: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    _notify();
  }

  Future<void> refreshTasks() async {
    await loadTasks(refresh: true);
  }

  bool _isCurrentRequest(int generation, int requestedUserId) {
    return !_isDisposed &&
        generation == _loadGeneration &&
        requestedUserId == _userId;
  }

  // ---------------------------------------------------------------------------
  // CREATE TASK
  // ---------------------------------------------------------------------------

  /// Creates a task using a TaskModel.
  ///
  /// Returns the saved task, or null if creation fails.
  Future<TaskModel?> createTask(TaskModel task) async {
    if (_isDisposed) return null;

    if (task.userId != _userId) {
      _setError('This task does not belong to the current user.');
      return null;
    }

    if (task.title.trim().isEmpty) {
      _setError('Please enter a task title.');
      return null;
    }

    _isSaving = true;
    _errorMessage = null;
    _notify();

    try {
      final savedTask = await _service.insertTask(task);

      if (_isDisposed || savedTask.userId != _userId) {
        return null;
      }

      _tasks.removeWhere((item) => item.id == savedTask.id);
      _tasks.add(savedTask);
      _tasks.sort(_compareTasks);

      _isInitialized = true;
      _loadStatus = TasksLoadStatus.loaded;
      _errorMessage = null;

      return savedTask;
    } catch (error, stackTrace) {
      _setError('Unable to create task: $error');

      debugPrint('TasksProvider create error: $error');
      debugPrintStack(stackTrace: stackTrace);

      return null;
    } finally {
      _isSaving = false;
      _notify();
    }
  }

  /// Convenience method for creating a task without manually constructing
  /// a TaskModel in the screen.
  Future<TaskModel?> addTask({
    required String title,
    String? description,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueAt,
  }) async {
    final now = DateTime.now();

    final task = TaskModel(
      userId: _userId,
      title: title.trim(),
      description: _normalizeDescription(description),
      priority: priority,
      status: TaskStatus.pending,
      dueAt: dueAt,
      createdAt: now,
      updatedAt: now,
    );

    return createTask(task);
  }

  // ---------------------------------------------------------------------------
  // UPDATE TASK
  // ---------------------------------------------------------------------------

  Future<bool> updateTask(TaskModel task) async {
    if (_isDisposed) return false;

    final taskId = task.id;

    if (taskId == null) {
      _setError('Task ID is missing.');
      return false;
    }

    if (task.userId != _userId) {
      _setError('This task does not belong to the current user.');
      return false;
    }

    if (task.title.trim().isEmpty) {
      _setError('Please enter a task title.');
      return false;
    }

    if (_updatingTaskIds.contains(taskId)) return false;

    _updatingTaskIds.add(taskId);
    _errorMessage = null;
    _notify();

    try {
      final updated = await _service.updateTask(
        task.copyWith(
          title: task.title.trim(),
          description: _normalizeDescription(task.description),
          updatedAt: DateTime.now(),
        ),
      );

      if (_isDisposed) return false;

      if (!updated) {
        _setError('Task could not be found or updated.');
        return false;
      }

      await _replaceTaskFromDatabase(taskId);

      return true;
    } catch (error, stackTrace) {
      _setError('Unable to update task: $error');

      debugPrint('TasksProvider update error: $error');
      debugPrintStack(stackTrace: stackTrace);

      return false;
    } finally {
      _updatingTaskIds.remove(taskId);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // TASK STATUS
  // ---------------------------------------------------------------------------

  Future<bool> completeTask(int taskId) async {
    return _runTaskAction(
      taskId: taskId,
      action: () => _service.completeTask(
        userId: _userId,
        taskId: taskId,
      ),
      failureMessage: 'Unable to complete task.',
    );
  }

  Future<bool> reopenTask(int taskId) async {
    return _runTaskAction(
      taskId: taskId,
      action: () => _service.reopenTask(
        userId: _userId,
        taskId: taskId,
      ),
      failureMessage: 'Unable to reopen task.',
    );
  }

  Future<bool> startTask(int taskId) async {
    return _runTaskAction(
      taskId: taskId,
      action: () => _service.startTask(
        userId: _userId,
        taskId: taskId,
      ),
      failureMessage: 'Unable to start task.',
    );
  }

  Future<bool> _runTaskAction({
    required int taskId,
    required Future<bool> Function() action,
    required String failureMessage,
  }) async {
    if (_isDisposed) return false;

    if (taskId <= 0) {
      _setError('Invalid task ID.');
      return false;
    }

    if (_updatingTaskIds.contains(taskId)) return false;

    _updatingTaskIds.add(taskId);
    _errorMessage = null;
    _notify();

    try {
      final success = await action();

      if (_isDisposed) return false;

      if (!success) {
        _setError(failureMessage);
        return false;
      }

      await _replaceTaskFromDatabase(taskId);

      return true;
    } catch (error, stackTrace) {
      _setError('$failureMessage $error');

      debugPrint('TasksProvider task action error: $error');
      debugPrintStack(stackTrace: stackTrace);

      return false;
    } finally {
      _updatingTaskIds.remove(taskId);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // DELETE TASK
  // ---------------------------------------------------------------------------

  /// Soft-deletes a task.
  Future<bool> deleteTask(int taskId) async {
    if (_isDisposed) return false;

    if (taskId <= 0) {
      _setError('Invalid task ID.');
      return false;
    }

    if (_updatingTaskIds.contains(taskId)) return false;

    _updatingTaskIds.add(taskId);
    _errorMessage = null;
    _notify();

    try {
      final deleted = await _service.deleteTask(
        userId: _userId,
        taskId: taskId,
      );

      if (_isDisposed) return false;

      if (!deleted) {
        _setError('Unable to delete task.');
        return false;
      }

      _tasks.removeWhere((task) => task.id == taskId);
      _errorMessage = null;

      return true;
    } catch (error, stackTrace) {
      _setError('Unable to delete task: $error');

      debugPrint('TasksProvider delete error: $error');
      debugPrintStack(stackTrace: stackTrace);

      return false;
    } finally {
      _updatingTaskIds.remove(taskId);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // RESTORE TASK
  // ---------------------------------------------------------------------------

  Future<bool> restoreTask(int taskId) async {
    if (_isDisposed) return false;

    if (taskId <= 0) {
      _setError('Invalid task ID.');
      return false;
    }

    if (_updatingTaskIds.contains(taskId)) return false;

    _updatingTaskIds.add(taskId);
    _errorMessage = null;
    _notify();

    try {
      final restored = await _service.restoreTask(
        userId: _userId,
        taskId: taskId,
      );

      if (_isDisposed) return false;

      if (!restored) {
        _setError('Unable to restore task.');
        return false;
      }

      await _replaceTaskFromDatabase(taskId);

      return true;
    } catch (error, stackTrace) {
      _setError('Unable to restore task: $error');

      debugPrint('TasksProvider restore error: $error');
      debugPrintStack(stackTrace: stackTrace);

      return false;
    } finally {
      _updatingTaskIds.remove(taskId);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // RELOAD ONE TASK
  // ---------------------------------------------------------------------------

  Future<void> _replaceTaskFromDatabase(int taskId) async {
    if (_isDisposed) return;

    final task = await _service.getTask(
      userId: _userId,
      taskId: taskId,
    );

    if (_isDisposed) return;

    _tasks.removeWhere((item) => item.id == taskId);

    if (task != null && !task.isDeleted && task.userId == _userId) {
      _tasks.add(task);
    }

    _tasks.sort(_compareTasks);
    _errorMessage = null;
    _loadStatus = TasksLoadStatus.loaded;
    _isInitialized = true;

    _notify();
  }

  // ---------------------------------------------------------------------------
  // FILTER AND SEARCH
  // ---------------------------------------------------------------------------

  void setFilter(TasksFilter filter) {
    if (_isDisposed || _selectedFilter == filter) return;

    _selectedFilter = filter;
    _notify();
  }

  void setSearchQuery(String query) {
    if (_isDisposed || _searchQuery == query) return;

    _searchQuery = query;
    _notify();
  }

  void clearSearch() {
    setSearchQuery('');
  }

  void clearFilter() {
    setFilter(TasksFilter.all);
  }

  void resetFilters() {
    if (_isDisposed) return;

    _selectedFilter = TasksFilter.all;
    _searchQuery = '';
    _notify();
  }

  // ---------------------------------------------------------------------------
  // TASK LOOKUP
  // ---------------------------------------------------------------------------

  TaskModel? getTaskById(int taskId) {
    try {
      return _tasks.firstWhere(
            (task) => task.id == taskId,
      );
    } catch (_) {
      return null;
    }
  }

  bool isTaskUpdating(int taskId) {
    return _updatingTaskIds.contains(taskId);
  }

  // ---------------------------------------------------------------------------
  // USER CHANGE
  // ---------------------------------------------------------------------------

  /// Switches the provider to another local user.
  ///
  /// Existing tasks are cleared before loading the new user's tasks.
  /// This prevents data from one account appearing in another account.
  Future<void> changeUser(int newUserId) async {
    if (newUserId <= 0) {
      throw ArgumentError('User ID must be greater than zero.');
    }

    if (_isDisposed || newUserId == _userId) return;

    _loadGeneration++;

    _userId = newUserId;

    _tasks.clear();
    _updatingTaskIds.clear();

    _selectedFilter = TasksFilter.all;
    _searchQuery = '';

    _isInitialized = false;
    _errorMessage = null;
    _loadStatus = TasksLoadStatus.initial;

    _notify();

    await loadTasks();
  }

  // ---------------------------------------------------------------------------
  // ERROR HANDLING
  // ---------------------------------------------------------------------------

  void clearError() {
    if (_isDisposed || _errorMessage == null) return;

    _errorMessage = null;

    if (_loadStatus == TasksLoadStatus.error) {
      _loadStatus = TasksLoadStatus.initial;
    }

    _notify();
  }

  void _setError(String message) {
    if (_isDisposed) return;

    _errorMessage = message;
    _notify();
  }

  String? _normalizeDescription(String? description) {
    final value = description?.trim();

    if (value == null || value.isEmpty) {
      return null;
    }

    return value;
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // DISPOSE
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    _tasks.clear();
    _updatingTaskIds.clear();

    // The shared AppDatabase is owned by DatabaseProvider.
    // Do not close it from this provider.

    super.dispose();
  }
}
