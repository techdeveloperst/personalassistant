
/// Task model for Kutty's Organizer module.
///
/// This model matches the columns in TasksTable:
/// id, user_id, title, description, priority, status,
/// due_at, completed_at, created_at, updated_at, deleted_at.
///
/// All timestamps are stored as UTC Unix epoch milliseconds
/// in the database and represented as DateTime in the app.

enum TaskPriority {
  low,
  medium,
  high,
}

enum TaskStatus {
  pending,
  inProgress,
  completed,
}

class TaskModel {
  /// Database-generated task ID.
  ///
  /// Null when creating a new task.
  final int? id;

  /// ID of the local user who owns this task.
  final int userId;

  final String title;
  final String? description;

  final TaskPriority priority;
  final TaskStatus status;

  /// Optional task deadline.
  final DateTime? dueAt;

  /// Set when the task is marked completed.
  final DateTime? completedAt;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Soft-delete timestamp.
  ///
  /// A non-null value means the task is deleted.
  final DateTime? deletedAt;

  const TaskModel({
    this.id,
    required this.userId,
    required this.title,
    this.description,
    this.priority = TaskPriority.medium,
    this.status = TaskStatus.pending,
    this.dueAt,
    this.completedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  // ---------------------------------------------------------------------------
  // BASIC GETTERS
  // ---------------------------------------------------------------------------

  bool get isPending => status == TaskStatus.pending;

  bool get isInProgress => status == TaskStatus.inProgress;

  bool get isCompleted => status == TaskStatus.completed;

  bool get isDeleted => deletedAt != null;

  bool get hasDescription =>
      description != null && description!.trim().isNotEmpty;

  bool get hasDueDate => dueAt != null;

  bool get isOverdue {
    final deadline = dueAt;

    return !isDeleted &&
        !isCompleted &&
        deadline != null &&
        deadline.isBefore(DateTime.now());
  }

  bool get isDueToday {
    final deadline = dueAt;

    if (deadline == null || isDeleted || isCompleted) {
      return false;
    }

    final now = DateTime.now();

    return deadline.year == now.year &&
        deadline.month == now.month &&
        deadline.day == now.day;
  }

  bool get isDueTomorrow {
    final deadline = dueAt;

    if (deadline == null || isDeleted || isCompleted) {
      return false;
    }

    final tomorrow = DateTime.now().add(const Duration(days: 1));

    return deadline.year == tomorrow.year &&
        deadline.month == tomorrow.month &&
        deadline.day == tomorrow.day;
  }

  String get priorityLabel {
    switch (priority) {
      case TaskPriority.low:
        return 'Low';
      case TaskPriority.medium:
        return 'Medium';
      case TaskPriority.high:
        return 'High';
    }
  }

  String get statusLabel {
    switch (status) {
      case TaskStatus.pending:
        return 'Pending';
      case TaskStatus.inProgress:
        return 'In Progress';
      case TaskStatus.completed:
        return 'Completed';
    }
  }

  String get displayTitle {
    final value = title.trim();
    return value.isEmpty ? 'Untitled task' : value;
  }

  String get displayDescription => description?.trim() ?? '';

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  bool get isValid {
    return userId > 0 &&
        title.trim().isNotEmpty &&
        title.trim().length <= 200 &&
        (description == null || description!.length <= 5000) &&
        (id == null || id! > 0) &&
        (status != TaskStatus.completed || completedAt != null);
  }

  // ---------------------------------------------------------------------------
  // ENUM CONVERSION
  // ---------------------------------------------------------------------------

  static TaskPriority priorityFromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'low':
        return TaskPriority.low;
      case 'high':
        return TaskPriority.high;
      case 'medium':
      default:
        return TaskPriority.medium;
    }
  }

  static TaskStatus statusFromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'in_progress':
      case 'inprogress':
        return TaskStatus.inProgress;
      case 'completed':
        return TaskStatus.completed;
      case 'pending':
      default:
        return TaskStatus.pending;
    }
  }

  static String priorityToString(TaskPriority value) {
    switch (value) {
      case TaskPriority.low:
        return 'low';
      case TaskPriority.medium:
        return 'medium';
      case TaskPriority.high:
        return 'high';
    }
  }

  static String statusToString(TaskStatus value) {
    switch (value) {
      case TaskStatus.pending:
        return 'pending';
      case TaskStatus.inProgress:
        return 'in_progress';
      case TaskStatus.completed:
        return 'completed';
    }
  }

  // ---------------------------------------------------------------------------
  // DATE CONVERSION
  // ---------------------------------------------------------------------------

  static DateTime? _dateFromMilliseconds(dynamic value) {
    if (value == null) return null;

    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(
        value,
        isUtc: true,
      ).toLocal();
    }

    if (value is DateTime) {
      return value.toLocal();
    }

    if (value is String) {
      final milliseconds = int.tryParse(value);

      if (milliseconds != null) {
        return DateTime.fromMillisecondsSinceEpoch(
          milliseconds,
          isUtc: true,
        ).toLocal();
      }

      return DateTime.tryParse(value)?.toLocal();
    }

    return null;
  }

  static int? _dateToMilliseconds(DateTime? value) {
    return value?.toUtc().millisecondsSinceEpoch;
  }

  // ---------------------------------------------------------------------------
  // MAP CONVERSION
  // ---------------------------------------------------------------------------

  /// Creates a TaskModel from a database-style map.
  ///
  /// Expected map keys use the SQLite column names:
  /// user_id, due_at, completed_at, created_at, updated_at,
  /// deleted_at.
  factory TaskModel.fromMap(Map<String, dynamic> map) {
    final createdAt = _dateFromMilliseconds(map['created_at']) ??
        DateTime.now();

    final updatedAt = _dateFromMilliseconds(map['updated_at']) ??
        createdAt;

    return TaskModel(
      id: map['id'] == null ? null : (map['id'] as num).toInt(),
      userId: (map['user_id'] as num).toInt(),
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      priority: priorityFromString(map['priority'] as String?),
      status: statusFromString(map['status'] as String?),
      dueAt: _dateFromMilliseconds(map['due_at']),
      completedAt: _dateFromMilliseconds(map['completed_at']),
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: _dateFromMilliseconds(map['deleted_at']),
    );
  }

  /// Converts this model into a map using the SQLite column names.
  ///
  /// Dates are converted to UTC Unix epoch milliseconds.
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'title': title.trim(),
      'description': description,
      'priority': priorityToString(priority),
      'status': statusToString(status),
      'due_at': _dateToMilliseconds(dueAt),
      'completed_at': _dateToMilliseconds(completedAt),
      'created_at': _dateToMilliseconds(createdAt),
      'updated_at': _dateToMilliseconds(updatedAt),
      'deleted_at': _dateToMilliseconds(deletedAt),
    };
  }

  // ---------------------------------------------------------------------------
  // JSON CONVERSION
  // ---------------------------------------------------------------------------

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    return TaskModel.fromMap(json);
  }

  Map<String, dynamic> toJson() {
    return toMap();
  }

  // ---------------------------------------------------------------------------
  // IMMUTABLE STATE UPDATES
  // ---------------------------------------------------------------------------

  TaskModel copyWith({
    int? id,
    int? userId,
    String? title,
    String? description,
    bool clearDescription = false,
    TaskPriority? priority,
    TaskStatus? status,
    DateTime? dueAt,
    bool clearDueAt = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return TaskModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      description: clearDescription
          ? null
          : description ?? this.description,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      dueAt: clearDueAt ? null : dueAt ?? this.dueAt,
      completedAt: clearCompletedAt
          ? null
          : completedAt ?? this.completedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // TASK ACTIONS
  // ---------------------------------------------------------------------------

  /// Marks the task as completed.
  TaskModel markCompleted() {
    final now = DateTime.now();

    return copyWith(
      status: TaskStatus.completed,
      completedAt: now,
      updatedAt: now,
    );
  }

  /// Reopens a completed task.
  TaskModel reopen() {
    final now = DateTime.now();

    return copyWith(
      status: TaskStatus.pending,
      clearCompletedAt: true,
      updatedAt: now,
    );
  }

  /// Moves the task into progress.
  TaskModel startProgress() {
    final now = DateTime.now();

    return copyWith(
      status: TaskStatus.inProgress,
      clearCompletedAt: true,
      updatedAt: now,
    );
  }

  /// Soft-deletes the task without removing its database row.
  TaskModel softDelete() {
    final now = DateTime.now();

    return copyWith(
      deletedAt: now,
      updatedAt: now,
    );
  }

  /// Restores a soft-deleted task.
  TaskModel restore() {
    final now = DateTime.now();

    return copyWith(
      clearDeletedAt: true,
      updatedAt: now,
    );
  }

  @override
  String toString() {
    return 'TaskModel('
        'id: $id, '
        'userId: $userId, '
        'title: $title, '
        'priority: ${priorityToString(priority)}, '
        'status: ${statusToString(status)}'
        ')';
  }
}
