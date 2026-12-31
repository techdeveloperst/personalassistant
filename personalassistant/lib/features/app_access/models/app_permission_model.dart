import 'dart:convert';
/// Permission Centre model for Kutty.
///
/// This model represents one Android permission or special access item.
///
/// It does NOT grant permissions itself.
/// Permission requests and settings navigation must be handled by
/// NativeBridgeService and the Permission Centre controller.

enum AppPermissionType {
  runtime,
  specialAccess,
  notificationListener,
  exactAlarm,
  backgroundAccess,
  systemSetting,
}

enum AppPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  notApplicable,
  unavailable,
  checking,
}

enum AppPermissionImportance {
  required,
  recommended,
  optional,
}

enum AppPermissionAction {
  request,
  openSettings,
  retry,
  none,
}

/// Permission groups used by the Permission Centre.
abstract final class AppPermissionGroup {
  static const String assistant = 'assistant';
  static const String voice = 'voice';
  static const String communication = 'communication';
  static const String notifications = 'notifications';
  static const String scheduling = 'scheduling';
  static const String deviceControl = 'device_control';
  static const String background = 'background';
  static const String privacy = 'privacy';
  static const String system = 'system';
}

/// Stable permission identifiers.
///
/// Keep these identifiers consistent with:
/// - PermissionConstants
/// - NativeBridgeService
/// - Permission Centre UI
/// - Permission request handlers
abstract final class AppPermissionIds {
  static const String microphone = 'microphone';
  static const String contacts = 'contacts';
  static const String phone = 'phone';
  static const String callPhone = 'call_phone';
  static const String sendSms = 'send_sms';

  static const String notificationListener =
      'notification_listener';

  static const String exactAlarm = 'exact_alarm';
  static const String batteryOptimization =
      'battery_optimization';

  static const String bluetoothConnect =
      'bluetooth_connect';
  static const String bluetoothScan = 'bluetooth_scan';

  static const String camera = 'camera';
  static const String readCalendar = 'read_calendar';
  static const String writeCalendar = 'write_calendar';

  static const String postNotifications =
      'post_notifications';

  static const String foregroundServiceMicrophone =
      'foreground_service_microphone';

  static const String doNotDisturbAccess =
      'do_not_disturb_access';
}

/// Immutable permission information model.
///
/// This is the model consumed by Permission Centre screens and tiles.
class AppPermissionModel {
  const AppPermissionModel({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.status,
    required this.importance,
    this.permissionName,
    this.reason,
    this.settingsLabel,
    this.group = AppPermissionGroup.system,
    this.isFeatureAvailable = true,
    this.isRequestable = true,
    this.requiresSettings = false,
    this.isRequiredForCurrentAction = false,
    this.isGrantedByDefault = false,
    this.requiresUserInitiatedAction = false,
    this.minimumAndroidSdk,
    this.maximumAndroidSdk,
    this.lastCheckedAt,
    this.lastRequestedAt,
    this.metadataJson,
  });

  /// Stable internal permission identifier.
  final String id;

  /// User-facing permission title.
  final String title;

  /// Explanation shown in the Permission Centre.
  final String description;

  /// Permission type.
  final AppPermissionType type;

  /// Latest known Android permission status.
  final AppPermissionStatus status;

  /// Importance for Kutty's current feature set.
  final AppPermissionImportance importance;

  /// Android permission name, if applicable.
  ///
  /// Example:
  /// android.permission.RECORD_AUDIO
  final String? permissionName;

  /// Explanation for why the permission is needed
  /// or why it is currently unavailable.
  final String? reason;

  /// Label for the Android settings destination.
  ///
  /// Example: Open notification access settings.
  final String? settingsLabel;

  /// Permission group.
  final String group;

  /// Whether the associated feature is supported
  /// on this device and Android version.
  final bool isFeatureAvailable;

  /// Whether the permission can be requested through
  /// the Android runtime permission API.
  final bool isRequestable;

  /// Whether the user must open Android settings
  /// instead of using a runtime permission request.
  final bool requiresSettings;

  /// Whether the permission is required for the
  /// currently selected action.
  final bool isRequiredForCurrentAction;

  /// Whether Android grants this permission by default
  /// or the permission is not applicable to the current device.
  final bool isGrantedByDefault;

  /// Whether the action requires an explicit user action,
  /// such as opening a settings screen.
  final bool requiresUserInitiatedAction;

  /// Minimum Android SDK supported by this permission.
  final int? minimumAndroidSdk;

  /// Maximum Android SDK supported by this permission.
  final int? maximumAndroidSdk;

  /// Last time the permission status was checked.
  final DateTime? lastCheckedAt;

  /// Last time Kutty attempted to request this permission.
  final DateTime? lastRequestedAt;

  /// Optional additional metadata stored as JSON.
  final String? metadataJson;

  // -------------------------------------------------------------------------
  // Computed status properties
  // -------------------------------------------------------------------------

  bool get isGranted =>
      status == AppPermissionStatus.granted;

  bool get isDenied =>
      status == AppPermissionStatus.denied;

  bool get isPermanentlyDenied =>
      status == AppPermissionStatus.permanentlyDenied;

  bool get isRestricted =>
      status == AppPermissionStatus.restricted;

  bool get isUnavailable =>
      status == AppPermissionStatus.unavailable;

  bool get isChecking =>
      status == AppPermissionStatus.checking;

  bool get isNotApplicable =>
      status == AppPermissionStatus.notApplicable;

  bool get needsPermission =>
      status == AppPermissionStatus.denied ||
          status == AppPermissionStatus.permanentlyDenied;

  bool get isResolved =>
      status != AppPermissionStatus.checking;

  bool get isGrantedOrNotRequired =>
      isGranted || isNotApplicable || isGrantedByDefault;

  bool get canRequest =>
      isFeatureAvailable &&
          isRequestable &&
          !requiresSettings &&
          status == AppPermissionStatus.denied;

  bool get canOpenSettings =>
      isFeatureAvailable &&
          (requiresSettings ||
              status == AppPermissionStatus.permanentlyDenied);

  bool get requiresUserAttention =>
      isRequiredForCurrentAction &&
          !isGrantedOrNotRequired &&
          status != AppPermissionStatus.unavailable &&
          status != AppPermissionStatus.restricted;

  bool get blocksCurrentAction =>
      isRequiredForCurrentAction &&
          !isGrantedOrNotRequired;

  bool get isOptional =>
      importance == AppPermissionImportance.optional;

  bool get isRequired =>
      importance == AppPermissionImportance.required;

  bool get isRecommended =>
      importance == AppPermissionImportance.recommended;

  /// The action the Permission Centre should present.
  ///
  /// This is a UI recommendation only.
  /// The controller must re-check Android state before acting.
  AppPermissionAction get recommendedAction {
    if (!isFeatureAvailable ||
        status == AppPermissionStatus.unavailable ||
        status == AppPermissionStatus.restricted ||
        status == AppPermissionStatus.notApplicable ||
        status == AppPermissionStatus.granted ||
        status == AppPermissionStatus.checking) {
      return AppPermissionAction.none;
    }

    if (status == AppPermissionStatus.permanentlyDenied) {
      return AppPermissionAction.openSettings;
    }

    if (requiresSettings ||
        type == AppPermissionType.specialAccess ||
        type == AppPermissionType.notificationListener ||
        type == AppPermissionType.exactAlarm ||
        type == AppPermissionType.backgroundAccess ||
        type == AppPermissionType.systemSetting) {
      return AppPermissionAction.openSettings;
    }

    if (status == AppPermissionStatus.denied &&
        isRequestable) {
      return AppPermissionAction.request;
    }

    return AppPermissionAction.none;
  }

  /// Whether the permission is applicable to the current
  /// Android version.
  bool isApplicableForSdk(int sdkVersion) {
    if (minimumAndroidSdk != null &&
        sdkVersion < minimumAndroidSdk!) {
      return false;
    }

    if (maximumAndroidSdk != null &&
        sdkVersion > maximumAndroidSdk!) {
      return false;
    }

    return true;
  }

  // -------------------------------------------------------------------------
  // Copy
  // -------------------------------------------------------------------------

  AppPermissionModel copyWith({
    String? id,
    String? title,
    String? description,
    AppPermissionType? type,
    AppPermissionStatus? status,
    AppPermissionImportance? importance,
    String? permissionName,
    bool clearPermissionName = false,
    String? reason,
    bool clearReason = false,
    String? settingsLabel,
    bool clearSettingsLabel = false,
    String? group,
    bool? isFeatureAvailable,
    bool? isRequestable,
    bool? requiresSettings,
    bool? isRequiredForCurrentAction,
    bool? isGrantedByDefault,
    bool? requiresUserInitiatedAction,
    int? minimumAndroidSdk,
    bool clearMinimumAndroidSdk = false,
    int? maximumAndroidSdk,
    bool clearMaximumAndroidSdk = false,
    DateTime? lastCheckedAt,
    bool clearLastCheckedAt = false,
    DateTime? lastRequestedAt,
    bool clearLastRequestedAt = false,
    String? metadataJson,
    bool clearMetadataJson = false,
  }) {
    return AppPermissionModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      type: type ?? this.type,
      status: status ?? this.status,
      importance: importance ?? this.importance,
      permissionName: clearPermissionName
          ? null
          : permissionName ?? this.permissionName,
      reason: clearReason ? null : reason ?? this.reason,
      settingsLabel: clearSettingsLabel
          ? null
          : settingsLabel ?? this.settingsLabel,
      group: group ?? this.group,
      isFeatureAvailable:
      isFeatureAvailable ?? this.isFeatureAvailable,
      isRequestable: isRequestable ?? this.isRequestable,
      requiresSettings:
      requiresSettings ?? this.requiresSettings,
      isRequiredForCurrentAction:
      isRequiredForCurrentAction ??
          this.isRequiredForCurrentAction,
      isGrantedByDefault:
      isGrantedByDefault ?? this.isGrantedByDefault,
      requiresUserInitiatedAction:
      requiresUserInitiatedAction ??
          this.requiresUserInitiatedAction,
      minimumAndroidSdk: clearMinimumAndroidSdk
          ? null
          : minimumAndroidSdk ?? this.minimumAndroidSdk,
      maximumAndroidSdk: clearMaximumAndroidSdk
          ? null
          : maximumAndroidSdk ?? this.maximumAndroidSdk,
      lastCheckedAt: clearLastCheckedAt
          ? null
          : lastCheckedAt ?? this.lastCheckedAt,
      lastRequestedAt: clearLastRequestedAt
          ? null
          : lastRequestedAt ?? this.lastRequestedAt,
      metadataJson: clearMetadataJson
          ? null
          : metadataJson ?? this.metadataJson,
    );
  }

  // -------------------------------------------------------------------------
  // Validation
  // -------------------------------------------------------------------------

  List<String> validate() {
    final errors = <String>[];

    if (id.trim().isEmpty) {
      errors.add('Permission ID is required.');
    }

    if (title.trim().isEmpty) {
      errors.add('Permission title is required.');
    }

    if (description.trim().isEmpty) {
      errors.add('Permission description is required.');
    }

    if (group.trim().isEmpty) {
      errors.add('Permission group is required.');
    }

    if (requiresSettings && isRequestable) {
      errors.add(
        'A settings-based permission cannot also be '
            'marked as runtime-requestable.',
      );
    }

    if (isRequestable &&
        (type == AppPermissionType.specialAccess ||
            type == AppPermissionType.notificationListener ||
            type == AppPermissionType.exactAlarm ||
            type == AppPermissionType.backgroundAccess ||
            type == AppPermissionType.systemSetting)) {
      errors.add(
        'This permission type should use a settings-based '
            'permission flow.',
      );
    }

    if (minimumAndroidSdk != null &&
        minimumAndroidSdk! < 1) {
      errors.add('Minimum Android SDK must be positive.');
    }

    if (maximumAndroidSdk != null &&
        maximumAndroidSdk! < 1) {
      errors.add('Maximum Android SDK must be positive.');
    }

    if (minimumAndroidSdk != null &&
        maximumAndroidSdk != null &&
        minimumAndroidSdk! > maximumAndroidSdk!) {
      errors.add(
        'Minimum Android SDK cannot exceed maximum SDK.',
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

  // -------------------------------------------------------------------------
  // Serialization
  // -------------------------------------------------------------------------

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'type': type.name,
      'status': status.name,
      'importance': importance.name,
      'permission_name': permissionName,
      'reason': reason,
      'settings_label': settingsLabel,
      'group': group,
      'is_feature_available': isFeatureAvailable,
      'is_requestable': isRequestable,
      'requires_settings': requiresSettings,
      'is_required_for_current_action':
      isRequiredForCurrentAction,
      'is_granted_by_default': isGrantedByDefault,
      'requires_user_initiated_action':
      requiresUserInitiatedAction,
      'minimum_android_sdk': minimumAndroidSdk,
      'maximum_android_sdk': maximumAndroidSdk,
      'last_checked_at':
      lastCheckedAt?.millisecondsSinceEpoch,
      'last_requested_at':
      lastRequestedAt?.millisecondsSinceEpoch,
      'metadata_json': metadataJson,
    };
  }

  factory AppPermissionModel.fromMap(
      Map<String, dynamic> map,
      ) {
    return AppPermissionModel(
      id: _readString(map['id']),
      title: _readString(map['title']),
      description: _readString(map['description']),
      type: _readEnum(
        AppPermissionType.values,
        map['type'],
        AppPermissionType.runtime,
      ),
      status: _readEnum(
        AppPermissionStatus.values,
        map['status'],
        AppPermissionStatus.checking,
      ),
      importance: _readEnum(
        AppPermissionImportance.values,
        map['importance'],
        AppPermissionImportance.optional,
      ),
      permissionName:
      _readNullableString(map['permission_name']),
      reason: _readNullableString(map['reason']),
      settingsLabel:
      _readNullableString(map['settings_label']),
      group: _readString(
        map['group'],
        fallback: AppPermissionGroup.system,
      ),
      isFeatureAvailable: _readBool(
        map['is_feature_available'],
        fallback: true,
      ),
      isRequestable: _readBool(
        map['is_requestable'],
        fallback: true,
      ),
      requiresSettings: _readBool(
        map['requires_settings'],
      ),
      isRequiredForCurrentAction: _readBool(
        map['is_required_for_current_action'],
      ),
      isGrantedByDefault: _readBool(
        map['is_granted_by_default'],
      ),
      requiresUserInitiatedAction: _readBool(
        map['requires_user_initiated_action'],
      ),
      minimumAndroidSdk:
      _readNullableInt(map['minimum_android_sdk']),
      maximumAndroidSdk:
      _readNullableInt(map['maximum_android_sdk']),
      lastCheckedAt: _readDateTime(
        map['last_checked_at'],
      ),
      lastRequestedAt: _readDateTime(
        map['last_requested_at'],
      ),
      metadataJson:
      _readNullableString(map['metadata_json']),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory AppPermissionModel.fromJson(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map) {
      throw const FormatException(
        'Permission JSON must contain an object.',
      );
    }

    return AppPermissionModel.fromMap(
      Map<String, dynamic>.from(decoded),
    );
  }

  @override
  String toString() {
    return 'AppPermissionModel('
        'id: $id, '
        'type: ${type.name}, '
        'status: ${status.name}, '
        'importance: ${importance.name}'
        ')';
  }
}

// ---------------------------------------------------------------------------
// Conversion to the existing AppPermissionTile DTO
// ---------------------------------------------------------------------------

/// The existing AppPermissionTile code uses AppPermissionInfo.
///
/// This adapter allows the model to feed that widget without
/// changing the tile's public constructor.
class AppPermissionInfo {
  const AppPermissionInfo({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.status,
    required this.importance,
    this.permissionName,
    this.reason,
    this.settingsLabel,
    this.isFeatureAvailable = true,
    this.isRequestable = true,
    this.requiresSettings = false,
    this.isRequiredForCurrentAction = false,
  });

  final String id;
  final String title;
  final String description;
  final AppPermissionType type;
  final AppPermissionStatus status;
  final AppPermissionImportance importance;
  final String? permissionName;
  final String? reason;
  final String? settingsLabel;
  final bool isFeatureAvailable;
  final bool isRequestable;
  final bool requiresSettings;
  final bool isRequiredForCurrentAction;
}

extension AppPermissionModelTileAdapter
on AppPermissionModel {
  AppPermissionInfo toPermissionInfo() {
    return AppPermissionInfo(
      id: id,
      title: title,
      description: description,
      type: type,
      status: status,
      importance: importance,
      permissionName: permissionName,
      reason: reason,
      settingsLabel: settingsLabel,
      isFeatureAvailable: isFeatureAvailable,
      isRequestable: isRequestable,
      requiresSettings: requiresSettings,
      isRequiredForCurrentAction:
      isRequiredForCurrentAction,
    );
  }
}

// ---------------------------------------------------------------------------
// Conversion helpers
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

int? _readNullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();

  if (value is String) {
    return int.tryParse(value);
  }

  return null;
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

T _readEnum<T extends Enum>(
    List<T> values,
    dynamic value,
    T fallback,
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
