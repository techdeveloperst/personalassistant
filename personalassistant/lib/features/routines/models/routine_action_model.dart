
import 'dart:convert';

/// Execution states stored for an individual routine action.
abstract final class RoutineActionModelStatus {
  static const String pending = 'pending';
  static const String running = 'running';
  static const String completed = 'completed';
  static const String failed = 'failed';
  static const String skipped = 'skipped';
  static const String cancelled = 'cancelled';

  static const Set<String> values = {
    pending,
    running,
    completed,
    failed,
    skipped,
    cancelled,
  };

  static bool isValid(String value) => values.contains(value);
}

/// Immutable model representing one action inside a Kutty routine.
///
/// This model describes an action. It does not execute it.
///
/// Security:
/// - actionId must identify a registered trusted action.
/// - argumentsJson must be validated against that action's schema.
/// - Never execute arbitrary code stored in argumentsJson.
/// - Recheck permissions, app access, confirmation and device state
///   immediately before execution.
class RoutineActionModel {
  const RoutineActionModel({
    this.id,
    required this.routineId,
    required this.actionOrder,
    required this.actionId,
    required this.actionName,
    this.description,
    this.category = 'general',
    this.argumentsJson = '{}',
    this.isEnabled = true,
    this.isOptional = false,
    this.requiresConfirmation = false,
    this.requiresUnlockedDevice = false,
    this.waitForPreviousAction = true,
    this.delayBeforeMs = 0,
    this.timeoutMilliseconds = 10000,
    this.isCancellable = true,
    this.stopRoutineOnFailure = true,
    this.conditionJson,
    this.lastExecutionStatus = RoutineActionModelStatus.pending,
    this.lastExecutedAt,
    this.lastExecutionErrorCode,
    this.iconKey,
    this.metadataJson,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  /// Local database row ID.
  final int? id;

  /// Parent routine ID.
  final int routineId;

  /// Position of this action inside the routine.
  /// Actions execute in ascending order.
  final int actionOrder;

  /// Registered action identifier.
  ///
  /// Examples:
  /// device.set_dnd
  /// device.set_volume
  /// app.launch
  /// timer.start
  /// assistant.speak
  final String actionId;

  /// User-visible action name.
  final String actionName;

  /// Optional description.
  final String? description;

  /// Action category.
  ///
  /// Examples: apps, device, communication, organizer,
  /// assistant, timer, routines.
  final String category;

  /// JSON arguments passed to the registered action handler.
  ///
  /// Example: {"packageName":"com.google.android.youtube"}
  final String argumentsJson;

  /// Whether this action is enabled.
  final bool isEnabled;

  /// Whether this action is optional.
  final bool isOptional;

  /// Whether explicit user confirmation is required.
  final bool requiresConfirmation;

  /// Whether the device must be unlocked.
  final bool requiresUnlockedDevice;

  /// Whether execution waits for the previous action.
  final bool waitForPreviousAction;

  /// Delay before execution, in milliseconds.
  final int delayBeforeMs;

  /// Maximum execution time, in milliseconds.
  final int timeoutMilliseconds;

  /// Whether the action can be cancelled while executing.
  final bool isCancellable;

  /// Whether a failure should stop the remaining routine.
  final bool stopRoutineOnFailure;

  /// Optional validated condition definition stored as JSON.
  final String? conditionJson;

  /// Latest execution status.
  final String lastExecutionStatus;

  /// Timestamp of the last execution.
  final DateTime? lastExecutedAt;

  /// Machine-readable last execution error code.
  final String? lastExecutionErrorCode;

  /// Optional icon identifier.
  final String? iconKey;

  /// Optional extra metadata stored as JSON.
  final String? metadataJson;

  /// Creation timestamp.
  final DateTime? createdAt;

  /// Last update timestamp.
  final DateTime? updatedAt;

  /// Soft deletion timestamp.
  final DateTime? deletedAt;

  // ---------------------------------------------------------------------------
  // Derived getters
  // ---------------------------------------------------------------------------

  bool get hasId => id != null && id! > 0;

  bool get hasDescription =>
      description != null && description!.trim().isNotEmpty;

  bool get hasIcon => iconKey != null && iconKey!.trim().isNotEmpty;

  bool get hasArguments => arguments.isNotEmpty;

  bool get hasCondition =>
      conditionJson != null && conditionJson!.trim().isNotEmpty;

  bool get hasMetadata =>
      metadataJson != null && metadataJson!.trim().isNotEmpty;

  bool get isPending =>
      lastExecutionStatus == RoutineActionModelStatus.pending;

  bool get isRunning =>
      lastExecutionStatus == RoutineActionModelStatus.running;

  bool get isCompleted =>
      lastExecutionStatus == RoutineActionModelStatus.completed;

  bool get isFailed =>
      lastExecutionStatus == RoutineActionModelStatus.failed;

  bool get isSkipped =>
      lastExecutionStatus == RoutineActionModelStatus.skipped;

  bool get isCancelled =>
      lastExecutionStatus == RoutineActionModelStatus.cancelled;

  bool get isDeleted => deletedAt != null;

  bool get isExecutable =>
      isEnabled && !isDeleted && actionId.trim().isNotEmpty;

  bool get needsConfirmation =>
      requiresConfirmation;

  bool get needsUnlockedDevice =>
      requiresUnlockedDevice;

  bool get hasExecutionError =>
      lastExecutionErrorCode != null &&
          lastExecutionErrorCode!.trim().isNotEmpty;

  /// Safely decoded action arguments.
  ///
  /// Invalid JSON returns an empty map. The action executor must still
  /// validate the arguments against its registered action schema.
  Map<String, dynamic> get arguments {
    return _decodeJsonMap(argumentsJson);
  }

  /// Safely decoded condition.
  Map<String, dynamic>? get condition {
    if (!hasCondition) return null;
    return _decodeNullableJsonMap(conditionJson);
  }

  /// Safely decoded metadata.
  Map<String, dynamic>? get metadata {
    if (!hasMetadata) return null;
    return _decodeNullableJsonMap(metadataJson);
  }

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  bool get hasValidIdentity =>
      routineId > 0 &&
          actionOrder >= 0 &&
          actionId.trim().isNotEmpty &&
          actionName.trim().isNotEmpty;

  bool get hasValidTiming =>
      delayBeforeMs >= 0 &&
          delayBeforeMs <= 300000 &&
          timeoutMilliseconds > 0 &&
          timeoutMilliseconds <= 120000;

  bool get hasValidJson {
    return _isValidJsonMap(argumentsJson) &&
        _isValidOptionalJsonMap(conditionJson) &&
        _isValidOptionalJsonMap(metadataJson);
  }

  bool get hasValidStatus =>
      RoutineActionModelStatus.isValid(lastExecutionStatus);

  /// Basic model validation.
  ///
  /// This does not replace repository validation or trusted action
  /// registry validation.
  List<String> validate() {
    final errors = <String>[];

    if (routineId <= 0) {
      errors.add('Routine ID must be greater than zero.');
    }

    if (actionOrder < 0) {
      errors.add('Action order cannot be negative.');
    }

    if (actionId.trim().isEmpty) {
      errors.add('Action ID is required.');
    }

    if (actionName.trim().isEmpty) {
      errors.add('Action name is required.');
    }

    if (category.trim().isEmpty) {
      errors.add('Action category is required.');
    }

    if (!hasValidTiming) {
      errors.add('Action delay or timeout is outside the allowed range.');
    }

    if (!hasValidJson) {
      errors.add('Action arguments, condition or metadata contain invalid JSON.');
    }

    if (!hasValidStatus) {
      errors.add('Action execution status is invalid.');
    }

    return List.unmodifiable(errors);
  }

  // ---------------------------------------------------------------------------
  // Copy
  // ---------------------------------------------------------------------------

  RoutineActionModel copyWith({
    int? id,
    bool clearId = false,
    int? routineId,
    int? actionOrder,
    String? actionId,
    String? actionName,
    String? description,
    bool clearDescription = false,
    String? category,
    String? argumentsJson,
    bool? isEnabled,
    bool? isOptional,
    bool? requiresConfirmation,
    bool? requiresUnlockedDevice,
    bool? waitForPreviousAction,
    int? delayBeforeMs,
    int? timeoutMilliseconds,
    bool? isCancellable,
    bool? stopRoutineOnFailure,
    String? conditionJson,
    bool clearCondition = false,
    String? lastExecutionStatus,
    DateTime? lastExecutedAt,
    bool clearLastExecutedAt = false,
    String? lastExecutionErrorCode,
    bool clearLastExecutionErrorCode = false,
    String? iconKey,
    bool clearIconKey = false,
    String? metadataJson,
    bool clearMetadata = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return RoutineActionModel(
      id: clearId ? null : id ?? this.id,
      routineId: routineId ?? this.routineId,
      actionOrder: actionOrder ?? this.actionOrder,
      actionId: actionId ?? this.actionId,
      actionName: actionName ?? this.actionName,
      description: clearDescription
          ? null
          : description ?? this.description,
      category: category ?? this.category,
      argumentsJson: argumentsJson ?? this.argumentsJson,
      isEnabled: isEnabled ?? this.isEnabled,
      isOptional: isOptional ?? this.isOptional,
      requiresConfirmation:
      requiresConfirmation ?? this.requiresConfirmation,
      requiresUnlockedDevice:
      requiresUnlockedDevice ?? this.requiresUnlockedDevice,
      waitForPreviousAction:
      waitForPreviousAction ?? this.waitForPreviousAction,
      delayBeforeMs: delayBeforeMs ?? this.delayBeforeMs,
      timeoutMilliseconds:
      timeoutMilliseconds ?? this.timeoutMilliseconds,
      isCancellable: isCancellable ?? this.isCancellable,
      stopRoutineOnFailure:
      stopRoutineOnFailure ?? this.stopRoutineOnFailure,
      conditionJson: clearCondition
          ? null
          : conditionJson ?? this.conditionJson,
      lastExecutionStatus:
      lastExecutionStatus ?? this.lastExecutionStatus,
      lastExecutedAt: clearLastExecutedAt
          ? null
          : lastExecutedAt ?? this.lastExecutedAt,
      lastExecutionErrorCode: clearLastExecutionErrorCode
          ? null
          : lastExecutionErrorCode ?? this.lastExecutionErrorCode,
      iconKey: clearIconKey ? null : iconKey ?? this.iconKey,
      metadataJson: clearMetadata
          ? null
          : metadataJson ?? this.metadataJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt
          ? null
          : deletedAt ?? this.deletedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON serialization
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'routine_id': routineId,
      'action_order': actionOrder,
      'action_id': actionId,
      'action_name': actionName,
      'description': description,
      'category': category,
      'arguments_json': argumentsJson,
      'is_enabled': isEnabled,
      'is_optional': isOptional,
      'requires_confirmation': requiresConfirmation,
      'requires_unlocked_device': requiresUnlockedDevice,
      'wait_for_previous_action': waitForPreviousAction,
      'delay_before_ms': delayBeforeMs,
      'timeout_milliseconds': timeoutMilliseconds,
      'is_cancellable': isCancellable,
      'stop_routine_on_failure': stopRoutineOnFailure,
      'condition_json': conditionJson,
      'last_execution_status': lastExecutionStatus,
      'last_executed_at': lastExecutedAt?.toUtc().millisecondsSinceEpoch,
      'last_execution_error_code': lastExecutionErrorCode,
      'icon_key': iconKey,
      'metadata_json': metadataJson,
      'created_at': createdAt?.toUtc().millisecondsSinceEpoch,
      'updated_at': updatedAt?.toUtc().millisecondsSinceEpoch,
      'deleted_at': deletedAt?.toUtc().millisecondsSinceEpoch,
    };
  }

  factory RoutineActionModel.fromMap(Map<String, dynamic> map) {
    return RoutineActionModel(
      id: _readNullableInt(map['id']),
      routineId: _readInt(map['routine_id']),
      actionOrder: _readInt(map['action_order']),
      actionId: _readString(map['action_id']),
      actionName: _readString(map['action_name']),
      description: _readNullableString(map['description']),
      category: _readString(
        map['category'],
        fallback: 'general',
      ),
      argumentsJson: _readString(
        map['arguments_json'],
        fallback: '{}',
      ),
      isEnabled: _readBool(map['is_enabled'], fallback: true),
      isOptional: _readBool(map['is_optional']),
      requiresConfirmation: _readBool(map['requires_confirmation']),
      requiresUnlockedDevice: _readBool(map['requires_unlocked_device']),
      waitForPreviousAction:
      _readBool(map['wait_for_previous_action'], fallback: true),
      delayBeforeMs: _readInt(map['delay_before_ms']),
      timeoutMilliseconds: _readInt(
        map['timeout_milliseconds'],
        fallback: 10000,
      ),
      isCancellable: _readBool(map['is_cancellable'], fallback: true),
      stopRoutineOnFailure:
      _readBool(map['stop_routine_on_failure'], fallback: true),
      conditionJson: _readNullableString(map['condition_json']),
      lastExecutionStatus: _readString(
        map['last_execution_status'],
        fallback: RoutineActionModelStatus.pending,
      ),
      lastExecutedAt: _readDateTime(map['last_executed_at']),
      lastExecutionErrorCode:
      _readNullableString(map['last_execution_error_code']),
      iconKey: _readNullableString(map['icon_key']),
      metadataJson: _readNullableString(map['metadata_json']),
      createdAt: _readDateTime(map['created_at']),
      updatedAt: _readDateTime(map['updated_at']),
      deletedAt: _readDateTime(map['deleted_at']),
    );
  }

  factory RoutineActionModel.fromJson(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map) {
      throw const FormatException(
        'Routine action JSON must contain an object.',
      );
    }

    return RoutineActionModel.fromMap(
      Map<String, dynamic>.from(decoded),
    );
  }

  String toJson() => jsonEncode(toMap());

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> _decodeJsonMap(String source) {
    try {
      final decoded = jsonDecode(source);

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Invalid JSON is handled by hasValidJson and validate().
    }

    return const {};
  }

  static Map<String, dynamic>? _decodeNullableJsonMap(String? source) {
    if (source == null || source.trim().isEmpty) return null;

    try {
      final decoded = jsonDecode(source);

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Invalid JSON is handled by hasValidJson and validate().
    }

    return null;
  }

  static bool _isValidJsonMap(String source) {
    try {
      return jsonDecode(source) is Map;
    } catch (_) {
      return false;
    }
  }

  static bool _isValidOptionalJsonMap(String? source) {
    if (source == null || source.trim().isEmpty) return true;
    return _isValidJsonMap(source);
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

  static DateTime? _readDateTime(dynamic value) {
    if (value == null) return null;

    if (value is DateTime) return value;

    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(
        value,
        isUtc: true,
      ).toLocal();
    }

    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        value.toInt(),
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
