import 'dart:convert';

/// Categories used to organise user-created commands in Kutty.
enum CustomCommandCategory {
  apps,
  communication,
  organizer,
  deviceControls,
  routines,
  navigation,
  general,
}

/// Risk level assigned to a custom command.
///
/// The trusted action registry remains authoritative. The executor must
/// combine this value with the registered action's own risk policy.
enum CustomCommandRisk {
  low,
  medium,
  high,
  critical,
}

/// User-facing lifecycle state of a custom command.
///
/// The local Drift table represents archived commands with [deletedAt].
enum CustomCommandStatus {
  active,
  disabled,
  archived,
}

/// Last execution result stored for a custom command.
enum CustomCommandExecutionStatus {
  neverUsed,
  success,
  failed,
  cancelled,
}

/// Immutable definition of a user-created voice or text command.
///
/// A custom command is only a phrase-to-registered-action mapping. It is not
/// executable code. `actionId` must resolve to an action in Kutty's trusted
/// action registry, and `actionArguments` must be validated against that
/// action's schema every time the command is executed.
///
/// Security requirements:
/// - Never evaluate or execute code from [actionArguments].
/// - Re-check Approved Apps access before app-related actions.
/// - Re-check individual capability approvals and Android permissions.
/// - Enforce the registered action's risk and confirmation policy.
/// - Treat high and critical actions as confirmation-required.
class CustomCommandModel {
  const CustomCommandModel({
    required this.commandId,
    required this.name,
    required this.phrase,
    this.alternativePhrases = const [],
    required this.actionId,
    this.actionArguments = const {},
    this.description = '',
    this.category = CustomCommandCategory.general,
    this.risk = CustomCommandRisk.low,
    this.requiredPermissions = const [],
    this.isEnabled = true,
    this.requiresConfirmation = false,
    this.voiceEnabled = true,
    this.textEnabled = true,
    this.routineId,
    this.tags = const [],
    required this.createdAt,
    required this.updatedAt,
    this.lastUsedAt,
    this.usageCount = 0,
    this.disabledReason,
    this.userId = '',
    this.allowInRoutines = true,
    this.lastExecutionStatus = CustomCommandExecutionStatus.neverUsed,
    this.lastExecutionErrorCode,
    this.deletedAt,
  });

  /// Stable identifier used by the application and trusted command registry.
  final String commandId;

  /// Local user who owns this command. Empty only for legacy/in-memory models.
  final String userId;

  final String name;
  final String phrase;
  final List<String> alternativePhrases;

  /// Identifier of a predefined trusted action, never a function or script.
  final String actionId;

  /// JSON-compatible parameters validated by the registered action schema.
  final Map<String, dynamic> actionArguments;

  final String description;
  final CustomCommandCategory category;
  final CustomCommandRisk risk;
  final List<String> requiredPermissions;

  /// Whether the command can be matched. This is not app/capability approval.
  final bool isEnabled;

  final bool requiresConfirmation;
  final bool voiceEnabled;
  final bool textEnabled;

  /// Optional routine association retained for compatibility with the UI.
  final String? routineId;

  final List<String> tags;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastUsedAt;
  final int usageCount;
  final String? disabledReason;

  /// Whether this command may be invoked as part of a routine.
  final bool allowInRoutines;

  final CustomCommandExecutionStatus lastExecutionStatus;
  final String? lastExecutionErrorCode;

  /// Soft-delete timestamp used by the current Drift table.
  final DateTime? deletedAt;

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  bool get hasId => commandId.trim().isNotEmpty;
  bool get hasUser => userId.trim().isNotEmpty;
  bool get hasName => name.trim().isNotEmpty;
  bool get hasAction => actionId.trim().isNotEmpty;
  bool get hasAlternativePhrases => alternativePhrases.isNotEmpty;
  bool get hasPermissions => requiredPermissions.isNotEmpty;
  bool get hasRoutine => routineId?.trim().isNotEmpty ?? false;
  bool get isArchived => deletedAt != null;
  bool get isHighRisk =>
      risk == CustomCommandRisk.high ||
          risk == CustomCommandRisk.critical;

  /// High/critical actions always require confirmation, even if the stored
  /// `requiresConfirmation` flag is accidentally false.
  bool get needsConfirmation => requiresConfirmation || isHighRisk;

  bool get isAvailable =>
      isEnabled &&
          !isArchived &&
          (voiceEnabled || textEnabled);

  bool get canBeTriggeredByVoice =>
      isEnabled && !isArchived && voiceEnabled;

  bool get canBeTriggeredByText =>
      isEnabled && !isArchived && textEnabled;

  List<String> get allPhrases => [
    phrase,
    ...alternativePhrases,
  ];

  List<String> get normalizedPhrases => allPhrases
      .map(normalizePhrase)
      .where((value) => value.isNotEmpty)
      .toSet()
      .toList(growable: false);

  // ---------------------------------------------------------------------------
  // PHRASE NORMALIZATION AND MATCHING
  // ---------------------------------------------------------------------------

  /// Normalizes punctuation and whitespace for exact phrase matching.
  ///
  /// This is not speech recognition and does not infer user intent.
  static String normalizePhrase(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool matchesPhrase(String input) {
    final normalizedInput = normalizePhrase(input);
    if (normalizedInput.isEmpty || !isAvailable) return false;
    return normalizedPhrases.contains(normalizedInput);
  }

  bool matchesVoicePhrase(String input) =>
      canBeTriggeredByVoice &&
          normalizedPhrases.contains(normalizePhrase(input)) &&
          normalizePhrase(input).isNotEmpty;

  bool matchesTextPhrase(String input) =>
      canBeTriggeredByText &&
          normalizedPhrases.contains(normalizePhrase(input)) &&
          normalizePhrase(input).isNotEmpty;

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  /// Returns all model-level validation errors.
  ///
  /// The action registry must additionally validate that `actionId` exists,
  /// that its argument schema matches, and that the user has permission to
  /// invoke it.
  List<String> validate() {
    final errors = <String>[];

    if (commandId.trim().isEmpty) {
      errors.add('Command ID is required.');
    } else if (commandId.trim().length > 128) {
      errors.add('Command ID cannot exceed 128 characters.');
    }

    if (userId.trim().length > 128) {
      errors.add('User ID cannot exceed 128 characters.');
    }

    if (name.trim().isEmpty) {
      errors.add('Command name is required.');
    } else if (name.trim().length > 80) {
      errors.add('Command name cannot exceed 80 characters.');
    }

    if (phrase.trim().isEmpty) {
      errors.add('A primary command phrase is required.');
    } else if (phrase.trim().length > 200) {
      errors.add('Primary phrase cannot exceed 200 characters.');
    }

    if (actionId.trim().isEmpty) {
      errors.add('Action ID is required.');
    } else if (actionId.trim().length > 128) {
      errors.add('Action ID cannot exceed 128 characters.');
    }

    if (description.length > 500) {
      errors.add('Description cannot exceed 500 characters.');
    }

    if (alternativePhrases.length > 20) {
      errors.add('A maximum of 20 alternative phrases is allowed.');
    }

    final seenPhrases = <String>{};
    for (final item in allPhrases) {
      if (item.trim().isEmpty) {
        errors.add('Command phrases cannot be empty.');
        continue;
      }
      if (item.trim().length > 200) {
        errors.add('Each command phrase cannot exceed 200 characters.');
      }
      final normalized = normalizePhrase(item);
      if (normalized.isEmpty) {
        errors.add('Each command phrase must contain searchable text.');
      } else if (!seenPhrases.add(normalized)) {
        errors.add('Duplicate command phrase found: "$item".');
      }
    }

    if (requiredPermissions.length > 30 ||
        requiredPermissions.any((item) => item.trim().isEmpty)) {
      errors.add('Permission identifiers must be non-empty (maximum 30).');
    }

    if (tags.length > 20 || tags.any((item) => item.trim().isEmpty)) {
      errors.add('Tags must be non-empty (maximum 20).');
    }

    if (routineId != null && routineId!.trim().isEmpty) {
      errors.add('Routine ID cannot be an empty string.');
    }

    if (usageCount < 0) {
      errors.add('Usage count cannot be negative.');
    }

    if (updatedAt.isBefore(createdAt)) {
      errors.add('Updated date cannot be before created date.');
    }

    if (lastUsedAt != null && lastUsedAt!.isBefore(createdAt)) {
      errors.add('Last used date cannot be before created date.');
    }

    if (deletedAt != null && deletedAt!.isBefore(createdAt)) {
      errors.add('Deleted date cannot be before created date.');
    }

    if (disabledReason != null && disabledReason!.length > 300) {
      errors.add('Disabled reason cannot exceed 300 characters.');
    }

    if (lastExecutionErrorCode != null &&
        lastExecutionErrorCode!.length > 128) {
      errors.add('Execution error code cannot exceed 128 characters.');
    }

    if (isHighRisk && !requiresConfirmation) {
      errors.add('High-risk and critical commands must require confirmation.');
    }

    if (!voiceEnabled && !textEnabled) {
      errors.add('Enable at least one input method: voice or text.');
    }

    try {
      jsonEncode(actionArguments);
    } catch (_) {
      errors.add('Action arguments must contain valid JSON-compatible data.');
    }

    return errors;
  }

  bool get isValid => validate().isEmpty;

  // ---------------------------------------------------------------------------
  // STATE OPERATIONS
  // ---------------------------------------------------------------------------

  CustomCommandModel enable() => copyWith(
    isEnabled: true,
    clearDisabledReason: true,
    updatedAt: DateTime.now(),
  );

  CustomCommandModel disable({String? reason}) => copyWith(
    isEnabled: false,
    disabledReason: reason ?? 'Disabled by user.',
    updatedAt: DateTime.now(),
  );

  CustomCommandModel archive() => copyWith(
    isEnabled: false,
    deletedAt: DateTime.now(),
    updatedAt: DateTime.now(),
    disabledReason: 'Archived by user.',
  );

  CustomCommandModel restore() => copyWith(
    isEnabled: false,
    clearDeletedAt: true,
    clearDisabledReason: true,
    updatedAt: DateTime.now(),
  );

  CustomCommandModel recordSuccessfulUsage() {
    final now = DateTime.now();
    return copyWith(
      usageCount: usageCount + 1,
      lastUsedAt: now,
      lastExecutionStatus: CustomCommandExecutionStatus.success,
      clearLastExecutionErrorCode: true,
      updatedAt: now,
    );
  }

  CustomCommandModel recordFailedUsage({String? errorCode}) {
    return copyWith(
      lastExecutionStatus: CustomCommandExecutionStatus.failed,
      lastExecutionErrorCode: errorCode,
      updatedAt: DateTime.now(),
    );
  }

  CustomCommandModel updatePhrase({
    required String newPhrase,
    List<String>? newAlternativePhrases,
  }) {
    return copyWith(
      phrase: newPhrase,
      alternativePhrases: newAlternativePhrases,
      updatedAt: DateTime.now(),
    );
  }

  CustomCommandModel updateAction({
    required String newActionId,
    Map<String, dynamic>? newArguments,
    List<String>? newPermissions,
    CustomCommandRisk? newRisk,
    bool? newRequiresConfirmation,
  }) {
    return copyWith(
      actionId: newActionId,
      actionArguments: newArguments,
      requiredPermissions: newPermissions,
      risk: newRisk,
      requiresConfirmation: newRequiresConfirmation,
      updatedAt: DateTime.now(),
    );
  }

  // ---------------------------------------------------------------------------
  // COPY WITH
  // ---------------------------------------------------------------------------

  CustomCommandModel copyWith({
    String? commandId,
    String? userId,
    String? name,
    String? phrase,
    List<String>? alternativePhrases,
    String? actionId,
    Map<String, dynamic>? actionArguments,
    String? description,
    CustomCommandCategory? category,
    CustomCommandRisk? risk,
    List<String>? requiredPermissions,
    bool? isEnabled,
    bool? requiresConfirmation,
    bool? voiceEnabled,
    bool? textEnabled,
    String? routineId,
    bool clearRoutineId = false,
    List<String>? tags,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastUsedAt,
    bool clearLastUsedAt = false,
    int? usageCount,
    String? disabledReason,
    bool clearDisabledReason = false,
    bool? allowInRoutines,
    CustomCommandExecutionStatus? lastExecutionStatus,
    String? lastExecutionErrorCode,
    bool clearLastExecutionErrorCode = false,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return CustomCommandModel(
      commandId: commandId ?? this.commandId,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      phrase: phrase ?? this.phrase,
      alternativePhrases: alternativePhrases ?? this.alternativePhrases,
      actionId: actionId ?? this.actionId,
      actionArguments: actionArguments ?? this.actionArguments,
      description: description ?? this.description,
      category: category ?? this.category,
      risk: risk ?? this.risk,
      requiredPermissions: requiredPermissions ?? this.requiredPermissions,
      isEnabled: isEnabled ?? this.isEnabled,
      requiresConfirmation:
      requiresConfirmation ?? this.requiresConfirmation,
      voiceEnabled: voiceEnabled ?? this.voiceEnabled,
      textEnabled: textEnabled ?? this.textEnabled,
      routineId: clearRoutineId ? null : (routineId ?? this.routineId),
      tags: tags ?? this.tags,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastUsedAt: clearLastUsedAt ? null : (lastUsedAt ?? this.lastUsedAt),
      usageCount: usageCount ?? this.usageCount,
      disabledReason:
      clearDisabledReason ? null : (disabledReason ?? this.disabledReason),
      allowInRoutines: allowInRoutines ?? this.allowInRoutines,
      lastExecutionStatus: lastExecutionStatus ?? this.lastExecutionStatus,
      lastExecutionErrorCode: clearLastExecutionErrorCode
          ? null
          : (lastExecutionErrorCode ?? this.lastExecutionErrorCode),
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  // ---------------------------------------------------------------------------
  // LEGACY / SERVICE MAP SERIALIZATION
  // ---------------------------------------------------------------------------

  /// Legacy map format retained for existing repositories and callers.
  ///
  /// It includes fields from the original model. The current Drift table does
  /// not have columns for all of these fields; use [toDatabaseMap] when mapping
  /// directly to the current `custom_commands` table.
  Map<String, dynamic> toMap() => {
    'command_id': commandId,
    'user_id': userId,
    'name': name,
    'phrase': phrase,
    'alternative_phrases_json': jsonEncode(alternativePhrases),
    'action_id': actionId,
    'action_arguments_json': jsonEncode(actionArguments),
    'description': description,
    'category': category.name,
    'risk': risk.name,
    'required_permissions_json': jsonEncode(requiredPermissions),
    'is_enabled': isEnabled ? 1 : 0,
    'requires_confirmation': requiresConfirmation ? 1 : 0,
    'voice_enabled': voiceEnabled ? 1 : 0,
    'text_enabled': textEnabled ? 1 : 0,
    'routine_id': routineId,
    'tags_json': jsonEncode(tags),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'last_used_at': lastUsedAt?.toIso8601String(),
    'usage_count': usageCount,
    'disabled_reason': disabledReason,
    'allow_in_routines': allowInRoutines ? 1 : 0,
    'last_execution_status': _executionStatusToDb(lastExecutionStatus),
    'last_execution_error_code': lastExecutionErrorCode,
    'deleted_at': deletedAt?.toIso8601String(),
  };

  /// Map containing exactly the columns represented by the current Drift
  /// `custom_commands` table. `userId` is mandatory for database persistence.
  ///
  /// Fields not present in that table (for example alternative phrases,
  /// voice/text toggles, tags, risk and required permissions) are intentionally
  /// not silently packed into `arguments_json`, because that JSON belongs to
  /// the selected action's argument schema.
  Map<String, dynamic> toDatabaseMap({String? ownerUserId}) {
    final owner = (ownerUserId ?? userId).trim();
    if (owner.isEmpty) {
      throw ArgumentError(
        'A local user ID is required to persist a custom command.',
      );
    }

    return {
      'user_id': owner,
      'command_name': name.trim(),
      'trigger_phrase': phrase.trim(),
      'normalized_trigger_phrase': normalizePhrase(phrase),
      'action_id': actionId.trim(),
      'arguments_json': jsonEncode(actionArguments),
      'description': description.trim().isEmpty ? null : description.trim(),
      'category': category.name,
      'is_enabled': isEnabled && !isArchived,
      'requires_confirmation': needsConfirmation,
      'allow_in_routines': allowInRoutines,
      'usage_count': usageCount,
      'last_used_at': lastUsedAt?.millisecondsSinceEpoch,
      'last_execution_status': _executionStatusToDb(lastExecutionStatus),
      'last_execution_error_code': lastExecutionErrorCode,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
      'deleted_at': deletedAt?.millisecondsSinceEpoch,
    };
  }

  /// Creates a model from the legacy/service map format.
  ///
  /// Also accepts aliases from the current Drift table through
  /// [fromDatabaseMap].
  factory CustomCommandModel.fromMap(Map<String, dynamic> map) {
    return CustomCommandModel(
      commandId: _readString(
        _first(map, const ['command_id', 'id']),
      ),
      userId: _readString(_first(map, const ['user_id', 'userId'])),
      name: _readString(
        _first(map, const ['name', 'command_name', 'commandName']),
      ),
      phrase: _readString(
        _first(map, const ['phrase', 'trigger_phrase', 'triggerPhrase']),
      ),
      alternativePhrases: _readStringList(
        _first(map, const [
          'alternative_phrases_json',
          'alternativePhrases',
        ]),
      ),
      actionId: _readString(
        _first(map, const ['action_id', 'actionId']),
      ),
      actionArguments: _readMap(
        _first(map, const [
          'action_arguments_json',
          'arguments_json',
          'actionArguments',
        ]),
      ),
      description: _readString(map['description']),
      category: _readEnum(
        CustomCommandCategory.values,
        map['category'],
        CustomCommandCategory.general,
      ),
      risk: _readEnum(
        CustomCommandRisk.values,
        map['risk'],
        CustomCommandRisk.low,
      ),
      requiredPermissions: _readStringList(
        _first(map, const [
          'required_permissions_json',
          'requiredPermissions',
        ]),
      ),
      isEnabled: _readBool(
        _first(map, const ['is_enabled', 'isEnabled']),
        defaultValue: true,
      ),
      requiresConfirmation: _readBool(
        _first(map, const ['requires_confirmation', 'requiresConfirmation']),
        defaultValue: false,
      ),
      voiceEnabled: _readBool(
        _first(map, const ['voice_enabled', 'voiceEnabled']),
        defaultValue: true,
      ),
      textEnabled: _readBool(
        _first(map, const ['text_enabled', 'textEnabled']),
        defaultValue: true,
      ),
      routineId: _readNullableString(
        _first(map, const ['routine_id', 'routineId']),
      ),
      tags: _readStringList(_first(map, const ['tags_json', 'tags'])),
      createdAt: _readDateTime(
        _first(map, const ['created_at', 'createdAt']),
      ) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: _readDateTime(
        _first(map, const ['updated_at', 'updatedAt']),
      ) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      lastUsedAt: _readDateTime(
        _first(map, const ['last_used_at', 'lastUsedAt']),
      ),
      usageCount: _readInt(
        _first(map, const ['usage_count', 'usageCount']),
        defaultValue: 0,
      ),
      disabledReason: _readNullableString(
        _first(map, const ['disabled_reason', 'disabledReason']),
      ),
      allowInRoutines: _readBool(
        _first(map, const ['allow_in_routines', 'allowInRoutines']),
        defaultValue: true,
      ),
      lastExecutionStatus: _readExecutionStatus(
        map['last_execution_status'] ?? map['lastExecutionStatus'],
      ),
      lastExecutionErrorCode: _readNullableString(
        map['last_execution_error_code'] ?? map['lastExecutionErrorCode'],
      ),
      deletedAt: _readDateTime(
        _first(map, const ['deleted_at', 'deletedAt']),
      ),
    );
  }

  /// Reads a row/map using the current Drift table's column names.
  ///
  /// The integer database `id` is used as a stable string command ID when
  /// no separate `command_id` exists.
  factory CustomCommandModel.fromDatabaseMap(Map<String, dynamic> map) {
    return CustomCommandModel.fromMap(map);
  }

  Map<String, dynamic> toJson() => toMap();

  factory CustomCommandModel.fromJson(Map<String, dynamic> json) =>
      CustomCommandModel.fromMap(json);

  String toJsonString() => jsonEncode(toJson());

  factory CustomCommandModel.fromJsonString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw const FormatException(
        'Custom command JSON must be an object.',
      );
    }
    return CustomCommandModel.fromJson(
      Map<String, dynamic>.from(decoded),
    );
  }

  // ---------------------------------------------------------------------------
  // SAFE MAP READERS
  // ---------------------------------------------------------------------------

  static dynamic _first(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      if (map.containsKey(key)) return map[key];
    }
    return null;
  }

  static String _readString(dynamic value) => value?.toString() ?? '';

  static String? _readNullableString(dynamic value) {
    if (value == null) return null;
    final result = value.toString().trim();
    return result.isEmpty ? null : result;
  }

  static int _readInt(dynamic value, {required int defaultValue}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? defaultValue;
  }

  static bool _readBool(dynamic value, {required bool defaultValue}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      switch (value.toLowerCase().trim()) {
        case '1':
        case 'true':
        case 'yes':
          return true;
        case '0':
        case 'false':
        case 'no':
          return false;
      }
    }
    return defaultValue;
  }

  static DateTime? _readDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;

    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        value.toInt(),
        isUtc: true,
      );
    }

    final text = value.toString().trim();
    if (text.isEmpty) return null;

    final parsed = DateTime.tryParse(text);
    if (parsed != null) return parsed;

    final epoch = int.tryParse(text);
    if (epoch != null) {
      return DateTime.fromMillisecondsSinceEpoch(epoch, isUtc: true);
    }
    return null;
  }

  static List<String> _readStringList(dynamic value) {
    if (value == null) return const [];
    dynamic decoded = value;

    if (value is String) {
      if (value.trim().isEmpty) return const [];
      try {
        decoded = jsonDecode(value);
      } catch (_) {
        return const [];
      }
    }

    if (decoded is! List) return const [];
    return decoded
        .where((item) => item != null)
        .map((item) => item.toString())
        .toList(growable: false);
  }

  static Map<String, dynamic> _readMap(dynamic value) {
    if (value == null) return const {};
    dynamic decoded = value;

    if (value is String) {
      if (value.trim().isEmpty) return const {};
      try {
        decoded = jsonDecode(value);
      } catch (_) {
        return const {};
      }
    }

    if (decoded is! Map) return const {};
    try {
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return const {};
    }
  }

  static T _readEnum<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    if (value == null) return fallback;
    final name = value.toString().split('.').last;
    for (final item in values) {
      if (item.name == name) return item;
    }
    return fallback;
  }

  static CustomCommandExecutionStatus _readExecutionStatus(dynamic value) {
    if (value == null) return CustomCommandExecutionStatus.neverUsed;
    final normalized = value.toString().split('.').last;
    switch (normalized) {
      case 'success':
        return CustomCommandExecutionStatus.success;
      case 'failed':
        return CustomCommandExecutionStatus.failed;
      case 'cancelled':
        return CustomCommandExecutionStatus.cancelled;
      case 'never_used':
      case 'neverUsed':
      default:
        return CustomCommandExecutionStatus.neverUsed;
    }
  }

  static String _executionStatusToDb(
      CustomCommandExecutionStatus status,
      ) {
    switch (status) {
      case CustomCommandExecutionStatus.neverUsed:
        return 'never_used';
      case CustomCommandExecutionStatus.success:
        return 'success';
      case CustomCommandExecutionStatus.failed:
        return 'failed';
      case CustomCommandExecutionStatus.cancelled:
        return 'cancelled';
    }
  }

  @override
  String toString() {
    return 'CustomCommandModel('
        'commandId: $commandId, '
        'userId: $userId, '
        'name: $name, '
        'actionId: $actionId, '
        'isEnabled: $isEnabled, '
        'isArchived: $isArchived, '
        'usageCount: $usageCount'
        ')';
  }
}
