
import 'package:drift/drift.dart';

/// Stores locally discovered Android applications.
///
/// This table is a local cache of installed application metadata.
///
/// Discovery:
/// - Android Kotlin PackageManager discovers installed applications.
/// - Flutter receives the discovered application information.
/// - The repository inserts or updates records in this table.
///
/// Security:
/// - An installed app is NOT automatically approved for Kutty.
/// - User-specific access is stored separately in app_access_rules.
/// - Supported actions are stored separately in app_capabilities.
/// - Actual package installation and availability must be rechecked
///   before attempting to launch an application.
@DataClassName('InstalledApp')
class InstalledAppsTable extends Table {
  /// Unique local database ID.
  IntColumn get id => integer().autoIncrement()();

  /// Android application package name.
  ///
  /// Examples:
  /// com.google.android.youtube
  /// com.whatsapp
  ///
  /// Package name is the stable application identifier.
  TextColumn get packageName => text().named('package_name')();

  /// Application display name.
  ///
  /// Example: YouTube, WhatsApp, Chrome.
  TextColumn get appName => text().named('app_name')();

  /// Application version name.
  ///
  /// Example: 20.10.35.
  TextColumn get versionName =>
      text().named('version_name').nullable()();

  /// Application version code.
  IntColumn get versionCode =>
      integer().named('version_code').nullable()();

  /// Android application icon reference.
  ///
  /// This may be a native icon identifier or a locally managed
  /// reference. Do not assume this is a valid Flutter asset path.
  TextColumn get iconReference =>
      text().named('icon_reference').nullable()();

  /// Whether Android currently reports the application as installed.
  ///
  /// This is cached information. Recheck with Android before launch.
  BoolColumn get isInstalled =>
      boolean().named('is_installed').withDefault(const Constant(true))();

  /// Whether this application is a system application.
  BoolColumn get isSystemApp =>
      boolean().named('is_system_app').withDefault(const Constant(false))();

  /// Whether the application is updated as a system application.
  BoolColumn get isUpdatedSystemApp =>
      boolean()
          .named('is_updated_system_app')
          .withDefault(const Constant(false))();

  /// Whether the application is enabled on the device.
  ///
  /// Disabled applications cannot normally be launched.
  BoolColumn get isEnabled =>
      boolean().named('is_enabled').withDefault(const Constant(true))();

  /// Whether the application has a launchable activity.
  ///
  /// This is discovery metadata, not a guarantee that launch will succeed.
  BoolColumn get isLaunchable =>
      boolean().named('is_launchable').withDefault(const Constant(false))();

  /// Whether the application is visible to the current Android package
  /// visibility configuration.
  ///
  /// This should be updated when discovery is performed.
  BoolColumn get isVisibleToAssistant =>
      boolean()
          .named('is_visible_to_assistant')
          .withDefault(const Constant(true))();

  /// Application category.
  ///
  /// Examples:
  /// communication, entertainment, productivity, social,
  /// browser, system, other.
  TextColumn get category =>
      text().named('category').withDefault(const Constant('other'))();

  /// Optional application installer package.
  ///
  /// Example: com.android.vending.
  TextColumn get installerPackageName =>
      text().named('installer_package_name').nullable()();

  /// First time the application was installed, if available.
  ///
  /// UTC epoch milliseconds.
  IntColumn get firstInstallTime =>
      integer().named('first_install_time').nullable()();

  /// Last time the application was updated, if available.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lastUpdateTime =>
      integer().named('last_update_time').nullable()();

  /// Whether this app was discovered by the most recent full scan.
  ///
  /// Useful for identifying applications no longer returned by Android.
  BoolColumn get foundInLastScan =>
      boolean()
          .named('found_in_last_scan')
          .withDefault(const Constant(true))();

  /// Timestamp of the last successful discovery.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lastDiscoveredAt =>
      integer().named('last_discovered_at')();

  /// Optional extra metadata returned by Android.
  ///
  /// Store valid JSON only. Do not store sensitive application data.
  TextColumn get metadataJson =>
      text().named('metadata_json').nullable()();

  /// Record creation timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get createdAt => integer().named('created_at')();

  /// Last metadata update timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get updatedAt => integer().named('updated_at')();

  @override
  String get tableName => 'installed_apps';

  @override
  Set<Column> get primaryKey => {id};

  /// A package must appear only once in the local installed-app cache.
  @override
  List<Set<Column>> get uniqueKeys => [
    {packageName},
  ];
}
