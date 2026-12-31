import '../models/app_access_model.dart';
import '../providers/app_access_provider.dart';

/// Actions that Kutty may request against an installed application.
///
/// These IDs correspond to the capability IDs documented in
/// AppAccessCapabilityModel.
enum AppAccessAction {
  launchApp,
  openSupportedContent,
  useSupportedActions,
  readNotifications,
}

/// Why a policy decision was allowed or denied.
enum AppAccessPolicyReason {
  allowed,
  invalidUser,
  invalidPackage,
  appRecordNotFound,
  userMismatch,
  appNotApproved,
  accessRevoked,
  appUnavailable,
  appDisabled,
  appNotLaunchable,
  appCapabilityDisabled,
  capabilityNotRegistered,
  capabilityUnsupported,
  capabilityUnavailable,
  confirmationRequired,
  deviceMustBeUnlocked,
  repositoryError,
}

/// Result of checking whether Kutty may perform an action.
///
/// This is an app-level policy decision only. It does not prove that
/// Android runtime permissions or special access have been granted.
class AppAccessPolicyDecision {
  const AppAccessPolicyDecision({
    required this.isAllowed,
    required this.reason,
    required this.message,
    this.userId,
    this.packageName,
    this.action,
    this.capabilityId,
    this.requiresConfirmation = false,
    this.requiresUnlockedDevice = false,
    this.requiredRuntimePermission,
    this.requiredSpecialAccess,
    this.riskLevel = AppAccessRiskLevel.low,
  });

  final bool isAllowed;
  final AppAccessPolicyReason reason;
  final String message;

  final int? userId;
  final String? packageName;
  final AppAccessAction? action;
  final String? capabilityId;

  /// The caller must obtain confirmation before execution if true.
  final bool requiresConfirmation;

  /// The caller must ensure the device is unlocked if true.
  final bool requiresUnlockedDevice;

  /// Android permission requirement to be checked by Permission Centre.
  final String? requiredRuntimePermission;

  /// Android special access requirement to be checked separately.
  final String? requiredSpecialAccess;

  final AppAccessRiskLevel riskLevel;

  bool get isDenied => !isAllowed;

  factory AppAccessPolicyDecision.allow({
    required int userId,
    required String packageName,
    required AppAccessAction action,
    required String capabilityId,
    required AppAccessCapabilityModel capability,
  }) {
    return AppAccessPolicyDecision(
      isAllowed: true,
      reason: AppAccessPolicyReason.allowed,
      message: 'App access is permitted.',
      userId: userId,
      packageName: packageName,
      action: action,
      capabilityId: capabilityId,
      requiresConfirmation: false,
      requiresUnlockedDevice: capability.requiresUnlockedDevice,
      requiredRuntimePermission:
      capability.requiredRuntimePermission,
      requiredSpecialAccess: capability.requiredSpecialAccess,
      riskLevel: capability.riskLevel,
    );
  }

  factory AppAccessPolicyDecision.deny({
    required AppAccessPolicyReason reason,
    required String message,
    int? userId,
    String? packageName,
    AppAccessAction? action,
    String? capabilityId,
    bool requiresConfirmation = false,
    bool requiresUnlockedDevice = false,
    String? requiredRuntimePermission,
    String? requiredSpecialAccess,
    AppAccessRiskLevel riskLevel = AppAccessRiskLevel.low,
  }) {
    return AppAccessPolicyDecision(
      isAllowed: false,
      reason: reason,
      message: message,
      userId: userId,
      packageName: packageName,
      action: action,
      capabilityId: capabilityId,
      requiresConfirmation: requiresConfirmation,
      requiresUnlockedDevice: requiresUnlockedDevice,
      requiredRuntimePermission: requiredRuntimePermission,
      requiredSpecialAccess: requiredSpecialAccess,
      riskLevel: riskLevel,
    );
  }
}

/// Request supplied by the command execution layer.
class AppAccessPolicyRequest {
  const AppAccessPolicyRequest({
    required this.userId,
    required this.packageName,
    required this.action,
    this.confirmationGranted = false,
    this.deviceUnlocked = false,
  });

  final int userId;
  final String packageName;
  final AppAccessAction action;

  /// Set true only after the user has explicitly confirmed the action.
  final bool confirmationGranted;

  /// Supply the actual device lock state from the native device service.
  final bool deviceUnlocked;
}

/// Central authorization service for Kutty's Approved Apps flow.
///
/// Responsibilities:
/// - Read the latest per-user app access record.
/// - Reject missing or mismatched user records.
/// - Reject blocked or revoked apps.
/// - Check app-level approval flags.
/// - Check the registered capability and its enabled state.
/// - Enforce confirmation and unlocked-device requirements.
///
/// Not responsible for:
/// - Requesting Android permissions.
/// - Checking Notification Listener access.
/// - Checking exact alarm or other special access.
/// - Launching applications or executing commands.
/// - Bypassing Android security restrictions.
///
/// Always call this service immediately before executing an app action.
class AppAccessPolicyService {
  AppAccessPolicyService({
    required AppAccessDataSource repository,
  }) : _repository = repository;

  final AppAccessDataSource _repository;

  /// Canonical capability IDs.
  ///
  /// Keep these IDs consistent with the capability registry and database.
  static const String launchCapabilityId = 'launch_app';
  static const String openContentCapabilityId =
      'open_supported_content';
  static const String supportedActionsCapabilityId =
      'use_supported_actions';
  static const String notificationCapabilityId =
      'read_notifications';

  /// Checks whether the current user is allowed to perform an action.
  ///
  /// The record is loaded from the repository for every authorization
  /// request. This avoids relying only on potentially stale screen state.
  Future<AppAccessPolicyDecision> authorize(
      AppAccessPolicyRequest request,
      ) async {
    final userId = request.userId;
    final packageName = request.packageName.trim();

    if (userId <= 0) {
      return AppAccessPolicyDecision.deny(
        reason: AppAccessPolicyReason.invalidUser,
        message: 'A valid local user session is required.',
        userId: userId,
        packageName: packageName,
        action: request.action,
      );
    }

    if (packageName.isEmpty) {
      return AppAccessPolicyDecision.deny(
        reason: AppAccessPolicyReason.invalidPackage,
        message: 'Application package name is required.',
        userId: userId,
        action: request.action,
      );
    }

    try {
      final app = await _repository.getAccessForPackage(
        userId: userId,
        packageName: packageName,
      );

      if (app == null) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.appRecordNotFound,
          'This app has no access record. It is blocked by default.',
        );
      }

      // Never trust a record returned for another user or package.
      if (app.userId != userId ||
          app.packageName != packageName) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.userMismatch,
          'The app access record does not belong to this user or app.',
        );
      }

      if (app.isRevoked) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.accessRevoked,
          'Access to this app has been revoked.',
        );
      }

      if (!app.isAllowed) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.appNotApproved,
          'You have not approved Kutty to access this app.',
        );
      }

      if (!app.isInstalled ||
          app.unavailableReason ==
              AppAccessUnavailableReason.notInstalled) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.appUnavailable,
          'This application is not installed on the device.',
        );
      }

      if (!app.isAppEnabled ||
          app.unavailableReason ==
              AppAccessUnavailableReason.disabledOnDevice) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.appDisabled,
          'This application is disabled on the device.',
        );
      }

      if (app.unavailableReason != null ||
          !app.isAvailable) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.appUnavailable,
          'This application is currently unavailable.',
        );
      }

      final capabilityId = _capabilityIdFor(request.action);

      // Check the app-level approval flag first.
      final appLevelAllowed = _isAppLevelActionAllowed(
        app,
        request.action,
      );

      if (!appLevelAllowed) {
        final reason = request.action == AppAccessAction.launchApp &&
            !app.isLaunchable
            ? AppAccessPolicyReason.appNotLaunchable
            : AppAccessPolicyReason.appCapabilityDisabled;

        return _denyRequest(
          request,
          packageName,
          reason,
          _appLevelDeniedMessage(request.action),
          capabilityId: capabilityId,
        );
      }

      // The capability must be explicitly registered.
      final capability = app.getCapability(capabilityId);

      if (capability == null) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.capabilityNotRegistered,
          'The requested capability is not registered for this app.',
          capabilityId: capabilityId,
        );
      }

      if (capability.packageName != packageName ||
          capability.capabilityId != capabilityId) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.capabilityNotRegistered,
          'The registered capability does not match this app.',
          capabilityId: capabilityId,
        );
      }

      if (!capability.isSupported) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.capabilityUnsupported,
          'Kutty does not support this action for this app.',
          capabilityId: capabilityId,
          riskLevel: capability.riskLevel,
        );
      }

      if (!capability.isAvailable) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.capabilityUnavailable,
          'This capability is currently unavailable on the device.',
          capabilityId: capabilityId,
          riskLevel: capability.riskLevel,
        );
      }

      if (!capability.isEnabled) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.appCapabilityDisabled,
          'This capability has not been enabled in App Access Manager.',
          capabilityId: capabilityId,
          riskLevel: capability.riskLevel,
        );
      }

      // Confirmation is required when explicitly configured or when
      // the capability is marked high/critical risk.
      final confirmationRequired =
          capability.requiresConfirmation ||
              capability.riskLevel == AppAccessRiskLevel.high ||
              capability.riskLevel == AppAccessRiskLevel.critical;

      if (confirmationRequired && !request.confirmationGranted) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.confirmationRequired,
          'Please confirm this action before Kutty continues.',
          capabilityId: capabilityId,
          requiresConfirmation: true,
          requiresUnlockedDevice:
          capability.requiresUnlockedDevice,
          requiredRuntimePermission:
          capability.requiredRuntimePermission,
          requiredSpecialAccess:
          capability.requiredSpecialAccess,
          riskLevel: capability.riskLevel,
        );
      }

      if (capability.requiresUnlockedDevice &&
          !request.deviceUnlocked) {
        return _denyRequest(
          request,
          packageName,
          AppAccessPolicyReason.deviceMustBeUnlocked,
          'Unlock your device before performing this action.',
          capabilityId: capabilityId,
          requiresUnlockedDevice: true,
          requiredRuntimePermission:
          capability.requiredRuntimePermission,
          requiredSpecialAccess:
          capability.requiredSpecialAccess,
          riskLevel: capability.riskLevel,
        );
      }

      return AppAccessPolicyDecision.allow(
        userId: userId,
        packageName: packageName,
        action: request.action,
        capabilityId: capabilityId,
        capability: capability,
      );
    } catch (error) {
      // Fail closed. Repository/database errors must never grant access.
      return AppAccessPolicyDecision.deny(
        reason: AppAccessPolicyReason.repositoryError,
        message: 'Unable to verify app access. The action was blocked.',
        userId: userId,
        packageName: packageName,
        action: request.action,
      );
    }
  }

  /// Convenience method for checking whether Kutty can launch an app.
  Future<AppAccessPolicyDecision> canLaunchApp({
    required int userId,
    required String packageName,
    bool deviceUnlocked = true,
  }) {
    return authorize(
      AppAccessPolicyRequest(
        userId: userId,
        packageName: packageName,
        action: AppAccessAction.launchApp,
        deviceUnlocked: deviceUnlocked,
      ),
    );
  }

  /// Convenience method for opening supported content.
  Future<AppAccessPolicyDecision> canOpenSupportedContent({
    required int userId,
    required String packageName,
    bool confirmationGranted = false,
    bool deviceUnlocked = true,
  }) {
    return authorize(
      AppAccessPolicyRequest(
        userId: userId,
        packageName: packageName,
        action: AppAccessAction.openSupportedContent,
        confirmationGranted: confirmationGranted,
        deviceUnlocked: deviceUnlocked,
      ),
    );
  }

  /// Convenience method for supported app actions.
  Future<AppAccessPolicyDecision> canUseSupportedActions({
    required int userId,
    required String packageName,
    bool confirmationGranted = false,
    bool deviceUnlocked = true,
  }) {
    return authorize(
      AppAccessPolicyRequest(
        userId: userId,
        packageName: packageName,
        action: AppAccessAction.useSupportedActions,
        confirmationGranted: confirmationGranted,
        deviceUnlocked: deviceUnlocked,
      ),
    );
  }

  /// Checks Kutty's approval to read an app's notifications.
  ///
  /// Android Notification Listener access must still be checked
  /// separately by the Permission Centre.
  Future<AppAccessPolicyDecision> canReadNotifications({
    required int userId,
    required String packageName,
    bool deviceUnlocked = true,
  }) {
    return authorize(
      AppAccessPolicyRequest(
        userId: userId,
        packageName: packageName,
        action: AppAccessAction.readNotifications,
        deviceUnlocked: deviceUnlocked,
      ),
    );
  }

  String _capabilityIdFor(AppAccessAction action) {
    switch (action) {
      case AppAccessAction.launchApp:
        return launchCapabilityId;

      case AppAccessAction.openSupportedContent:
        return openContentCapabilityId;

      case AppAccessAction.useSupportedActions:
        return supportedActionsCapabilityId;

      case AppAccessAction.readNotifications:
        return notificationCapabilityId;
    }
  }

  bool _isAppLevelActionAllowed(
      AppAccessModel app,
      AppAccessAction action,
      ) {
    switch (action) {
      case AppAccessAction.launchApp:
        return app.canLaunch && app.isLaunchable;

      case AppAccessAction.openSupportedContent:
        return app.canOpenContent;

      case AppAccessAction.useSupportedActions:
        return app.canUseSupportedActions;

      case AppAccessAction.readNotifications:
        return app.canReadNotifications;
    }
  }

  String _appLevelDeniedMessage(AppAccessAction action) {
    switch (action) {
      case AppAccessAction.launchApp:
        return 'Kutty is not allowed to launch this app.';

      case AppAccessAction.openSupportedContent:
        return 'Kutty is not allowed to open content in this app.';

      case AppAccessAction.useSupportedActions:
        return 'Kutty is not allowed to perform supported actions in this app.';

      case AppAccessAction.readNotifications:
        return 'Kutty is not allowed to read notifications from this app.';
    }
  }

  AppAccessPolicyDecision _denyRequest(
      AppAccessPolicyRequest request,
      String packageName,
      AppAccessPolicyReason reason,
      String message, {
        String? capabilityId,
        bool requiresConfirmation = false,
        bool requiresUnlockedDevice = false,
        String? requiredRuntimePermission,
        String? requiredSpecialAccess,
        AppAccessRiskLevel riskLevel = AppAccessRiskLevel.low,
      }) {
    return AppAccessPolicyDecision.deny(
      reason: reason,
      message: message,
      userId: request.userId,
      packageName: packageName,
      action: request.action,
      capabilityId: capabilityId,
      requiresConfirmation: requiresConfirmation,
      requiresUnlockedDevice: requiresUnlockedDevice,
      requiredRuntimePermission: requiredRuntimePermission,
      requiredSpecialAccess: requiredSpecialAccess,
      riskLevel: riskLevel,
    );
  }
}
