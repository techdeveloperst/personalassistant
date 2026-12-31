
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Access state displayed by the app access card.
enum AppAccessCardStatus {
  allowed,
  blocked,
  partiallyAllowed,
}

/// Individual capabilities that can be enabled for an application.
enum AppAccessCapability {
  launch,
  openContent,
  supportedActions,
  readNotifications,
}

/// Describes one capability of an installed application.
@immutable
class AppAccessCapabilityInfo {
  const AppAccessCapabilityInfo({
    required this.capability,
    required this.title,
    required this.description,
    required this.isSupported,
    required this.isAvailable,
    required this.isEnabled,
    this.requiresRuntimePermission = false,
    this.requiresSpecialAccess = false,
    this.requiresConfirmation = false,
    this.unavailableMessage,
  });

  final AppAccessCapability capability;

  final String title;

  final String description;

  /// Whether the application supports this capability.
  ///
  /// This information comes from the global app capability registry.
  final bool isSupported;

  /// Whether the capability is currently available on this device.
  ///
  /// This may depend on Android version, installed app version,
  /// device hardware or OS support.
  final bool isAvailable;

  /// Whether the current local user has enabled this capability.
  final bool isEnabled;

  final bool requiresRuntimePermission;

  final bool requiresSpecialAccess;

  final bool requiresConfirmation;

  final String? unavailableMessage;

  bool get canBeEnabled =>
      isSupported && isAvailable;

  AppAccessCapabilityInfo copyWith({
    bool? isSupported,
    bool? isAvailable,
    bool? isEnabled,
    bool? requiresRuntimePermission,
    bool? requiresSpecialAccess,
    bool? requiresConfirmation,
    String? unavailableMessage,
  }) {
    return AppAccessCapabilityInfo(
      capability: capability,
      title: title,
      description: description,
      isSupported: isSupported ?? this.isSupported,
      isAvailable: isAvailable ?? this.isAvailable,
      isEnabled: isEnabled ?? this.isEnabled,
      requiresRuntimePermission:
      requiresRuntimePermission ?? this.requiresRuntimePermission,
      requiresSpecialAccess:
      requiresSpecialAccess ?? this.requiresSpecialAccess,
      requiresConfirmation:
      requiresConfirmation ?? this.requiresConfirmation,
      unavailableMessage:
      unavailableMessage ?? this.unavailableMessage,
    );
  }
}

/// Reusable card for displaying one installed application's
/// access and capability configuration.
///
/// This widget only displays and collects user choices.
/// The parent screen/repository must persist changes in
/// AppAccessTable and enforce them in the command execution service.
///
/// Newly discovered applications must be initialized with
/// isAllowed = false and all capabilities disabled.
class AppAccessCard extends StatelessWidget {
  const AppAccessCard({
    super.key,
    required this.appName,
    required this.packageName,
    required this.isAllowed,
    required this.capabilities,
    required this.onAccessChanged,
    required this.onCapabilityChanged,
    this.appIcon,
    this.isSystemApp = false,
    this.isInstalled = true,
    this.isEnabled = true,
    this.isExpanded = false,
    this.onExpansionChanged,
    this.onManageTap,
    this.onAppTap,
    this.isUpdating = false,
    this.showPackageName = false,
    this.showCapabilityCount = true,
    this.showSystemAppLabel = true,
    this.showExpansion = true,
    this.compact = false,
  });

  /// Display name of the installed application.
  final String appName;

  /// Android package name.
  final String packageName;

  /// Whether the current local user has approved this application.
  final bool isAllowed;

  /// Capabilities discovered for this application.
  final List<AppAccessCapabilityInfo> capabilities;

  /// Called when the user changes application-level access.
  ///
  /// The parent should persist this in AppAccessTable.
  final ValueChanged<bool> onAccessChanged;

  /// Called when the user enables or disables an individual capability.
  ///
  /// The parent should validate support, availability and OS access,
  /// then persist the capability permission in AppAccessTable.
  final void Function(
      AppAccessCapability capability,
      bool enabled,
      ) onCapabilityChanged;

  /// Optional application icon.
  ///
  /// Supply an Image widget, such as an image decoded from the
  /// Android icon cache. Do not pass an untrusted network image.
  final Widget? appIcon;

  final bool isSystemApp;

  /// Whether Android currently reports this application as installed.
  final bool isInstalled;

  /// Whether the installed application is enabled on Android.
  final bool isEnabled;

  /// Initial expansion state.
  final bool isExpanded;

  /// Expansion callback.
  final ValueChanged<bool>? onExpansionChanged;

  /// Optional manage/details action.
  final VoidCallback? onManageTap;

  /// Optional app-card tap.
  final VoidCallback? onAppTap;

  /// Whether a save/update operation is in progress.
  final bool isUpdating;

  final bool showPackageName;

  final bool showCapabilityCount;

  final bool showSystemAppLabel;

  final bool showExpansion;

  final bool compact;

  bool get _hasEnabledCapabilities =>
      capabilities.any((item) => item.isEnabled);

  int get _enabledCapabilityCount =>
      capabilities.where((item) => item.isEnabled).length;

  int get _availableCapabilityCount =>
      capabilities.where((item) => item.canBeEnabled).length;

  AppAccessCardStatus get _accessStatus {
    if (!isAllowed) {
      return AppAccessCardStatus.blocked;
    }

    if (_enabledCapabilityCount == 0) {
      return AppAccessCardStatus.allowed;
    }

    if (_enabledCapabilityCount < _availableCapabilityCount) {
      return AppAccessCardStatus.partiallyAllowed;
    }

    return AppAccessCardStatus.allowed;
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = isAllowed
        ? AppColors.primary.withValues(alpha: 0.22)
        : AppColors.border;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: EdgeInsets.only(
        bottom: compact ? 10 : 14,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: borderColor,
          width: isAllowed ? 1.2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildAppHeader(context),

          if (showExpansion)
            _buildExpansionSection(context),
        ],
      ),
    );
  }

  Widget _buildAppHeader(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: Row(
        children: [
          _buildAppIcon(),

          const SizedBox(width: 12),

          Expanded(
            child: InkWell(
              onTap: onAppTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          appName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.titleMedium.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),

                        if (showSystemAppLabel && isSystemApp)
                          _buildSmallLabel(
                            'System',
                            AppColors.primary,
                          ),
                      ],
                    ),

                    if (showPackageName) ...[
                      const SizedBox(height: 3),
                      Text(
                        packageName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],

                    const SizedBox(height: 7),

                    Wrap(
                      spacing: 7,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildStatusLabel(),

                        if (showCapabilityCount)
                          _buildCapabilityCountLabel(),

                        if (!isInstalled)
                          _buildSmallLabel(
                            'Not installed',
                            AppColors.error,
                          ),

                        if (isInstalled && !isEnabled)
                          _buildSmallLabel(
                            'Disabled on device',
                            AppColors.warning,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          _buildAccessSwitch(context),
        ],
      ),
    );
  }

  Widget _buildAppIcon() {
    return Container(
      width: compact ? 46 : 54,
      height: compact ? 46 : 54,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: AppColors.primaryLight.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: appIcon ??
            Icon(
              Icons.android_rounded,
              size: 30,
              color: AppColors.primary,
            ),
      ),
    );
  }

  Widget _buildAccessSwitch(BuildContext context) {
    final canChange = !isUpdating &&
        isInstalled &&
        isEnabled;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isUpdating)
          const SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: SizedBox(
                width: 19,
                height: 19,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                ),
              ),
            ),
          )
        else
          Switch.adaptive(
            value: isAllowed,
            onChanged: canChange ? onAccessChanged : null,
            activeThumbColor: AppColors.primary,
            activeTrackColor:
            AppColors.primary.withValues(alpha: 0.25),
          ),

        Text(
          isAllowed ? 'Allowed' : 'Blocked',
          style: AppTextStyles.labelSmall.copyWith(
            color: isAllowed
                ? AppColors.primary
                : AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildExpansionSection(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        dividerColor: Colors.transparent,
        splashColor: AppColors.primary.withValues(alpha: 0.04),
        highlightColor: Colors.transparent,
      ),
      child: ExpansionTile(
        key: PageStorageKey<String>(
          'app-access-$packageName',
        ),
        initiallyExpanded: isExpanded,
        onExpansionChanged: onExpansionChanged,
        tilePadding: const EdgeInsets.symmetric(
          horizontal: 16,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(
          16,
          0,
          16,
          14,
        ),
        leading: Icon(
          Icons.tune_rounded,
          size: 19,
          color: AppColors.primary,
        ),
        title: Text(
          'Access permissions',
          style: AppTextStyles.labelLarge.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          isAllowed
              ? 'Manage what Kutty can do'
              : 'App access is blocked',
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        children: [
          if (!isAllowed)
            _buildBlockedInformation()
          else if (!isInstalled || !isEnabled)
            _buildUnavailableInformation()
          else if (capabilities.isEmpty)
              _buildEmptyCapabilities()
            else
              _buildCapabilitiesList(),

          if (onManageTap != null) ...[
            const SizedBox(height: 12),
            _buildManageButton(),
          ],
        ],
      ),
    );
  }

  Widget _buildCapabilitiesList() {
    return Column(
      children: capabilities.map((capability) {
        return _buildCapabilityTile(capability);
      }).toList(),
    );
  }

  Widget _buildCapabilityTile(
      AppAccessCapabilityInfo capability,
      ) {
    final available = capability.canBeEnabled &&
        isAllowed &&
        isInstalled &&
        isEnabled;

    final switchEnabled = available && !isUpdating;

    final statusMessage = _getCapabilityStatusMessage(
      capability,
    );

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: AppColors.border.withValues(alpha: 0.75),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primaryLight.withValues(
                alpha: 0.5,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _getCapabilityIcon(capability.capability),
              size: 18,
              color: capability.isSupported
                  ? AppColors.primary
                  : AppColors.textSecondary,
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  capability.title,
                  style: AppTextStyles.labelLarge.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  capability.description,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),

                if (statusMessage != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    statusMessage,
                    style: AppTextStyles.labelSmall.copyWith(
                      color: capability.isSupported
                          ? AppColors.warning
                          : AppColors.textSecondary,
                    ),
                  ),
                ],

                if (capability.requiresConfirmation) ...[
                  const SizedBox(height: 5),
                  _buildRequirementLabel(
                    'Confirmation required',
                    Icons.verified_user_outlined,
                  ),
                ],

                if (capability.requiresRuntimePermission) ...[
                  const SizedBox(height: 5),
                  _buildRequirementLabel(
                    'Android permission required',
                    Icons.security_rounded,
                  ),
                ],

                if (capability.requiresSpecialAccess) ...[
                  const SizedBox(height: 5),
                  _buildRequirementLabel(
                    'Special access required',
                    Icons.settings_outlined,
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(width: 6),

          Switch.adaptive(
            value: capability.isEnabled,
            onChanged: switchEnabled
                ? (value) {
              onCapabilityChanged(
                capability.capability,
                value,
              );
            }
                : null,
            activeThumbColor: AppColors.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildBlockedInformation() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.error.withValues(alpha: 0.15),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 19,
            color: AppColors.error,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'Kutty cannot access this application. '
                  'Allow access above to configure individual capabilities.',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnavailableInformation() {
    return _buildInformationBox(
      icon: Icons.info_outline_rounded,
      message: !isInstalled
          ? 'This application is no longer installed. '
          'Its access cannot be used.'
          : 'This application is disabled on the device.',
      color: AppColors.warning,
    );
  }

  Widget _buildEmptyCapabilities() {
    return _buildInformationBox(
      icon: Icons.info_outline_rounded,
      message: 'No supported capabilities have been registered '
          'for this application yet.',
      color: AppColors.textSecondary,
    );
  }

  Widget _buildInformationBox({
    required IconData icon,
    required String message,
    required Color color,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 19,
            color: color,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManageButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: isUpdating ? null : onManageTap,
        icon: const Icon(
          Icons.settings_outlined,
          size: 17,
        ),
        label: const Text('Manage app access'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.35),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(
            vertical: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildStatusLabel() {
    final Color color;
    final String label;
    final IconData icon;

    switch (_accessStatus) {
      case AppAccessCardStatus.allowed:
        color = AppColors.success;
        label = 'Access allowed';
        icon = Icons.check_circle_outline_rounded;

      case AppAccessCardStatus.blocked:
        color = AppColors.error;
        label = 'Access blocked';
        icon = Icons.block_rounded;

      case AppAccessCardStatus.partiallyAllowed:
        color = AppColors.warning;
        label = 'Partial access';
        icon = Icons.tune_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTextStyles.labelSmall.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilityCountLabel() {
    return _buildSmallLabel(
      '$_enabledCapabilityCount/${capabilities.length} features',
      AppColors.textSecondary,
    );
  }

  Widget _buildSmallLabel(
      String label,
      Color color,
      ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 7,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: AppTextStyles.labelSmall.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildRequirementLabel(
      String label,
      IconData icon,
      ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 12,
          color: AppColors.warning,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: AppTextStyles.labelSmall.copyWith(
              color: AppColors.warning,
            ),
          ),
        ),
      ],
    );
  }

  String? _getCapabilityStatusMessage(
      AppAccessCapabilityInfo capability,
      ) {
    if (!capability.isSupported) {
      return capability.unavailableMessage ??
          'This capability is not supported by the app.';
    }

    if (!capability.isAvailable) {
      return capability.unavailableMessage ??
          'This capability is not currently available on this device.';
    }

    return null;
  }

  IconData _getCapabilityIcon(
      AppAccessCapability capability,
      ) {
    switch (capability) {
      case AppAccessCapability.launch:
        return Icons.open_in_new_rounded;

      case AppAccessCapability.openContent:
        return Icons.folder_open_rounded;

      case AppAccessCapability.supportedActions:
        return Icons.bolt_rounded;

      case AppAccessCapability.readNotifications:
        return Icons.notifications_active_outlined;
    }
  }
}
