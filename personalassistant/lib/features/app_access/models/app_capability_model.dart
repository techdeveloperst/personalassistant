
import 'dart:convert';

/// Risk level associated with executing an app capability.
enum AppCapabilityRiskLevel {
  low,
  medium,
  high,
  critical,
}

/// Source used to register or discover a capability.
enum AppCapabilityDiscoverySource {
  builtinRegistry,
  androidDiscovery,
  manual,
}

/// Categories used to group app capabilities in Kutty.
abstract final class AppCapabilityCategory {
  static const String general = 'general';
  static const String launch = 'launch';
  static const String communication = 'communication';
  static const String messaging = 'messaging';
  static const String calling = 'calling';
  static const String content = 'content';
  static const String notification = 'notification';
  static const String media = 'media';
  static const String productivity = 'productivity';
  static const String deviceControl = 'device_control';
  static const String system = 'system';
}

/// Stable capability identifiers.
///
/// These identifiers must match the IDs used by:
/// - AppCapabilitiesTable
/// - AppAccessModel
/// - CommandsRepository
/// - Trusted command execution handlers
abstract final class AppCapabilityIds {
  static const String launchApp = 'launch_app';
  static const String openSupportedContent =
      'open_supported_content';
  static const String useSupportedActions =
      'use_supported_actions';
  static const String readNotifications =
      'read_notifications';

  static const String openChat = 'open_chat';
  static const String prepareMessage = 'prepare_message';
  static const String makeCall = 'make_call';
  static const String searchContent = 'search_content';
  static const String shareContent = 'share_content';
}

/// Global capability definition for an installed application.
///
/// IMPORTANT:
/// This is a global registry model, not a per-user permission model.
///
/// It describes:
/// - What an app can support.
/// - Whether Kutty has implemented that capability.
/// - Whether the capability is available on this device.
/// - What Android permissions or special access it needs.
/// - Whether confirmation or an unlocked device is required.
///
/// It does NOT store whether a particular user approved the capability.
///
/// User approval belongs to AppAccessModel and AppAccessTable.
class AppCapabilityModel {
  const AppCapabilityModel({
    required this.packageName,
    required this.appName,
    required this.capabilityId,
    required this.capabilityName,
    this.description,
    this.isSupported = false,
    this.isAvailable = false,
    this.requiresRuntimePermission = false,
    this.requiredRuntimePermission,
    this.requiresSpecialAccess = false,
    this.requiredSpecialAccess,
    this.requiresConfirmation = false,
    this.requiresUnlockedDevice = false,
    this.category = AppCapabilityCategory.general,
    this.riskLevel = AppCapabilityRiskLevel.low,
    this.discoverySource =
        AppCapabilityDiscoverySource.builtinRegistry,
    this.metadataJson,
    this.createdAt,
    this.updatedAt,
  });

  /// Android package name.
  ///
  /// Example: com.whatsapp
  final String packageName;

  /// Display name of the application.
  ///
  /// Example: WhatsApp
  final String appName;

  /// Stable identifier for this capability.
  ///
  /// Example: launch_app
  final String capabilityId;

  /// Human-readable capability name.
  ///
  /// Example: Launch application
  final String capabilityName;

  /// Optional explanation of what this capability does.
  final String? description;

  /// Whether Kutty has implemented a trusted handler
  /// for this capability.
  ///
  /// A capability should not be marked supported merely
  /// because Android or the target app exposes a feature.
  final bool isSupported;

  /// Whether this capability is currently available
  /// for this application on this device.
  ///
  /// This can depend on:
  /// - App installation state.
  /// - Android version.
  /// - Available intents or integrations.
  /// - Device hardware.
  ///
  /// This is not the same as the user's approval.
  final bool isAvailable;

  /// Whether Android runtime permission is required.
  final bool requiresRuntimePermission;

  /// Android permission identifier.
  ///
  /// Example: android.permission.READ_CONTACTS
  final String? requiredRuntimePermission;

  /// Whether Android special access is required.
  ///
  /// Examples:
  /// - notification_listener
  /// - exact_alarm
  /// - do_not_disturb_access
  final bool requiresSpecialAccess;

  /// Stable identifier for the required special access.
  final String? requiredSpecialAccess;

  /// Whether Kutty must ask the user for confirmation
  /// before executing this capability.
  final bool requiresConfirmation;

  /// Whether the phone must be unlocked.
  final bool requiresUnlockedDevice;

  /// Capability category.
  final String category;

  /// Execution risk classification.
  final AppCapabilityRiskLevel riskLevel;

  /// How this capability entered the registry.
  final AppCapabilityDiscoverySource discoverySource;

  /// Optional additional metadata stored as JSON.
  final String? metadataJson;

  /// Record creation time.
  final DateTime? createdAt;

  /// Last update time.
  final DateTime? updatedAt;

  // -------------------------------------------------------------------------
  // Computed properties
  // -------------------------------------------------------------------------

  /// Whether this capability can be offered by Kutty.
  ///
  /// This checks only implementation and device availability.
  /// It does not check user approval or Android permission grants.
  bool get canBeOffered => isSupported && isAvailable;

  /// Whether this capability has a runtime permission requirement.
  bool get hasRuntimePermissionRequirement =>
      requiresRuntimePermission &&
          requiredRuntimePermission != null &&
          requiredRuntimePermission!.trim().isNotEmpty;

  /// Whether this capability has a special-access requirement.
  bool get hasSpecialAccessRequirement =>
      requiresSpecialAccess &&
          requiredSpecialAccess != null &&
          requiredSpecialAccess!.trim().isNotEmpty;

  /// Whether this capability has any declared Android
  /// permission or special-access requirement.
  bool get hasAndroidAccessRequirement =>
      hasRuntimePermissionRequirement ||
          hasSpecialAccessRequirement;

  /// Whether this capability is classified as high risk.
  bool get isHighRisk =>
      riskLevel == AppCapabilityRiskLevel.high ||
          riskLevel == AppCapabilityRiskLevel.critical;

  /// Whether confirmation is required either explicitly
  /// or due to the risk classification.
  ///
  /// High-risk and critical actions should always receive
  /// additional execution-policy checks.
  bool get shouldRequireConfirmation =>
      requiresConfirmation || isHighRisk;

  /// Whether the capability can be included in a routine.
  ///
  /// This is only a preliminary check. The routine execution
  /// service must still check user approval, OS permissions,
  /// confirmation requirements and device state.
  bool get canBeUsedInRoutine =>
      isSupported &&
          isAvailable &&
          riskLevel != AppCapabilityRiskLevel.critical;

  // -------------------------------------------------------------------------
  // Copy
  // -------------------------------------------------------------------------

  AppCapabilityModel copyWith({
    String? packageName,
    String? appName,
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
    bool? requiresConfirmation,
    bool? requiresUnlockedDevice,
    String? category,
    AppCapabilityRiskLevel? riskLevel,
    AppCapabilityDiscoverySource? discoverySource,
    String? metadataJson,
    bool clearMetadataJson = false,
    DateTime? createdAt,
    bool clearCreatedAt = false,
    DateTime? updatedAt,
    bool clearUpdatedAt = false,
  }) {
    return AppCapabilityModel(
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      capabilityId: capabilityId ?? this.capabilityId,
      capabilityName:
      capabilityName ?? this.capabilityName,
      description: clearDescription
          ? null
          : description ?? this.description,
      isSupported: isSupported ?? this.isSupported,
      isAvailable: isAvailable ?? this.isAvailable,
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
      requiredSpecialAccess:
      clearRequiredSpecialAccess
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
      createdAt: clearCreatedAt
          ? null
          : createdAt ?? this.createdAt,
      updatedAt: clearUpdatedAt
          ? null
          : updatedAt ?? this.updatedAt,
    );
  }

  // -------------------------------------------------------------------------
  // Database serialization
  // -------------------------------------------------------------------------

  /// Converts this model into a map matching the
  /// AppCapabilitiesTable database column names.
  ///
  /// This intentionally contains no user approval field.
  Map<String, dynamic> toDatabaseMap() {
    return {
      'package_name': packageName,
      'app_name': appName,
      'capability_id': capabilityId,
      'capability_name': capabilityName,
      'description': description,
      'is_supported': isSupported,
      'is_available': isAvailable,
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
      'discovery_source': _discoverySourceToDatabaseValue(
        discoverySource,
      ),
      'metadata_json': metadataJson,
      'created_at': createdAt?.millisecondsSinceEpoch,
      'updated_at': updatedAt?.millisecondsSinceEpoch,
    };
  }

  /// Reconstructs the model from an AppCapabilitiesTable
  /// compatible map.
  factory AppCapabilityModel.fromDatabaseMap(
      Map<String, dynamic> map,
      ) {
    return AppCapabilityModel(
      packageName: _readString(map['package_name']),
      appName: _readString(map['app_name']),
      capabilityId: _readString(map['capability_id']),
      capabilityName:
      _readString(map['capability_name']),
      description: _readNullableString(map['description']),
      isSupported: _readBool(map['is_supported']),
      isAvailable: _readBool(map['is_available']),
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
        fallback: AppCapabilityCategory.general,
      ),
      riskLevel: _enumFromName(
        AppCapabilityRiskLevel.values,
        map['risk_level'],
        AppCapabilityRiskLevel.low,
      )!,
      discoverySource: _readDiscoverySource(
        map['discovery_source'],
      ),
      metadataJson:
      _readNullableString(map['metadata_json']),
      createdAt: _readDateTime(map['created_at']),
      updatedAt: _readDateTime(map['updated_at']),
    );
  }

  // -------------------------------------------------------------------------
  // JSON serialization
  // -------------------------------------------------------------------------

  Map<String, dynamic> toMap() {
    return toDatabaseMap();
  }

  factory AppCapabilityModel.fromMap(
      Map<String, dynamic> map,
      ) {
    return AppCapabilityModel.fromDatabaseMap(map);
  }

  String toJson() => jsonEncode(toMap());

  factory AppCapabilityModel.fromJson(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map) {
      throw const FormatException(
        'App capability JSON must contain an object.',
      );
    }

    return AppCapabilityModel.fromMap(
      Map<String, dynamic>.from(decoded),
    );
  }

  // -------------------------------------------------------------------------
  // Validation
  // -------------------------------------------------------------------------

  /// Returns validation errors for this capability definition.
  ///
  /// This validates the registry record, not user permissions.
  List<String> validate() {
    final errors = <String>[];

    if (packageName.trim().isEmpty) {
      errors.add('Package name is required.');
    }

    if (appName.trim().isEmpty) {
      errors.add('App name is required.');
    }

    if (capabilityId.trim().isEmpty) {
      errors.add('Capability ID is required.');
    }

    if (capabilityName.trim().isEmpty) {
      errors.add('Capability name is required.');
    }

    if (category.trim().isEmpty) {
      errors.add('Capability category is required.');
    }

    if (requiresRuntimePermission &&
        (requiredRuntimePermission == null ||
            requiredRuntimePermission!.trim().isEmpty)) {
      errors.add(
        'Runtime permission identifier is required.',
      );
    }

    if (requiresSpecialAccess &&
        (requiredSpecialAccess == null ||
            requiredSpecialAccess!.trim().isEmpty)) {
      errors.add(
        'Special access identifier is required.',
      );
    }

    if (metadataJson != null &&
        metadataJson!.trim().isNotEmpty) {
      try {
        jsonDecode(metadataJson!);
      } on FormatException {
        errors.add('Metadata must contain valid JSON.');
      }
    }

    return errors;
  }

  bool get isValid => validate().isEmpty;

  @override
  String toString() {
    return 'AppCapabilityModel('
        'packageName: $packageName, '
        'capabilityId: $capabilityId, '
        'isSupported: $isSupported, '
        'isAvailable: $isAvailable, '
        'riskLevel: ${riskLevel.name}'
        ')';
  }
}

// ---------------------------------------------------------------------------
// Database and JSON conversion helpers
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

  if (value is DateTime) {
    return value;
  }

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

AppCapabilityDiscoverySource _readDiscoverySource(
    dynamic value,
    ) {
  if (value == null) {
    return AppCapabilityDiscoverySource.builtinRegistry;
  }

  final normalized = value.toString().trim();

  // Database uses snake_case for this value.
  switch (normalized) {
    case 'builtin_registry':
    case 'builtinRegistry':
      return AppCapabilityDiscoverySource.builtinRegistry;

    case 'android_discovery':
    case 'androidDiscovery':
      return AppCapabilityDiscoverySource.androidDiscovery;

    case 'manual':
      return AppCapabilityDiscoverySource.manual;
  }

  return _enumFromName(
    AppCapabilityDiscoverySource.values,
    normalized,
    AppCapabilityDiscoverySource.builtinRegistry,
  ) ??
      AppCapabilityDiscoverySource.builtinRegistry;
}

String _discoverySourceToDatabaseValue(
    AppCapabilityDiscoverySource source,
    ) {
  switch (source) {
    case AppCapabilityDiscoverySource.builtinRegistry:
      return 'builtin_registry';

    case AppCapabilityDiscoverySource.androidDiscovery:
      return 'android_discovery';

    case AppCapabilityDiscoverySource.manual:
      return 'manual';
  }
}
