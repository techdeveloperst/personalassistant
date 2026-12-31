import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/installed_app_model.dart';

/// Loading state for the installed-app list.
enum InstalledAppsLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

/// Filters available in the Approved Apps / App Access Manager screen.
enum InstalledAppsFilter {
  all,
  userApps,
  systemApps,
  allowed,
  notAllowed,
  restricted,
}

/// Contract between [InstalledAppsProvider] and the local data layer.
///
/// Implement this using:
/// - Android PackageManager through the native Kotlin bridge.
/// - Local SQLite / Drift storage for app-level access settings.
///
/// Store access settings using BOTH [userId] and [packageName]. Never treat
/// discovery of an installed app as permission to use it: apps not present in
/// the saved settings map are denied by default.
///
/// Capability approvals (for example, notification reading) must remain
/// separate from this app-level approval and be checked by the command
/// execution layer before every relevant action.
abstract class InstalledAppsDataSource {
  /// Discovers applications currently installed on Android.
  Future<List<InstalledAppModel>> discoverInstalledApps();

  /// Loads saved app-level access settings for one local user.
  ///
  /// The returned map must be keyed by the exact Android package name.
  Future<Map<String, InstalledAppAccessStatus>> getAppAccessSettings({
    required String userId,
  });

  /// Persists the app-level access status for one user and package.
  Future<void> saveAppAccessSetting({
    required String userId,
    required String packageName,
    required InstalledAppAccessStatus accessStatus,
  });
}

/// Manages installed apps and the user's explicit app-level approvals.
///
/// Security rules:
/// - Newly discovered apps default to [InstalledAppAccessStatus.notAllowed].
/// - Only an explicit [allowAppAccess] call grants app-level approval.
/// - Disabled apps cannot be approved.
/// - State changes only after persistence succeeds.
/// - A failed refresh preserves the previously loaded list.
/// - This provider does not itself launch apps or grant Android runtime or
///   special permissions. Those operations belong to the native/data layers.
class InstalledAppsProvider extends ChangeNotifier {
  InstalledAppsProvider({
    required this.dataSource,
    required this.userId,
  }) {
    if (userId.trim().isEmpty) {
      throw ArgumentError('A valid local user ID is required.');
    }
  }

  final InstalledAppsDataSource dataSource;

  /// ID of the currently active local Kutty user.
  ///
  /// Kept as String to preserve the existing project-facing API.
  final String userId;

  // ---------------------------------------------------------------------------
  // Internal state
  // ---------------------------------------------------------------------------

  List<InstalledAppModel> _installedApps = <InstalledAppModel>[];
  List<InstalledAppModel> _filteredApps = <InstalledAppModel>[];

  InstalledAppsLoadStatus _loadStatus = InstalledAppsLoadStatus.initial;
  InstalledAppsFilter _selectedFilter = InstalledAppsFilter.all;

  String _searchQuery = '';
  String? _errorMessage;

  final Set<String> _updatingPackages = <String>{};

  bool _isDisposed = false;
  int _loadGeneration = 0;

  // ---------------------------------------------------------------------------
  // Public getters
  // ---------------------------------------------------------------------------

  List<InstalledAppModel> get installedApps =>
      List<InstalledAppModel>.unmodifiable(_installedApps);

  List<InstalledAppModel> get filteredApps =>
      List<InstalledAppModel>.unmodifiable(_filteredApps);

  InstalledAppsLoadStatus get loadStatus => _loadStatus;

  InstalledAppsFilter get selectedFilter => _selectedFilter;

  String get searchQuery => _searchQuery;

  String? get errorMessage => _errorMessage;

  bool get isLoading => _loadStatus == InstalledAppsLoadStatus.loading;

  bool get isRefreshing => _loadStatus == InstalledAppsLoadStatus.refreshing;

  bool get isLoaded => _loadStatus == InstalledAppsLoadStatus.loaded;

  bool get hasError => _errorMessage != null;

  bool get isUpdatingAccess => _updatingPackages.isNotEmpty;

  bool get isEmpty => _installedApps.isEmpty;

  bool get hasApps => _installedApps.isNotEmpty;

  bool get hasFilteredApps => _filteredApps.isNotEmpty;

  bool get hasSearchQuery => _searchQuery.trim().isNotEmpty;

  bool isPackageUpdating(String packageName) =>
      _updatingPackages.contains(packageName.trim());

  int get totalApps => _installedApps.length;

  int get totalUserApps =>
      _installedApps.where((app) => !app.isSystemApp).length;

  int get totalSystemApps =>
      _installedApps.where((app) => app.isSystemApp).length;

  int get totalAllowedApps =>
      _installedApps.where((app) => app.isAllowed).length;

  int get totalNotAllowedApps =>
      _installedApps.where((app) => !app.isAllowed).length;

  int get totalRestrictedApps => _installedApps
      .where(
        (app) => app.accessStatus == InstalledAppAccessStatus.restricted,
  )
      .length;

  // ---------------------------------------------------------------------------
  // Initialization and loading
  // ---------------------------------------------------------------------------

  /// Loads installed applications and merges their saved access settings.
  ///
  /// Safe to call more than once. Concurrent load/refresh calls are ignored.
  Future<void> initialize() => loadInstalledApps();

  Future<void> loadInstalledApps() async {
    if (_isDisposed || _isBusyLoading) return;

    final generation = ++_loadGeneration;
    _loadStatus = InstalledAppsLoadStatus.loading;
    _errorMessage = null;
    _notify();

    try {
      final apps = await _fetchAndMergeApps();

      if (!_isCurrentLoad(generation)) return;

      _installedApps = apps;
      _applyFilters();
      _loadStatus = InstalledAppsLoadStatus.loaded;
      _errorMessage = null;
    } catch (error) {
      if (!_isCurrentLoad(generation)) return;

      _loadStatus = InstalledAppsLoadStatus.error;
      _errorMessage = _formatError(
        error,
        'Unable to load installed applications.',
      );
    }

    _notify();
  }

  /// Rediscovers installed apps.
  ///
  /// If refresh fails after data has already been loaded, the old list remains
  /// visible and the load status returns to `loaded`.
  Future<void> refreshInstalledApps() async {
    if (_isDisposed || _isBusyLoading) return;

    final hadPreviousData = _installedApps.isNotEmpty;
    final generation = ++_loadGeneration;

    _loadStatus = hadPreviousData
        ? InstalledAppsLoadStatus.refreshing
        : InstalledAppsLoadStatus.loading;
    _errorMessage = null;
    _notify();

    try {
      final apps = await _fetchAndMergeApps();

      if (!_isCurrentLoad(generation)) return;

      _installedApps = apps;
      _applyFilters();
      _loadStatus = InstalledAppsLoadStatus.loaded;
      _errorMessage = null;
    } catch (error) {
      if (!_isCurrentLoad(generation)) return;

      _loadStatus = hadPreviousData
          ? InstalledAppsLoadStatus.loaded
          : InstalledAppsLoadStatus.error;
      _errorMessage = _formatError(
        error,
        'Unable to refresh installed applications.',
      );
    }

    _notify();
  }

  bool get _isBusyLoading =>
      _loadStatus == InstalledAppsLoadStatus.loading ||
          _loadStatus == InstalledAppsLoadStatus.refreshing;

  /// Discovers apps and merges persisted approvals.
  ///
  /// Any app absent from the saved settings is explicitly treated as denied.
  Future<List<InstalledAppModel>> _fetchAndMergeApps() async {
    final results = await Future.wait<Object>(<Future<Object>>[
      dataSource.discoverInstalledApps(),
      dataSource.getAppAccessSettings(userId: userId),
    ]);

    final discoveredApps = results[0] as List<InstalledAppModel>;
    final savedSettings =
    results[1] as Map<String, InstalledAppAccessStatus>;

    final uniqueApps = <String, InstalledAppModel>{};

    for (final app in discoveredApps) {
      final packageName = app.packageName.trim();
      if (packageName.isEmpty) continue;

      // Do not inherit approval from the model/native discovery result.
      // The local user-scoped persisted setting is the source of truth.
      final savedStatus = savedSettings[packageName];
      final accessStatus =
          savedStatus ?? InstalledAppAccessStatus.notAllowed;

      final mergedApp = app.copyWith(
        isAllowed: accessStatus == InstalledAppAccessStatus.allowed,
        accessStatus: accessStatus,
      );

      // A duplicate package name is collapsed to one record.
      uniqueApps[packageName] = mergedApp;
    }

    final apps = uniqueApps.values.toList()
      ..sort(
            (a, b) => a.appName.toLowerCase().compareTo(
          b.appName.toLowerCase(),
        ),
      );

    return apps;
  }

  // ---------------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------------

  void searchApps(String query) {
    if (_isDisposed) return;

    final normalized = query.trim();
    if (_searchQuery == normalized) return;

    _searchQuery = normalized;
    _applyFilters();
    _notify();
  }

  void clearSearch() {
    if (_isDisposed || _searchQuery.isEmpty) return;

    _searchQuery = '';
    _applyFilters();
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Filters
  // ---------------------------------------------------------------------------

  void setFilter(InstalledAppsFilter filter) {
    if (_isDisposed || _selectedFilter == filter) return;

    _selectedFilter = filter;
    _applyFilters();
    _notify();
  }

  void filterApps(InstalledAppsFilter filter) => setFilter(filter);

  void showAllApps() => setFilter(InstalledAppsFilter.all);

  void showUserApps() => setFilter(InstalledAppsFilter.userApps);

  void showSystemApps() => setFilter(InstalledAppsFilter.systemApps);

  void showAllowedApps() => setFilter(InstalledAppsFilter.allowed);

  void showNotAllowedApps() => setFilter(InstalledAppsFilter.notAllowed);

  void showRestrictedApps() => setFilter(InstalledAppsFilter.restricted);

  void _applyFilters() {
    Iterable<InstalledAppModel> result = _installedApps;

    switch (_selectedFilter) {
      case InstalledAppsFilter.all:
        break;
      case InstalledAppsFilter.userApps:
        result = result.where((app) => !app.isSystemApp);
        break;
      case InstalledAppsFilter.systemApps:
        result = result.where((app) => app.isSystemApp);
        break;
      case InstalledAppsFilter.allowed:
        result = result.where((app) => app.isAllowed);
        break;
      case InstalledAppsFilter.notAllowed:
        result = result.where((app) => !app.isAllowed);
        break;
      case InstalledAppsFilter.restricted:
        result = result.where(
              (app) => app.accessStatus == InstalledAppAccessStatus.restricted,
        );
        break;
    }

    final query = _searchQuery.toLowerCase();
    if (query.isNotEmpty) {
      result = result.where((app) {
        return app.appName.toLowerCase().contains(query) ||
            app.packageName.toLowerCase().contains(query) ||
            (app.category?.toLowerCase().contains(query) ?? false);
      });
    }

    _filteredApps = result.toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // App lookup and access checks
  // ---------------------------------------------------------------------------

  InstalledAppModel? getAppByPackageName(String packageName) {
    final normalized = packageName.trim();
    if (normalized.isEmpty) return null;

    for (final app in _installedApps) {
      if (app.packageName == normalized) return app;
    }
    return null;
  }

  InstalledAppModel? getAppByName(String appName) {
    final normalized = appName.trim().toLowerCase();
    if (normalized.isEmpty) return null;

    for (final app in _installedApps) {
      if (app.appName.trim().toLowerCase() == normalized) return app;
    }
    return null;
  }

  bool isAppInstalled(String packageName) =>
      getAppByPackageName(packageName) != null;

  /// Returns only the app-level approval state.
  ///
  /// This is NOT sufficient to authorize sensitive capabilities. The
  /// command-execution layer must also verify the specific capability approval
  /// and any Android runtime/special permission required for that action.
  bool isAppAllowed(String packageName) =>
      getAppByPackageName(packageName)?.isAllowed ?? false;

  // ---------------------------------------------------------------------------
  // Grant app-level access
  // ---------------------------------------------------------------------------

  /// Grants app-level access after an explicit user action.
  ///
  /// Persist first; update the visible model only after storage succeeds.
  Future<bool> allowAppAccess(String packageName) async {
    final normalized = packageName.trim();
    if (_isDisposed || normalized.isEmpty) return false;
    if (_updatingPackages.contains(normalized)) return false;

    final app = getAppByPackageName(normalized);
    if (app == null) {
      _setError('Application is no longer available in the installed-app list.');
      return false;
    }

    if (!app.isEnabled) {
      _setError('This application is disabled on Android.');
      return false;
    }

    if (app.isAllowed &&
        app.accessStatus == InstalledAppAccessStatus.allowed) {
      return true;
    }

    final operationGeneration = _loadGeneration;
    _setPackageUpdating(normalized, true);

    try {
      await dataSource.saveAppAccessSetting(
        userId: userId,
        packageName: normalized,
        accessStatus: InstalledAppAccessStatus.allowed,
      );

      if (_isDisposed || operationGeneration != _loadGeneration) return false;

      final index = _findAppIndex(normalized);
      if (index == -1) return false;

      _installedApps[index] = _installedApps[index].allowAccess();
      _errorMessage = null;
      _applyFilters();
      return true;
    } catch (error) {
      if (!_isDisposed) {
        _errorMessage = _formatError(
          error,
          'Unable to grant application access.',
        );
      }
      return false;
    } finally {
      _setPackageUpdating(normalized, false);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Revoke app-level access
  // ---------------------------------------------------------------------------

  /// Revokes app-level access. Command execution must deny the app immediately
  /// after this persisted change, regardless of any remaining capability rows.
  Future<bool> revokeAppAccess(String packageName) async {
    final normalized = packageName.trim();
    if (_isDisposed || normalized.isEmpty) return false;
    if (_updatingPackages.contains(normalized)) return false;

    final app = getAppByPackageName(normalized);
    if (app == null) return false;

    if (!app.isAllowed &&
        app.accessStatus == InstalledAppAccessStatus.notAllowed) {
      return true;
    }

    final operationGeneration = _loadGeneration;
    _setPackageUpdating(normalized, true);

    try {
      await dataSource.saveAppAccessSetting(
        userId: userId,
        packageName: normalized,
        accessStatus: InstalledAppAccessStatus.notAllowed,
      );

      if (_isDisposed || operationGeneration != _loadGeneration) return false;

      final index = _findAppIndex(normalized);
      if (index == -1) return false;

      _installedApps[index] = _installedApps[index].revokeAccess();
      _errorMessage = null;
      _applyFilters();
      return true;
    } catch (error) {
      if (!_isDisposed) {
        _errorMessage = _formatError(
          error,
          'Unable to revoke application access.',
        );
      }
      return false;
    } finally {
      _setPackageUpdating(normalized, false);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Restrict app-level access
  // ---------------------------------------------------------------------------

  /// Marks the app as restricted.
  ///
  /// Restricted is not the same as approved: [isAppAllowed] remains false.
  Future<bool> restrictAppAccess(String packageName) async {
    final normalized = packageName.trim();
    if (_isDisposed || normalized.isEmpty) return false;
    if (_updatingPackages.contains(normalized)) return false;

    if (getAppByPackageName(normalized) == null) return false;

    final operationGeneration = _loadGeneration;
    _setPackageUpdating(normalized, true);

    try {
      await dataSource.saveAppAccessSetting(
        userId: userId,
        packageName: normalized,
        accessStatus: InstalledAppAccessStatus.restricted,
      );

      if (_isDisposed || operationGeneration != _loadGeneration) return false;

      final index = _findAppIndex(normalized);
      if (index == -1) return false;

      _installedApps[index] = _installedApps[index].restrictAccess();
      _errorMessage = null;
      _applyFilters();
      return true;
    } catch (error) {
      if (!_isDisposed) {
        _errorMessage = _formatError(
          error,
          'Unable to restrict application access.',
        );
      }
      return false;
    } finally {
      _setPackageUpdating(normalized, false);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Toggle access
  // ---------------------------------------------------------------------------

  Future<bool> toggleAppAccess(String packageName) async {
    if (_isDisposed) return false;

    final app = getAppByPackageName(packageName);
    if (app == null) return false;

    return app.isAllowed
        ? revokeAppAccess(packageName)
        : allowAppAccess(packageName);
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  int _findAppIndex(String packageName) {
    return _installedApps.indexWhere(
          (app) => app.packageName == packageName,
    );
  }

  void _setPackageUpdating(String packageName, bool updating) {
    if (_isDisposed) return;

    if (updating) {
      _updatingPackages.add(packageName);
    } else {
      _updatingPackages.remove(packageName);
    }
  }

  bool _isCurrentLoad(int generation) =>
      !_isDisposed && generation == _loadGeneration;

  String _formatError(Object error, String fallback) {
    final detail = error.toString().trim();
    if (detail.isEmpty) return fallback;

    // Keep a useful message without duplicating the fallback.
    return '$fallback $detail';
  }

  void _setError(String message) {
    if (_isDisposed) return;
    _errorMessage = message;
    _notify();
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Error management
  // ---------------------------------------------------------------------------

  void clearError() {
    if (_isDisposed || _errorMessage == null) return;

    _errorMessage = null;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Reset / local-user change
  // ---------------------------------------------------------------------------

  /// Clears in-memory state.
  ///
  /// Persisted access settings are intentionally not deleted. The provider's
  /// [userId] is final, so create a new provider when switching local users.
  /// Incrementing the generation prevents an older in-flight load from
  /// repopulating this reset provider.
  void reset() {
    if (_isDisposed) return;

    _loadGeneration++;

    _installedApps = <InstalledAppModel>[];
    _filteredApps = <InstalledAppModel>[];
    _selectedFilter = InstalledAppsFilter.all;
    _searchQuery = '';
    _loadStatus = InstalledAppsLoadStatus.initial;
    _errorMessage = null;
    _updatingPackages.clear();

    _notify();
  }

  // ---------------------------------------------------------------------------
  // Dispose
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    if (_isDisposed) return;

    _isDisposed = true;
    _loadGeneration++;

    _installedApps = <InstalledAppModel>[];
    _filteredApps = <InstalledAppModel>[];
    _updatingPackages.clear();

    super.dispose();
  }
}
