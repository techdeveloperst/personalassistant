import 'dart:convert';

import 'routine_action_model.dart';

/// Routine execution status.
abstract final class RoutineModelStatus {
  static const String active = 'active';
  static const String inactive = 'inactive';
  static const String running = 'running';
  static const String paused = 'paused';
  static const String completed = 'completed';
  static const String failed = 'failed';
  static const String archived = 'archived';

  static const Set<String> values = {
    active,
    inactive,
    running,
    paused,
    completed,
    failed,
    archived,
  };

  static bool isValid(String value) => values.contains(value);
}

/// Routine trigger type.
abstract final class RoutineTriggerType {
  static const String manual = 'manual';
  static const String scheduled = 'scheduled';
  static const String voice = 'voice';
  static const String event = 'event';
  static const String location = 'location';

  static const Set<String> values = {
    manual,
    scheduled,
    voice,
    event,
    location,
  };

  static bool isValid(String value) => values.contains(value);
}

/// Routine repeat frequency.
abstract final class RoutineRepeatType {
  static const String none = 'none';
  static const String daily = 'daily';
  static const String weekly = 'weekly';
  static const String monthly = 'monthly';
  static const String weekdays = 'weekdays';
  static const String weekends = 'weekends';
  static const String custom = 'custom';

  static const Set<String> values = {
    none,
    daily,
    weekly,
    monthly,
    weekdays,
    weekends,
    custom,
  };

  static bool isValid(String value) => values.contains(value);
}

/// Immutable domain model for a Kutty routine.
///
/// A routine contains ordered RoutineActionModel objects.
///
/// This model describes the routine configuration. It does not execute
/// routine actions or bypass Android permissions.
class RoutineModel {
  RoutineModel({
    this.id,
    required this.userId,
    required this.name,
    this.description,
    this.category = 'general',
    this.iconKey,
    this.colorValue,
    this.status = RoutineModelStatus.active,
    this.triggerType = RoutineTriggerType.manual,
    this.triggerPhrase,
    this.isEnabled = true,
    this.isFavorite = false,
    this.isPinned = false,
    this.askBeforeExecution = false,
    this.requiresUnlockedDevice = false,
    this.stopOnFailure = true,
    this.allowParallelExecution = false,
    this.repeatType = RoutineRepeatType.none,
    List<int> repeatDays = const [],
    this.scheduledTime,
    this.startDate,
    this.endDate,
    this.lastExecutedAt,
    this.nextExecutionAt,
    this.lastExecutionStatus,
    this.lastExecutionError,
    this.executionCount = 0,
    this.successCount = 0,
    this.failureCount = 0,
    this.totalDurationMilliseconds = 0,
    List<RoutineActionModel> actions = const [],
    this.triggerConfigJson,
    this.metadataJson,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.deletedAt,
  })  : actions = List.unmodifiable(
    List<RoutineActionModel>.of(actions)
      ..sort((a, b) => a.actionOrder.compareTo(b.actionOrder)),
  ),
        repeatDays = List.unmodifiable(
          repeatDays.toSet().toList()..sort(),
        ),
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  // ---------------------------------------------------------------------------
  // Identity
  // ---------------------------------------------------------------------------

  final int? id;

  /// Local user ID. Routines belong to individual local accounts.
  final int userId;

  // ---------------------------------------------------------------------------
  // Basic information
  // ---------------------------------------------------------------------------

  final String name;
  final String? description;
  final String category;
  final String? iconKey;

  /// Optional ARGB integer color value.
  final int? colorValue;

  // ---------------------------------------------------------------------------
  // Status and activation
  // ---------------------------------------------------------------------------

  final String status;
  final bool isEnabled;
  final bool isFavorite;
  final bool isPinned;

  // ---------------------------------------------------------------------------
  // Trigger configuration
  // ---------------------------------------------------------------------------

  final String triggerType;
  final String? triggerPhrase;

  /// Optional trigger-specific configuration.
  final String? triggerConfigJson;

  // ---------------------------------------------------------------------------
  // Execution configuration
  // ---------------------------------------------------------------------------

  final bool askBeforeExecution;
  final bool requiresUnlockedDevice;
  final bool stopOnFailure;
  final bool allowParallelExecution;

  // ---------------------------------------------------------------------------
  // Scheduling
  // ---------------------------------------------------------------------------

  final String repeatType;

  /// Weekdays use Dart DateTime weekday values:
  /// Monday = 1, Sunday = 7.
  final List<int> repeatDays;

  /// Scheduled local clock time in HH:mm format.
  final String? scheduledTime;

  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? nextExecutionAt;

  // ---------------------------------------------------------------------------
  // Execution history
  // ---------------------------------------------------------------------------

  final DateTime? lastExecutedAt;
  final String? lastExecutionStatus;
  final String? lastExecutionError;

  final int executionCount;
  final int successCount;
  final int failureCount;
  final int totalDurationMilliseconds;

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  final List<RoutineActionModel> actions;

  // ---------------------------------------------------------------------------
  // Metadata and timestamps
  // ---------------------------------------------------------------------------

  final String? metadataJson;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  // ---------------------------------------------------------------------------
  // Basic getters
  // ---------------------------------------------------------------------------

  bool get hasId => id != null && id! > 0;

  bool get hasDescription =>
      description != null && description!.trim().isNotEmpty;

  bool get hasTriggerPhrase =>
      triggerPhrase != null && triggerPhrase!.trim().isNotEmpty;

  bool get hasIcon => iconKey != null && iconKey!.trim().isNotEmpty;

  bool get hasTriggerConfig =>
      triggerConfigJson != null &&
          triggerConfigJson!.trim().isNotEmpty;

  bool get hasMetadata =>
      metadataJson != null && metadataJson!.trim().isNotEmpty;

  bool get isDeleted => deletedAt != null;

  bool get isActive =>
      isEnabled &&
          !isDeleted &&
          status == RoutineModelStatus.active;

  bool get isRunning => status == RoutineModelStatus.running;

  bool get isPaused => status == RoutineModelStatus.paused;

  bool get isArchived => status == RoutineModelStatus.archived;

  bool get isManual =>
      triggerType == RoutineTriggerType.manual;

  bool get isScheduled =>
      triggerType == RoutineTriggerType.scheduled;

  bool get isVoiceTriggered =>
      triggerType == RoutineTriggerType.voice;

  bool get isEventTriggered =>
      triggerType == RoutineTriggerType.event;

  bool get isLocationTriggered =>
      triggerType == RoutineTriggerType.location;

  bool get repeats => repeatType != RoutineRepeatType.none;

  bool get hasSchedule => scheduledTime != null;

  // ---------------------------------------------------------------------------
  // Action getters
  // ---------------------------------------------------------------------------

  int get totalActions => actions.length;

  int get enabledActionCount =>
      actions.where((action) => action.isEnabled && !action.isDeleted).length;

  int get disabledActionCount =>
      actions.where((action) => !action.isEnabled).length;

  int get optionalActionCount =>
      actions.where((action) => action.isOptional).length;

  int get confirmationRequiredActionCount =>
      actions.where((action) => action.requiresConfirmation).length;

  int get executableActionCount =>
      actions.where((action) => action.isExecutable).length;

  bool get hasActions => actions.isNotEmpty;

  bool get hasEnabledActions => enabledActionCount > 0;

  List<RoutineActionModel> get enabledActions =>
      List.unmodifiable(
        actions
            .where((action) => action.isEnabled && !action.isDeleted)
            .toList()
          ..sort(
                (a, b) => a.actionOrder.compareTo(b.actionOrder),
          ),
      );

  // ---------------------------------------------------------------------------
  // Execution statistics
  // ---------------------------------------------------------------------------

  double get successRate {
    if (executionCount == 0) return 0;

    return successCount / executionCount;
  }

  double get failureRate {
    if (executionCount == 0) return 0;

    return failureCount / executionCount;
  }

  int get averageDurationMilliseconds {
    if (executionCount == 0) return 0;

    return totalDurationMilliseconds ~/ executionCount;
  }

  bool get hasBeenExecuted => executionCount > 0;

  bool get hasExecutionError =>
      lastExecutionError != null &&
          lastExecutionError!.trim().isNotEmpty;

  // ---------------------------------------------------------------------------
  // JSON getters
  // ---------------------------------------------------------------------------

  Map<String, dynamic>? get triggerConfig {
    return _decodeOptionalMap(triggerConfigJson);
  }

  Map<String, dynamic>? get metadata {
    return _decodeOptionalMap(metadataJson);
  }

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  bool get hasValidIdentity =>
      userId > 0 && name.trim().isNotEmpty;

  bool get hasValidStatus =>
      RoutineModelStatus.isValid(status);

  bool get hasValidTrigger =>
      RoutineTriggerType.isValid(triggerType);

  bool get hasValidRepeatType =>
      RoutineRepeatType.isValid(repeatType);

  bool get hasValidRepeatDays =>
      repeatDays.every((day) => day >= 1 && day <= 7);

  bool get hasValidScheduledTime {
    if (scheduledTime == null || scheduledTime!.isEmpty) {
      return !isScheduled;
    }

    return RegExp(r'^([01]\d|2[0-3]):[0-5]\d$')
        .hasMatch(scheduledTime!);
  }

  bool get hasValidDates {
    if (startDate == null || endDate == null) return true;

    return !endDate!.isBefore(startDate!);
  }

  bool get hasValidStatistics =>
      executionCount >= 0 &&
          successCount >= 0 &&
          failureCount >= 0 &&
          totalDurationMilliseconds >= 0 &&
          successCount + failureCount <= executionCount;

  bool get hasValidJson =>
      _isValidOptionalJsonMap(triggerConfigJson) &&
          _isValidOptionalJsonMap(metadataJson);

  /// Validate the routine and its child actions.
  List<String> validate() {
    final errors = <String>[];

    if (userId <= 0) {
      errors.add('User ID must be greater than zero.');
    }

    if (name.trim().isEmpty) {
      errors.add('Routine name is required.');
    }

    if (category.trim().isEmpty) {
      errors.add('Routine category is required.');
    }

    if (!hasValidStatus) {
      errors.add('Routine status is invalid.');
    }

    if (!hasValidTrigger) {
      errors.add('Routine trigger type is invalid.');
    }

    if (!hasValidRepeatType) {
      errors.add('Routine repeat type is invalid.');
    }

    if (!hasValidRepeatDays) {
      errors.add('Repeat days must be between 1 and 7.');
    }

    if (!hasValidScheduledTime) {
      errors.add('Scheduled time must use HH:mm format.');
    }

    if (!hasValidDates) {
      errors.add('End date cannot be earlier than start date.');
    }

    if (!hasValidStatistics) {
      errors.add('Routine execution statistics are invalid.');
    }

    if (!hasValidJson) {
      errors.add('Routine configuration contains invalid JSON.');
    }

    if (isVoiceTriggered && !hasTriggerPhrase) {
      errors.add('A voice-triggered routine requires a trigger phrase.');
    }

    if (isScheduled && !hasSchedule) {
      errors.add('A scheduled routine requires a scheduled time.');
    }

    final seenOrders = <int>{};

    for (final action in actions) {
      if (action.routineId != 0 &&
          hasId &&
          action.routineId != id) {
        errors.add(
          'Action ${action.actionName} belongs to another routine.',
        );
      }

      if (!seenOrders.add(action.actionOrder)) {
        errors.add(
          'Duplicate action order: ${action.actionOrder}.',
        );
      }

      for (final error in action.validate()) {
        errors.add('${action.actionName}: $error');
      }
    }

    return List.unmodifiable(errors);
  }

  // ---------------------------------------------------------------------------
  // Action lookup
  // ---------------------------------------------------------------------------

  RoutineActionModel? getActionById(int actionId) {
    for (final action in actions) {
      if (action.id == actionId) return action;
    }

    return null;
  }

  RoutineActionModel? getActionByOrder(int order) {
    for (final action in actions) {
      if (action.actionOrder == order) return action;
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Copy
  // ---------------------------------------------------------------------------

  RoutineModel copyWith({
    int? id,
    bool clearId = false,
    int? userId,
    String? name,
    String? description,
    bool clearDescription = false,
    String? category,
    String? iconKey,
    bool clearIconKey = false,
    int? colorValue,
    bool clearColorValue = false,
    String? status,
    bool? isEnabled,
    bool? isFavorite,
    bool? isPinned,
    String? triggerType,
    String? triggerPhrase,
    bool clearTriggerPhrase = false,
    String? triggerConfigJson,
    bool clearTriggerConfig = false,
    bool? askBeforeExecution,
    bool? requiresUnlockedDevice,
    bool? stopOnFailure,
    bool? allowParallelExecution,
    String? repeatType,
    List<int>? repeatDays,
    String? scheduledTime,
    bool clearScheduledTime = false,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
    DateTime? lastExecutedAt,
    bool clearLastExecutedAt = false,
    DateTime? nextExecutionAt,
    bool clearNextExecutionAt = false,
    String? lastExecutionStatus,
    bool clearLastExecutionStatus = false,
    String? lastExecutionError,
    bool clearLastExecutionError = false,
    int? executionCount,
    int? successCount,
    int? failureCount,
    int? totalDurationMilliseconds,
    List<RoutineActionModel>? actions,
    String? metadataJson,
    bool clearMetadata = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return RoutineModel(
      id: clearId ? null : id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      description: clearDescription
          ? null
          : description ?? this.description,
      category: category ?? this.category,
      iconKey: clearIconKey ? null : iconKey ?? this.iconKey,
      colorValue: clearColorValue
          ? null
          : colorValue ?? this.colorValue,
      status: status ?? this.status,
      isEnabled: isEnabled ?? this.isEnabled,
      isFavorite: isFavorite ?? this.isFavorite,
      isPinned: isPinned ?? this.isPinned,
      triggerType: triggerType ?? this.triggerType,
      triggerPhrase: clearTriggerPhrase
          ? null
          : triggerPhrase ?? this.triggerPhrase,
      triggerConfigJson: clearTriggerConfig
          ? null
          : triggerConfigJson ?? this.triggerConfigJson,
      askBeforeExecution:
      askBeforeExecution ?? this.askBeforeExecution,
      requiresUnlockedDevice:
      requiresUnlockedDevice ?? this.requiresUnlockedDevice,
      stopOnFailure: stopOnFailure ?? this.stopOnFailure,
      allowParallelExecution:
      allowParallelExecution ?? this.allowParallelExecution,
      repeatType: repeatType ?? this.repeatType,
      repeatDays: repeatDays ?? this.repeatDays,
      scheduledTime: clearScheduledTime
          ? null
          : scheduledTime ?? this.scheduledTime,
      startDate: clearStartDate ? null : startDate ?? this.startDate,
      endDate: clearEndDate ? null : endDate ?? this.endDate,
      lastExecutedAt: clearLastExecutedAt
          ? null
          : lastExecutedAt ?? this.lastExecutedAt,
      nextExecutionAt: clearNextExecutionAt
          ? null
          : nextExecutionAt ?? this.nextExecutionAt,
      lastExecutionStatus: clearLastExecutionStatus
          ? null
          : lastExecutionStatus ?? this.lastExecutionStatus,
      lastExecutionError: clearLastExecutionError
          ? null
          : lastExecutionError ?? this.lastExecutionError,
      executionCount: executionCount ?? this.executionCount,
      successCount: successCount ?? this.successCount,
      failureCount: failureCount ?? this.failureCount,
      totalDurationMilliseconds:
      totalDurationMilliseconds ?? this.totalDurationMilliseconds,
      actions: actions ?? this.actions,
      metadataJson: clearMetadata
          ? null
          : metadataJson ?? this.metadataJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // Serialization
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toMap({
    bool includeActions = true,
  }) {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'description': description,
      'category': category,
      'icon_key': iconKey,
      'color_value': colorValue,
      'status': status,
      'trigger_type': triggerType,
      'trigger_phrase': triggerPhrase,
      'is_enabled': isEnabled,
      'is_favorite': isFavorite,
      'is_pinned': isPinned,
      'ask_before_execution': askBeforeExecution,
      'requires_unlocked_device': requiresUnlockedDevice,
      'stop_on_failure': stopOnFailure,
      'allow_parallel_execution': allowParallelExecution,
      'repeat_type': repeatType,
      'repeat_days': jsonEncode(repeatDays),
      'scheduled_time': scheduledTime,
      'start_date': startDate?.toUtc().millisecondsSinceEpoch,
      'end_date': endDate?.toUtc().millisecondsSinceEpoch,
      'last_executed_at':
      lastExecutedAt?.toUtc().millisecondsSinceEpoch,
      'next_execution_at':
      nextExecutionAt?.toUtc().millisecondsSinceEpoch,
      'last_execution_status': lastExecutionStatus,
      'last_execution_error': lastExecutionError,
      'execution_count': executionCount,
      'success_count': successCount,
      'failure_count': failureCount,
      'total_duration_ms': totalDurationMilliseconds,
      'trigger_config_json': triggerConfigJson,
      'metadata_json': metadataJson,
      'created_at': createdAt.toUtc().millisecondsSinceEpoch,
      'updated_at': updatedAt.toUtc().millisecondsSinceEpoch,
      'deleted_at': deletedAt?.toUtc().millisecondsSinceEpoch,
      if (includeActions)
        'actions': actions.map((action) => action.toMap()).toList(),
    };
  }

  factory RoutineModel.fromMap(Map<String, dynamic> map) {
    final rawActions = map['actions'];
    final parsedActions = <RoutineActionModel>[];

    if (rawActions is List) {
      for (final item in rawActions) {
        if (item is RoutineActionModel) {
          parsedActions.add(item);
        } else if (item is Map) {
          parsedActions.add(
            RoutineActionModel.fromMap(
              Map<String, dynamic>.from(item),
            ),
          );
        }
      }
    }

    return RoutineModel(
      id: _readNullableInt(map['id']),
      userId: _readInt(map['user_id']),
      name: _readString(map['name']),
      description: _readNullableString(map['description']),
      category: _readString(map['category'], fallback: 'general'),
      iconKey: _readNullableString(map['icon_key']),
      colorValue: _readNullableInt(map['color_value']),
      status: _readString(
        map['status'],
        fallback: RoutineModelStatus.active,
      ),
      triggerType: _readString(
        map['trigger_type'],
        fallback: RoutineTriggerType.manual,
      ),
      triggerPhrase: _readNullableString(map['trigger_phrase']),
      isEnabled: _readBool(map['is_enabled'], fallback: true),
      isFavorite: _readBool(map['is_favorite']),
      isPinned: _readBool(map['is_pinned']),
      askBeforeExecution: _readBool(map['ask_before_execution']),
      requiresUnlockedDevice:
      _readBool(map['requires_unlocked_device']),
      stopOnFailure: _readBool(map['stop_on_failure'], fallback: true),
      allowParallelExecution:
      _readBool(map['allow_parallel_execution']),
      repeatType: _readString(
        map['repeat_type'],
        fallback: RoutineRepeatType.none,
      ),
      repeatDays: _readIntList(map['repeat_days']),
      scheduledTime: _readNullableString(map['scheduled_time']),
      startDate: _readDateTime(map['start_date']),
      endDate: _readDateTime(map['end_date']),
      lastExecutedAt: _readDateTime(map['last_executed_at']),
      nextExecutionAt: _readDateTime(map['next_execution_at']),
      lastExecutionStatus:
      _readNullableString(map['last_execution_status']),
      lastExecutionError:
      _readNullableString(map['last_execution_error']),
      executionCount: _readInt(map['execution_count']),
      successCount: _readInt(map['success_count']),
      failureCount: _readInt(map['failure_count']),
      totalDurationMilliseconds:
      _readInt(map['total_duration_ms']),
      actions: parsedActions,
      triggerConfigJson:
      _readNullableJsonString(map['trigger_config_json']),
      metadataJson:
      _readNullableJsonString(map['metadata_json']),
      createdAt: _readDateTime(map['created_at']),
      updatedAt: _readDateTime(map['updated_at']),
      deletedAt: _readDateTime(map['deleted_at']),
    );
  }

  factory RoutineModel.fromJson(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map) {
      throw const FormatException(
        'Routine JSON must contain an object.',
      );
    }

    return RoutineModel.fromMap(
      Map<String, dynamic>.from(decoded),
    );
  }

  String toJson({bool includeActions = true}) =>
      jsonEncode(toMap(includeActions: includeActions));

  // ---------------------------------------------------------------------------
  // Parsing helpers
  // ---------------------------------------------------------------------------

  static Map<String, dynamic>? _decodeOptionalMap(String? source) {
    if (source == null || source.trim().isEmpty) return null;

    try {
      final value = jsonDecode(source);

      if (value is Map) {
        return Map<String, dynamic>.from(value);
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  static bool _isValidOptionalJsonMap(String? source) {
    if (source == null || source.trim().isEmpty) return true;

    try {
      return jsonDecode(source) is Map;
    } catch (_) {
      return false;
    }
  }

  static String _readString(
      dynamic value, {
        String fallback = '',
      }) {
    if (value == null) return fallback;
    return value.toString();
  }

  static String? _readNullableString(dynamic value) {
    if (value == null) return null;
    return value.toString();
  }

  static String? _readNullableJsonString(dynamic value) {
    if (value == null) return null;

    if (value is String) return value;

    try {
      return jsonEncode(value);
    } catch (_) {
      return null;
    }
  }

  static int _readInt(
      dynamic value, {
        int fallback = 0,
      }) {
    if (value is int) return value;
    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  static int? _readNullableInt(dynamic value) {
    if (value == null) return null;
    return _readInt(value);
  }

  static bool _readBool(
      dynamic value, {
        bool fallback = false,
      }) {
    if (value is bool) return value;
    if (value is num) return value != 0;

    if (value is String) {
      switch (value.toLowerCase().trim()) {
        case 'true':
        case '1':
        case 'yes':
          return true;
        case 'false':
        case '0':
        case 'no':
          return false;
      }
    }

    return fallback;
  }

  static List<int> _readIntList(dynamic value) {
    if (value == null) return const [];

    dynamic decoded = value;

    if (value is String) {
      try {
        decoded = jsonDecode(value);
      } catch (_) {
        return const [];
      }
    }

    if (decoded is! List) return const [];

    return decoded
        .map((item) => _readInt(item, fallback: -1))
        .where((item) => item >= 1 && item <= 7)
        .toSet()
        .toList()
      ..sort();
  }

  static DateTime? _readDateTime(dynamic value) {
    if (value == null) return null;

    if (value is DateTime) return value;

    if (value is int || value is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        (value as num).toInt(),
        isUtc: true,
      ).toLocal();
    }

    if (value is String) {
      final numeric = int.tryParse(value);

      if (numeric != null) {
        return DateTime.fromMillisecondsSinceEpoch(
          numeric,
          isUtc: true,
        ).toLocal();
      }

      return DateTime.tryParse(value);
    }

    return null;
  }
}
