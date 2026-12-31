
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_access_model.dart';

/// Result status returned by AppAccessProvider operations.
enum AppAccessProviderStatus {
  success,
  loading,
  notLoaded,
  notAuthenticated,
  invalidInput,
  notFound,
  unavailable,
  permissionDenied,
  error,
}

/// Generic result for provider operations.
class AppAccessProviderResult<T> {
  const AppAccessProviderResult({
    required this.status,
    this.data,
    this.message,
    this.error,
  });

  final AppAccessProviderStatus status;
  final T? data;
  final String? message;
  final Object? error;

  bool get isSuccess =>
      status == AppAccessProviderStatus.success;

  bool get isLoading =>
      status == AppAccessProviderStatus.loading;

  bool get hasError =>
      status == AppAccessProviderStatus.error ||
          status == AppAccessProviderStatus.invalidInput ||
          status == AppAccessProviderStatus.notFound ||
          status == AppAccessProviderStatus.unavailable ||
          status == AppAccessProviderStatus.permissionDenied;

  factory AppAccessProviderResult.success(
      T data, {
        String? message,
      }) {
    return AppAccessProviderResult<T>(
      status: AppAccessProviderStatus.success,
      data: data,
      message: message,
    );
  }

  factory AppAccessProviderResult.failure(
      AppAccessProviderStatus status,
      String message, {
        Object? error,
      }) {
    return AppAccessProviderResult<T>(
      status: status,
      message: message,
      error: error,
    );
  }
}

/// Repository contract used by AppAccessProvider.
///
/// Implement this contract in:
/// lib/data/repositories/app_access_repository.dart
///
/// The repository must:
/// - Scope every access query by userId.
/// - Create new app access records as blocked.
/// - Keep global capabilities separate from user access.
/// - Persist changes before returning success.
/// - Never treat Android OS permission status as user approval.
abstract interface class AppAccessDataSource {
  Future<List<AppAccessModel>> getAccessForUser({
    required int userId,
  });

  Future<AppAccessModel?> getAccessForPackage({
    required int userId,
    required String packageName,
  });

  Future<AppAccessModel> ensureBlockedRecord({
    required int userId,
    required String packageName,
    required String appName,
    String? appIconReference,
    bool isSystemApp = false,
    bool isUpdatedSystemApp = false,
    bool isLaunchable = true,
  });

  Future<AppAccessModel> updateAccess({
    required int userId,
    required AppAccessModel access,
  });

  Future<AppAccessModel> approveApp({
    required int userId,
    required String packageName,
    required bool allowLaunch,
    required bool allowOpenContent,
    required bool allowSupportedActions,
    required bool allowNotificationReading,
  });

  Future<AppAccessModel> revokeApp({
    required int userId,
    required String packageName,
  });

  Future<AppAccessModel> updateCapability({
    required int userId,
    required String packageName,
    required String capabilityId,
    required bool enabled,
  });
}

/// Central state provider for the App Access Manager.
///
/// Used by:
/// - Installed Apps screen
/// - Approved Apps screen
/// - App Access Manager
/// - App Access Filters
/// - App Details screen
///
/// This provider manages UI state only.
/// Command execution must independently verify access
/// through the repository and trusted execution service.
class AppAccessProvider extends ChangeNotifier {
  AppAccessProvider({
    required AppAccessDataSource repository,
  }) : _repository = repository;

  final AppAccessDataSource _repository;

  // -------------------------------------------------------------------------
  // Internal state
  // -------------------------------------------------------------------------

  int? _currentUserId;

  List<AppAccessModel> _accessRecords = [];

  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _isDisposed = false;

  String? _errorMessage;
  Object? _lastError;

  int _loadGeneration = 0;

  final Set<String> _updatingPackages = {};
  final Set<String> _expandedPackages = {};

  AppAccessModelStatus? _activeStatusFilter;

  bool? _systemAppFilter;

  String _searchQuery = '';

  // -------------------------------------------------------------------------
  // Public state
  // -------------------------------------------------------------------------

  int? get currentUserId => _currentUserId;

  List<AppAccessModel> get accessRecords =>
      List.unmodifiable(_accessRecords);

  bool get isLoading => _isLoading;

  bool get isRefreshing => _isRefreshing;

  bool get isBusy => _isLoading || _isRefreshing;

  bool get hasLoaded => _currentUserId != null && !_isLoading;

  bool get hasError => _errorMessage != null;

  String? get errorMessage => _errorMessage;

  Object? get lastError => _lastError;

  AppAccessModelStatus? get activeStatusFilter =>
      _activeStatusFilter;

  bool? get systemAppFilter => _systemAppFilter;

  String get searchQuery => _searchQuery;

  Set<String> get updatingPackages =>
      Set.unmodifiable(_updatingPackages);

  Set<String> get expandedPackages =>
      Set.unmodifiable(_expandedPackages);

  bool get hasUpdatingItems => _updatingPackages.isNotEmpty;

  bool get hasRecords => _accessRecords.isNotEmpty;

  // -------------------------------------------------------------------------
  // Counts
  // -------------------------------------------------------------------------

  int get totalCount => _accessRecords.length;

  int get allowedCount => _accessRecords.where((app) {
    return app.status == AppAccessModelStatus.allowed;
  }).length;

  int get blockedCount => _accessRecords.where((app) {
    return app.status == AppAccessModelStatus.blocked;
  }).length;

  int get partiallyAllowedCount =>
      _accessRecords.where((app) {
        return app.status ==
            AppAccessModelStatus.partiallyAllowed;
      }).length;

  int get unavailableCount =>
      _accessRecords.where((app) {
        return app.status ==
            AppAccessModelStatus.unavailable;
      }).length;

  int get systemAppCount =>
      _accessRecords.where((app) => app.isSystemApp).length;

  int get userAppCount =>
      _accessRecords.where((app) => !app.isSystemApp).length;

  int get usableAppCount =>
      _accessRecords.where((app) {
        return app.hasUsableCapabilities;
      }).length;

  int get enabledCapabilityCount =>
      _accessRecords.fold<int>(
        0,
            (total, app) =>
        total + app.enabledCapabilityCount,
      );

  // -------------------------------------------------------------------------
  // Filtered records
  // -------------------------------------------------------------------------

  List<AppAccessModel> get filteredAccessRecords {
    Iterable<AppAccessModel> result = _accessRecords;

    if (_activeStatusFilter != null) {
      result = result.where(
            (app) => app.status == _activeStatusFilter,
      );
    }

    if (_systemAppFilter != null) {
      result = result.where(
            (app) => app.isSystemApp == _systemAppFilter,
      );
    }

    final query = _searchQuery.trim().toLowerCase();

    if (query.isNotEmpty) {
      result = result.where((app) {
        return app.appName.toLowerCase().contains(query) ||
            app.packageName.toLowerCase().contains(query);
      });
    }

    final items = result.toList();

    items.sort((a, b) {
      final nameComparison = a.appName
          .toLowerCase()
          .compareTo(b.appName.toLowerCase());

      if (nameComparison != 0) return nameComparison;

      return a.packageName.compareTo(b.packageName);
    });

    return List.unmodifiable(items);
  }

  List<AppAccessModel> get allowedApps =>
      List.unmodifiable(
        _accessRecords.where((app) {
          return app.isAllowed &&
              !app.isRevoked &&
              app.isInstalled;
        }),
      );

  List<AppAccessModel> get blockedApps =>
      List.unmodifiable(
        _accessRecords.where((app) {
          return !app.isAllowed || app.isRevoked;
        }),
      );

  List<AppAccessModel> get partiallyAllowedApps =>
      List.unmodifiable(
        _accessRecords.where((app) {
          return app.status ==
              AppAccessModelStatus.partiallyAllowed;
        }),
      );

  List<AppAccessModel> get unavailableApps =>
      List.unmodifiable(
        _accessRecords.where((app) {
          return app.status ==
              AppAccessModelStatus.unavailable;
        }),
      );

  List<AppAccessModel> get systemApps =>
      List.unmodifiable(
        _accessRecords.where((app) => app.isSystemApp),
      );

  List<AppAccessModel> get userApps =>
      List.unmodifiable(
        _accessRecords.where((app) => !app.isSystemApp),
      );

  // -------------------------------------------------------------------------
  // Load access records
  // -------------------------------------------------------------------------

  /// Loads access records for a local user.
  ///
  /// Call this after successful local authentication.
  ///
  /// Changing the user invalidates previous asynchronous loads.
  Future<AppAccessProviderResult<List<AppAccessModel>>>
  loadForUser({
    required int userId,
  }) async {
    if (_isDisposed) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.error,
        'App access provider is disposed.',
      );
    }

    if (userId <= 0) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.invalidInput,
        'Invalid user ID.',
      );
    }

    final generation = ++_loadGeneration;

    _currentUserId = userId;
    _isLoading = true;
    _isRefreshing = false;
    _errorMessage = null;
    _lastError = null;

    _accessRecords = [];
    _updatingPackages.clear();
    _expandedPackages.clear();

    _activeStatusFilter = null;
    _systemAppFilter = null;
    _searchQuery = '';

    _notify();

    try {
      final records = await _repository.getAccessForUser(
        userId: userId,
      );

      if (!_isCurrentGeneration(generation, userId)) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.notLoaded,
          'The user session changed during loading.',
        );
      }

      _accessRecords = _normaliseRecords(
        records,
        userId,
      );

      _isLoading = false;
      _errorMessage = null;
      _lastError = null;

      _notify();

      return AppAccessProviderResult.success(
        accessRecords,
        message: 'App access records loaded.',
      );
    } catch (error) {
      if (!_isCurrentGeneration(generation, userId)) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.notLoaded,
          'The user session changed during loading.',
          error: error,
        );
      }

      _isLoading = false;
      _errorMessage = 'Unable to load app access records.';
      _lastError = error;

      _notify();

      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.error,
        _errorMessage!,
        error: error,
      );
    }
  }

  /// Refreshes access records for the currently active user.
  Future<AppAccessProviderResult<List<AppAccessModel>>>
  refresh() async {
    final userId = _currentUserId;

    if (userId == null) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.notAuthenticated,
        'Please log in to view app access.',
      );
    }

    if (_isLoading || _isRefreshing) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.loading,
        'App access records are already being loaded.',
      );
    }

    final generation = ++_loadGeneration;

    _isRefreshing = true;
    _errorMessage = null;
    _lastError = null;

    _notify();

    try {
      final records = await _repository.getAccessForUser(
        userId: userId,
      );

      if (!_isCurrentGeneration(generation, userId)) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.notLoaded,
          'The user session changed during refresh.',
        );
      }

      _accessRecords = _normaliseRecords(
        records,
        userId,
      );

      _isRefreshing = false;
      _errorMessage = null;
      _lastError = null;

      _notify();

      return AppAccessProviderResult.success(
        accessRecords,
        message: 'App access refreshed.',
      );
    } catch (error) {
      if (!_isCurrentGeneration(generation, userId)) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.notLoaded,
          'The user session changed during refresh.',
          error: error,
        );
      }

      _isRefreshing = false;
      _errorMessage = 'Unable to refresh app access.';
      _lastError = error;

      _notify();

      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.error,
        _errorMessage!,
        error: error,
      );
    }
  }

  // -------------------------------------------------------------------------
  // Individual app lookup
  // -------------------------------------------------------------------------

  AppAccessModel? getByPackage(String packageName) {
    final normalized = packageName.trim();

    if (normalized.isEmpty) return null;

    for (final app in _accessRecords) {
      if (app.packageName == normalized) {
        return app;
      }
    }

    return null;
  }

  bool hasRecord(String packageName) =>
      getByPackage(packageName) != null;

  bool isAppUpdating(String packageName) =>
      _updatingPackages.contains(packageName);

  bool isExpanded(String packageName) =>
      _expandedPackages.contains(packageName);

  // -------------------------------------------------------------------------
  // Ensure a newly discovered app has a blocked record
  // -------------------------------------------------------------------------

  /// Creates a blocked access record if the current user
  /// does not already have one.
  ///
  /// This method never automatically approves an app.
  Future<AppAccessProviderResult<AppAccessModel>>
  ensureBlockedRecord({
    required String packageName,
    required String appName,
    String? appIconReference,
    bool isSystemApp = false,
    bool isUpdatedSystemApp = false,
    bool isLaunchable = true,
  }) async {
    final userId = _currentUserId;

    if (userId == null) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    final package = packageName.trim();
    final name = appName.trim();

    if (package.isEmpty || name.isEmpty) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.invalidInput,
        'Package name and app name are required.',
      );
    }

    final existing = getByPackage(package);

    if (existing != null) {
      return AppAccessProviderResult.success(existing);
    }

    if (!_beginUpdate(package)) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.loading,
        'This app is already being updated.',
      );
    }

    try {
      final record = await _repository.ensureBlockedRecord(
        userId: userId,
        packageName: package,
        appName: name,
        appIconReference: appIconReference,
        isSystemApp: isSystemApp,
        isUpdatedSystemApp: isUpdatedSystemApp,
        isLaunchable: isLaunchable,
      );

      if (!_isSameUser(userId)) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.notLoaded,
          'The user session changed.',
        );
      }

      if (record.userId != userId ||
          record.packageName != package) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.error,
          'Repository returned an invalid access record.',
        );
      }

      _upsertLocalRecord(record);

      return AppAccessProviderResult.success(
        record,
        message: 'Blocked app record created.',
      );
    } catch (error) {
      return _handleOperationError(
        error,
        'Unable to create app access record.',
        userId: userId,
      );
    } finally {
      _endUpdate(package, userId: userId);
    }
  }

  // -------------------------------------------------------------------------
  // Approve app
  // -------------------------------------------------------------------------

  /// Approves an app for the current user.
  ///
  /// All permissions default to false.
  /// The caller must explicitly select the capabilities
  /// that should be enabled.
  Future<AppAccessProviderResult<AppAccessModel>>
  approveApp({
    required String packageName,
    bool allowLaunch = false,
    bool allowOpenContent = false,
    bool allowSupportedActions = false,
    bool allowNotificationReading = false,
  }) async {
    final userId = _currentUserId;

    if (userId == null) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    final package = packageName.trim();

    if (package.isEmpty) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.invalidInput,
        'Package name is required.',
      );
    }

    final current = getByPackage(package);

    if (current == null) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.notFound,
        'App access record was not found.',
      );
    }

    if (!current.canEnableAccess) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.unavailable,
        'This application is not available on the device.',
      );
    }

    if (!_beginUpdate(package)) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.loading,
        'This app is already being updated.',
      );
    }

    try {
      final updated = await _repository.approveApp(
        userId: userId,
        packageName: package,
        allowLaunch: allowLaunch,
        allowOpenContent: allowOpenContent,
        allowSupportedActions: allowSupportedActions,
        allowNotificationReading: allowNotificationReading,
      );

      if (!_isSameUser(userId)) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.notLoaded,
          'The user session changed.',
        );
      }

      if (updated.userId != userId ||
          updated.packageName != package ||
          !updated.isAllowed ||
          updated.isRevoked) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.error,
          'Repository returned an invalid approval result.',
        );
      }

      _upsertLocalRecord(updated);

      return AppAccessProviderResult.success(
        updated,
        message: 'App access approved.',
      );
    } catch (error) {
      return _handleOperationError(
        error,
        'Unable to approve app access.',
        userId: userId,
      );
    } finally {
      _endUpdate(package, userId: userId);
    }
  }

  // -------------------------------------------------------------------------
  // Revoke app
  // -------------------------------------------------------------------------

  /// Revokes every Kutty-level capability for an app.
  ///
  /// This does not revoke Android OS permissions.
  Future<AppAccessProviderResult<AppAccessModel>>
  revokeApp({
    required String packageName,
  }) async {
    final userId = _currentUserId;

    if (userId == null) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    final package = packageName.trim();

    if (package.isEmpty) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.invalidInput,
        'Package name is required.',
      );
    }

    if (getByPackage(package) == null) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.notFound,
        'App access record was not found.',
      );
    }

    if (!_beginUpdate(package)) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.loading,
        'This app is already being updated.',
      );
    }

    try {
      final revoked = await _repository.revokeApp(
        userId: userId,
        packageName: package,
      );

      if (!_isSameUser(userId)) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.notLoaded,
          'The user session changed.',
        );
      }

      if (revoked.userId != userId ||
          revoked.packageName != package ||
          revoked.isAllowed ||
          !revoked.isRevoked) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.error,
          'Repository returned an invalid revocation result.',
        );
      }

      _upsertLocalRecord(revoked);

      return AppAccessProviderResult.success(
        revoked,
        message: 'App access revoked.',
      );
    } catch (error) {
      return _handleOperationError(
        error,
        'Unable to revoke app access.',
        userId: userId,
      );
    } finally {
      _endUpdate(package, userId: userId);
    }
  }

  // -------------------------------------------------------------------------
  // Capability updates
  // -------------------------------------------------------------------------

  /// Enables or disables one capability for one app.
  ///
  /// This is a per-user setting. It does not change the
  /// global AppCapabilityModel registry.
  Future<AppAccessProviderResult<AppAccessModel>>
  updateCapability({
    required String packageName,
    required String capabilityId,
    required bool enabled,
  }) async {
    final userId = _currentUserId;

    if (userId == null) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    final package = packageName.trim();
    final capability = capabilityId.trim();

    if (package.isEmpty || capability.isEmpty) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.invalidInput,
        'Package name and capability ID are required.',
      );
    }

    final current = getByPackage(package);

    if (current == null) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.notFound,
        'App access record was not found.',
      );
    }

    if (!current.isAllowed || current.isRevoked) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.permissionDenied,
        'Approve this app before changing its capabilities.',
      );
    }

    final targetCapability =
    current.getCapability(capability);

    if (targetCapability == null) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.notFound,
        'Capability was not found for this app.',
      );
    }

    if (enabled &&
        (!targetCapability.isSupported ||
            !targetCapability.isAvailable)) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.unavailable,
        'This capability is not available on this device.',
      );
    }

    if (!_beginUpdate(package)) {
      return AppAccessProviderResult.failure(
        AppAccessProviderStatus.loading,
        'This app is already being updated.',
      );
    }

    try {
      final updated = await _repository.updateCapability(
        userId: userId,
        packageName: package,
        capabilityId: capability,
        enabled: enabled,
      );

      if (!_isSameUser(userId)) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.notLoaded,
          'The user session changed.',
        );
      }

      if (updated.userId != userId ||
          updated.packageName != package) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.error,
          'Repository returned an invalid capability result.',
        );
      }

      final updatedCapability =
      updated.getCapability(capability);

      if (updatedCapability == null ||
          updatedCapability.isEnabled != enabled) {
        return AppAccessProviderResult.failure(
          AppAccessProviderStatus.error,
          'Capability update was not confirmed by the repository.',
        );
      }

      _upsertLocalRecord(updated);

      return AppAccessProviderResult.success(
        updated,
        message: enabled
            ? 'Capability enabled.'
            : 'Capability disabled.',
      );
    } catch (error) {
      return _handleOperationError(
        error,
        'Unable to update app capability.',
        userId: userId,
      );
    } finally {
      _endUpdate(package, userId: userId);
    }
  }

  // -------------------------------------------------------------------------
  // Search and filters
  // -------------------------------------------------------------------------

  void setSearchQuery(String query) {
    final normalized = query.trim();

    if (_searchQuery == normalized) return;

    _searchQuery = normalized;
    _notify();
  }

  void clearSearch() {
    if (_searchQuery.isEmpty) return;

    _searchQuery = '';
    _notify();
  }

  void setStatusFilter(AppAccessModelStatus? status) {
    if (_activeStatusFilter == status) return;

    _activeStatusFilter = status;
    _notify();
  }

  void setSystemAppFilter(bool? isSystemApp) {
    if (_systemAppFilter == isSystemApp) return;

    _systemAppFilter = isSystemApp;
    _notify();
  }

  void clearFilters() {
    if (_activeStatusFilter == null &&
        _systemAppFilter == null &&
        _searchQuery.isEmpty) {
      return;
    }

    _activeStatusFilter = null;
    _systemAppFilter = null;
    _searchQuery = '';

    _notify();
  }

  // -------------------------------------------------------------------------
  // Expansion state
  // -------------------------------------------------------------------------

  void setExpanded({
    required String packageName,
    required bool expanded,
  }) {
    final package = packageName.trim();

    if (package.isEmpty) return;

    final changed = expanded
        ? _expandedPackages.add(package)
        : _expandedPackages.remove(package);

    if (changed) _notify();
  }

  void toggleExpanded(String packageName) {
    final package = packageName.trim();

    if (package.isEmpty) return;

    if (_expandedPackages.contains(package)) {
      _expandedPackages.remove(package);
    } else {
      _expandedPackages.add(package);
    }

    _notify();
  }

  void collapseAll() {
    if (_expandedPackages.isEmpty) return;

    _expandedPackages.clear();
    _notify();
  }

  // -------------------------------------------------------------------------
  // Local record helpers
  // -------------------------------------------------------------------------

  List<AppAccessModel> _normaliseRecords(
      List<AppAccessModel> records,
      int userId,
      ) {
    final byPackage = <String, AppAccessModel>{};

    for (final record in records) {
      if (record.userId != userId) {
        throw StateError(
          'Repository returned an app access record '
              'belonging to another user.',
        );
      }

      final package = record.packageName.trim();

      if (package.isEmpty) {
        throw StateError(
          'Repository returned a record with an empty package name.',
        );
      }

      if (byPackage.containsKey(package)) {
        throw StateError(
          'Duplicate app access record for package: $package',
        );
      }

      byPackage[package] = record;
    }

    final result = byPackage.values.toList();

    result.sort((a, b) {
      return a.appName
          .toLowerCase()
          .compareTo(b.appName.toLowerCase());
    });

    return result;
  }

  void _upsertLocalRecord(AppAccessModel record) {
    final index = _accessRecords.indexWhere((item) {
      return item.userId == record.userId &&
          item.packageName == record.packageName;
    });

    if (index == -1) {
      _accessRecords = [..._accessRecords, record];
    } else {
      final updated = [..._accessRecords];
      updated[index] = record;
      _accessRecords = updated;
    }

    _accessRecords.sort((a, b) {
      return a.appName
          .toLowerCase()
          .compareTo(b.appName.toLowerCase());
    });

    _notify();
  }

  // -------------------------------------------------------------------------
  // Update locking
  // -------------------------------------------------------------------------

  bool _beginUpdate(String packageName) {
    if (_isDisposed) return false;

    if (_updatingPackages.contains(packageName)) {
      return false;
    }

    _updatingPackages.add(packageName);
    _notify();

    return true;
  }

  void _endUpdate(String packageName, {required int userId}) {
    // An older request must not clear the update lock belonging to a new user.
    if (_isDisposed || _currentUserId != userId) return;

    if (_updatingPackages.remove(packageName)) {
      _notify();
    }
  }

  // -------------------------------------------------------------------------
  // Session handling
  // -------------------------------------------------------------------------

  /// Clears current user state on logout or account switch.
  ///
  /// Does not delete database records.
  void clearSession() {
    if (_isDisposed) return;

    // Invalidate pending asynchronous operations.
    _loadGeneration++;

    _currentUserId = null;
    _accessRecords = [];

    _isLoading = false;
    _isRefreshing = false;

    _errorMessage = null;
    _lastError = null;

    _updatingPackages.clear();
    _expandedPackages.clear();

    _activeStatusFilter = null;
    _systemAppFilter = null;
    _searchQuery = '';

    _notify();
  }

  bool _isSameUser(int userId) {
    return !_isDisposed && _currentUserId == userId;
  }

  bool _isCurrentGeneration(
      int generation,
      int userId,
      ) {
    return !_isDisposed &&
        _loadGeneration == generation &&
        _currentUserId == userId;
  }

  // -------------------------------------------------------------------------
  // Error handling
  // -------------------------------------------------------------------------

  AppAccessProviderResult<T> _handleOperationError<T>(
      Object error,
      String message, {
        required int userId,
      }) {
    // Do not leak an old session's error into the currently active account.
    if (!_isDisposed && _currentUserId == userId) {
      _errorMessage = message;
      _lastError = error;
      _notify();
    }

    return AppAccessProviderResult.failure(
      AppAccessProviderStatus.error,
      message,
      error: error,
    );
  }

  // -------------------------------------------------------------------------
  // Notifications
  // -------------------------------------------------------------------------

  void _notify() {
    if (_isDisposed) return;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Disposal
  // -------------------------------------------------------------------------

  @override
  void dispose() {
    if (_isDisposed) return;

    _isDisposed = true;
    _loadGeneration++;

    _accessRecords = [];
    _updatingPackages.clear();
    _expandedPackages.clear();

    super.dispose();
  }
}
