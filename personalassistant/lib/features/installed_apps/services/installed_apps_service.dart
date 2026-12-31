import 'dart:convert';

import '../../../data/database/app_database.dart';
import '../../../data/repositories/installed_apps_repository.dart';
import '../../../features/app_access/services/app_access_service.dart';
import '../../../services/native_bridge_service.dart';
import '../models/installed_app_model.dart';
import '../providers/installed_apps_provider.dart';

/// Data service for InstalledAppsProvider.
///
/// Responsibilities:
/// - Discover installed Android applications through NativeBridgeService.
/// - Synchronise discovered metadata with the local Drift repository.
/// - Ensure every discovered app has a user-scoped AppAccess record.
/// - Load and persist app-level approval through AppAccessService.
///
/// Security model:
/// - A newly discovered app is registered as blocked.
/// - Refreshing the list must not overwrite an existing approval.
/// - App-level approval is separate from capability approval.
/// - Notification reading and other sensitive capabilities must remain
///   disabled until separately approved and checked at execution time.
/// - No cloud service or AI API is used by this service.
class InstalledAppsService implements InstalledAppsDataSource {
  InstalledAppsService({
    required this.repository,
    required this.appAccessService,
    required this.localUserId,
    NativeBridgeService? nativeBridge,
    this.includeSystemApps = true,
  })  : _nativeBridge = nativeBridge ?? NativeBridgeService(),
        _ownsNativeBridge = nativeBridge == null {
    if (localUserId <= 0) {
      throw ArgumentError.value(
        localUserId,
        'localUserId',
        'A positive local user ID is required.',
      );
    }
  }

  final InstalledAppsRepository repository;
  final AppAccessService appAccessService;
  final int localUserId;

  final NativeBridgeService _nativeBridge;
  final bool _ownsNativeBridge;
  final bool includeSystemApps;

  bool _isDisposed = false;
  Future<List<InstalledAppModel>>? _discoveryInProgress;

  // ---------------------------------------------------------------------------
  // DISCOVER AND SYNCHRONISE
  // ---------------------------------------------------------------------------

  @override
  Future<List<InstalledAppModel>> discoverInstalledApps() {
    _ensureNotDisposed();

    // Coalesce simultaneous refreshes so the same discovery operation does
    // not race itself while writing the local app cache/access records.
    final current = _discoveryInProgress;
    if (current != null) return current;

    final operation = _discoverAndSynchronise();
    _discoveryInProgress = operation;

    return operation.whenComplete(() {
      if (identical(_discoveryInProgress, operation)) {
        _discoveryInProgress = null;
      }
    });
  }

  Future<List<InstalledAppModel>> _discoverAndSynchronise() async {
    _ensureNotDisposed();

    final nativeResult = await _nativeBridge.getInstalledApps(
      includeSystemApps: includeSystemApps,
    );

    _ensureNotDisposed();

    if (!nativeResult.isSuccess || nativeResult.data == null) {
      throw StateError(
        nativeResult.message ?? 'Unable to discover installed applications.',
      );
    }

    final discoveredApps = <DiscoveredApp>[];
    final seenPackages = <String>{};

    for (final nativeApp in nativeResult.data!) {
      final packageName = nativeApp.packageName.trim();
      final appName = nativeApp.appName.trim();

      if (packageName.isEmpty || appName.isEmpty) continue;

      // Defensive de-duplication. Android package names are unique, but
      // malformed/native bridge responses should not create duplicate rows.
      if (!seenPackages.add(packageName)) continue;

      discoveredApps.add(
        DiscoveredApp(
          packageName: packageName,
          appName: appName,
          versionName: nativeApp.versionName,
          versionCode: nativeApp.versionCode,
          iconReference: null,
          isSystemApp: nativeApp.isSystemApp,
          isEnabled: nativeApp.isEnabled,
          isLaunchable: nativeApp.isLaunchable,
          category: nativeApp.isSystemApp ? 'system' : 'other',
          installerPackageName: nativeApp.installerPackageName,
          metadata: <String, dynamic>{
            if (nativeApp.iconBase64 != null &&
                nativeApp.iconBase64!.trim().isNotEmpty)
              'iconBase64': nativeApp.iconBase64,
          },
        ),
      );
    }

    _ensureNotDisposed();

    // Do not alter the local cache when native discovery failed. An empty list
    // is a valid discovery result and is synchronised as such.
    await repository.syncDiscoveredApps(discoveredApps);

    _ensureNotDisposed();

    // ensureBlockedRecord must be idempotent: create new apps as blocked but
    // preserve an existing user's approval on subsequent refreshes.
    for (final app in discoveredApps) {
      final registration = await appAccessService.ensureBlockedRecord(
        userId: localUserId,
        packageName: app.packageName,
        appName: app.appName,
        appIconReference: app.iconReference,
        isSystemApp: app.isSystemApp,
        isUpdatedSystemApp: app.isUpdatedSystemApp,
        isLaunchable: app.isLaunchable,
      );

      _ensureNotDisposed();

      if (!registration.isSuccess) {
        throw StateError(
          registration.message ??
              'Unable to register app access for ${app.packageName}.',
        );
      }
    }

    final cachedApps = await repository.getInstalledApps(
      includeSystemApps: includeSystemApps,
      includeDisabledApps: true,
    );

    _ensureNotDisposed();

    return cachedApps
        .map(_toInstalledAppModel)
        .toList(growable: false);
  }

  InstalledAppModel _toInstalledAppModel(InstalledApp record) {
    final iconBase64 = _readIconBase64(record.metadataJson);

    return InstalledAppModel(
      packageName: record.packageName,
      appName: record.appName,
      versionName: record.versionName,
      versionCode: record.versionCode,
      isSystemApp: record.isSystemApp,
      isEnabled: record.isEnabled,
      isLaunchable: record.isLaunchable,

      // Never trust the global installed-app cache for user approval.
      // InstalledAppsProvider merges the current user's access records.
      isAllowed: false,
      accessStatus: InstalledAppAccessStatus.notAllowed,

      category: record.category,
      iconBase64: iconBase64,
      discoveredAt: DateTime.fromMillisecondsSinceEpoch(record.createdAt),
      lastUpdatedAt: DateTime.fromMillisecondsSinceEpoch(record.updatedAt),
    );
  }

  String? _readIconBase64(String? metadataJson) {
    if (metadataJson == null || metadataJson.trim().isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(metadataJson);

      if (decoded is Map) {
        final icon = decoded['iconBase64'];
        if (icon is String && icon.trim().isNotEmpty) {
          return icon;
        }
      }
    } on FormatException {
      // An invalid optional icon must not prevent the app list from loading.
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // LOAD USER-SPECIFIC ACCESS SETTINGS
  // ---------------------------------------------------------------------------

  @override
  Future<Map<String, InstalledAppAccessStatus>> getAppAccessSettings({
    required String userId,
  }) async {
    _ensureNotDisposed();

    final parsedUserId = _validateUserId(userId);

    final result = await appAccessService.getAccessForUser(
      userId: parsedUserId,
    );

    _ensureNotDisposed();

    if (!result.isSuccess) {
      throw StateError(
        result.message ?? 'Unable to load app access settings.',
      );
    }

    final records = result.data ?? const [];
    final settings = <String, InstalledAppAccessStatus>{};

    for (final record in records) {
      // Do not ever merge another local user's approval into this provider.
      if (record.userId != parsedUserId) {
        throw StateError(
          'An app access record belongs to a different local user.',
        );
      }

      final packageName = record.packageName.trim();
      if (packageName.isEmpty) continue;

      // AppAccessService currently models approval/revocation, not a separate
      // persisted "restricted" state. A revoked record is safely denied.
      settings[packageName] = record.isAllowed && !record.isRevoked
          ? InstalledAppAccessStatus.allowed
          : InstalledAppAccessStatus.notAllowed;
    }

    return settings;
  }

  // ---------------------------------------------------------------------------
  // SAVE USER-SPECIFIC ACCESS SETTINGS
  // ---------------------------------------------------------------------------

  @override
  Future<void> saveAppAccessSetting({
    required String userId,
    required String packageName,
    required InstalledAppAccessStatus accessStatus,
  }) async {
    _ensureNotDisposed();

    final parsedUserId = _validateUserId(userId);
    final normalizedPackage = packageName.trim();

    if (normalizedPackage.isEmpty) {
      throw ArgumentError.value(
        packageName,
        'packageName',
        'Package name cannot be empty.',
      );
    }

    // Ensure that the requested package is known to the installed-app cache.
    final installedApp = await repository.getAppByPackageName(
      normalizedPackage,
    );

    _ensureNotDisposed();

    if (installedApp == null) {
      throw StateError(
        'Cannot update access: $normalizedPackage is not installed.',
      );
    }

    if (accessStatus == InstalledAppAccessStatus.allowed) {
      // General app approval does not grant launch, content, arbitrary intent,
      // or notification-reading capabilities. Each capability is separately
      // controlled by AppAccessService and verified by command execution.
      final result = await appAccessService.approveApp(
        userId: parsedUserId,
        packageName: normalizedPackage,
        allowLaunch: false,
        allowOpenContent: false,
        allowSupportedActions: false,
        allowNotificationReading: false,
      );

      _ensureNotDisposed();

      if (!result.isSuccess || result.data == null) {
        throw StateError(
          result.message ?? 'Unable to approve application access.',
        );
      }

      final savedRecord = result.data!;

      if (!savedRecord.isAllowed || savedRecord.isRevoked) {
        throw StateError(
          'The application approval could not be verified.',
        );
      }

      // Verify that approval did not accidentally grant any capability.
      if (savedRecord.canLaunch ||
          savedRecord.canOpenContent ||
          savedRecord.canUseSupportedActions ||
          savedRecord.canReadNotifications) {
        // Fail closed. Revoke the unexpected capabilities/approval before
        // reporting the inconsistent persisted state.
        final rollback = await appAccessService.revokeApp(
          userId: parsedUserId,
          packageName: normalizedPackage,
        );

        if (!rollback.isSuccess ||
            rollback.data == null ||
            rollback.data!.isAllowed ||
            !rollback.data!.isRevoked ||
            rollback.data!.canLaunch ||
            rollback.data!.canOpenContent ||
            rollback.data!.canUseSupportedActions ||
            rollback.data!.canReadNotifications ||
            rollback.data!.hasEnabledCapabilities) {
          throw StateError(
            'App approval returned unexpected capabilities and the '
                'automatic revocation could not be verified. Do not use this '
                'app through Kutty until its access is revoked manually.',
          );
        }

        throw StateError(
          'App approval unexpectedly enabled a capability. '
              'The approval was revoked for safety.',
        );
      }

      return;
    }

    // The current AppAccessService has revokeApp(), but no distinct persisted
    // "restricted" state. Both notAllowed and restricted therefore persist as
    // a revocation. The provider may show restricted during this session; on
    // the next load it will safely appear as notAllowed.
    final result = await appAccessService.revokeApp(
      userId: parsedUserId,
      packageName: normalizedPackage,
    );

    _ensureNotDisposed();

    if (!result.isSuccess || result.data == null) {
      throw StateError(
        result.message ?? 'Unable to revoke application access.',
      );
    }

    final savedRecord = result.data!;

    if (savedRecord.isAllowed ||
        !savedRecord.isRevoked ||
        savedRecord.canLaunch ||
        savedRecord.canOpenContent ||
        savedRecord.canUseSupportedActions ||
        savedRecord.canReadNotifications ||
        savedRecord.hasEnabledCapabilities) {
      throw StateError(
        'Application access revocation could not be verified.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  int _validateUserId(String value) {
    final normalized = value.trim();
    final parsed = int.tryParse(normalized);

    if (parsed == null || parsed <= 0) {
      throw ArgumentError.value(
        value,
        'userId',
        'The provider userId must be the positive numeric local user ID.',
      );
    }

    if (parsed != localUserId) {
      throw StateError(
        'The requested user ID does not match this service instance.',
      );
    }

    return parsed;
  }

  void _ensureNotDisposed() {
    if (_isDisposed) {
      throw StateError('InstalledAppsService has already been disposed.');
    }
  }

  // ---------------------------------------------------------------------------
  // DISPOSAL
  // ---------------------------------------------------------------------------

  /// Disposes only a bridge created by this service.
  ///
  /// If a shared NativeBridgeService was injected, its original owner remains
  /// responsible for disposing it.
  Future<void> dispose() async {
    if (_isDisposed) return;

    _isDisposed = true;

    if (_ownsNativeBridge) {
      await _nativeBridge.dispose();
    }
  }
}
