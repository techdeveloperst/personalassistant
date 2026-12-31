
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Access states for an installed application.
///
/// These states describe the current user's access configuration.
/// They do not represent Android runtime or special permission grants.
enum AppAccessStatus {
  allowed,
  blocked,
  partiallyAllowed,
  unavailable,
  pending,
}

/// Additional information about why an app is unavailable.
enum AppAccessUnavailableReason {
  notInstalled,
  disabledOnDevice,
  unsupported,
}

/// Presentation information for an app access status.
@immutable
class AppAccessStatusInfo {
  const AppAccessStatusInfo({
    required this.status,
    required this.label,
    required this.description,
    required this.icon,
    required this.color,
    required this.backgroundColor,
  });

  final AppAccessStatus status;
  final String label;
  final String description;
  final IconData icon;
  final Color color;
  final Color backgroundColor;

  /// Creates the standard presentation for an access status.
  factory AppAccessStatusInfo.fromStatus(
      AppAccessStatus status,
      ) {
    switch (status) {
      case AppAccessStatus.allowed:
        return AppAccessStatusInfo(
          status: status,
          label: 'Allowed',
          description: 'Kutty can use the enabled capabilities.',
          icon: Icons.check_circle_outline_rounded,
          color: AppColors.success,
          backgroundColor:
          AppColors.success.withValues(alpha: 0.09),
        );

      case AppAccessStatus.blocked:
        return AppAccessStatusInfo(
          status: status,
          label: 'Blocked',
          description: 'Kutty cannot access this application.',
          icon: Icons.block_rounded,
          color: AppColors.error,
          backgroundColor:
          AppColors.error.withValues(alpha: 0.08),
        );

      case AppAccessStatus.partiallyAllowed:
        return AppAccessStatusInfo(
          status: status,
          label: 'Partial access',
          description: 'Only selected capabilities are enabled.',
          icon: Icons.tune_rounded,
          color: AppColors.warning,
          backgroundColor:
          AppColors.warning.withValues(alpha: 0.09),
        );

      case AppAccessStatus.unavailable:
        return AppAccessStatusInfo(
          status: status,
          label: 'Unavailable',
          description: 'This application cannot currently be accessed.',
          icon: Icons.info_outline_rounded,
          color: AppColors.textSecondary,
          backgroundColor:
          AppColors.border.withValues(alpha: 0.35),
        );

      case AppAccessStatus.pending:
        return AppAccessStatusInfo(
          status: status,
          label: 'Updating',
          description: 'Saving access settings...',
          icon: Icons.sync_rounded,
          color: AppColors.primary,
          backgroundColor:
          AppColors.primary.withValues(alpha: 0.08),
        );
    }
  }
}

/// Calculates the effective app access status.
///
/// Use this class when displaying the status of an application
/// using its current user's access record and installed-app state.
///
/// IMPORTANT:
/// - A newly discovered app without an access record is blocked.
/// - An app with isAllowed=false is blocked, even if capability flags
///   were previously enabled.
/// - Capability availability is determined separately from user consent.
/// - An app that is not installed or is disabled is unavailable.
/// - Pending takes precedence while a save operation is running.
abstract final class AppAccessStatusResolver {
  /// Resolves the effective status of an application.
  ///
  /// [isAllowed] is the current user's app-level approval.
  ///
  /// [enabledCapabilities] is the number of enabled capabilities
  /// belonging to this user.
  ///
  /// [supportedCapabilities] is the number of capabilities that are
  /// supported and available for this app on this device.
  static AppAccessStatus resolve({
    required bool isAllowed,
    required int enabledCapabilities,
    required int supportedCapabilities,
    bool isInstalled = true,
    bool isEnabledOnDevice = true,
    bool isPending = false,
  }) {
    if (isPending) {
      return AppAccessStatus.pending;
    }

    if (!isInstalled || !isEnabledOnDevice) {
      return AppAccessStatus.unavailable;
    }

    if (!isAllowed) {
      return AppAccessStatus.blocked;
    }

    final enabled = enabledCapabilities < 0
        ? 0
        : enabledCapabilities;

    final supported = supportedCapabilities < 0
        ? 0
        : supportedCapabilities;

    if (enabled == 0 || supported == 0) {
      return AppAccessStatus.allowed;
    }

    if (enabled < supported) {
      return AppAccessStatus.partiallyAllowed;
    }

    return AppAccessStatus.allowed;
  }

  /// Resolves status directly from capability information.
  ///
  /// This avoids counting unsupported capabilities as disabled
  /// user permissions.
  static AppAccessStatus resolveFromCapabilities({
    required bool isAllowed,
    required List<AppAccessCapabilityStatus> capabilities,
    bool isInstalled = true,
    bool isEnabledOnDevice = true,
    bool isPending = false,
  }) {
    if (isPending) {
      return AppAccessStatus.pending;
    }

    if (!isInstalled || !isEnabledOnDevice) {
      return AppAccessStatus.unavailable;
    }

    if (!isAllowed) {
      return AppAccessStatus.blocked;
    }

    final availableCapabilities = capabilities.where(
          (item) => item.isSupported && item.isAvailable,
    );

    final enabledCount = availableCapabilities
        .where((item) => item.isEnabled)
        .length;

    final totalAvailableCount = availableCapabilities.length;

    if (enabledCount == 0 || totalAvailableCount == 0) {
      return AppAccessStatus.allowed;
    }

    if (enabledCount < totalAvailableCount) {
      return AppAccessStatus.partiallyAllowed;
    }

    return AppAccessStatus.allowed;
  }

  /// Returns the status presentation information.
  static AppAccessStatusInfo getInfo(
      AppAccessStatus status,
      ) {
    return AppAccessStatusInfo.fromStatus(status);
  }
}

/// Capability information used by the status resolver.
///
/// This is a lightweight UI model. It is not a database table.
@immutable
class AppAccessCapabilityStatus {
  const AppAccessCapabilityStatus({
    required this.capabilityId,
    required this.isSupported,
    required this.isAvailable,
    required this.isEnabled,
  });

  final String capabilityId;
  final bool isSupported;
  final bool isAvailable;
  final bool isEnabled;
}

/// Compact status badge for application cards and lists.
class AppAccessStatusBadge extends StatelessWidget {
  const AppAccessStatusBadge({
    super.key,
    required this.status,
    this.compact = false,
    this.showIcon = true,
    this.showLabel = true,
    this.customLabel,
  });

  final AppAccessStatus status;
  final bool compact;
  final bool showIcon;
  final bool showLabel;
  final String? customLabel;

  @override
  Widget build(BuildContext context) {
    final info = AppAccessStatusInfo.fromStatus(status);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: info.backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: info.color.withValues(alpha: 0.16),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == AppAccessStatus.pending)
            SizedBox(
              width: compact ? 12 : 14,
              height: compact ? 12 : 14,
              child: CircularProgressIndicator(
                strokeWidth: 1.7,
                valueColor: AlwaysStoppedAnimation<Color>(
                  info.color,
                ),
              ),
            )
          else if (showIcon)
            Icon(
              info.icon,
              size: compact ? 13 : 15,
              color: info.color,
            ),

          if (showIcon || status == AppAccessStatus.pending)
            if (showLabel) const SizedBox(width: 5),

          if (showLabel)
            Text(
              customLabel ?? info.label,
              style: (compact
                  ? AppTextStyles.labelSmall
                  : AppTextStyles.labelMedium)
                  .copyWith(
                color: info.color,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

/// Detailed status information panel.
///
/// Useful on the individual application access details screen.
class AppAccessStatusPanel extends StatelessWidget {
  const AppAccessStatusPanel({
    super.key,
    required this.status,
    this.unavailableReason,
    this.showDescription = true,
    this.padding,
  });

  final AppAccessStatus status;

  final AppAccessUnavailableReason? unavailableReason;

  final bool showDescription;

  final EdgeInsetsGeometry? padding;

  String _getDescription(AppAccessStatusInfo info) {
    if (status == AppAccessStatus.unavailable) {
      switch (unavailableReason) {
        case AppAccessUnavailableReason.notInstalled:
          return 'This application is no longer installed. '
              'Its saved access configuration cannot currently be used.';

        case AppAccessUnavailableReason.disabledOnDevice:
          return 'This application is disabled in Android settings. '
              'Enable it on your device before using it with Kutty.';

        case AppAccessUnavailableReason.unsupported:
          return 'This application or its required functionality '
              'is not supported on this device.';

        case null:
          return info.description;
      }
    }

    return info.description;
  }

  @override
  Widget build(BuildContext context) {
    final info = AppAccessStatusInfo.fromStatus(status);

    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: info.backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: info.color.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (status == AppAccessStatus.pending)
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(
                  info.color,
                ),
              ),
            )
          else
            Icon(
              info.icon,
              color: info.color,
              size: 21,
            ),

          const SizedBox(width: 11),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.label,
                  style: AppTextStyles.titleSmall.copyWith(
                    color: info.color,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                if (showDescription) ...[
                  const SizedBox(height: 4),
                  Text(
                    _getDescription(info),
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
