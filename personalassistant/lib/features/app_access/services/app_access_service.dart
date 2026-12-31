
import '../models/app_access_model.dart';
import '../providers/app_access_provider.dart';

/// Result status for AppAccessService operations.
enum AppAccessServiceStatus {
  success,
  invalidInput,
  notAuthenticated,
  notFound,
  unavailable,
  permissionDenied,
  error,
}

/// Standard result returned by AppAccessService.
class AppAccessServiceResult<T> {
  const AppAccessServiceResult({
    required this.status,
    this.data,
    this.message,
    this.error,
  });

  final AppAccessServiceStatus status;
  final T? data;
  final String? message;
  final Object? error;

  bool get isSuccess => status == AppAccessServiceStatus.success;

  bool get hasError => !isSuccess;

  factory AppAccessServiceResult.success(
      T data, {
        String? message,
      }) {
    return AppAccessServiceResult<T>(
      status: AppAccessServiceStatus.success,
      data: data,
      message: message,
    );
  }

  factory AppAccessServiceResult.failure(
      AppAccessServiceStatus status,
      String message, {
        Object? error,
      }) {
    return AppAccessServiceResult<T>(
      status: status,
      message: message,
      error: error,
    );
  }
}

/// Central domain service for managing per-user app access.
///
/// Responsibilities:
/// - Retrieve access records for a local user.
/// - Retrieve an individual app access record.
/// - Register newly discovered apps as blocked.
/// - Approve app access with explicitly selected permissions.
/// - Revoke app access.
/// - Enable or disable individual capabilities.
/// - Validate repository results before returning them.
///
/// This service does not:
/// - Scan installed applications.
/// - Launch applications.
/// - Execute Android intents.
/// - Request Android runtime permissions.
/// - Grant Android special access.
/// - Decide whether a command may execute.
///
/// Use AppAccessPolicyService for command-time authorization.
class AppAccessService {
  AppAccessService({
    required AppAccessDataSource repository,
  }) : _repository = repository;

  final AppAccessDataSource _repository;

  // ---------------------------------------------------------------------------
  // Load all access records
  // ---------------------------------------------------------------------------

  /// Returns all app access records belonging to one local user.
  ///
  /// The repository must scope its database query by userId.
  Future<AppAccessServiceResult<List<AppAccessModel>>> getAccessForUser({
    required int userId,
  }) async {
    if (userId <= 0) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.invalidInput,
        'A valid user ID is required.',
      );
    }

    try {
      final records = await _repository.getAccessForUser(
        userId: userId,
      );

      final validatedRecords = <AppAccessModel>[];
      final seenPackages = <String>{};

      for (final record in records) {
        if (record.userId != userId) {
          return AppAccessServiceResult.failure(
            AppAccessServiceStatus.error,
            'The repository returned a record belonging to another user.',
          );
        }

        final packageName = record.packageName.trim();

        if (packageName.isEmpty) {
          return AppAccessServiceResult.failure(
            AppAccessServiceStatus.error,
            'The repository returned an invalid package name.',
          );
        }

        if (!seenPackages.add(packageName)) {
          return AppAccessServiceResult.failure(
            AppAccessServiceStatus.error,
            'Duplicate access record found for $packageName.',
          );
        }

        validatedRecords.add(record);
      }

      validatedRecords.sort(
            (a, b) => a.appName.toLowerCase().compareTo(
          b.appName.toLowerCase(),
        ),
      );

      return AppAccessServiceResult.success(
        List.unmodifiable(validatedRecords),
        message: 'App access records loaded.',
      );
    } catch (error) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.error,
        'Unable to load app access records.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Get one app access record
  // ---------------------------------------------------------------------------

  /// Retrieves the current user's access record for one package.
  ///
  /// Returns a successful result with null data if no record exists.
  Future<AppAccessServiceResult<AppAccessModel?>> getAccessForPackage({
    required int userId,
    required String packageName,
  }) async {
    final validation = _validateIdentity(
      userId: userId,
      packageName: packageName,
    );

    if (validation != null) {
      return AppAccessServiceResult.failure(
        validation.status,
        validation.message!,
      );
    }

    final normalizedPackage = packageName.trim();

    try {
      final record = await _repository.getAccessForPackage(
        userId: userId,
        packageName: normalizedPackage,
      );

      if (record == null) {
        return AppAccessServiceResult.success(
          null,
          message: 'No app access record exists.',
        );
      }

      if (!_matchesIdentity(
        record,
        userId: userId,
        packageName: normalizedPackage,
      )) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The repository returned an invalid app access record.',
        );
      }

      return AppAccessServiceResult.success(
        record,
        message: 'App access record retrieved.',
      );
    } catch (error) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.error,
        'Unable to retrieve app access.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Register a newly discovered app
  // ---------------------------------------------------------------------------

  /// Creates a blocked record for a newly discovered application.
  ///
  /// Installing or discovering an app must never automatically approve it.
  ///
  /// If the record already exists, the existing record is returned.
  Future<AppAccessServiceResult<AppAccessModel>> ensureBlockedRecord({
    required int userId,
    required String packageName,
    required String appName,
    String? appIconReference,
    bool isSystemApp = false,
    bool isUpdatedSystemApp = false,
    bool isLaunchable = true,
  }) async {
    final validation = _validateIdentity(
      userId: userId,
      packageName: packageName,
    );

    if (validation != null) {
      return AppAccessServiceResult.failure(
        validation.status,
        validation.message!,
      );
    }

    final normalizedPackage = packageName.trim();
    final normalizedName = appName.trim();

    if (normalizedName.isEmpty) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.invalidInput,
        'Application name is required.',
      );
    }

    try {
      // Check first so an existing approval is never overwritten
      // when Android rediscovers the same installed application.
      final existing = await _repository.getAccessForPackage(
        userId: userId,
        packageName: normalizedPackage,
      );

      if (existing != null) {
        if (!_matchesIdentity(
          existing,
          userId: userId,
          packageName: normalizedPackage,
        )) {
          return AppAccessServiceResult.failure(
            AppAccessServiceStatus.error,
            'The existing access record is invalid.',
          );
        }

        return AppAccessServiceResult.success(
          existing,
          message: 'Existing app access record retained.',
        );
      }

      final record = await _repository.ensureBlockedRecord(
        userId: userId,
        packageName: normalizedPackage,
        appName: normalizedName,
        appIconReference: appIconReference,
        isSystemApp: isSystemApp,
        isUpdatedSystemApp: isUpdatedSystemApp,
        isLaunchable: isLaunchable,
      );

      if (!_matchesIdentity(
        record,
        userId: userId,
        packageName: normalizedPackage,
      )) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The repository returned an invalid blocked record.',
        );
      }

      // Verify that the newly created record is actually blocked.
      if (record.isAllowed ||
          record.isRevoked ||
          record.canLaunch ||
          record.canOpenContent ||
          record.canUseSupportedActions ||
          record.canReadNotifications ||
          record.hasEnabledCapabilities) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'A newly discovered app must start with all access disabled.',
        );
      }

      return AppAccessServiceResult.success(
        record,
        message: 'App registered with blocked access.',
      );
    } catch (error) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.error,
        'Unable to register the application.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Approve app access
  // ---------------------------------------------------------------------------

  /// Approves an app for the specified local user.
  ///
  /// All capabilities are disabled by default.
  /// The caller must explicitly select which app-level permissions
  /// should be granted.
  Future<AppAccessServiceResult<AppAccessModel>> approveApp({
    required int userId,
    required String packageName,
    bool allowLaunch = false,
    bool allowOpenContent = false,
    bool allowSupportedActions = false,
    bool allowNotificationReading = false,
  }) async {
    final validation = _validateIdentity(
      userId: userId,
      packageName: packageName,
    );

    if (validation != null) {
      return AppAccessServiceResult.failure(
        validation.status,
        validation.message!,
      );
    }

    final normalizedPackage = packageName.trim();

    try {
      final current = await _repository.getAccessForPackage(
        userId: userId,
        packageName: normalizedPackage,
      );

      if (current == null) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.notFound,
          'Register this app before approving access.',
        );
      }

      if (!_matchesIdentity(
        current,
        userId: userId,
        packageName: normalizedPackage,
      )) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The existing app access record is invalid.',
        );
      }

      if (!current.canEnableAccess) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.unavailable,
          'This application is not installed or enabled.',
        );
      }

      if (allowLaunch && !current.isLaunchable) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.unavailable,
          'This application cannot be launched by Kutty.',
        );
      }

      final updated = await _repository.approveApp(
        userId: userId,
        packageName: normalizedPackage,
        allowLaunch: allowLaunch,
        allowOpenContent: allowOpenContent,
        allowSupportedActions: allowSupportedActions,
        allowNotificationReading: allowNotificationReading,
      );

      if (!_matchesIdentity(
        updated,
        userId: userId,
        packageName: normalizedPackage,
      )) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The repository returned an invalid approval record.',
        );
      }

      if (!updated.isAllowed || updated.isRevoked) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The app approval could not be confirmed.',
        );
      }

      if (updated.canLaunch != allowLaunch ||
          updated.canOpenContent != allowOpenContent ||
          updated.canUseSupportedActions != allowSupportedActions ||
          updated.canReadNotifications != allowNotificationReading) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The saved app permissions do not match the requested settings.',
        );
      }

      return AppAccessServiceResult.success(
        updated,
        message: 'App access approved.',
      );
    } catch (error) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.error,
        'Unable to approve app access.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Revoke app access
  // ---------------------------------------------------------------------------

  /// Revokes every Kutty-level capability for an app.
  ///
  /// This does not revoke Android runtime permissions or special access.
  Future<AppAccessServiceResult<AppAccessModel>> revokeApp({
    required int userId,
    required String packageName,
  }) async {
    final validation = _validateIdentity(
      userId: userId,
      packageName: packageName,
    );

    if (validation != null) {
      return AppAccessServiceResult.failure(
        validation.status,
        validation.message!,
      );
    }

    final normalizedPackage = packageName.trim();

    try {
      final current = await _repository.getAccessForPackage(
        userId: userId,
        packageName: normalizedPackage,
      );

      if (current == null) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.notFound,
          'App access record was not found.',
        );
      }

      if (!_matchesIdentity(
        current,
        userId: userId,
        packageName: normalizedPackage,
      )) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The existing app access record is invalid.',
        );
      }

      final revoked = await _repository.revokeApp(
        userId: userId,
        packageName: normalizedPackage,
      );

      if (!_matchesIdentity(
        revoked,
        userId: userId,
        packageName: normalizedPackage,
      )) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The repository returned an invalid revocation record.',
        );
      }

      if (revoked.isAllowed ||
          !revoked.isRevoked ||
          revoked.canLaunch ||
          revoked.canOpenContent ||
          revoked.canUseSupportedActions ||
          revoked.canReadNotifications ||
          revoked.hasEnabledCapabilities) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'App access revocation could not be confirmed.',
        );
      }

      return AppAccessServiceResult.success(
        revoked,
        message: 'All Kutty access to this app has been revoked.',
      );
    } catch (error) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.error,
        'Unable to revoke app access.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Update individual capability
  // ---------------------------------------------------------------------------

  /// Enables or disables one registered capability for a user.
  ///
  /// This updates the per-user capability state only.
  /// It does not modify the global capability registry or Android permissions.
  Future<AppAccessServiceResult<AppAccessModel>> updateCapability({
    required int userId,
    required String packageName,
    required String capabilityId,
    required bool enabled,
  }) async {
    final validation = _validateIdentity(
      userId: userId,
      packageName: packageName,
    );

    if (validation != null) {
      return AppAccessServiceResult.failure(
        validation.status,
        validation.message!,
      );
    }

    final normalizedPackage = packageName.trim();
    final normalizedCapability = capabilityId.trim();

    if (normalizedCapability.isEmpty) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.invalidInput,
        'Capability ID is required.',
      );
    }

    try {
      final current = await _repository.getAccessForPackage(
        userId: userId,
        packageName: normalizedPackage,
      );

      if (current == null) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.notFound,
          'App access record was not found.',
        );
      }

      if (!_matchesIdentity(
        current,
        userId: userId,
        packageName: normalizedPackage,
      )) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The existing app access record is invalid.',
        );
      }

      if (!current.isAllowed || current.isRevoked) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.permissionDenied,
          'Approve the app before changing its capabilities.',
        );
      }

      if (!current.isAvailable) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.unavailable,
          'This application is currently unavailable.',
        );
      }

      final capability = current.getCapability(
        normalizedCapability,
      );

      if (capability == null) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.notFound,
          'The requested capability is not registered for this app.',
        );
      }

      if (capability.packageName != normalizedPackage) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The capability belongs to a different application.',
        );
      }

      if (enabled &&
          (!capability.isSupported || !capability.isAvailable)) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.unavailable,
          'This capability is not supported or available on this device.',
        );
      }

      final updated = await _repository.updateCapability(
        userId: userId,
        packageName: normalizedPackage,
        capabilityId: normalizedCapability,
        enabled: enabled,
      );

      if (!_matchesIdentity(
        updated,
        userId: userId,
        packageName: normalizedPackage,
      )) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The repository returned an invalid capability record.',
        );
      }

      if (!updated.isAllowed || updated.isRevoked) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.permissionDenied,
          'App access changed while the capability was being updated.',
        );
      }

      final updatedCapability = updated.getCapability(
        normalizedCapability,
      );

      if (updatedCapability == null ||
          updatedCapability.isEnabled != enabled) {
        return AppAccessServiceResult.failure(
          AppAccessServiceStatus.error,
          'The capability update could not be confirmed.',
        );
      }

      return AppAccessServiceResult.success(
        updated,
        message: enabled
            ? 'Capability enabled.'
            : 'Capability disabled.',
      );
    } catch (error) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.error,
        'Unable to update the app capability.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // App access status helpers
  // ---------------------------------------------------------------------------

  /// Returns whether the app is approved for the current user.
  ///
  /// This is a status helper, not a command authorization check.
  /// Use AppAccessPolicyService immediately before execution.
  Future<AppAccessServiceResult<bool>> isAppApproved({
    required int userId,
    required String packageName,
  }) async {
    final result = await getAccessForPackage(
      userId: userId,
      packageName: packageName,
    );

    if (!result.isSuccess) {
      return AppAccessServiceResult.failure(
        result.status,
        result.message ?? 'Unable to check app approval.',
        error: result.error,
      );
    }

    final app = result.data;

    return AppAccessServiceResult.success(
      app != null &&
          app.isAllowed &&
          !app.isRevoked &&
          app.isAvailable,
    );
  }

  /// Returns whether a specific capability is enabled and usable
  /// at the app-access layer.
  ///
  /// This does not check Android permissions or device state.
  Future<AppAccessServiceResult<bool>> isCapabilityEnabled({
    required int userId,
    required String packageName,
    required String capabilityId,
  }) async {
    final normalizedCapability = capabilityId.trim();

    if (normalizedCapability.isEmpty) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.invalidInput,
        'Capability ID is required.',
      );
    }

    final result = await getAccessForPackage(
      userId: userId,
      packageName: packageName,
    );

    if (!result.isSuccess) {
      return AppAccessServiceResult.failure(
        result.status,
        result.message ?? 'Unable to check capability.',
        error: result.error,
      );
    }

    final app = result.data;

    if (app == null) {
      return AppAccessServiceResult.success(false);
    }

    return AppAccessServiceResult.success(
      app.hasCapability(normalizedCapability),
    );
  }

  // ---------------------------------------------------------------------------
  // Internal validation
  // ---------------------------------------------------------------------------

  AppAccessServiceResult<void>? _validateIdentity({
    required int userId,
    required String packageName,
  }) {
    if (userId <= 0) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.invalidInput,
        'A valid user ID is required.',
      );
    }

    if (packageName.trim().isEmpty) {
      return AppAccessServiceResult.failure(
        AppAccessServiceStatus.invalidInput,
        'Application package name is required.',
      );
    }

    return null;
  }

  bool _matchesIdentity(
      AppAccessModel record, {
        required int userId,
        required String packageName,
      }) {
    return record.userId == userId &&
        record.packageName.trim() == packageName;
  }
}
