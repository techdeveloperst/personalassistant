import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../app_access/models/app_access_model.dart';
import '../../app_access/providers/app_access_provider.dart';

class AppAccessDetailsScreen extends StatefulWidget {
  const AppAccessDetailsScreen({
    super.key,
    required this.provider,
    required this.packageName,
  });

  /// Shared AppAccessProvider instance.
  ///
  /// Pass the same provider instance used by the Installed Apps
  /// and Approved Apps screens.
  final AppAccessProvider provider;

  /// Android package name of the selected application.
  final String packageName;

  @override
  State<AppAccessDetailsScreen> createState() =>
      _AppAccessDetailsScreenState();
}

class _AppAccessDetailsScreenState
    extends State<AppAccessDetailsScreen> {
  bool _isPerformingAction = false;
  String? _localMessage;

  AppAccessModel? get _app =>
      widget.provider.getByPackage(widget.packageName);

  @override
  void initState() {
    super.initState();

    // The provider is shared with the rest of the app.
    // This screen does not create another provider or database.
  }

  Future<void> _refresh() async {
    final result = await widget.provider.refresh();

    if (!mounted) return;

    if (!result.isSuccess) {
      setState(() {
        _localMessage = result.message ??
            'Unable to refresh app access information.';
      });
    } else {
      setState(() {
        _localMessage = null;
      });
    }
  }

  Future<void> _approveApp(AppAccessModel app) async {
    if (_isPerformingAction) return;

    setState(() {
      _isPerformingAction = true;
      _localMessage = null;
    });

    try {
      final result = await widget.provider.approveApp(
        packageName: app.packageName,

        // App-level approval is separate from every capability.
        // The user must explicitly enable launch/content/actions/
        // notification capabilities below, one at a time.
        allowLaunch: false,
        allowOpenContent: false,
        allowSupportedActions: false,
        allowNotificationReading: false,
      );

      if (!mounted) return;

      setState(() {
        _localMessage = result.message ??
            (result.isSuccess
                ? 'App access approved.'
                : 'Unable to approve app access.');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isPerformingAction = false;
        });
      }
    }
  }

  Future<void> _revokeApp(AppAccessModel app) async {
    if (_isPerformingAction) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Revoke app access?'),
          content: Text(
            'Kutty will no longer be allowed to use '
                '${app.appName} through its app-access features. '
                'Your Android permissions will not be changed.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .error,
              ),
              child: const Text('Revoke access'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isPerformingAction = true;
      _localMessage = null;
    });

    try {
      final result = await widget.provider.revokeApp(
        packageName: app.packageName,
      );

      if (!mounted) return;

      setState(() {
        _localMessage = result.message ??
            (result.isSuccess
                ? 'App access revoked.'
                : 'Unable to revoke app access.');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isPerformingAction = false;
        });
      }
    }
  }

  Future<void> _updateCapability({
    required AppAccessModel app,
    required AppAccessCapabilityModel capability,
    required bool enabled,
  }) async {
    if (_isPerformingAction ||
        widget.provider.isAppUpdating(app.packageName)) {
      return;
    }

    if (!app.isAllowed || app.isRevoked || !app.isAvailable) {
      setState(() {
        _localMessage =
        'Approve the app and make sure it is available before '
            'changing its capabilities.';
      });
      return;
    }

    if (enabled &&
        (!capability.isSupported || !capability.isAvailable)) {
      setState(() {
        _localMessage =
        'This capability is not currently supported and available.';
      });
      return;
    }

    setState(() {
      _localMessage = null;
    });

    final result = await widget.provider.updateCapability(
      packageName: app.packageName,
      capabilityId: capability.capabilityId,
      enabled: enabled,
    );

    if (!mounted) return;

    setState(() {
      _localMessage = result.message ??
          (result.isSuccess
              ? 'Capability updated.'
              : 'Unable to update capability.');
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.provider,
      builder: (context, _) {
        final app = _app;

        return Scaffold(
          backgroundColor:
          Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            title: const Text('App Access Details'),
            centerTitle: false,
            actions: [
              IconButton(
                tooltip: 'Refresh',
                onPressed: widget.provider.isBusy
                    ? null
                    : _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: _buildBody(app),
        );
      },
    );
  }

  Widget _buildBody(AppAccessModel? app) {
    if (widget.provider.isLoading && app == null) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (app == null) {
      return _buildUnavailableRecord();
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _buildAppHeader(app),
          const SizedBox(height: 20),
          _buildStatusCard(app),
          if (_localMessage != null) ...[
            const SizedBox(height: 12),
            _buildMessage(_localMessage!),
          ],
          if (widget.provider.errorMessage != null) ...[
            const SizedBox(height: 12),
            _buildMessage(
              widget.provider.errorMessage!,
              isError: true,
            ),
          ],
          const SizedBox(height: 20),
          _buildAccessOverview(app),
          const SizedBox(height: 20),
          _buildCapabilitiesSection(app),
          const SizedBox(height: 20),
          _buildAccessActions(app),
          const SizedBox(height: 20),
          _buildAndroidPermissionNotice(),
          const SizedBox(height: 20),
          _buildAppInformation(app),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // App header
  // -------------------------------------------------------------------------

  Widget _buildAppHeader(AppAccessModel app) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          _buildAppIcon(app),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  app.appName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  app.packageName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                if (app.isSystemApp) ...[
                  const SizedBox(height: 8),
                  _buildSmallLabel(
                    'System app',
                    colorScheme.secondaryContainer,
                    colorScheme.onSecondaryContainer,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppIcon(AppAccessModel app) {
    final colorScheme = Theme.of(context).colorScheme;

    // appIconReference is a local reference only.
    // This screen does not assume it is a valid network URL.
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Icon(
        Icons.apps_rounded,
        size: 34,
        color: colorScheme.onPrimaryContainer,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Status
  // -------------------------------------------------------------------------

  Widget _buildStatusCard(AppAccessModel app) {
    final colorScheme = Theme.of(context).colorScheme;

    final status = app.status;
    final Color statusColor;
    final IconData statusIcon;
    final String statusTitle;
    final String statusDescription;

    switch (status) {
      case AppAccessModelStatus.allowed:
        statusColor = AppColors.success;
        statusIcon = Icons.check_circle_rounded;
        statusTitle = 'Access allowed';
        statusDescription =
        'Kutty has been approved to use the selected '
            'app-level capabilities.';
        break;

      case AppAccessModelStatus.blocked:
        statusColor = colorScheme.error;
        statusIcon = Icons.block_rounded;
        statusTitle = 'Access blocked';
        statusDescription =
        'Kutty cannot use this app until you approve access.';
        break;

      case AppAccessModelStatus.partiallyAllowed:
        statusColor = AppColors.warning;
        statusIcon = Icons.tune_rounded;
        statusTitle = 'Partially allowed';
        statusDescription =
        'Only some available capabilities have been enabled.';
        break;

      case AppAccessModelStatus.unavailable:
        statusColor = colorScheme.onSurfaceVariant;
        statusIcon = Icons.info_outline_rounded;
        statusTitle = 'App unavailable';
        statusDescription = _unavailableDescription(app);
        break;

      default:
        statusColor = colorScheme.onSurfaceVariant;
        statusIcon = Icons.info_outline_rounded;
        statusTitle = 'Status unavailable';
        statusDescription =
        'The current app-access status could not be determined.';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            statusIcon,
            color: statusColor,
            size: 26,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statusTitle,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  statusDescription,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(
                    color: colorScheme.onSurface,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _unavailableDescription(AppAccessModel app) {
    if (!app.isInstalled) {
      return 'This application is not installed on the device.';
    }

    if (!app.isAppEnabled) {
      return 'This application is disabled on the device.';
    }

    switch (app.unavailableReason) {
      case AppAccessUnavailableReason.notInstalled:
        return 'This application is not installed.';

      case AppAccessUnavailableReason.disabledOnDevice:
        return 'This application is disabled on the device.';

      case AppAccessUnavailableReason.unsupported:
        return 'Kutty does not currently support this application.';

      case null:
        return 'This application is currently unavailable.';
      default:
        return 'This application is currently unavailable.';
    }
  }

  // -------------------------------------------------------------------------
  // Access overview
  // -------------------------------------------------------------------------

  Widget _buildAccessOverview(AppAccessModel app) {
    return _buildSection(
      title: 'Access Overview',
      subtitle: 'Current app-level access for this user.',
      child: Column(
        children: [
          _buildOverviewRow(
            icon: Icons.apps_rounded,
            title: 'Application installed',
            value: app.isInstalled ? 'Yes' : 'No',
            isPositive: app.isInstalled,
          ),
          _buildOverviewRow(
            icon: Icons.toggle_on_rounded,
            title: 'Application enabled',
            value: app.isAppEnabled ? 'Yes' : 'No',
            isPositive: app.isAppEnabled,
          ),
          _buildOverviewRow(
            icon: Icons.verified_user_outlined,
            title: 'Kutty access',
            value: app.isAllowed && !app.isRevoked
                ? 'Approved'
                : 'Blocked',
            isPositive: app.isAllowed && !app.isRevoked,
          ),
          _buildOverviewRow(
            icon: Icons.play_arrow_rounded,
            title: 'Launch application',
            value: app.canBeLaunched ? 'Enabled' : 'Disabled',
            isPositive: app.canBeLaunched,
          ),
          _buildOverviewRow(
            icon: Icons.open_in_new_rounded,
            title: 'Open supported content',
            value: app.canOpenSupportedContent
                ? 'Enabled'
                : 'Disabled',
            isPositive: app.canOpenSupportedContent,
          ),
          _buildOverviewRow(
            icon: Icons.notifications_active_outlined,
            title: 'Read notifications',
            value: app.canReadSupportedNotifications
                ? 'Enabled'
                : 'Disabled',
            isPositive: app.canReadSupportedNotifications,
            showDivider: false,
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewRow({
    required IconData icon,
    required String title,
    required String value,
    required bool isPositive,
    bool showDivider = true,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              Text(
                value,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(
                  color: isPositive
                      ? AppColors.success
                      : colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            color: colorScheme.outlineVariant,
          ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Capabilities
  // -------------------------------------------------------------------------

  Widget _buildCapabilitiesSection(AppAccessModel app) {
    final capabilities = app.capabilities;

    return _buildSection(
      title: 'App Capabilities',
      subtitle:
      'Choose which supported features Kutty can use.',
      trailing: Text(
        '${app.enabledCapabilityCount}/${app.availableCapabilityCount}',
        style: Theme.of(context).textTheme.labelLarge,
      ),
      child: capabilities.isEmpty
          ? _buildEmptyCapabilities()
          : Column(
        children: [
          for (int index = 0;
          index < capabilities.length;
          index++) ...[
            _buildCapabilityTile(
              app: app,
              capability: capabilities[index],
            ),
            if (index != capabilities.length - 1)
              Divider(
                height: 1,
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCapabilityTile({
    required AppAccessModel app,
    required AppAccessCapabilityModel capability,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    final canChange = app.isAllowed &&
        !app.isRevoked &&
        app.isAvailable &&
        capability.isSupported &&
        capability.isAvailable &&
        !_isPerformingAction &&
        !widget.provider.isAppUpdating(app.packageName);

    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      value: capability.isEnabled,
      onChanged: canChange
          ? (enabled) {
        _updateCapability(
          app: app,
          capability: capability,
          enabled: enabled,
        );
      }
          : null,
      title: Text(
        capability.capabilityName,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (capability.description != null &&
              capability.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              capability.description!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildSmallLabel(
                capability.isSupported
                    ? 'Supported'
                    : 'Not implemented',
                capability.isSupported
                    ? colorScheme.secondaryContainer
                    : colorScheme.surfaceContainerHighest,
                capability.isSupported
                    ? colorScheme.onSecondaryContainer
                    : colorScheme.onSurfaceVariant,
              ),
              _buildSmallLabel(
                capability.isAvailable
                    ? 'Available'
                    : 'Unavailable',
                capability.isAvailable
                    ? colorScheme.secondaryContainer
                    : colorScheme.surfaceContainerHighest,
                capability.isAvailable
                    ? colorScheme.onSecondaryContainer
                    : colorScheme.onSurfaceVariant,
              ),
              if (capability.requiresConfirmation)
                _buildSmallLabel(
                  'Confirmation required',
                  colorScheme.tertiaryContainer,
                  colorScheme.onTertiaryContainer,
                ),
              if (capability.requiresUnlockedDevice)
                _buildSmallLabel(
                  'Unlock required',
                  colorScheme.surfaceContainerHighest,
                  colorScheme.onSurfaceVariant,
                ),
            ],
          ),
          if (!app.isAllowed || app.isRevoked) ...[
            const SizedBox(height: 6),
            Text(
              'Approve this app before enabling capabilities.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                color: colorScheme.error,
              ),
            ),
          ] else if (capability.requiresRuntimePermission ||
              capability.requiresSpecialAccess) ...[
            const SizedBox(height: 6),
            Text(
              _androidRequirementDescription(capability),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ] else if (!capability.isSupported) ...[
            const SizedBox(height: 6),
            Text(
              'This capability has no active Kutty implementation.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ] else if (!capability.isAvailable) ...[
            const SizedBox(height: 6),
            Text(
              'This capability is not available on this device.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _androidRequirementDescription(
      AppAccessCapabilityModel capability,
      ) {
    final requirements = <String>[];

    if (capability.requiresRuntimePermission) {
      final permission = capability.requiredRuntimePermission;
      requirements.add(
        permission == null || permission.trim().isEmpty
            ? 'an Android runtime permission'
            : 'Android permission: $permission',
      );
    }

    if (capability.requiresSpecialAccess) {
      final specialAccess = capability.requiredSpecialAccess;
      requirements.add(
        specialAccess == null || specialAccess.trim().isEmpty
            ? 'Android special access'
            : 'Android special access: $specialAccess',
      );
    }

    return 'Kutty approval is separate. You must also grant '
        '${requirements.join(' and ')} in Android settings/permission centre.';
  }

  Widget _buildEmptyCapabilities() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(
            Icons.extension_off_outlined,
            size: 36,
            color: Theme.of(context)
                .colorScheme
                .onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            'No capabilities registered',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 5),
          Text(
            'Supported actions for this app will appear here '
                'when they are registered.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  Widget _buildAccessActions(AppAccessModel app) {
    final isApproved = app.isAllowed && !app.isRevoked;

    return _buildSection(
      title: 'Manage Access',
      subtitle: 'Control what Kutty can do with this application.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isApproved) ...[
            FilledButton.icon(
              onPressed: _isPerformingAction ||
                  !app.canEnableAccess
                  ? null
                  : () => _approveApp(app),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Approve app access'),
            ),
            const SizedBox(height: 10),
            Text(
              'Newly discovered applications remain blocked until you '
                  'approve them. Approval alone does not enable launching, '
                  'content access, supported actions or notification reading.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ] else ...[
            OutlinedButton.icon(
              onPressed: _isPerformingAction
                  ? null
                  : () => _revokeApp(app),
              icon: const Icon(Icons.block_rounded),
              label: const Text('Revoke app access'),
              style: OutlinedButton.styleFrom(
                foregroundColor:
                Theme.of(context).colorScheme.error,
                side: BorderSide(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Revoking access disables Kutty-level access to '
                  'this app. Android permissions remain unchanged.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (_isPerformingAction ||
              widget.provider.isAppUpdating(app.packageName)) ...[
            const SizedBox(height: 14),
            const LinearProgressIndicator(),
          ],
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Android permission notice
  // -------------------------------------------------------------------------

  Widget _buildAndroidPermissionNotice() {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.security_outlined,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Android permissions are separate',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall,
                ),
                const SizedBox(height: 5),
                Text(
                  'Approving an app and enabling a capability here do not '
                      'grant Android permissions. Runtime permissions and '
                      'special access are managed separately in Kutty Permission '
                      'Centre or Android settings. Reading notifications also '
                      'requires the Android Notification Listener access to be '
                      'enabled separately.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // App information
  // -------------------------------------------------------------------------

  Widget _buildAppInformation(AppAccessModel app) {
    return _buildSection(
      title: 'Application Information',
      child: Column(
        children: [
          _buildInformationRow(
            'Package name',
            app.packageName,
          ),
          _buildInformationRow(
            'Application type',
            app.isSystemApp
                ? 'System application'
                : 'User application',
          ),
          _buildInformationRow(
            'Launchable',
            app.isLaunchable ? 'Yes' : 'No',
          ),
          _buildInformationRow(
            'Created',
            _formatDateTime(app.createdAt),
          ),
          _buildInformationRow(
            'Last updated',
            _formatDateTime(app.updatedAt),
          ),
          if (app.revokedAt != null)
            _buildInformationRow(
              'Access revoked',
              _formatDateTime(app.revokedAt!),
            ),
        ],
      ),
    );
  }

  Widget _buildInformationRow(
      String title,
      String value,
      ) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Shared layout helpers
  // -------------------------------------------------------------------------

  Widget _buildSection({
    required String title,
    String? subtitle,
    required Widget child,
    Widget? trailing,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 5),
            Text(
              subtitle,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildSmallLabel(
      String label,
      Color background,
      Color foreground,
      ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildMessage(
      String message, {
        bool isError = false,
      }) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = isError
        ? colorScheme.error
        : colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isError
                ? Icons.error_outline
                : Icons.info_outline,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnavailableRecord() {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.apps_outlined,
              size: 56,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'App access record not found',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              widget.provider.errorMessage ??
                  'This app may not have been discovered yet, '
                      'or its access record has not been loaded.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: widget.provider.isBusy
                  ? null
                  : _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();

    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();

    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');

    return '$day/$month/$year, $hour:$minute';
  }
}
