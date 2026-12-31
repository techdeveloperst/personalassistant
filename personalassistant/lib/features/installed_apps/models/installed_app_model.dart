/// Kutty – Installed App Model
///
/// Represents an application discovered on the Android device.
///
/// Responsibilities:
/// - Store installed application details.
/// - Identify user and system applications.
/// - Track explicit user approval for Kutty.
/// - Track whether Android reports the app as enabled and launchable.
/// - Support filtering, searching, copying and local JSON persistence.
///
/// Security:
/// - Access is denied by default.
/// - An app is considered accessible only when both [isAllowed] and
///   [accessStatus] explicitly indicate approval.
/// - This model does not launch applications, inspect notifications, or
///   request Android permissions. Those operations belong to the native
///   services and must independently enforce the user's approval.
enum InstalledAppType {
  user,
  system,
  unknown,
}

enum InstalledAppAccessStatus {
  notAllowed,
  allowed,
  restricted,
}

class InstalledAppModel {
  /// Android package name, for example `com.whatsapp`.
  final String packageName;

  /// User-visible application name.
  final String appName;

  /// Optional application version name.
  final String? versionName;

  /// Optional Android version code.
  final int? versionCode;

  /// Whether Android identifies this as a system application.
  final bool isSystemApp;

  /// Whether Android reports that this application is enabled.
  final bool isEnabled;

  /// Whether Android reports that this application has a launch intent.
  final bool isLaunchable;

  /// Whether the user has explicitly approved Kutty to use this application.
  ///
  /// This is not an Android runtime permission. It is the app-level approval
  /// controlled by the user in Kutty's Approved Apps screen.
  final bool isAllowed;

  /// Current user-controlled access status.
  final InstalledAppAccessStatus accessStatus;

  /// Optional category supplied by the Android discovery layer.
  final String? category;

  /// Optional Base64-encoded application icon.
  ///
  /// Keep null if the native layer does not provide an icon.
  final String? iconBase64;

  /// When Kutty first discovered this application, if known.
  final DateTime? discoveredAt;

  /// When this application's metadata was last refreshed, if known.
  final DateTime? lastUpdatedAt;

  const InstalledAppModel({
    required this.packageName,
    required this.appName,
    this.versionName,
    this.versionCode,
    this.isSystemApp = false,
    this.isEnabled = true,
    this.isLaunchable = true,
    this.isAllowed = false,
    this.accessStatus = InstalledAppAccessStatus.notAllowed,
    this.category,
    this.iconBase64,
    this.discoveredAt,
    this.lastUpdatedAt,
  });

  // ---------------------------------------------------------------------------
  // DERIVED DETAILS
  // ---------------------------------------------------------------------------

  InstalledAppType get appType =>
      isSystemApp ? InstalledAppType.system : InstalledAppType.user;

  bool get isUserApp => !isSystemApp;

  /// Compatibility alias for existing UI and service code.
  bool get isSystem => isSystemApp;

  /// True only when the user has explicitly approved this app.
  ///
  /// A mismatch between the boolean and enum is treated as denied.
  bool get isAccessible =>
      isAllowed && accessStatus == InstalledAppAccessStatus.allowed;

  /// Whether Android says the app can currently be launched.
  ///
  /// This does not imply that Kutty is authorized to launch it.
  bool get canLaunch => isEnabled && isLaunchable;

  /// Whether both core identifying fields contain usable values.
  bool get hasValidPackageName => packageName.trim().isNotEmpty;

  bool get hasValidName => appName.trim().isNotEmpty;

  bool get isValid => hasValidPackageName && hasValidName;

  String get displayName {
    final name = appName.trim();
    return name.isEmpty ? packageName.trim() : name;
  }

  /// Normalized text suitable for case-insensitive search.
  String get searchableText =>
      '${appName.trim()} ${packageName.trim()} ${(category ?? '').trim()}'
          .toLowerCase();

  bool matchesSearch(String query) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return true;
    return searchableText.contains(normalizedQuery);
  }

  // ---------------------------------------------------------------------------
  // ACCESS MANAGEMENT
  // ---------------------------------------------------------------------------

  /// Returns an approved copy after the user explicitly grants app access.
  ///
  /// Persist the resulting value through the app-access repository/service.
  InstalledAppModel allowAccess({DateTime? updatedAt}) {
    return copyWith(
      isAllowed: true,
      accessStatus: InstalledAppAccessStatus.allowed,
      lastUpdatedAt: updatedAt ?? DateTime.now(),
    );
  }

  /// Returns a denied copy after the user revokes app access.
  InstalledAppModel revokeAccess({DateTime? updatedAt}) {
    return copyWith(
      isAllowed: false,
      accessStatus: InstalledAppAccessStatus.notAllowed,
      lastUpdatedAt: updatedAt ?? DateTime.now(),
    );
  }

  /// Returns a restricted copy.
  ///
  /// Restricted apps are not accessible, even if stale persisted data
  /// contains `isAllowed: true`.
  InstalledAppModel restrictAccess({DateTime? updatedAt}) {
    return copyWith(
      isAllowed: false,
      accessStatus: InstalledAppAccessStatus.restricted,
      lastUpdatedAt: updatedAt ?? DateTime.now(),
    );
  }

  // ---------------------------------------------------------------------------
  // COPY / REFRESH
  // ---------------------------------------------------------------------------

  /// Creates a new instance while retaining unchanged values.
  ///
  /// Nullable fields have explicit clear flags so callers can distinguish
  /// "leave unchanged" from "set to null".
  InstalledAppModel copyWith({
    String? packageName,
    String? appName,
    String? versionName,
    bool clearVersionName = false,
    int? versionCode,
    bool clearVersionCode = false,
    bool? isSystemApp,
    bool? isEnabled,
    bool? isLaunchable,
    bool? isAllowed,
    InstalledAppAccessStatus? accessStatus,
    String? category,
    bool clearCategory = false,
    String? iconBase64,
    bool clearIcon = false,
    DateTime? discoveredAt,
    bool clearDiscoveredAt = false,
    DateTime? lastUpdatedAt,
    bool clearLastUpdatedAt = false,
  }) {
    // Keep the two approval fields consistent when callers update either one.
    // Explicit accessStatus takes precedence; otherwise an explicit isAllowed
    // value updates the status as well.
    final nextAccessStatus = accessStatus ??
        (isAllowed == null
            ? this.accessStatus
            : isAllowed
            ? InstalledAppAccessStatus.allowed
            : InstalledAppAccessStatus.notAllowed);

    final nextIsAllowed =
        nextAccessStatus == InstalledAppAccessStatus.allowed;

    return InstalledAppModel(
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      versionName:
      clearVersionName ? null : versionName ?? this.versionName,
      versionCode:
      clearVersionCode ? null : versionCode ?? this.versionCode,
      isSystemApp: isSystemApp ?? this.isSystemApp,
      isEnabled: isEnabled ?? this.isEnabled,
      isLaunchable: isLaunchable ?? this.isLaunchable,
      isAllowed: nextIsAllowed,
      accessStatus: nextAccessStatus,
      category: clearCategory ? null : category ?? this.category,
      iconBase64: clearIcon ? null : iconBase64 ?? this.iconBase64,
      discoveredAt:
      clearDiscoveredAt ? null : discoveredAt ?? this.discoveredAt,
      lastUpdatedAt:
      clearLastUpdatedAt ? null : lastUpdatedAt ?? this.lastUpdatedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON SERIALIZATION
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'packageName': packageName,
      'appName': appName,
      'versionName': versionName,
      'versionCode': versionCode,
      'isSystemApp': isSystemApp,
      'isEnabled': isEnabled,
      'isLaunchable': isLaunchable,
      'isAllowed': isAllowed,
      'accessStatus': accessStatus.name,
      'category': category,
      'iconBase64': iconBase64,
      'discoveredAt': discoveredAt?.toIso8601String(),
      'lastUpdatedAt': lastUpdatedAt?.toIso8601String(),
    };
  }

  factory InstalledAppModel.fromJson(Map<String, dynamic> json) {
    final rawStatus = _readEnum<InstalledAppAccessStatus>(
      InstalledAppAccessStatus.values,
      json['accessStatus'],
      InstalledAppAccessStatus.notAllowed,
    );

    final hasAllowedField = json.containsKey('isAllowed');
    final rawAllowed = json['isAllowed'] == true;

    // Backward compatibility:
    // - Old records may have only isAllowed.
    // - New records store both isAllowed and accessStatus.
    // - Restricted status always wins over stale approval data.
    final resolvedStatus = switch (rawStatus) {
      InstalledAppAccessStatus.restricted =>
      InstalledAppAccessStatus.restricted,
      InstalledAppAccessStatus.allowed =>
      (!hasAllowedField || rawAllowed)
          ? InstalledAppAccessStatus.allowed
          : InstalledAppAccessStatus.notAllowed,
      InstalledAppAccessStatus.notAllowed =>
      (!hasAllowedField && rawAllowed)
          ? InstalledAppAccessStatus.allowed
          : InstalledAppAccessStatus.notAllowed,
    };

    final packageName = _readString(json['packageName']).trim();
    final appName = _readString(json['appName']).trim();

    return InstalledAppModel(
      packageName: packageName,
      appName: appName,
      versionName: _readNullableString(json['versionName']),
      versionCode: _readNullableInt(json['versionCode']),
      isSystemApp: json['isSystemApp'] == true,
      isEnabled: json['isEnabled'] != false,
      isLaunchable: json['isLaunchable'] != false,
      isAllowed: resolvedStatus == InstalledAppAccessStatus.allowed,
      accessStatus: resolvedStatus,
      category: _readNullableString(json['category']),
      iconBase64: _readNullableString(json['iconBase64']),
      discoveredAt: _readNullableDate(json['discoveredAt']),
      lastUpdatedAt: _readNullableDate(json['lastUpdatedAt']),
    );
  }

  // ---------------------------------------------------------------------------
  // SAFE JSON HELPERS
  // ---------------------------------------------------------------------------

  static String _readString(dynamic value) {
    return value is String ? value : '';
  }

  static String? _readNullableString(dynamic value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static int? _readNullableInt(dynamic value) {
    if (value is int) return value;
    if (value is num && value.isFinite) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static DateTime? _readNullableDate(dynamic value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value.trim());
    if (value is int) {
      // Accept epoch milliseconds from older/native serialized records.
      try {
        return DateTime.fromMillisecondsSinceEpoch(value);
      } on RangeError {
        return null;
      }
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

  // ---------------------------------------------------------------------------
  // EQUALITY
  // ---------------------------------------------------------------------------

  /// Package name uniquely identifies an installed Android app on a device.
  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is InstalledAppModel &&
            other.packageName.trim().toLowerCase() ==
                packageName.trim().toLowerCase();
  }

  @override
  int get hashCode => packageName.trim().toLowerCase().hashCode;

  @override
  String toString() {
    return 'InstalledAppModel('
        'appName: $appName, '
        'packageName: $packageName, '
        'isSystemApp: $isSystemApp, '
        'isAllowed: $isAllowed, '
        'accessStatus: ${accessStatus.name}'
        ')';
  }
}
