import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/tables/installed_apps_table.dart';
import '../database/tables/app_capabilities_table.dart';
import '../database/tables/app_access_table.dart';
import '../../features/installed_apps/models/installed_app_model.dart';

/// Data received from the Android native app-discovery service.
///
/// Kotlin PackageManager should provide this information through
/// NativeBridgeService.
///
/// This class represents device discovery only.
/// It does not represent user approval.
class DiscoveredApp {
  const DiscoveredApp({
    required this.packageName,
    required this.appName,
    this.versionName,
    this.versionCode,
    this.iconReference,
    this.isSystemApp = false,
    this.isUpdatedSystemApp = false,
    this.isEnabled = true,
    this.isLaunchable = false,
    this.category = 'other',
    this.installerPackageName,
    this.firstInstallTime,
    this.lastUpdateTime,
    this.metadata = const {},
  });

  final String packageName;
  final String appName;

  final String? versionName;
  final int? versionCode;
  final String? iconReference;

  final bool isSystemApp;
  final bool isUpdatedSystemApp;
  final bool isEnabled;
  final bool isLaunchable;

  final String category;
  final String? installerPackageName;

  final DateTime? firstInstallTime;
  final DateTime? lastUpdateTime;

  final Map<String, dynamic> metadata;
}

/// Installed-app scan result.
class InstalledAppsSyncResult {
  const InstalledAppsSyncResult({
    required this.totalDiscovered,
    required this.inserted,
    required this.updated,
    required this.markedUninstalled,
  });

  final int totalDiscovered;
  final int inserted;
  final int updated;
  final int markedUninstalled;
}

/// Repository for installed application management.
///
/// Responsibilities:
/// - Store Android-discovered applications.
/// - Synchronise the installed application cache.
/// - Search and filter applications.
/// - Detect removed applications.
/// - Read supported application capabilities.
/// - Merge installed-app metadata with per-user approval state.
/// - Create blocked-by-default access records for newly discovered apps.
/// - Persist explicit approval and revocation for one local user.
///
/// Android runtime and special permissions remain separate and must be
/// checked by the relevant platform/service layer at execution time.
class InstalledAppsRepository {
  InstalledAppsRepository({
    required this._database,
  });

  final AppDatabase _database;

  // ==========================================================
  // TABLE ACCESS
  // ==========================================================

  $InstalledAppsTableTable get _apps =>
      _database.installedAppsTable;

  $AppCapabilitiesTableTable get _capabilities =>
      _database.appCapabilitiesTable;

  // ==========================================================
  // GET ALL INSTALLED APPS
  // ==========================================================

  /// Get all applications currently marked as installed.
  ///
  /// By default, disabled and system apps are included.
  Future<List<InstalledApp>> getInstalledApps({
    bool includeSystemApps = true,
    bool includeDisabledApps = true,
  }) async {
    final query = _database.select(_apps)
      ..where((table) {
        var condition = table.isInstalled.equals(true);

        if (!includeSystemApps) {
          condition = condition &
          table.isSystemApp.equals(false);
        }

        if (!includeDisabledApps) {
          condition = condition &
          table.isEnabled.equals(true);
        }

        return condition;
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.appName,
          mode: OrderingMode.asc,
        ),
      ]);

    return query.get();
  }

  /// Get all installed applications that Android reports
  /// as launchable.
  Future<List<InstalledApp>> getLaunchableApps() async {
    return (_database.select(_apps)
      ..where((table) {
        return table.isInstalled.equals(true) &
        table.isEnabled.equals(true) &
        table.isLaunchable.equals(true);
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.appName,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  /// Get installed user applications.
  Future<List<InstalledApp>> getUserApps() async {
    return (_database.select(_apps)
      ..where((table) {
        return table.isInstalled.equals(true) &
        table.isSystemApp.equals(false);
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.appName,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  /// Get installed system applications.
  Future<List<InstalledApp>> getSystemApps() async {
    return (_database.select(_apps)
      ..where((table) {
        return table.isInstalled.equals(true) &
        table.isSystemApp.equals(true);
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.appName,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  // ==========================================================
  // GET APP BY PACKAGE NAME
  // ==========================================================

  /// Retrieve an application using its Android package name.
  Future<InstalledApp?> getAppByPackageName(
      String packageName,
      ) async {
    final normalizedPackage = packageName.trim();

    if (normalizedPackage.isEmpty) {
      return null;
    }

    return (_database.select(_apps)
      ..where((table) {
        return table.packageName.equals(normalizedPackage) &
        table.isInstalled.equals(true);
      }))
        .getSingleOrNull();
  }

  /// Check whether an application is installed in the cache.
  Future<bool> isAppInstalled(
      String packageName,
      ) async {
    final app = await getAppByPackageName(packageName);

    return app != null;
  }

  /// Check whether an application is launchable according
  /// to the latest discovery data.
  Future<bool> isAppLaunchable(
      String packageName,
      ) async {
    final app = await getAppByPackageName(packageName);

    return app != null &&
        app.isEnabled &&
        app.isLaunchable;
  }

  // ==========================================================
  // SEARCH
  // ==========================================================

  /// Search installed applications by display name or
  /// package name.
  Future<List<InstalledApp>> searchApps(
      String searchQuery, {
        bool includeSystemApps = true,
      }) async {
    final queryText = searchQuery.trim();

    if (queryText.isEmpty) {
      return getInstalledApps(
        includeSystemApps: includeSystemApps,
      );
    }

    final pattern = '%${_escapeLike(queryText)}%';

    final query = _database.select(_apps)
      ..where((table) {
        var condition = table.isInstalled.equals(true) &
        (table.appName.like(pattern) |
        table.packageName.like(pattern));

        if (!includeSystemApps) {
          condition = condition &
          table.isSystemApp.equals(false);
        }

        return condition;
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.appName,
          mode: OrderingMode.asc,
        ),
      ]);

    return query.get();
  }

  // ==========================================================
  // SYNCHRONISE DISCOVERED APPLICATIONS
  // ==========================================================

  /// Synchronise a complete Android application scan.
  ///
  /// Only call this after Android has successfully completed
  /// a full discovery scan.
  ///
  /// Do not call this with a partial list after a discovery
  /// failure. Doing so could incorrectly mark applications
  /// as uninstalled.
  Future<InstalledAppsSyncResult> syncDiscoveredApps(
      List<DiscoveredApp> discoveredApps, {
        int? userId,
      }) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    // Validate and de-duplicate native discovery results.
    final uniqueApps = <String, DiscoveredApp>{};

    for (final app in discoveredApps) {
      final packageName = app.packageName.trim();
      final appName = app.appName.trim();

      if (packageName.isEmpty || appName.isEmpty) {
        continue;
      }

      if (!_isValidPackageName(packageName)) {
        continue;
      }

      uniqueApps[packageName] = app;
    }

    var inserted = 0;
    var updated = 0;
    var markedUninstalled = 0;

    await _database.transaction(() async {
      final existingApps = await _database.select(_apps).get();

      final existingByPackage = <String, InstalledApp>{
        for (final app in existingApps)
          app.packageName: app,
      };

      final discoveredPackageNames = uniqueApps.keys.toSet();

      // ------------------------------------------------------
      // INSERT OR UPDATE DISCOVERED APPLICATIONS
      // ------------------------------------------------------

      for (final entry in uniqueApps.entries) {
        final packageName = entry.key;
        final discovered = entry.value;

        final previous = existingByPackage[packageName];

        final metadataJson = jsonEncode(
          discovered.metadata,
        );

        if (previous == null) {
          await _database.into(_apps).insert(
            InstalledAppsTableCompanion.insert(
              packageName: packageName,
              appName: discovered.appName.trim(),
              versionName: Value(discovered.versionName),
              versionCode: Value(discovered.versionCode),
              iconReference: Value(
                discovered.iconReference,
              ),
              isInstalled: const Value(true),
              isSystemApp: Value(discovered.isSystemApp),
              isUpdatedSystemApp: Value(
                discovered.isUpdatedSystemApp,
              ),
              isEnabled: Value(discovered.isEnabled),
              isLaunchable: Value(discovered.isLaunchable),
              isVisibleToAssistant: const Value(false),
              category: Value(
                discovered.category.trim().isEmpty
                    ? 'other'
                    : discovered.category.trim().toLowerCase(),
              ),
              installerPackageName: Value(
                discovered.installerPackageName,
              ),
              firstInstallTime: Value(
                discovered.firstInstallTime?.millisecondsSinceEpoch,
              ),
              lastUpdateTime: Value(
                discovered.lastUpdateTime?.millisecondsSinceEpoch,
              ),
              foundInLastScan: const Value(true),
              lastDiscoveredAt: now,
              metadataJson: Value(metadataJson),
              createdAt: now,
              updatedAt: now,
            ),
          );

          inserted++;
        } else {
          await (_database.update(_apps)
            ..where((table) {
              return table.packageName.equals(packageName);
            }))
              .write(
            InstalledAppsTableCompanion(
              appName: Value(discovered.appName.trim()),
              versionName: Value(discovered.versionName),
              versionCode: Value(discovered.versionCode),
              iconReference: Value(discovered.iconReference),
              isInstalled: const Value(true),
              isSystemApp: Value(discovered.isSystemApp),
              isUpdatedSystemApp: Value(
                discovered.isUpdatedSystemApp,
              ),
              isEnabled: Value(discovered.isEnabled),
              isLaunchable: Value(discovered.isLaunchable),
              category: Value(
                discovered.category.trim().isEmpty
                    ? 'other'
                    : discovered.category.trim().toLowerCase(),
              ),
              installerPackageName: Value(
                discovered.installerPackageName,
              ),
              firstInstallTime: Value(
                discovered.firstInstallTime?.millisecondsSinceEpoch,
              ),
              lastUpdateTime: Value(
                discovered.lastUpdateTime?.millisecondsSinceEpoch,
              ),
              foundInLastScan: const Value(true),
              lastDiscoveredAt: Value(now),
              metadataJson: Value(metadataJson),
              updatedAt: Value(now),
            ),
          );

          updated++;
        }
      }

      // ------------------------------------------------------
      // MARK APPLICATIONS MISSING FROM THE COMPLETE SCAN
      // ------------------------------------------------------

      for (final existing in existingApps) {
        if (!existing.isInstalled) {
          continue;
        }

        if (discoveredPackageNames.contains(
          existing.packageName,
        )) {
          continue;
        }

        await (_database.update(_apps)
          ..where((table) {
            return table.packageName.equals(
              existing.packageName,
            );
          }))
            .write(
          InstalledAppsTableCompanion(
            isInstalled: const Value(false),
            isLaunchable: const Value(false),
            isVisibleToAssistant: const Value(false),
            foundInLastScan: const Value(false),
            updatedAt: Value(now),
          ),
        );

        markedUninstalled++;
      }
    });

    // Seed only missing rows. Existing approvals/revocations are preserved.
    if (userId != null) {
      await ensureBlockedAccessRecordsForUser(userId: userId);
    }

    return InstalledAppsSyncResult(
      totalDiscovered: uniqueApps.length,
      inserted: inserted,
      updated: updated,
      markedUninstalled: markedUninstalled,
    );
  }

  // ==========================================================
  // MARK SCAN FAILURE
  // ==========================================================

  /// Record that a discovery scan failed.
  ///
  /// This deliberately does not mark any applications as
  /// uninstalled.
  Future<void> handleDiscoveryFailure() async {
    // Keep the existing installed-app cache unchanged.
    //
    // The caller should report the discovery error to the UI
    // and retry when Android access becomes available.
  }

  // ==========================================================
  // REMOVE APP FROM CACHE
  // ==========================================================

  /// Mark a package as uninstalled without physically deleting
  /// its record.
  ///
  /// Historical records and app access rules remain available
  /// for diagnostics and future reinstall handling.
  Future<bool> markAppUninstalled(
      String packageName,
      ) async {
    final normalizedPackage = packageName.trim();

    if (normalizedPackage.isEmpty) {
      return false;
    }

    final existing = await (_database.select(_apps)
      ..where((table) {
        return table.packageName.equals(normalizedPackage);
      }))
        .getSingleOrNull();

    if (existing == null) {
      return false;
    }

    await (_database.update(_apps)
      ..where((table) {
        return table.packageName.equals(normalizedPackage);
      }))
        .write(
      InstalledAppsTableCompanion(
        isInstalled: const Value(false),
        isLaunchable: const Value(false),
        isVisibleToAssistant: const Value(false),
        foundInLastScan: const Value(false),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );

    return true;
  }


  // ==========================================================
  // USER-SCOPED APP APPROVAL INTEGRATION
  // ==========================================================

  /// Returns installed apps merged with the approval state belonging to
  /// [userId]. Missing access rows are treated as denied.
  Future<List<InstalledAppModel>> getInstalledAppsForUser({
    required int userId,
    bool includeSystemApps = true,
    bool includeDisabledApps = true,
  }) async {
    _validateUserId(userId);
    final installed = await getInstalledApps(
      includeSystemApps: includeSystemApps,
      includeDisabledApps: includeDisabledApps,
    );
    final accessRows = await (_database.select(_database.appAccessTable)
      ..where((table) => table.userId.equals(userId))).get();
    final accessByPackage = <String, AppAccess>{
      for (final row in accessRows) row.packageName: row,
    };

    return installed.map((app) {
      final access = accessByPackage[app.packageName];
      final approved = access != null &&
          access.isAllowed &&
          access.revokedAt == null;
      final restricted = !app.isEnabled || !app.isInstalled;
      final status = restricted
          ? InstalledAppAccessStatus.restricted
          : approved
          ? InstalledAppAccessStatus.allowed
          : InstalledAppAccessStatus.notAllowed;

      return InstalledAppModel(
        packageName: app.packageName,
        appName: app.appName,
        versionName: app.versionName,
        versionCode: app.versionCode,
        isSystemApp: app.isSystemApp,
        isEnabled: app.isEnabled,
        isLaunchable: app.isLaunchable,
        isAllowed: approved && !restricted,
        accessStatus: status,
        category: app.category,
        iconBase64: app.iconReference,
        discoveredAt: DateTime.fromMillisecondsSinceEpoch(app.createdAt),
        lastUpdatedAt: DateTime.fromMillisecondsSinceEpoch(app.updatedAt),
      );
    }).toList(growable: false);
  }

  /// Returns one user's access row for a package. Missing means denied.
  Future<AppAccess?> getAppAccessForPackage({
    required int userId,
    required String packageName,
  }) async {
    _validateUserId(userId);
    final package = _validatePackageName(packageName);
    return (_database.select(_database.appAccessTable)
      ..where((table) =>
      table.userId.equals(userId) &
      table.packageName.equals(package)))
        .getSingleOrNull();
  }

  /// Creates missing access rows for all currently installed apps.
  /// Existing approvals and revocations are never overwritten.
  Future<int> ensureBlockedAccessRecordsForUser({
    required int userId,
  }) async {
    _validateUserId(userId);
    final apps = await getInstalledApps();
    var inserted = 0;

    await _database.transaction(() async {
      for (final app in apps) {
        final existing = await (_database.select(_database.appAccessTable)
          ..where((table) =>
          table.userId.equals(userId) &
          table.packageName.equals(app.packageName)))
            .getSingleOrNull();
        if (existing != null) continue;

        final now = DateTime.now();
        await _database.into(_database.appAccessTable).insert(
          AppAccessTableCompanion.insert(
            id: '$userId:${app.packageName}',
            userId: userId,
            packageName: app.packageName,
            appName: app.appName,
            appIconReference: Value(app.iconReference),
            isAllowed: const Value(false),
            canLaunch: const Value(false),
            canOpenContent: const Value(false),
            canUseSupportedActions: const Value(false),
            canReadNotifications: const Value(false),
            createdAt: now,
            updatedAt: now,
          ),
          mode: InsertMode.insertOrIgnore,
        );
        inserted++;
      }
    });
    return inserted;
  }

  /// Explicitly approves an app after a user action. Capability switches
  /// remain disabled unless the caller explicitly enables them.
  Future<AppAccess> approveAppForUser({
    required int userId,
    required String packageName,
    bool allowLaunch = false,
    bool allowOpenContent = false,
    bool allowSupportedActions = false,
    bool allowNotificationReading = false,
  }) async {
    _validateUserId(userId);
    final package = _validatePackageName(packageName);
    final app = await getAppByPackageName(package);
    if (app == null || !app.isEnabled) {
      throw StateError('The application is not installed or enabled.');
    }
    if (allowLaunch && !app.isLaunchable) {
      throw StateError('The application has no launchable activity.');
    }

    await _ensureBlockedRecordForPackage(userId: userId, app: app);
    final now = DateTime.now();
    await (_database.update(_database.appAccessTable)
      ..where((table) =>
      table.userId.equals(userId) &
      table.packageName.equals(package)))
        .write(
      AppAccessTableCompanion(
        appName: Value(app.appName),
        appIconReference: Value(app.iconReference),
        isAllowed: const Value(true),
        canLaunch: Value(allowLaunch),
        canOpenContent: Value(allowOpenContent),
        canUseSupportedActions: Value(allowSupportedActions),
        canReadNotifications: Value(allowNotificationReading),
        revokedAt: const Value(null),
        updatedAt: Value(now),
      ),
    );

    final saved = await getAppAccessForPackage(
      userId: userId,
      packageName: package,
    );
    if (saved == null || !saved.isAllowed || saved.revokedAt != null) {
      throw StateError('App approval could not be confirmed after saving.');
    }
    return saved;
  }

  /// Revokes all Kutty-level capabilities for this user and app.
  /// Android OS permissions are not modified.
  Future<AppAccess?> revokeAppForUser({
    required int userId,
    required String packageName,
  }) async {
    _validateUserId(userId);
    final package = _validatePackageName(packageName);
    final existing = await getAppAccessForPackage(
      userId: userId,
      packageName: package,
    );
    if (existing == null) return null;

    final now = DateTime.now();
    await (_database.update(_database.appAccessTable)
      ..where((table) =>
      table.userId.equals(userId) &
      table.packageName.equals(package)))
        .write(
      AppAccessTableCompanion(
        isAllowed: const Value(false),
        canLaunch: const Value(false),
        canOpenContent: const Value(false),
        canUseSupportedActions: const Value(false),
        canReadNotifications: const Value(false),
        revokedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return getAppAccessForPackage(userId: userId, packageName: package);
  }

  /// Updates one of the four app-level capability switches stored in
  /// app_access_rules. Global capability definitions are not modified.
  Future<AppAccess> updateAppCapabilityForUser({
    required int userId,
    required String packageName,
    required String capabilityId,
    required bool enabled,
  }) async {
    _validateUserId(userId);
    final package = _validatePackageName(packageName);
    final capability = capabilityId.trim();
    if (capability.isEmpty) {
      throw ArgumentError.value(capabilityId, 'capabilityId', 'Capability ID is required.');
    }

    final current = await getAppAccessForPackage(
      userId: userId,
      packageName: package,
    );
    if (current == null) throw StateError('App access record was not found.');
    if (!current.isAllowed || current.revokedAt != null) {
      throw StateError('Approve the app before changing its capabilities.');
    }

    final now = DateTime.now();
    final update = switch (capability) {
      'launch_app' || 'launch' => AppAccessTableCompanion(
          canLaunch: Value(enabled), updatedAt: Value(now)),
      'open_content' || 'open_supported_content' => AppAccessTableCompanion(
          canOpenContent: Value(enabled), updatedAt: Value(now)),
      'supported_actions' || 'use_supported_actions' =>
          AppAccessTableCompanion(
              canUseSupportedActions: Value(enabled), updatedAt: Value(now)),
      'read_notifications' => AppAccessTableCompanion(
          canReadNotifications: Value(enabled), updatedAt: Value(now)),
      _ => throw ArgumentError.value(
          capabilityId, 'capabilityId', 'Unsupported app-level capability ID.'),
    };

    await (_database.update(_database.appAccessTable)
      ..where((table) =>
      table.userId.equals(userId) &
      table.packageName.equals(package)))
        .write(update);

    final saved = await getAppAccessForPackage(
      userId: userId,
      packageName: package,
    );
    if (saved == null) throw StateError('Updated access record could not be loaded.');
    return saved;
  }

  Future<void> _ensureBlockedRecordForPackage({
    required int userId,
    required InstalledApp app,
  }) async {
    final existing = await getAppAccessForPackage(
      userId: userId,
      packageName: app.packageName,
    );
    if (existing != null) return;

    final now = DateTime.now();
    await _database.into(_database.appAccessTable).insert(
      AppAccessTableCompanion.insert(
        id: '$userId:${app.packageName}',
        userId: userId,
        packageName: app.packageName,
        appName: app.appName,
        appIconReference: Value(app.iconReference),
        isAllowed: const Value(false),
        canLaunch: const Value(false),
        canOpenContent: const Value(false),
        canUseSupportedActions: const Value(false),
        canReadNotifications: const Value(false),
        createdAt: now,
        updatedAt: now,
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  int _validateUserId(int userId) {
    if (userId <= 0) {
      throw ArgumentError.value(userId, 'userId', 'A valid local user ID is required.');
    }
    return userId;
  }

  String _validatePackageName(String packageName) {
    final value = packageName.trim();
    if (!_isValidPackageName(value)) {
      throw ArgumentError.value(packageName, 'packageName', 'A valid Android package name is required.');
    }
    return value;
  }

  // ==========================================================
  // APP CAPABILITIES
  // ==========================================================

  /// Retrieve supported capabilities for a package.
  ///
  /// This is a global capability registry.
  /// It does not mean the current user has approved them.
  Future<List<AppCapability>> getSupportedCapabilities(
      String packageName,
      ) async {
    final normalizedPackage = packageName.trim();

    if (normalizedPackage.isEmpty) {
      return [];
    }

    return (_database.select(_capabilities)
      ..where((table) {
        return table.packageName.equals(normalizedPackage) &
        table.isSupported.equals(true);
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.capabilityName,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  /// Retrieve all registered capabilities for a package,
  /// including capabilities that are not currently supported.
  Future<List<AppCapability>> getAllCapabilities(
      String packageName,
      ) async {
    final normalizedPackage = packageName.trim();

    if (normalizedPackage.isEmpty) {
      return [];
    }

    return (_database.select(_capabilities)
      ..where((table) {
        return table.packageName.equals(normalizedPackage);
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.capabilityName,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  // ==========================================================
  // APP CATEGORY FILTERING
  // ==========================================================

  Future<List<InstalledApp>> getAppsByCategory(
      String category,
      ) async {
    final normalizedCategory = category.trim().toLowerCase();

    if (normalizedCategory.isEmpty) {
      return [];
    }

    return (_database.select(_apps)
      ..where((table) {
        return table.isInstalled.equals(true) &
        table.category.equals(normalizedCategory);
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.appName,
          mode: OrderingMode.asc,
        ),
      ]))
        .get();
  }

  // ==========================================================
  // APP COUNTS
  // ==========================================================

  Future<int> getInstalledAppCount() async {
    final count = _apps.packageName.count();

    final query = _database.selectOnly(_apps)
      ..addColumns([count])
      ..where(_apps.isInstalled.equals(true));

    final row = await query.getSingle();

    return row.read(count) ?? 0;
  }

  Future<int> getLaunchableAppCount() async {
    final count = _apps.packageName.count();

    final query = _database.selectOnly(_apps)
      ..addColumns([count])
      ..where(
        _apps.isInstalled.equals(true) &
        _apps.isEnabled.equals(true) &
        _apps.isLaunchable.equals(true),
      );

    final row = await query.getSingle();

    return row.read(count) ?? 0;
  }

  Future<int> getSystemAppCount() async {
    final count = _apps.packageName.count();

    final query = _database.selectOnly(_apps)
      ..addColumns([count])
      ..where(
        _apps.isInstalled.equals(true) &
        _apps.isSystemApp.equals(true),
      );

    final row = await query.getSingle();

    return row.read(count) ?? 0;
  }

  // ==========================================================
  // CACHE MANAGEMENT
  // ==========================================================

  /// Remove old records for packages that are no longer
  /// installed.
  ///
  /// Keep this disabled by default. Historical access rules
  /// and package references may still be useful.
  Future<int> purgeUninstalledApps({
    Duration olderThan = const Duration(days: 90),
  }) async {
    final cutoff = DateTime.now()
        .subtract(olderThan)
        .millisecondsSinceEpoch;

    final staleApps = await (_database.select(_apps)
      ..where((table) {
        return table.isInstalled.equals(false) &
        table.updatedAt.isSmallerThanValue(cutoff);
      }))
        .get();

    if (staleApps.isEmpty) {
      return 0;
    }

    // Before physically deleting a package cache entry,
    // check that no user access rules or other records refer
    // to it. This repository intentionally does not delete
    // app records automatically.
    //
    // Return the number of eligible stale records for review.
    return staleApps.length;
  }

  // ==========================================================
  // INTERNAL HELPERS
  // ==========================================================

  String _escapeLike(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }

  bool _isValidPackageName(String packageName) {
    return RegExp(
      r'^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$',
    ).hasMatch(packageName);
  }
}
