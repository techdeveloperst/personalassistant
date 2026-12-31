

import '../models/app_permission_model.dart';

/// Result status for Permission Centre operations.
enum AppPermissionServiceStatus {
  success,
  invalidInput,
  notFound,
  notApplicable,
  unavailable,
  notRequestable,
  settingsRequired,
  permissionDenied,
  permanentlyDenied,
  platformError,
  storageError,
  error,
}

/// Standard result returned by AppPermissionService.
class AppPermissionServiceResult<T> {
  const AppPermissionServiceResult({
    required this.status,
    this.data,
    this.message,
    this.error,
  });

  final AppPermissionServiceStatus status;
  final T? data;
  final String? message;
  final Object? error;

  bool get isSuccess => status == AppPermissionServiceStatus.success;

  bool get hasError => !isSuccess;

  factory AppPermissionServiceResult.success(
      T data, {
        String? message,
      }) {
    return AppPermissionServiceResult<T>(
      status: AppPermissionServiceStatus.success,
      data: data,
      message: message,
    );
  }

  factory AppPermissionServiceResult.failure(
      AppPermissionServiceStatus status,
      String message, {
        Object? error,
      }) {
    return AppPermissionServiceResult<T>(
      status: status,
      message: message,
      error: error,
    );
  }
}

/// Result returned by the Android permission platform.
///
/// The platform gateway must report the actual Android state.
/// It must never assume that a request succeeded merely because
/// the request dialog was displayed.
class AppPermissionPlatformResult {
  const AppPermissionPlatformResult({
    required this.status,
    this.reason,
    this.message,
  });

  final AppPermissionStatus status;
  final String? reason;
  final String? message;

  bool get isGranted => status == AppPermissionStatus.granted;

  bool get isPermanentlyDenied =>
      status == AppPermissionStatus.permanentlyDenied;
}

/// Local permission-catalog persistence contract.
///
/// Implement this using the existing local database/repository.
///
/// Permission records describe device-level Android permission state.
/// They are not app-approval records and should not be treated as
/// per-user app-access approvals.
abstract interface class AppPermissionDataSource {
  Future<List<AppPermissionModel>> getAllPermissions();

  Future<AppPermissionModel?> getPermissionById({
    required String permissionId,
  });

  /// Saves the latest Android permission status in the local database.
  ///
  /// The implementation should update:
  /// - status
  /// - reason
  /// - checkedAt
  ///
  /// Return the updated model.
  Future<AppPermissionModel> savePermissionStatus({
    required String permissionId,
    required AppPermissionStatus status,
    String? reason,
    required DateTime checkedAt,
  });
}

/// Android platform permission contract.
///
/// Implement this using NativeBridgeService and Kotlin.
///
/// The implementation is responsible for:
/// - Checking actual Android permission state.
/// - Requesting runtime permissions.
/// - Opening the correct Android settings screen.
///
/// It must not report a permission as granted unless Android confirms it.
abstract interface class AppPermissionPlatformGateway {
  Future<AppPermissionPlatformResult> checkPermission({
    required AppPermissionModel permission,
  });

  Future<AppPermissionPlatformResult> requestPermission({
    required AppPermissionModel permission,
  });

  Future<bool> openPermissionSettings({
    required AppPermissionModel permission,
  });
}

/// Central service for Kutty's Permission Centre.
///
/// Responsibilities:
/// - Load registered permission definitions.
/// - Refresh actual Android permission statuses.
/// - Request runtime permissions.
/// - Open Android settings for special access.
/// - Persist permission status changes.
/// - Provide feature-level permission checks.
///
/// This service does not:
/// - Approve installed applications.
/// - Grant app-level capabilities.
/// - Bypass Android permission restrictions.
/// - Assume that opening settings means permission was granted.
class AppPermissionService {
  AppPermissionService({
    required AppPermissionDataSource dataSource,
    required AppPermissionPlatformGateway platform,
  })  : _dataSource = dataSource,
        _platform = platform;

  final AppPermissionDataSource _dataSource;
  final AppPermissionPlatformGateway _platform;

  // ---------------------------------------------------------------------------
  // Load permission catalog
  // ---------------------------------------------------------------------------

  /// Loads all registered permissions from the local database.
  Future<AppPermissionServiceResult<List<AppPermissionModel>>>
  getAllPermissions() async {
    try {
      final permissions = await _dataSource.getAllPermissions();

      final seenIds = <String>{};

      for (final permission in permissions) {
        final id = permission.id.trim();

        if (id.isEmpty) {
          return AppPermissionServiceResult.failure(
            AppPermissionServiceStatus.storageError,
            'The permission catalog contains an empty permission ID.',
          );
        }

        if (!seenIds.add(id)) {
          return AppPermissionServiceResult.failure(
            AppPermissionServiceStatus.storageError,
            'Duplicate permission definition found: $id.',
          );
        }
      }

      final sorted = List<AppPermissionModel>.from(permissions)
        ..sort((a, b) {
          final importanceOrder =
          _importancePriority(a.importance).compareTo(
            _importancePriority(b.importance),
          );

          if (importanceOrder != 0) {
            return importanceOrder;
          }

          return a.title.toLowerCase().compareTo(
            b.title.toLowerCase(),
          );
        });

      return AppPermissionServiceResult.success(
        List.unmodifiable(sorted),
        message: 'Permission catalog loaded.',
      );
    } catch (error) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.storageError,
        'Unable to load the permission catalog.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Get one permission
  // ---------------------------------------------------------------------------

  Future<AppPermissionServiceResult<AppPermissionModel>>
  getPermissionById({
    required String permissionId,
  }) async {
    final id = permissionId.trim();

    if (id.isEmpty) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.invalidInput,
        'Permission ID is required.',
      );
    }

    try {
      final permission = await _dataSource.getPermissionById(
        permissionId: id,
      );

      if (permission == null) {
        return AppPermissionServiceResult.failure(
          AppPermissionServiceStatus.notFound,
          'Permission definition was not found.',
        );
      }

      return AppPermissionServiceResult.success(permission);
    } catch (error) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.storageError,
        'Unable to retrieve permission details.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Check one permission
  // ---------------------------------------------------------------------------

  /// Checks the actual Android state and saves the latest result.
  Future<AppPermissionServiceResult<AppPermissionModel>>
  checkPermission({
    required String permissionId,
  }) async {
    final permissionResult = await getPermissionById(
      permissionId: permissionId,
    );

    if (!permissionResult.isSuccess ||
        permissionResult.data == null) {
      return AppPermissionServiceResult.failure(
        permissionResult.status,
        permissionResult.message ?? 'Permission could not be loaded.',
        error: permissionResult.error,
      );
    }

    final permission = permissionResult.data!;

    // Android SDK applicability is checked by the platform gateway.
    // The model exposes isApplicableForSdk(int), not a current-SDK getter.

    if (!permission.isFeatureAvailable) {
      return _saveStatus(
        permission: permission,
        status: AppPermissionStatus.unavailable,
        reason: 'The feature associated with this permission is unavailable.',
      );
    }

    try {
      final platformResult = await _platform.checkPermission(
        permission: permission,
      );

      return _saveStatus(
        permission: permission,
        status: platformResult.status,
        reason: platformResult.reason,
        message: platformResult.message,
      );
    } catch (error) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.platformError,
        'Unable to check the Android permission.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Refresh all permissions
  // ---------------------------------------------------------------------------

  /// Checks all registered permissions individually.
  ///
  /// A failure for one permission does not stop the remaining checks.
  Future<AppPermissionServiceResult<List<AppPermissionModel>>>
  refreshAllPermissions() async {
    final catalogResult = await getAllPermissions();

    if (!catalogResult.isSuccess || catalogResult.data == null) {
      return AppPermissionServiceResult.failure(
        catalogResult.status,
        catalogResult.message ?? 'Unable to load permissions.',
        error: catalogResult.error,
      );
    }

    final refreshed = <AppPermissionModel>[];
    final failures = <String>[];

    for (final permission in catalogResult.data!) {
      final result = await checkPermission(
        permissionId: permission.id,
      );

      if (result.isSuccess && result.data != null) {
        refreshed.add(result.data!);
      } else {
        failures.add(permission.id);
      }
    }

    if (failures.isNotEmpty) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.error,
        'Some permissions could not be refreshed: ${failures.join(', ')}.',
      );
    }

    return AppPermissionServiceResult.success(
      List.unmodifiable(refreshed),
      message: 'All permission statuses refreshed.',
    );
  }

  // ---------------------------------------------------------------------------
  // Request permission
  // ---------------------------------------------------------------------------

  /// Requests an Android permission when it is requestable.
  ///
  /// Special access and notification-listener access must be opened
  /// through Android settings instead of a runtime permission dialog.
  Future<AppPermissionServiceResult<AppPermissionModel>>
  requestPermission({
    required String permissionId,
  }) async {
    final permissionResult = await getPermissionById(
      permissionId: permissionId,
    );

    if (!permissionResult.isSuccess ||
        permissionResult.data == null) {
      return AppPermissionServiceResult.failure(
        permissionResult.status,
        permissionResult.message ?? 'Permission could not be loaded.',
        error: permissionResult.error,
      );
    }

    final permission = permissionResult.data!;

    // Android SDK applicability is checked by the platform gateway.
    // The model exposes isApplicableForSdk(int), not a current-SDK getter.

    if (!permission.isFeatureAvailable) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.unavailable,
        'The associated feature is unavailable.',
      );
    }

    if (permission.isGranted) {
      return _saveStatus(
        permission: permission,
        status: AppPermissionStatus.granted,
        reason: 'Permission is already granted.',
      );
    }

    if (!permission.isRequestable || permission.requiresSettings) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.settingsRequired,
        'This permission must be enabled through Android settings.',
      );
    }

    try {
      final platformResult = await _platform.requestPermission(
        permission: permission,
      );

      final savedResult = await _saveStatus(
        permission: permission,
        status: platformResult.status,
        reason: platformResult.reason,
        message: platformResult.message,
      );

      if (!savedResult.isSuccess || savedResult.data == null) {
        return savedResult;
      }

      switch (platformResult.status) {
        case AppPermissionStatus.granted:
          return AppPermissionServiceResult.success(
            savedResult.data!,
            message: 'Permission granted.',
          );

        case AppPermissionStatus.permanentlyDenied:
          return AppPermissionServiceResult.failure(
            AppPermissionServiceStatus.permanentlyDenied,
            'Permission was permanently denied. Open Android settings to enable it.',
          );

        case AppPermissionStatus.denied:
          return AppPermissionServiceResult.failure(
            AppPermissionServiceStatus.permissionDenied,
            'Permission was denied.',
          );

        case AppPermissionStatus.restricted:
          return AppPermissionServiceResult.failure(
            AppPermissionServiceStatus.permissionDenied,
            'Permission is restricted by Android or device policy.',
          );

        case AppPermissionStatus.notApplicable:
          return AppPermissionServiceResult.failure(
            AppPermissionServiceStatus.notApplicable,
            'This permission is not applicable.',
          );

        case AppPermissionStatus.unavailable:
          return AppPermissionServiceResult.failure(
            AppPermissionServiceStatus.unavailable,
            'The permission is unavailable on this device.',
          );

        case AppPermissionStatus.checking:
          return AppPermissionServiceResult.failure(
            AppPermissionServiceStatus.error,
            'Permission status is still being checked.',
          );
      }
    } catch (error) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.platformError,
        'Unable to request the Android permission.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Open Android settings
  // ---------------------------------------------------------------------------

  /// Opens the appropriate Android settings screen for a permission.
  ///
  /// This method does not mark the permission as granted.
  /// The caller must refresh the permission after returning from settings.
  Future<AppPermissionServiceResult<bool>> openSettings({
    required String permissionId,
  }) async {
    final permissionResult = await getPermissionById(
      permissionId: permissionId,
    );

    if (!permissionResult.isSuccess ||
        permissionResult.data == null) {
      return AppPermissionServiceResult.failure(
        permissionResult.status,
        permissionResult.message ?? 'Permission could not be loaded.',
        error: permissionResult.error,
      );
    }

    final permission = permissionResult.data!;

    // Android SDK applicability is checked by the platform gateway.
    // The model exposes isApplicableForSdk(int), not a current-SDK getter.

    if (!permission.isFeatureAvailable) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.unavailable,
        'The associated feature is unavailable.',
      );
    }

    if (permission.isGranted) {
      return AppPermissionServiceResult.success(
        true,
        message: 'Permission is already granted.',
      );
    }

    try {
      final opened = await _platform.openPermissionSettings(
        permission: permission,
      );

      if (!opened) {
        return AppPermissionServiceResult.failure(
          AppPermissionServiceStatus.platformError,
          'Android settings could not be opened.',
        );
      }

      return AppPermissionServiceResult.success(
        true,
        message: 'Android settings opened. Refresh the permission when you return.',
      );
    } catch (error) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.platformError,
        'Unable to open Android settings.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Perform an action from a permission tile
  // ---------------------------------------------------------------------------

  /// Handles AppPermissionAction from AppPermissionTile.
  ///
  /// The UI passes the selected action to this method.
  Future<AppPermissionServiceResult<AppPermissionModel>> performAction({
    required String permissionId,
    required AppPermissionAction action,
  }) async {
    switch (action) {
      case AppPermissionAction.request:
        return requestPermission(
          permissionId: permissionId,
        );

      case AppPermissionAction.openSettings:
        final result = await openSettings(
          permissionId: permissionId,
        );

        if (!result.isSuccess) {
          return AppPermissionServiceResult.failure(
            result.status,
            result.message ?? 'Unable to open settings.',
            error: result.error,
          );
        }

        // Settings were opened, but Android has not yet confirmed
        // that the permission was granted.
        final refreshed = await checkPermission(
          permissionId: permissionId,
        );

        if (!refreshed.isSuccess || refreshed.data == null) {
          return refreshed;
        }

        return AppPermissionServiceResult.success(
          refreshed.data!,
          message: 'Settings opened. Permission status checked.',
        );

      case AppPermissionAction.retry:
        return checkPermission(
          permissionId: permissionId,
        );

      case AppPermissionAction.none:
        return AppPermissionServiceResult.failure(
          AppPermissionServiceStatus.invalidInput,
          'No permission action is available.',
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Feature-level checks
  // ---------------------------------------------------------------------------

  /// Checks whether a permission is currently granted.
  ///
  /// This checks one permission only. A feature requiring multiple
  /// permissions must check all of them.
  Future<AppPermissionServiceResult<bool>> isPermissionGranted({
    required String permissionId,
  }) async {
    final result = await checkPermission(
      permissionId: permissionId,
    );

    if (!result.isSuccess || result.data == null) {
      return AppPermissionServiceResult.failure(
        result.status,
        result.message ?? 'Unable to verify permission.',
        error: result.error,
      );
    }

    return AppPermissionServiceResult.success(
      result.data!.isGranted,
    );
  }

  /// Checks multiple permissions required by a feature.
  ///
  /// Returns true only when every requested permission is granted.
  Future<AppPermissionServiceResult<bool>> arePermissionsGranted({
    required List<String> permissionIds,
  }) async {
    if (permissionIds.isEmpty) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.invalidInput,
        'At least one permission ID is required.',
      );
    }

    final uniqueIds = permissionIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();

    if (uniqueIds.length != permissionIds.length) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.invalidInput,
        'Permission IDs must be non-empty and unique.',
      );
    }

    for (final id in uniqueIds) {
      final result = await isPermissionGranted(
        permissionId: id,
      );

      if (!result.isSuccess) {
        return AppPermissionServiceResult.failure(
          result.status,
          result.message ?? 'Unable to verify required permissions.',
          error: result.error,
        );
      }

      if (result.data != true) {
        return AppPermissionServiceResult.success(
          false,
          message: 'One or more required permissions are not granted.',
        );
      }
    }

    return AppPermissionServiceResult.success(
      true,
      message: 'All required permissions are granted.',
    );
  }

  // ---------------------------------------------------------------------------
  // Internal status persistence
  // ---------------------------------------------------------------------------

  Future<AppPermissionServiceResult<AppPermissionModel>> _saveStatus({
    required AppPermissionModel permission,
    required AppPermissionStatus status,
    String? reason,
    String? message,
  }) async {
    try {
      final updated = await _dataSource.savePermissionStatus(
        permissionId: permission.id,
        status: status,
        reason: reason,
        checkedAt: DateTime.now(),
      );

      if (updated.id != permission.id) {
        return AppPermissionServiceResult.failure(
          AppPermissionServiceStatus.storageError,
          'The repository returned an incorrect permission record.',
        );
      }

      if (updated.status != status) {
        return AppPermissionServiceResult.failure(
          AppPermissionServiceStatus.storageError,
          'The saved permission status does not match the Android result.',
        );
      }

      return AppPermissionServiceResult.success(
        updated,
        message: message ?? 'Permission status updated.',
      );
    } catch (error) {
      return AppPermissionServiceResult.failure(
        AppPermissionServiceStatus.storageError,
        'Unable to save the permission status.',
        error: error,
      );
    }
  }

  int _importancePriority(AppPermissionImportance importance) {
    switch (importance) {
      case AppPermissionImportance.required:
        return 0;
      case AppPermissionImportance.recommended:
        return 1;
      case AppPermissionImportance.optional:
        return 2;
    }
  }
}

