import 'package:flutter/foundation.dart';

import '../../app_access/models/app_permission_model.dart';
import '../../app_access/services/app_permission_service.dart';

/// Loading state of the Permission Centre.
enum PermissionsLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

/// Manages Android runtime and special permissions for Kutty.
///
/// Important:
/// - AppPermissionModel represents Android permission state.
/// - AppAccessModel represents user approval for installed apps.
/// - This provider does not grant permissions by itself.
/// - Android permission operations are delegated to AppPermissionService.
class PermissionsProvider extends ChangeNotifier {
  PermissionsProvider({
    required AppPermissionService service,
  }) : _service = service;

  final AppPermissionService _service;

  // ---------------------------------------------------------------------------
  // State
  // ---------------------------------------------------------------------------

  List<AppPermissionModel> _permissions = [];

  PermissionsLoadStatus _loadStatus =
      PermissionsLoadStatus.initial;

  String _searchQuery = '';
  String? _selectedGroup;
  String? _errorMessage;
  String? _successMessage;

  final Set<String> _checkingPermissionIds = {};
  final Set<String> _requestingPermissionIds = {};
  final Set<String> _openingSettingsIds = {};

  bool _isDisposed = false;
  int _catalogRequestId = 0;

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  List<AppPermissionModel> get permissions =>
      List.unmodifiable(_permissions);

  PermissionsLoadStatus get loadStatus => _loadStatus;

  String get searchQuery => _searchQuery;

  String? get selectedGroup => _selectedGroup;

  String? get errorMessage => _errorMessage;

  String? get successMessage => _successMessage;

  bool get isInitialized =>
      _loadStatus == PermissionsLoadStatus.loaded ||
          (_permissions.isNotEmpty &&
              _loadStatus != PermissionsLoadStatus.initial);

  bool get isLoading =>
      _loadStatus == PermissionsLoadStatus.loading;

  bool get isRefreshing =>
      _loadStatus == PermissionsLoadStatus.refreshing;

  bool get hasError =>
      _errorMessage != null && _errorMessage!.isNotEmpty;

  bool get hasPermissions => _permissions.isNotEmpty;

  bool get hasSearchQuery => _searchQuery.trim().isNotEmpty;

  bool get hasGroupFilter => _selectedGroup != null;

  bool get isBusy =>
      isLoading ||
          isRefreshing ||
          _checkingPermissionIds.isNotEmpty ||
          _requestingPermissionIds.isNotEmpty ||
          _openingSettingsIds.isNotEmpty;

  int get totalCount => _permissions.length;

  int get grantedCount =>
      _permissions.where((permission) => permission.isGranted).length;

  int get deniedCount =>
      _permissions.where((permission) => permission.isDenied).length;

  int get permanentlyDeniedCount => _permissions
      .where((permission) => permission.isPermanentlyDenied)
      .length;

  int get unavailableCount =>
      _permissions.where((permission) => permission.isUnavailable).length;

  int get restrictedCount =>
      _permissions.where((permission) => permission.isRestricted).length;

  int get notApplicableCount => _permissions
      .where((permission) => permission.isNotApplicable)
      .length;

  int get checkingCount =>
      _permissions.where((permission) => permission.isChecking).length;

  int get requiredCount =>
      _permissions.where((permission) => permission.isRequired).length;

  int get recommendedCount =>
      _permissions.where((permission) => permission.isRecommended).length;

  int get optionalCount =>
      _permissions.where((permission) => permission.isOptional).length;

  int get attentionRequiredCount =>
      _permissions.where((permission) => permission.requiresUserAttention).length;

  int get blockedActionCount =>
      _permissions.where((permission) => permission.blocksCurrentAction).length;

  int get completedCount =>
      _permissions.where((permission) => permission.isGrantedOrNotRequired).length;

  double get completionPercentage {
    if (_permissions.isEmpty) return 0;

    return completedCount / _permissions.length;
  }

  /// Distinct permission groups currently present in the catalogue.
  List<String> get availableGroups {
    final groups = _permissions
        .map((permission) => permission.group)
        .where((group) => group.trim().isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    return List.unmodifiable(groups);
  }

  /// Permissions after applying the selected group and search query.
  List<AppPermissionModel> get filteredPermissions {
    final query = _searchQuery.trim().toLowerCase();

    return _permissions.where((permission) {
      if (_selectedGroup != null &&
          permission.group != _selectedGroup) {
        return false;
      }

      if (query.isEmpty) return true;

      return permission.title.toLowerCase().contains(query) ||
          permission.description.toLowerCase().contains(query) ||
          permission.id.toLowerCase().contains(query) ||
          permission.group.toLowerCase().contains(query) ||
          (permission.permissionName?.toLowerCase().contains(query) ??
              false);
    }).toList(growable: false);
  }

  int get filteredCount => filteredPermissions.length;

  bool get hasFilteredPermissions => filteredPermissions.isNotEmpty;

  // ---------------------------------------------------------------------------
  // Initialization and loading
  // ---------------------------------------------------------------------------

  /// Loads the permission catalogue once.
  Future<void> initialize() async {
    if (isInitialized || isLoading) return;

    await loadPermissions();
  }

  /// Loads registered permission definitions and their stored statuses.
  ///
  /// This does not automatically request permissions from Android.
  Future<void> loadPermissions() async {
    if (_isDisposed || isLoading || isRefreshing) return;

    final requestId = ++_catalogRequestId;
    _setLoadStatus(PermissionsLoadStatus.loading);
    _clearMessages();

    try {
      final result = await _service.getAllPermissions();

      if (_isDisposed || requestId != _catalogRequestId) return;

      if (!result.isSuccess || result.data == null) {
        _setError(result.message ?? 'Unable to load permissions.');
        _setLoadStatus(
          _permissions.isEmpty
              ? PermissionsLoadStatus.error
              : PermissionsLoadStatus.loaded,
        );
        return;
      }

      _permissions = List<AppPermissionModel>.unmodifiable(result.data!);
      _setLoadStatus(PermissionsLoadStatus.loaded);
    } catch (error) {
      if (_isDisposed || requestId != _catalogRequestId) return;
      _setError('Unable to load permissions: $error');
      _setLoadStatus(
        _permissions.isEmpty
            ? PermissionsLoadStatus.error
            : PermissionsLoadStatus.loaded,
      );
    }
  }

  /// Checks every registered permission against the actual Android state.
  ///
  /// A permission is only considered granted when Android confirms it.
  Future<void> refreshPermissions() async {
    if (_isDisposed || isRefreshing) return;

    final requestId = ++_catalogRequestId;
    _setLoadStatus(PermissionsLoadStatus.refreshing);
    _clearMessages();

    try {
      final result = await _service.refreshAllPermissions();

      if (_isDisposed || requestId != _catalogRequestId) return;

      if (result.data != null) {
        _replacePermissions(result.data!);
      }

      if (!result.isSuccess || result.data == null) {
        _setError(
          result.message ?? 'Some permissions could not be refreshed.',
        );
        _setLoadStatus(
          _permissions.isEmpty
              ? PermissionsLoadStatus.error
              : PermissionsLoadStatus.loaded,
        );
        return;
      }

      _setLoadStatus(PermissionsLoadStatus.loaded);
      _setSuccess('Permission statuses refreshed.');
    } catch (error) {
      if (_isDisposed || requestId != _catalogRequestId) return;
      _setError('Unable to refresh permissions: $error');
      _setLoadStatus(
        _permissions.isEmpty
            ? PermissionsLoadStatus.error
            : PermissionsLoadStatus.loaded,
      );
    }
  }

  /// Alias for screens that use a shorter refresh method name.
  Future<void> refresh() => refreshPermissions();

  // ---------------------------------------------------------------------------
  // Find permission
  // ---------------------------------------------------------------------------

  AppPermissionModel? getPermission(String permissionId) {
    final id = permissionId.trim();

    if (id.isEmpty) return null;

    for (final permission in _permissions) {
      if (permission.id == id) return permission;
    }

    return null;
  }

  bool isChecking(String permissionId) =>
      _checkingPermissionIds.contains(permissionId);

  bool isRequesting(String permissionId) =>
      _requestingPermissionIds.contains(permissionId);

  bool isOpeningSettings(String permissionId) =>
      _openingSettingsIds.contains(permissionId);

  bool isPermissionBusy(String permissionId) =>
      isChecking(permissionId) ||
          isRequesting(permissionId) ||
          isOpeningSettings(permissionId);

  // ---------------------------------------------------------------------------
  // Check one permission
  // ---------------------------------------------------------------------------

  Future<AppPermissionModel?> checkPermission(
      String permissionId,
      ) async {
    final id = permissionId.trim();

    if (id.isEmpty || isChecking(id)) return null;

    _checkingPermissionIds.add(id);
    _clearMessages();
    _notify();

    try {
      final result = await _service.checkPermission(
        permissionId: id,
      );

      if (_isDisposed) return null;

      if (!result.isSuccess || result.data == null) {
        _setError(
          result.message ?? 'Unable to check this permission.',
        );
        return null;
      }

      _upsertPermission(result.data!);
      _setSuccess('${result.data!.title} status updated.');

      return result.data;
    } catch (error) {
      if (!_isDisposed) {
        _setError('Unable to check permission: $error');
      }
      return null;
    } finally {
      if (!_isDisposed) {
        _checkingPermissionIds.remove(id);
        _notify();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Request runtime permission
  // ---------------------------------------------------------------------------

  Future<AppPermissionModel?> requestPermission(
      String permissionId,
      ) async {
    final id = permissionId.trim();

    if (id.isEmpty || isPermissionBusy(id)) return null;

    final permission = getPermission(id);

    if (permission == null) {
      _setError('Permission definition was not found.');
      return null;
    }

    if (!permission.canRequest) {
      _setError(
        permission.requiresSettings
            ? 'Open Android settings to enable this permission.'
            : 'This permission cannot be requested right now.',
      );
      return null;
    }

    _requestingPermissionIds.add(id);
    _clearMessages();
    _notify();

    try {
      final result = await _service.requestPermission(
        permissionId: id,
      );

      if (_isDisposed) return null;

      if (result.data != null) {
        _upsertPermission(result.data!);
      }

      if (!result.isSuccess || result.data == null) {
        _setError(
          result.message ?? 'Permission request failed.',
        );
        return result.data;
      }

      if (result.data!.isGranted) {
        _setSuccess('${result.data!.title} granted.');
      } else {
        _setError(
          result.message ?? '${result.data!.title} was not granted.',
        );
      }

      return result.data;
    } catch (error) {
      if (!_isDisposed) {
        _setError('Unable to request permission: $error');
      }
      return null;
    } finally {
      if (!_isDisposed) {
        _requestingPermissionIds.remove(id);
        _notify();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Open Android settings
  // ---------------------------------------------------------------------------

  Future<bool> openPermissionSettings(
      String permissionId,
      ) async {
    final id = permissionId.trim();

    if (id.isEmpty || isPermissionBusy(id)) return false;

    final permission = getPermission(id);

    if (permission == null) {
      _setError('Permission definition was not found.');
      return false;
    }

    _openingSettingsIds.add(id);
    _clearMessages();
    _notify();

    try {
      final result = await _service.openSettings(
        permissionId: id,
      );

      if (_isDisposed) return false;

      if (!result.isSuccess || result.data != true) {
        _setError(
          result.message ?? 'Unable to open Android settings.',
        );
        return false;
      }

      _setSuccess(
        result.message ??
            'Android settings opened. Check the permission when you return.',
      );

      return true;
    } catch (error) {
      if (!_isDisposed) {
        _setError('Unable to open settings: $error');
      }
      return false;
    } finally {
      if (!_isDisposed) {
        _openingSettingsIds.remove(id);
        _notify();
      }
    }
  }

  /// Call this when the app resumes after the user returns from Android
  /// settings. Opening settings alone never means the permission is granted.
  Future<AppPermissionModel?> refreshPermissionAfterSettings(
      String permissionId,
      ) {
    return checkPermission(permissionId);
  }

  // ---------------------------------------------------------------------------
  // Perform recommended action
  // ---------------------------------------------------------------------------

  Future<AppPermissionModel?> performPermissionAction({
    required String permissionId,
    required AppPermissionAction action,
  }) async {
    switch (action) {
      case AppPermissionAction.request:
        return requestPermission(permissionId);

      case AppPermissionAction.openSettings:
        final opened = await openPermissionSettings(permissionId);
        if (!opened) return null;

        // The user may not have changed the setting yet.
        // The screen should refresh again when the app resumes.
        return getPermission(permissionId);

      case AppPermissionAction.retry:
        return checkPermission(permissionId);

      case AppPermissionAction.none:
        _setError('No action is available for this permission.');
        return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Feature-level permission checks
  // ---------------------------------------------------------------------------

  Future<bool> isPermissionGranted(
      String permissionId,
      ) async {
    final result = await _service.isPermissionGranted(
      permissionId: permissionId,
    );

    if (_isDisposed) return false;

    if (!result.isSuccess || result.data == null) {
      _setError(
        result.message ?? 'Unable to verify permission.',
      );
      return false;
    }

    // The service checks Android and persists the latest result.
    await _syncOnePermission(permissionId);

    return result.data!;
  }

  Future<bool> arePermissionsGranted(
      List<String> permissionIds,
      ) async {
    final result = await _service.arePermissionsGranted(
      permissionIds: permissionIds,
    );

    if (_isDisposed) return false;

    if (!result.isSuccess || result.data == null) {
      _setError(
        result.message ?? 'Unable to verify required permissions.',
      );
      return false;
    }

    for (final id in permissionIds) {
      await _syncOnePermission(id);
    }

    return result.data!;
  }

  // ---------------------------------------------------------------------------
  // Search and filters
  // ---------------------------------------------------------------------------

  void searchPermissions(String query) {
    if (_isDisposed) return;
    final value = query.trim();

    if (_searchQuery == value) return;

    _searchQuery = value;
    _notify();
  }

  void setSearchQuery(String query) {
    searchPermissions(query);
  }

  void clearSearch() {
    if (_isDisposed) return;
    if (_searchQuery.isEmpty) return;

    _searchQuery = '';
    _notify();
  }

  void setGroupFilter(String? group) {
    if (_isDisposed) return;
    final value = group?.trim();

    final normalized =
    value == null || value.isEmpty ? null : value;

    if (_selectedGroup == normalized) return;

    _selectedGroup = normalized;
    _notify();
  }

  void setSelectedGroup(String? group) {
    setGroupFilter(group);
  }

  void clearGroupFilter() {
    if (_isDisposed) return;
    if (_selectedGroup == null) return;

    _selectedGroup = null;
    _notify();
  }

  void clearFilters() {
    if (_isDisposed) return;
    if (_searchQuery.isEmpty && _selectedGroup == null) return;

    _searchQuery = '';
    _selectedGroup = null;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Status helpers
  // ---------------------------------------------------------------------------

  List<AppPermissionModel> getPermissionsByGroup(String group) {
    return _permissions
        .where((permission) => permission.group == group)
        .toList(growable: false);
  }

  List<AppPermissionModel> getPermissionsByStatus(
      AppPermissionStatus status,
      ) {
    return _permissions
        .where((permission) => permission.status == status)
        .toList(growable: false);
  }

  List<AppPermissionModel> getRequiredPermissions() {
    return _permissions
        .where((permission) => permission.isRequired)
        .toList(growable: false);
  }

  List<AppPermissionModel> getPermissionsNeedingAttention() {
    return _permissions
        .where((permission) => permission.requiresUserAttention)
        .toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Messages and errors
  // ---------------------------------------------------------------------------

  void clearError() {
    if (_isDisposed) return;
    if (_errorMessage == null) return;

    _errorMessage = null;
    _notify();
  }

  void clearSuccessMessage() {
    if (_isDisposed) return;
    if (_successMessage == null) return;

    _successMessage = null;
    _notify();
  }

  void clearMessages() {
    if (_isDisposed) return;
    if (_errorMessage == null && _successMessage == null) return;

    _clearMessages();
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  Future<void> _syncOnePermission(String permissionId) async {
    final result = await _service.getPermissionById(
      permissionId: permissionId,
    );

    if (_isDisposed) return;

    if (result.isSuccess && result.data != null) {
      _upsertPermission(result.data!);
    }
  }

  void _replacePermissions(List<AppPermissionModel> values) {
    if (_isDisposed) return;
    _permissions = List<AppPermissionModel>.unmodifiable(values);
    _notify();
  }

  void _upsertPermission(AppPermissionModel permission) {
    if (_isDisposed) return;
    final index = _permissions.indexWhere(
          (item) => item.id == permission.id,
    );

    if (index == -1) {
      _permissions.add(permission);
    } else {
      _permissions[index] = permission;
    }

    _notify();
  }

  void _setLoadStatus(PermissionsLoadStatus status) {
    if (_isDisposed) return;
    _loadStatus = status;
    _notify();
  }

  void _setError(String message) {
    if (_isDisposed) return;
    _errorMessage = message;
    _successMessage = null;
    _notify();
  }

  void _setSuccess(String message) {
    if (_isDisposed) return;
    _successMessage = message;
    _errorMessage = null;
    _notify();
  }

  void _clearMessages() {
    _errorMessage = null;
    _successMessage = null;
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _catalogRequestId++;
    _checkingPermissionIds.clear();
    _requestingPermissionIds.clear();
    _openingSettingsIds.clear();
    super.dispose();
  }
}
