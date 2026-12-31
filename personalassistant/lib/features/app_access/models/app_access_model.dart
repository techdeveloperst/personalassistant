
import 'dart:convert';

/// App-level access status.
///
/// This is separate from Android OS permission status.
/// An app can be approved here while an Android permission
/// required by a particular capability is still denied.
enum AppAccessModelStatus {
  allowed,
  blocked,
  partiallyAllowed,
  unavailable,
}

/// Reason why an app cannot currently be accessed.
enum AppAccessUnavailableReason {
  notInstalled,
  disabledOnDevice,
  unsupported,
}

/// Risk level of an app capability.
enum AppAccessRiskLevel {
  low,
  medium,
  high,
  critical,
}

/// Source from which a capability was discovered.
enum AppCapabilityDiscoverySource {
  builtinRegistry,
  androidDiscovery,
  manual,
}

/// Canonical model for an individual app capability.
///
/// This represents what an app can potentially do.
/// It does NOT represent whether the current user has approved it.
///
/// User approval is stored separately in AppAccessModel.
class AppAccessCapabilityModel {
  const AppAccessCapabilityModel({
    required this.packageName,
    required this.capabilityId,
    required this.capabilityName,
    this.description,
    this.isSupported = false,
    this.isAvailable = false,
    this.isEnabled = false,
    this.requiresRuntimePermission = false,
    this.requiredRuntimePermission,
    this.requiresSpecialAccess = false,
    this.requiredSpecialAccess,
    this.requiresConfirmation = false,
    this.requiresUnlockedDevice = false,
    this.category = 'general',
    this.riskLevel = AppAccessRiskLevel.low,
    this.discoverySource =
        AppCapabilityDiscoverySource.builtinRegistry,
    this.metadataJson,
    this.createdAt,
    this.updatedAt,
  });

  /// Android package name.
  final String packageName;

  /// Stable identifier for this capability.
  ///
  /// Examples:
  /// launch_app
  /// open_supported_content
  /// use_supported_actions
  /// read_notifications
  final String capabilityId;

  /// Human-readable capability name.
  final String capabilityName;

  final String? description;

  /// Whether Kutty has an implementation for this capability.
  final bool isSupported;

  /// Whether the capability is currently available on the device.
  final bool isAvailable;

  /// Whether the current user has enabled this capability.
  ///
  /// This is a runtime/model value derived from the user's
  /// AppAccessModel permission flags. It is not an OS permission.
  final bool isEnabled;

  /// Whether Android runtime permission is required.
  final bool requiresRuntimePermission;

  final String? requiredRuntimePermission;

  /// Whether Android special access is required.
  final bool requiresSpecialAccess;

  final String? requiredSpecialAccess;

  /// Whether execution requires user confirmation.
  final bool requiresConfirmation;

  /// Whether the device must be unlocked.
  final bool requiresUnlockedDevice;

  final String category;

  final AppAccessRiskLevel riskLevel;

  final AppCapabilityDiscoverySource discoverySource;

  final String? metadataJson;

  final DateTime? createdAt;

  final DateTime? updatedAt;

  /// Whether this capability can currently be used.
  ///
  /// Actual execution must still check app approval,
  /// OS permissions, device state and command authorization.
  bool get isUsable =>
      isSupported && isAvailable && isEnabled;

  AppAccessCapabilityModel copyWith({
    String? packageName,
    String? capabilityId,
    String? capabilityName,
    String? description,
    bool clearDescription = false,
    bool? isSupported,
    bool? isAvailable,
    bool? isEnabled,
    bool? requiresRuntimePermission,
    String? requiredRuntimePermission,
    bool clearRequiredRuntimePermission = false,
    bool? requiresSpecialAccess,
    String? requiredSpecialAccess,
    bool clearRequiredSpecialAccess = false,
    bool? requiresConfirmation,
    bool? requiresUnlockedDevice,
    String? category,
    AppAccessRiskLevel? riskLevel,
    AppCapabilityDiscoverySource? discoverySource,
    String? metadataJson,
    bool clearMetadataJson = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AppAccessCapabilityModel(
      packageName: packageName ?? this.packageName,
      capabilityId: capabilityId ?? this.capabilityId,
      capabilityName: capabilityName ?? this.capabilityName,
      description: clearDescription
          ? null
          : description ?? this.description,
      isSupported: isSupported ?? this.isSupported,
      isAvailable: isAvailable ?? this.isAvailable,
      isEnabled: isEnabled ?? this.isEnabled,
      requiresRuntimePermission:
      requiresRuntimePermission ??
          this.requiresRuntimePermission,
      requiredRuntimePermission:
      clearRequiredRuntimePermission
          ? null
          : requiredRuntimePermission ??
          this.requiredRuntimePermission,
      requiresSpecialAccess:
      requiresSpecialAccess ??
          this.requiresSpecialAccess,
      requiredSpecialAccess: clearRequiredSpecialAccess
          ? null
          : requiredSpecialAccess ??
          this.requiredSpecialAccess,
      requiresConfirmation:
      requiresConfirmation ?? this.requiresConfirmation,
      requiresUnlockedDevice:
      requiresUnlockedDevice ??
          this.requiresUnlockedDevice,
      category: category ?? this.category,
      riskLevel: riskLevel ?? this.riskLevel,
      discoverySource:
      discoverySource ?? this.discoverySource,
      metadataJson: clearMetadataJson
          ? null
          : metadataJson ?? this.metadataJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'package_name': packageName,
      'capability_id': capabilityId,
      'capability_name': capabilityName,
      'description': description,
      'is_supported': isSupported,
      'is_available': isAvailable,
      'is_enabled': isEnabled,
      'requires_runtime_permission':
      requiresRuntimePermission,
      'required_runtime_permission':
      requiredRuntimePermission,
      'requires_special_access': requiresSpecialAccess,
      'required_special_access': requiredSpecialAccess,
      'requires_confirmation': requiresConfirmation,
      'requires_unlocked_device': requiresUnlockedDevice,
      'category': category,
      'risk_level': riskLevel.name,
      'discovery_source': discoverySource.name,
      'metadata_json': metadataJson,
      'created_at': createdAt?.millisecondsSinceEpoch,
      'updated_at': updatedAt?.millisecondsSinceEpoch,
    };
  }

  factory AppAccessCapabilityModel.fromMap(
      Map<String, dynamic> map,
      ) {
    return AppAccessCapabilityModel(
      packageName: _readString(map['package_name']),
      capabilityId: _readString(map['capability_id']),
      capabilityName:
      _readString(map['capability_name']),
      description: _readNullableString(map['description']),
      isSupported: _readBool(map['is_supported']),
      isAvailable: _readBool(map['is_available']),
      isEnabled: _readBool(map['is_enabled']),
      requiresRuntimePermission:
      _readBool(map['requires_runtime_permission']),
      requiredRuntimePermission:
      _readNullableString(
        map['required_runtime_permission'],
      ),
      requiresSpecialAccess:
      _readBool(map['requires_special_access']),
      requiredSpecialAccess:
      _readNullableString(
        map['required_special_access'],
      ),
      requiresConfirmation:
      _readBool(map['requires_confirmation']),
      requiresUnlockedDevice:
      _readBool(map['requires_unlocked_device']),
      category: _readString(
        map['category'],
        fallback: 'general',
      ),
      riskLevel: _enumFromName(
        AppAccessRiskLevel.values,
        map['risk_level'],
        AppAccessRiskLevel.low,
      ) ?? AppAccessRiskLevel.low,
      discoverySource: _enumFromName(
        AppCapabilityDiscoverySource.values,
        map['discovery_source'],
        AppCapabilityDiscoverySource.builtinRegistry,
      ) ?? AppCapabilityDiscoverySource.builtinRegistry,
      metadataJson:
      _readNullableString(map['metadata_json']),
      createdAt: _readDateTime(map['created_at']),
      updatedAt: _readDateTime(map['updated_at']),
    );
  }

  factory AppAccessCapabilityModel.fromJson(
      String source,
      ) {
    final decoded = jsonDecode(source);

    if (decoded is! Map) {
      throw const FormatException(
        'Capability JSON must contain an object.',
      );
    }

    return AppAccessCapabilityModel.fromMap(
      Map<String, dynamic>.from(decoded),
    );
  }

  String toJson() => jsonEncode(toMap());
}

/// Canonical per-user app access model.
///
/// This model corresponds to the app_access_rules table.
///
/// Each user has a separate access record for each package.
///
/// Important:
/// - New apps default to blocked.
/// - App installation does not imply user approval.
/// - OS permissions are checked separately.
/// - Capabilities are separate from app-level approval.
class AppAccessModel {
  AppAccessModel({
    required this.userId,
    required this.packageName,
    required this.appName,
    this.id,
    this.appIconReference,
    this.isAllowed = false,
    this.canLaunch = false,
    this.canOpenContent = false,
    this.canUseSupportedActions = false,
    this.canReadNotifications = false,
    this.isInstalled = true,
    this.isAppEnabled = true,
    this.isSystemApp = false,
    this.isUpdatedSystemApp = false,
    this.isLaunchable = true,
    this.unavailableReason,
    List<AppAccessCapabilityModel> capabilities = const [],
    DateTime? createdAt,
    DateTime? updatedAt,
    this.revokedAt,
  })  : capabilities =
  List.unmodifiable(capabilities),
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  /// Local database record ID.
  final int? id;

  /// ID of the local user who owns this access record.
  final int userId;

  /// Android package name.
  final String packageName;

  /// Display name of the application.
  final String appName;

  /// Optional locally cached icon reference.
  final String? appIconReference;

  /// Whether the current user has approved the app.
  ///
  /// Defaults to false for newly discovered applications.
  final bool isAllowed;

  /// Whether Kutty can launch the application.
  final bool canLaunch;

  /// Whether Kutty can open supported content in the app.
  final bool canOpenContent;

  /// Whether Kutty can execute supported actions.
  final bool canUseSupportedActions;

  /// Whether Kutty can access supported notification data.
  ///
  /// Android Notification Listener access is still required.
  final bool canReadNotifications;

  /// Device installation state.
  ///
  /// These fields are derived from the installed-app cache,
  /// not from the per-user access approval table.
  final bool isInstalled;

  /// Whether the Android application is enabled.
  final bool isAppEnabled;

  final bool isSystemApp;

  final bool isUpdatedSystemApp;

  final bool isLaunchable;

  /// Reason the application is unavailable, if applicable.
  final AppAccessUnavailableReason? unavailableReason;

  /// Capability definitions with the current user's enabled state.
  final List<AppAccessCapabilityModel> capabilities;

  final DateTime createdAt;

  final DateTime updatedAt;

  /// Non-null when access has been revoked.
  final DateTime? revokedAt;

  /// Whether the application can currently be discovered.
  bool get isAvailable =>
      isInstalled &&
          isAppEnabled &&
          unavailableReason == null;

  /// Whether this record has been revoked.
  bool get isRevoked => revokedAt != null;

  /// Whether the application has at least one enabled capability.
  bool get hasEnabledCapabilities =>
      capabilities.any((capability) => capability.isEnabled);

  /// Number of capabilities currently enabled by this user.
  int get enabledCapabilityCount =>
      capabilities.where((capability) {
        return capability.isEnabled;
      }).length;

  /// Number of capabilities supported and available on this device.
  int get availableCapabilityCount =>
      capabilities.where((capability) {
        return capability.isSupported &&
            capability.isAvailable;
      }).length;

  /// Number of usable capabilities.
  int get usableCapabilityCount =>
      capabilities.where((capability) {
        return capability.isUsable;
      }).length;

  /// Whether the app has any usable capability.
  ///
  /// This does not replace command-time authorization.
  bool get hasUsableCapabilities =>
      isAllowed &&
          isAvailable &&
          capabilities.any(
                (capability) => capability.isUsable,
          );

  /// Current app-level access status.
  AppAccessModelStatus get status {
    if (!isInstalled ||
        !isAppEnabled ||
        unavailableReason != null) {
      return AppAccessModelStatus.unavailable;
    }

    if (!isAllowed || isRevoked) {
      return AppAccessModelStatus.blocked;
    }

    final availableCount = availableCapabilityCount;

    // App-level approval is valid even when the device has
    // no separately registered capabilities.
    if (availableCount == 0) {
      return AppAccessModelStatus.allowed;
    }

    final enabledCount = capabilities.where((capability) {
      return capability.isSupported &&
          capability.isAvailable &&
          capability.isEnabled;
    }).length;

    if (enabledCount == availableCount) {
      return AppAccessModelStatus.allowed;
    }

    return AppAccessModelStatus.partiallyAllowed;
  }

  /// Whether the user can enable access to this app.
  bool get canEnableAccess =>
      isInstalled && isAppEnabled;

  /// Whether the app has at least one supported action enabled.
  bool get canPerformSupportedActions =>
      isAllowed &&
          !isRevoked &&
          isAvailable &&
          canUseSupportedActions;

  /// Whether the app can be launched through Kutty.
  bool get canBeLaunched =>
      isAllowed &&
          !isRevoked &&
          isAvailable &&
          isLaunchable &&
          canLaunch;

  /// Whether supported content can be opened.
  bool get canOpenSupportedContent =>
      isAllowed &&
          !isRevoked &&
          isAvailable &&
          canOpenContent;

  /// Whether notification reading has been approved at the
  /// app-access layer.
  ///
  /// The Android Notification Listener permission must also
  /// be checked before reading actual notifications.
  bool get canReadSupportedNotifications =>
      isAllowed &&
          !isRevoked &&
          isAvailable &&
          canReadNotifications;

  /// Returns whether a specific capability is enabled
  /// and usable at the app-access layer.
  bool hasCapability(String capabilityId) {
    if (!isAllowed || isRevoked || !isAvailable) {
      return false;
    }

    return capabilities.any((capability) {
      return capability.capabilityId == capabilityId &&
          capability.isUsable;
    });
  }

  /// Returns the matching capability, if present.
  AppAccessCapabilityModel? getCapability(
      String capabilityId,
      ) {
    for (final capability in capabilities) {
      if (capability.capabilityId == capabilityId) {
        return capability;
      }
    }

    return null;
  }

  /// Returns a copy with updated access settings.
  AppAccessModel copyWith({
    int? id,
    int? userId,
    String? packageName,
    String? appName,
    String? appIconReference,
    bool clearAppIconReference = false,
    bool? isAllowed,
    bool? canLaunch,
    bool? canOpenContent,
    bool? canUseSupportedActions,
    bool? canReadNotifications,
    bool? isInstalled,
    bool? isAppEnabled,
    bool? isSystemApp,
    bool? isUpdatedSystemApp,
    bool? isLaunchable,
    AppAccessUnavailableReason? unavailableReason,
    bool clearUnavailableReason = false,
    List<AppAccessCapabilityModel>? capabilities,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? revokedAt,
    bool clearRevokedAt = false,
  }) {
    return AppAccessModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      appIconReference: clearAppIconReference
          ? null
          : appIconReference ?? this.appIconReference,
      isAllowed: isAllowed ?? this.isAllowed,
      canLaunch: canLaunch ?? this.canLaunch,
      canOpenContent: canOpenContent ?? this.canOpenContent,
      canUseSupportedActions:
      canUseSupportedActions ??
          this.canUseSupportedActions,
      canReadNotifications:
      canReadNotifications ??
          this.canReadNotifications,
      isInstalled: isInstalled ?? this.isInstalled,
      isAppEnabled: isAppEnabled ?? this.isAppEnabled,
      isSystemApp: isSystemApp ?? this.isSystemApp,
      isUpdatedSystemApp:
      isUpdatedSystemApp ?? this.isUpdatedSystemApp,
      isLaunchable: isLaunchable ?? this.isLaunchable,
      unavailableReason: clearUnavailableReason
          ? null
          : unavailableReason ?? this.unavailableReason,
      capabilities: capabilities ?? this.capabilities,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      revokedAt: clearRevokedAt
          ? null
          : revokedAt ?? this.revokedAt,
    );
  }

  /// Approves app-level access.
  ///
  /// Capabilities remain individually controlled.
  AppAccessModel approve({
    bool allowLaunch = false,
    bool allowOpenContent = false,
    bool allowSupportedActions = false,
    bool allowNotificationReading = false,
  }) {
    if (!canEnableAccess) {
      return this;
    }

    return copyWith(
      isAllowed: true,
      canLaunch: allowLaunch,
      canOpenContent: allowOpenContent,
      canUseSupportedActions: allowSupportedActions,
      canReadNotifications: allowNotificationReading,
      clearRevokedAt: true,
      updatedAt: DateTime.now(),
    );
  }

  /// Revokes all app-level access for the current user.
  ///
  /// This does not revoke Android OS permissions.
  AppAccessModel revoke() {
    final now = DateTime.now();

    return copyWith(
      isAllowed: false,
      canLaunch: false,
      canOpenContent: false,
      canUseSupportedActions: false,
      canReadNotifications: false,
      revokedAt: now,
      updatedAt: now,
      capabilities: capabilities.map((capability) {
        return capability.copyWith(
          isEnabled: false,
        );
      }).toList(),
    );
  }

  /// Updates one capability without changing the global
  /// capability registry.
  AppAccessModel updateCapability({
    required String capabilityId,
    required bool enabled,
  }) {
    final updatedCapabilities = capabilities.map((capability) {
      if (capability.capabilityId != capabilityId) {
        return capability;
      }

      return capability.copyWith(
        isEnabled: enabled,
      );
    }).toList();

    return copyWith(
      capabilities: updatedCapabilities,
      updatedAt: DateTime.now(),
    );
  }

  /// Creates a blocked access record for a newly discovered app.
  factory AppAccessModel.newBlocked({
    required int userId,
    required String packageName,
    required String appName,
    String? appIconReference,
    bool isSystemApp = false,
    bool isUpdatedSystemApp = false,
    bool isLaunchable = true,
    List<AppAccessCapabilityModel> capabilities = const [],
  }) {
    final now = DateTime.now();

    return AppAccessModel(
      userId: userId,
      packageName: packageName,
      appName: appName,
      appIconReference: appIconReference,
      isAllowed: false,
      canLaunch: false,
      canOpenContent: false,
      canUseSupportedActions: false,
      canReadNotifications: false,
      isInstalled: true,
      isAppEnabled: true,
      isSystemApp: isSystemApp,
      isUpdatedSystemApp: isUpdatedSystemApp,
      isLaunchable: isLaunchable,
      capabilities: capabilities,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Converts this model to a map compatible with the
  /// app_access_rules database columns.
  ///
  /// Device-global installed-app information and capability
  /// registry information are intentionally not included.
  Map<String, dynamic> toDatabaseMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'package_name': packageName,
      'app_name': appName,
      'app_icon_reference': appIconReference,
      'is_allowed': isAllowed,
      'can_launch': canLaunch,
      'can_open_content': canOpenContent,
      'can_use_supported_actions':
      canUseSupportedActions,
      'can_read_notifications': canReadNotifications,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
      'revoked_at': revokedAt?.millisecondsSinceEpoch,
    };
  }

  /// Reconstructs an app access model from a database map.
  ///
  /// Device-global installed-app fields and capability
  /// registry entries can be supplied separately.
  factory AppAccessModel.fromDatabaseMap(
      Map<String, dynamic> map, {
        bool isInstalled = true,
        bool isAppEnabled = true,
        bool isSystemApp = false,
        bool isUpdatedSystemApp = false,
        bool isLaunchable = true,
        AppAccessUnavailableReason? unavailableReason,
        List<AppAccessCapabilityModel> capabilities = const [],
      }) {
    return AppAccessModel(
      id: _readNullableInt(map['id']),
      userId: _readInt(map['user_id']),
      packageName: _readString(map['package_name']),
      appName: _readString(map['app_name']),
      appIconReference:
      _readNullableString(map['app_icon_reference']),
      isAllowed: _readBool(map['is_allowed']),
      canLaunch: _readBool(map['can_launch']),
      canOpenContent: _readBool(map['can_open_content']),
      canUseSupportedActions:
      _readBool(map['can_use_supported_actions']),
      canReadNotifications:
      _readBool(map['can_read_notifications']),
      isInstalled: isInstalled,
      isAppEnabled: isAppEnabled,
      isSystemApp: isSystemApp,
      isUpdatedSystemApp: isUpdatedSystemApp,
      isLaunchable: isLaunchable,
      unavailableReason: unavailableReason,
      capabilities: capabilities,
      createdAt: _readDateTime(map['created_at']) ??
          DateTime.now(),
      updatedAt: _readDateTime(map['updated_at']) ??
          DateTime.now(),
      revokedAt: _readDateTime(map['revoked_at']),
    );
  }

  /// Converts the model to JSON, including its capabilities.
  ///
  /// Intended for local serialization or diagnostics.
  /// Do not use this JSON as an authorization token.
  Map<String, dynamic> toMap() {
    return {
      ...toDatabaseMap(),
      'is_installed': isInstalled,
      'is_app_enabled': isAppEnabled,
      'is_system_app': isSystemApp,
      'is_updated_system_app': isUpdatedSystemApp,
      'is_launchable': isLaunchable,
      'unavailable_reason': unavailableReason?.name,
      'status': status.name,
      'capabilities': capabilities
          .map((capability) => capability.toMap())
          .toList(),
    };
  }

  factory AppAccessModel.fromMap(
      Map<String, dynamic> map,
      ) {
    final rawCapabilities = map['capabilities'];

    final parsedCapabilities =
    rawCapabilities is List
        ? rawCapabilities
        .whereType<Map>()
        .map(
          (item) =>
          AppAccessCapabilityModel.fromMap(
            Map<String, dynamic>.from(item),
          ),
    )
        .toList()
        : <AppAccessCapabilityModel>[];

    return AppAccessModel.fromDatabaseMap(
      map,
      isInstalled: _readBool(
        map['is_installed'],
        fallback: true,
      ),
      isAppEnabled: _readBool(
        map['is_app_enabled'],
        fallback: true,
      ),
      isSystemApp: _readBool(map['is_system_app']),
      isUpdatedSystemApp:
      _readBool(map['is_updated_system_app']),
      isLaunchable: _readBool(
        map['is_launchable'],
        fallback: true,
      ),
      unavailableReason: _enumFromName(
        AppAccessUnavailableReason.values,
        map['unavailable_reason'],
        null,
      ),
      capabilities: parsedCapabilities,
    );
  }

  factory AppAccessModel.fromJson(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map) {
      throw const FormatException(
        'App access JSON must contain an object.',
      );
    }

    return AppAccessModel.fromMap(
      Map<String, dynamic>.from(decoded),
    );
  }

  String toJson() => jsonEncode(toMap());

  @override
  String toString() {
    return 'AppAccessModel('
        'userId: $userId, '
        'packageName: $packageName, '
        'appName: $appName, '
        'status: ${status.name}'
        ')';
  }
}

// ---------------------------------------------------------------------------
// Safe conversion helpers
// ---------------------------------------------------------------------------

String _readString(
    dynamic value, {
      String fallback = '',
    }) {
  if (value == null) return fallback;
  return value.toString();
}

String? _readNullableString(dynamic value) {
  if (value == null) return null;
  return value.toString();
}

int _readInt(
    dynamic value, {
      int fallback = 0,
    }) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    return int.tryParse(value) ?? fallback;
  }
  return fallback;
}

int? _readNullableInt(dynamic value) {
  if (value == null) return null;
  return _readInt(value);
}

bool _readBool(
    dynamic value, {
      bool fallback = false,
    }) {
  if (value is bool) return value;

  if (value is num) {
    return value != 0;
  }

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

DateTime? _readDateTime(dynamic value) {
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

T? _enumFromName<T extends Enum>(
    List<T> values,
    dynamic value,
    T? fallback,
    ) {
  if (value == null) return fallback;

  final name = value.toString().split('.').last;

  for (final item in values) {
    if (item.name == name) {
      return item;
    }
  }

  return fallback;
}