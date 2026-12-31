
/// Kutty - App Command Model
///
/// Represents a custom voice command associated with an installed app.
///
/// Responsibilities:
/// - Store app identity and command details.
/// - Store custom phrases and action information.
/// - Track approval and execution status.
/// - Keep commands isolated by local user ID.
/// - Validate commands before execution.
///
/// This model does not execute commands. Execution and permission
/// verification must happen in AppCommandService.

enum AppCommandActionType {
  launchApp,
  openFeature,
  openUrl,
  customIntent,
  unsupported,
}

enum AppCommandStatus {
  active,
  disabled,
  pendingApproval,
  revoked,
}

enum AppCommandExecutionStatus {
  pending,
  successful,
  failed,
  cancelled,
  awaitingPermission,
}

class AppCommandModel {
  final String id;

  /// Local account that owns this command.
  final String userId;

  /// Package name of the installed Android application.
  final String packageName;

  /// Display name of the installed application.
  final String appName;

  /// User-defined command name.
  final String commandName;

  /// Primary phrase used to identify the command.
  final String primaryPhrase;

  /// Additional phrases that can trigger this command.
  final List<String> alternativePhrases;

  /// Type of action associated with this command.
  final AppCommandActionType actionType;

  /// Optional action identifier understood by the trusted service.
  final String? actionId;

  /// Optional action arguments.
  ///
  /// These are data only. Never execute arbitrary code from this map.
  final Map<String, dynamic> arguments;

  /// Whether the user has explicitly approved this command.
  final bool isApproved;

  /// Whether the application itself is currently allowed.
  final bool isAppAllowed;

  /// Current command status.
  final AppCommandStatus status;

  /// Last execution result.
  final AppCommandExecutionStatus lastExecutionStatus;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastExecutedAt;

  final int executionCount;
  final String? description;
  final String? lastError;

  const AppCommandModel({
    required this.id,
    required this.userId,
    required this.packageName,
    required this.appName,
    required this.commandName,
    required this.primaryPhrase,
    this.alternativePhrases = const [],
    this.actionType = AppCommandActionType.launchApp,
    this.actionId,
    this.arguments = const {},
    this.isApproved = false,
    this.isAppAllowed = false,
    this.status = AppCommandStatus.pendingApproval,
    this.lastExecutionStatus = AppCommandExecutionStatus.pending,
    required this.createdAt,
    required this.updatedAt,
    this.lastExecutedAt,
    this.executionCount = 0,
    this.description,
    this.lastError,
  });

  // ------------------------------------------------------------
  // VALIDATION
  // ------------------------------------------------------------

  bool get hasValidIdentity =>
      id.trim().isNotEmpty &&
          userId.trim().isNotEmpty &&
          packageName.trim().isNotEmpty;

  bool get hasValidCommand =>
      commandName.trim().isNotEmpty &&
          primaryPhrase.trim().isNotEmpty;

  bool get isValid => hasValidIdentity && hasValidCommand;

  /// A command is eligible for execution only when all approval
  /// and access requirements are satisfied.
  bool get canExecute =>
      isValid &&
          isApproved &&
          isAppAllowed &&
          status == AppCommandStatus.active &&
          actionType != AppCommandActionType.unsupported;

  bool get isRevoked => status == AppCommandStatus.revoked;

  bool get isDisabled => status == AppCommandStatus.disabled;

  bool get requiresApproval =>
      !isApproved ||
          status == AppCommandStatus.pendingApproval;

  // ------------------------------------------------------------
  // PHRASE MATCHING
  // ------------------------------------------------------------

  List<String> get allPhrases {
    final phrases = <String>{
      primaryPhrase,
      ...alternativePhrases,
    };

    return phrases
        .map((phrase) => phrase.trim())
        .where((phrase) => phrase.isNotEmpty)
        .toList(growable: false);
  }

  bool matchesPhrase(String input) {
    final normalizedInput = _normalize(input);

    if (normalizedInput.isEmpty) return false;

    return allPhrases.any(
          (phrase) => _normalize(phrase) == normalizedInput,
    );
  }

  static String _normalize(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  // ------------------------------------------------------------
  // COPY WITH
  // ------------------------------------------------------------

  AppCommandModel copyWith({
    String? id,
    String? userId,
    String? packageName,
    String? appName,
    String? commandName,
    String? primaryPhrase,
    List<String>? alternativePhrases,
    AppCommandActionType? actionType,
    String? actionId,
    bool clearActionId = false,
    Map<String, dynamic>? arguments,
    bool? isApproved,
    bool? isAppAllowed,
    AppCommandStatus? status,
    AppCommandExecutionStatus? lastExecutionStatus,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastExecutedAt,
    bool clearLastExecutedAt = false,
    int? executionCount,
    String? description,
    bool clearDescription = false,
    String? lastError,
    bool clearLastError = false,
  }) {
    return AppCommandModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      commandName: commandName ?? this.commandName,
      primaryPhrase: primaryPhrase ?? this.primaryPhrase,
      alternativePhrases:
      alternativePhrases ?? this.alternativePhrases,
      actionType: actionType ?? this.actionType,
      actionId: clearActionId ? null : actionId ?? this.actionId,
      arguments: arguments ?? this.arguments,
      isApproved: isApproved ?? this.isApproved,
      isAppAllowed: isAppAllowed ?? this.isAppAllowed,
      status: status ?? this.status,
      lastExecutionStatus:
      lastExecutionStatus ?? this.lastExecutionStatus,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastExecutedAt: clearLastExecutedAt
          ? null
          : lastExecutedAt ?? this.lastExecutedAt,
      executionCount: executionCount ?? this.executionCount,
      description:
      clearDescription ? null : description ?? this.description,
      lastError: clearLastError ? null : lastError ?? this.lastError,
    );
  }

  // ------------------------------------------------------------
  // EXECUTION STATE
  // ------------------------------------------------------------

  AppCommandModel markSuccessful({
    DateTime? executedAt,
  }) {
    final now = executedAt ?? DateTime.now();

    return copyWith(
      lastExecutionStatus: AppCommandExecutionStatus.successful,
      lastExecutedAt: now,
      updatedAt: now,
      executionCount: executionCount + 1,
      clearLastError: true,
    );
  }

  AppCommandModel markFailed(
      String error, {
        DateTime? executedAt,
      }) {
    final now = executedAt ?? DateTime.now();

    return copyWith(
      lastExecutionStatus: AppCommandExecutionStatus.failed,
      lastExecutedAt: now,
      updatedAt: now,
      executionCount: executionCount + 1,
      lastError: error,
    );
  }

  AppCommandModel markCancelled({
    DateTime? executedAt,
  }) {
    final now = executedAt ?? DateTime.now();

    return copyWith(
      lastExecutionStatus: AppCommandExecutionStatus.cancelled,
      lastExecutedAt: now,
      updatedAt: now,
    );
  }

  AppCommandModel markAwaitingPermission() {
    return copyWith(
      lastExecutionStatus:
      AppCommandExecutionStatus.awaitingPermission,
      updatedAt: DateTime.now(),
    );
  }

  // ------------------------------------------------------------
  // APPROVAL AND ACCESS
  // ------------------------------------------------------------

  AppCommandModel approve() {
    final now = DateTime.now();

    return copyWith(
      isApproved: true,
      status: AppCommandStatus.active,
      updatedAt: now,
    );
  }

  AppCommandModel revoke() {
    final now = DateTime.now();

    return copyWith(
      isApproved: false,
      status: AppCommandStatus.revoked,
      updatedAt: now,
    );
  }

  AppCommandModel disable() {
    return copyWith(
      status: AppCommandStatus.disabled,
      updatedAt: DateTime.now(),
    );
  }

  AppCommandModel enable() {
    return copyWith(
      status: isApproved
          ? AppCommandStatus.active
          : AppCommandStatus.pendingApproval,
      updatedAt: DateTime.now(),
    );
  }

  AppCommandModel updateAppAccess(bool allowed) {
    return copyWith(
      isAppAllowed: allowed,
      updatedAt: DateTime.now(),
    );
  }

  // ------------------------------------------------------------
  // JSON SERIALIZATION
  // ------------------------------------------------------------

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'packageName': packageName,
      'appName': appName,
      'commandName': commandName,
      'primaryPhrase': primaryPhrase,
      'alternativePhrases': alternativePhrases,
      'actionType': actionType.name,
      'actionId': actionId,
      'arguments': arguments,
      'isApproved': isApproved,
      'isAppAllowed': isAppAllowed,
      'status': status.name,
      'lastExecutionStatus': lastExecutionStatus.name,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'lastExecutedAt': lastExecutedAt?.toIso8601String(),
      'executionCount': executionCount,
      'description': description,
      'lastError': lastError,
    };
  }

  factory AppCommandModel.fromJson(Map<String, dynamic> json) {
    return AppCommandModel(
      id: _readString(json['id']),
      userId: _readString(json['userId']),
      packageName: _readString(json['packageName']),
      appName: _readString(json['appName']),
      commandName: _readString(json['commandName']),
      primaryPhrase: _readString(json['primaryPhrase']),
      alternativePhrases: _readStringList(
        json['alternativePhrases'],
      ),
      actionType: _readEnum(
        AppCommandActionType.values,
        json['actionType'],
        AppCommandActionType.launchApp,
      ),
      actionId: _readNullableString(json['actionId']),
      arguments: _readMap(json['arguments']),
      isApproved: json['isApproved'] == true,
      isAppAllowed: json['isAppAllowed'] == true,
      status: _readEnum(
        AppCommandStatus.values,
        json['status'],
        AppCommandStatus.pendingApproval,
      ),
      lastExecutionStatus: _readEnum(
        AppCommandExecutionStatus.values,
        json['lastExecutionStatus'],
        AppCommandExecutionStatus.pending,
      ),
      createdAt: _readDate(json['createdAt']),
      updatedAt: _readDate(json['updatedAt']),
      lastExecutedAt: _readNullableDate(json['lastExecutedAt']),
      executionCount: _readInt(json['executionCount']),
      description: _readNullableString(json['description']),
      lastError: _readNullableString(json['lastError']),
    );
  }

  static String _readString(dynamic value) {
    return value is String ? value : '';
  }

  static String? _readNullableString(dynamic value) {
    if (value is! String || value.trim().isEmpty) return null;
    return value;
  }

  static int _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return 0;
  }

  static List<String> _readStringList(dynamic value) {
    if (value is! List) return const [];

    return value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  static Map<String, dynamic> _readMap(dynamic value) {
    if (value is! Map) return const {};

    return Map<String, dynamic>.from(value);
  }

  static DateTime _readDate(dynamic value) {
    if (value is DateTime) return value;

    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.now();
    }

    return DateTime.now();
  }

  static DateTime? _readNullableDate(dynamic value) {
    if (value is DateTime) return value;

    if (value is String) {
      return DateTime.tryParse(value);
    }

    return null;
  }

  static T _readEnum<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    if (value is! String) return fallback;

    for (final item in values) {
      if (item.name == value) return item;
    }

    return fallback;
  }

  @override
  String toString() {
    return 'AppCommandModel('
        'id: $id, '
        'appName: $appName, '
        'commandName: $commandName, '
        'status: ${status.name}, '
        'canExecute: $canExecute'
        ')';
  }
}
