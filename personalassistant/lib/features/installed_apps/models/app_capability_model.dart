/// Kutty – App Capability Model
///
/// Describes one capability that an installed application may expose to
/// Kutty. This model stores capability metadata; it does not execute actions,
/// grant Android permissions, or grant user approval.
///
/// SECURITY FLOW:
/// 1. The user approves an application in Approved Apps.
/// 2. The user separately enables the required capability in that app's
///    access settings.
/// 3. CommandExecutionService checks app approval, capability support and
///    availability, capability-specific approval, and Android permissions.
/// 4. A trusted native/Dart handler performs the operation.
///
/// Capability IDs used by the current command-access flow include:
/// - launch_app
/// - open_content
/// - open_chat
/// - read_notifications
///
/// Keep IDs stable because command actions and local database records refer
/// to them. Additional capability IDs can be added without changing this
/// model.
class AppCapabilityModel {
  /// Android package name this capability belongs to.
  final String packageName;

  /// Stable capability identifier, e.g. `launch_app`.
  final String capabilityId;

  /// Human-readable capability title.
  final String capabilityName;

  /// Short explanation shown in the Approved Apps interface.
  final String? description;

  /// Whether the application/platform supports this capability.
  final bool isSupported;

  /// Whether the capability is currently available for this installed app.
  ///
  /// For example, a supported capability may be unavailable when the app is
  /// disabled, the required intent cannot be resolved, or native discovery
  /// cannot verify the target operation.
  final bool isAvailable;

  /// Whether Android runtime permission is needed before using this capability.
  final bool requiresRuntimePermission;

  /// Permission identifier understood by NativeBridgeService, if required.
  final String? requiredRuntimePermission;

  /// Whether Android special access is needed before using this capability.
  final bool requiresSpecialAccess;

  /// Special-access identifier understood by NativeBridgeService, if required.
  final String? requiredSpecialAccess;

  /// Optional grouping label for the UI, such as `App`, `Content`, or
  /// `Notifications`.
  final String? category;

  /// Optional icon key/name for UI presentation.
  ///
  /// This is a semantic key, not an executable method or arbitrary native
  /// command name.
  final String? iconKey;

  /// Whether this capability is considered sensitive.
  ///
  /// Notification reading should be marked sensitive and must still require
  /// the Android Notification Listener special access independently.
  final bool isSensitive;

  /// First time this capability was discovered, if known.
  final DateTime? discoveredAt;

  /// Last time this capability metadata was refreshed, if known.
  final DateTime? lastUpdatedAt;

  const AppCapabilityModel({
    required this.packageName,
    required this.capabilityId,
    required this.capabilityName,
    this.description,
    this.isSupported = false,
    this.isAvailable = false,
    this.requiresRuntimePermission = false,
    this.requiredRuntimePermission,
    this.requiresSpecialAccess = false,
    this.requiredSpecialAccess,
    this.category,
    this.iconKey,
    this.isSensitive = false,
    this.discoveredAt,
    this.lastUpdatedAt,
  });

  // ---------------------------------------------------------------------------
  // CANONICAL CAPABILITY IDS
  // ---------------------------------------------------------------------------

  static const String launchAppId = 'launch_app';
  static const String openContentId = 'open_content';
  static const String openChatId = 'open_chat';
  static const String readNotificationsId = 'read_notifications';

  // ---------------------------------------------------------------------------
  // DERIVED DETAILS
  // ---------------------------------------------------------------------------

  String get normalizedPackageName => packageName.trim();

  String get normalizedCapabilityId => capabilityId.trim().toLowerCase();

  String get displayName {
    final value = capabilityName.trim();
    if (value.isNotEmpty) return value;

    switch (normalizedCapabilityId) {
      case launchAppId:
        return 'Launch app';
      case openContentId:
        return 'Open supported content';
      case openChatId:
        return 'Open chat';
      case readNotificationsId:
        return 'Read notifications';
      default:
        return _humanizeIdentifier(normalizedCapabilityId);
    }
  }

  String get displayDescription {
    final value = description?.trim();
    if (value != null && value.isNotEmpty) return value;

    switch (normalizedCapabilityId) {
      case launchAppId:
        return 'Allow Kutty to open this application.';
      case openContentId:
        return 'Allow Kutty to open supported links or content in this app.';
      case openChatId:
        return 'Allow Kutty to open supported conversations in this app.';
      case readNotificationsId:
        return 'Allow separately authorised notification access for this app.';
      default:
        return 'Allow Kutty to use this supported app feature.';
    }
  }

  bool get hasValidPackageName =>
      normalizedPackageName.isNotEmpty &&
          normalizedPackageName.length <= 255 &&
          RegExp(r'^[a-zA-Z0-9_]+(\.[a-zA-Z0-9_]+)+$')
              .hasMatch(normalizedPackageName);

  bool get hasValidCapabilityId =>
      normalizedCapabilityId.isNotEmpty &&
          normalizedCapabilityId.length <= 128 &&
          RegExp(r'^[a-z0-9_]+$').hasMatch(normalizedCapabilityId);

  bool get isValid => hasValidPackageName && hasValidCapabilityId;

  /// Whether metadata says this capability can be attempted.
  ///
  /// This is not an authorization check. User approval and Android access
  /// must be checked by the execution service every time.
  bool get canBeUsed => isSupported && isAvailable;

  bool get needsAndroidAccess =>
      requiresRuntimePermission || requiresSpecialAccess;

  bool get hasRuntimePermissionConfiguration =>
      !requiresRuntimePermission ||
          (requiredRuntimePermission?.trim().isNotEmpty ?? false);

  bool get hasSpecialAccessConfiguration =>
      !requiresSpecialAccess ||
          (requiredSpecialAccess?.trim().isNotEmpty ?? false);

  bool get hasCompleteAccessConfiguration =>
      hasRuntimePermissionConfiguration && hasSpecialAccessConfiguration;

  bool get isLaunchCapability =>
      normalizedCapabilityId == launchAppId;

  bool get isContentCapability =>
      normalizedCapabilityId == openContentId ||
          normalizedCapabilityId == openChatId;

  bool get isNotificationCapability =>
      normalizedCapabilityId == readNotificationsId;

  static String _humanizeIdentifier(String value) {
    if (value.isEmpty) return 'App capability';

    return value
        .split('_')
        .where((part) => part.isNotEmpty)
        .map((part) =>
    '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}')
        .join(' ');
  }

  // ---------------------------------------------------------------------------
  // COPY / REFRESH
  // ---------------------------------------------------------------------------

  AppCapabilityModel copyWith({
    String? packageName,
    String? capabilityId,
    String? capabilityName,
    String? description,
    bool clearDescription = false,
    bool? isSupported,
    bool? isAvailable,
    bool? requiresRuntimePermission,
    String? requiredRuntimePermission,
    bool clearRequiredRuntimePermission = false,
    bool? requiresSpecialAccess,
    String? requiredSpecialAccess,
    bool clearRequiredSpecialAccess = false,
    String? category,
    bool clearCategory = false,
    String? iconKey,
    bool clearIconKey = false,
    bool? isSensitive,
    DateTime? discoveredAt,
    bool clearDiscoveredAt = false,
    DateTime? lastUpdatedAt,
    bool clearLastUpdatedAt = false,
  }) {
    return AppCapabilityModel(
      packageName: packageName ?? this.packageName,
      capabilityId: capabilityId ?? this.capabilityId,
      capabilityName: capabilityName ?? this.capabilityName,
      description:
      clearDescription ? null : description ?? this.description,
      isSupported: isSupported ?? this.isSupported,
      isAvailable: isAvailable ?? this.isAvailable,
      requiresRuntimePermission:
      requiresRuntimePermission ?? this.requiresRuntimePermission,
      requiredRuntimePermission: clearRequiredRuntimePermission
          ? null
          : requiredRuntimePermission ?? this.requiredRuntimePermission,
      requiresSpecialAccess:
      requiresSpecialAccess ?? this.requiresSpecialAccess,
      requiredSpecialAccess: clearRequiredSpecialAccess
          ? null
          : requiredSpecialAccess ?? this.requiredSpecialAccess,
      category: clearCategory ? null : category ?? this.category,
      iconKey: clearIconKey ? null : iconKey ?? this.iconKey,
      isSensitive: isSensitive ?? this.isSensitive,
      discoveredAt:
      clearDiscoveredAt ? null : discoveredAt ?? this.discoveredAt,
      lastUpdatedAt:
      clearLastUpdatedAt ? null : lastUpdatedAt ?? this.lastUpdatedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON SERIALIZATION
  // --------------------------------------------------------------------------------------

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'packageName': packageName,
      'capabilityId': capabilityId,
      'capabilityName': capabilityName,
      'description': description,
      'isSupported': isSupported,
      'isAvailable': isAvailable,
      'requiresRuntimePermission': requiresRuntimePermission,
      'requiredRuntimePermission': requiredRuntimePermission,
      'requiresSpecialAccess': requiresSpecialAccess,
      'requiredSpecialAccess': requiredSpecialAccess,
      'category': category,
      'iconKey': iconKey,
      'isSensitive': isSensitive,
      'discoveredAt': discoveredAt?.toIso8601String(),
      'lastUpdatedAt': lastUpdatedAt?.toIso8601String(),
    };
  }

  factory AppCapabilityModel.fromJson(Map<String, dynamic> json) {
    final capabilityId = _readString(
      json['capabilityId'] ?? json['capability_id'],
    ).trim();

    final packageName = _readString(
      json['packageName'] ?? json['package_name'],
    ).trim();

    final defaultName = _humanizeIdentifier(
      capabilityId.toLowerCase(),
    );

    return AppCapabilityModel(
      packageName: packageName,
      capabilityId: capabilityId,
      capabilityName: _readString(
        json['capabilityName'] ??
            json['name'] ??
            json['displayName'] ??
            json['display_name'],
      ).trim().isEmpty
          ? defaultName
          : _readString(
        json['capabilityName'] ??
            json['name'] ??
            json['displayName'] ??
            json['display_name'],
      ).trim(),
      description: _readNullableString(
        json['description'] ?? json['details'],
      ),
      isSupported: _readBool(
        json['isSupported'] ?? json['is_supported'],
        fallback: false,
      ),
      isAvailable: _readBool(
        json['isAvailable'] ?? json['is_available'],
        fallback: false,
      ),
      requiresRuntimePermission: _readBool(
        json['requiresRuntimePermission'] ??
            json['requires_runtime_permission'],
      ),
      requiredRuntimePermission: _readNullableString(
        json['requiredRuntimePermission'] ??
            json['required_runtime_permission'],
      ),
      requiresSpecialAccess: _readBool(
        json['requiresSpecialAccess'] ?? json['requires_special_access'],
      ),
      requiredSpecialAccess: _readNullableString(
        json['requiredSpecialAccess'] ?? json['required_special_access'],
      ),
      category: _readNullableString(json['category']),
      iconKey: _readNullableString(json['iconKey'] ?? json['icon_key']),
      isSensitive: _readBool(
        json['isSensitive'] ?? json['is_sensitive'],
      ),
      discoveredAt: _readNullableDate(
        json['discoveredAt'] ?? json['discovered_at'],
      ),
      lastUpdatedAt: _readNullableDate(
        json['lastUpdatedAt'] ?? json['last_updated_at'],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SAFE JSON HELPERS
  // ---------------------------------------------------------------------------

  static String _readString(dynamic value) =>
      value is String ? value : '';

  static String? _readNullableString(dynamic value) {
    if (value is! String) return null;
    final result = value.trim();
    return result.isEmpty ? null : result;
  }

  static bool _readBool(dynamic value, {bool fallback = false}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      switch (value.trim().toLowerCase()) {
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

  static DateTime? _readNullableDate(dynamic value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value.trim());

    if (value is int) {
      try {
        return DateTime.fromMillisecondsSinceEpoch(value);
      } on RangeError {
        return null;
      }
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // EQUALITY
  // ---------------------------------------------------------------------------

  /// A capability is uniquely identified by its app package and capability ID.
  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppCapabilityModel &&
            other.normalizedPackageName.toLowerCase() ==
                normalizedPackageName.toLowerCase() &&
            other.normalizedCapabilityId == normalizedCapabilityId;
  }

  @override
  int get hashCode => Object.hash(
    normalizedPackageName.toLowerCase(),
    normalizedCapabilityId,
  );

  @override
  String toString() {
    return 'AppCapabilityModel('
        'packageName: $packageName, '
        'capabilityId: $capabilityId, '
        'isSupported: $isSupported, '
        'isAvailable: $isAvailable, '
        'requiresRuntimePermission: $requiresRuntimePermission, '
        'requiresSpecialAccess: $requiresSpecialAccess'
        ')';
  }
}
