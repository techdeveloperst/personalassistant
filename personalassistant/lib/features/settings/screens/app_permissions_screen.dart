import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../permissions/models/permission_model.dart';
import '../../permissions/providers/permissions_provider.dart';

class AppPermissionsScreen extends StatefulWidget {
  const AppPermissionsScreen({super.key});

  @override
  State<AppPermissionsScreen> createState() =>
      _AppPermissionsScreenState();
}

class _AppPermissionsScreenState
    extends State<AppPermissionsScreen>
    with WidgetsBindingObserver {
  final TextEditingController _searchController =
  TextEditingController();

  bool _hasReturnedFromSettings = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      context.read<PermissionsProvider>().initialize();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _hasReturnedFromSettings = true;
    }

    if (state == AppLifecycleState.resumed &&
        _hasReturnedFromSettings) {
      _hasReturnedFromSettings = false;

      if (mounted) {
        context.read<PermissionsProvider>().refreshPermissions();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Consumer<PermissionsProvider>(
          builder: (context, provider, child) {
            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: provider.refreshPermissions,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: _buildHeader(context),
                  ),
                  SliverToBoxAdapter(
                    child: _buildOverview(provider),
                  ),
                  SliverToBoxAdapter(
                    child: _buildSearch(provider),
                  ),
                  SliverToBoxAdapter(
                    child: _buildGroupFilters(provider),
                  ),
                  SliverToBoxAdapter(
                    child: _buildMessages(provider),
                  ),
                  SliverToBoxAdapter(
                    child: _buildPermissionHeading(provider),
                  ),
                  _buildPermissionList(provider),
                  const SliverToBoxAdapter(
                    child: SizedBox(height: 32),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Header
  // ---------------------------------------------------------------------------

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Row(
        children: [
          _roundIconButton(
            icon: Icons.arrow_back_rounded,
            onTap: () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'App Permissions',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Manage Android permissions used by Kutty',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Consumer<PermissionsProvider>(
            builder: (context, provider, child) {
              return _roundIconButton(
                icon: Icons.refresh_rounded,
                isLoading: provider.isRefreshing,
                onTap: provider.isRefreshing
                    ? null
                    : () => provider.refreshPermissions(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _roundIconButton({
    required IconData icon,
    required VoidCallback? onTap,
    bool isLoading = false,
  }) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Center(
            child: isLoading
                ? const SizedBox(
              width: 19,
              height: 19,
              child: CircularProgressIndicator(
                strokeWidth: 2,
              ),
            )
                : Icon(
              icon,
              color: AppColors.textPrimary,
              size: 21,
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Permission overview
  // ---------------------------------------------------------------------------

  Widget _buildOverview(PermissionsProvider provider) {
    final percentage = provider.completionPercentage;

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: Colors.white,
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Android permissions',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Your device, your control.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${(percentage * 100).round()}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: percentage.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${provider.completedCount} of ${provider.totalCount} permissions granted or not required',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'These are Android device permissions. App-by-app approval is managed separately in Approved Apps.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _overviewItem(
                  icon: Icons.check_circle_outline,
                  value: provider.grantedCount.toString(),
                  label: 'Granted',
                ),
              ),
              Expanded(
                child: _overviewItem(
                  icon: Icons.error_outline,
                  value: provider.attentionRequiredCount.toString(),
                  label: 'Attention',
                ),
              ),
              Expanded(
                child: _overviewItem(
                  icon: Icons.lock_outline,
                  value: provider.requiredCount.toString(),
                  label: 'Required',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _overviewItem({
    required IconData icon,
    required String value,
    required String label,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          color: Colors.white.withValues(alpha: 0.9),
          size: 19,
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------------

  Widget _buildSearch(PermissionsProvider provider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: TextField(
        controller: _searchController,
        onChanged: provider.searchPermissions,
        decoration: InputDecoration(
          hintText: 'Search permissions...',
          hintStyle: const TextStyle(
            color: AppColors.textTertiary,
            fontSize: 13,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppColors.textSecondary,
          ),
          suffixIcon: provider.hasSearchQuery
              ? IconButton(
            onPressed: () {
              _searchController.clear();
              provider.clearSearch();
            },
            icon: const Icon(Icons.close_rounded),
          )
              : null,
          filled: true,
          fillColor: AppColors.surface,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(
              color: AppColors.primary,
              width: 1.4,
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Group filters
  // ---------------------------------------------------------------------------

  Widget _buildGroupFilters(PermissionsProvider provider) {
    final groups = provider.availableGroups;

    if (groups.isEmpty) {
      return const SizedBox(height: 12);
    }

    return SizedBox(
      height: 54,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
        scrollDirection: Axis.horizontal,
        children: [
          _filterChip(
            label: 'All',
            selected: provider.selectedGroup == null,
            onTap: () => provider.clearGroupFilter(),
          ),
          const SizedBox(width: 8),
          ...groups.map(
                (group) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _filterChip(
                label: _groupLabel(group),
                selected: provider.selectedGroup == group,
                onTap: () => provider.setGroupFilter(group),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(30),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 9,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Messages
  // ---------------------------------------------------------------------------

  Widget _buildMessages(PermissionsProvider provider) {
    if (!provider.hasError && provider.successMessage == null) {
      return const SizedBox.shrink();
    }

    final isError = provider.hasError;
    final message = isError
        ? (provider.errorMessage ?? 'Something went wrong. Please try again.')
        : (provider.successMessage ?? 'Permissions updated.');

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: isError
            ? const Color(0xFFFFEEEE)
            : const Color(0xFFEAF8F1),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isError
              ? const Color(0xFFF5C8C8)
              : const Color(0xFFC5EAD8),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            color: isError
                ? AppColors.error
                : AppColors.success,
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isError
                    ? AppColors.error
                    : AppColors.success,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          InkWell(
            onTap: provider.clearMessages,
            child: Icon(
              Icons.close_rounded,
              size: 18,
              color: isError
                  ? AppColors.error
                  : AppColors.success,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Permission list heading
  // ---------------------------------------------------------------------------

  Widget _buildPermissionHeading(PermissionsProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Android permissions',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            '${provider.filteredCount} items',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Permission list
  // ---------------------------------------------------------------------------

  Widget _buildPermissionList(PermissionsProvider provider) {
    if (provider.isLoading && !provider.hasPermissions) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: CircularProgressIndicator(
            color: AppColors.primary,
          ),
        ),
      );
    }

    if (provider.hasError && !provider.hasPermissions) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _emptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Unable to load permissions',
          description: provider.errorMessage ??
              'Please try again.',
          buttonText: 'Retry',
          onPressed: provider.loadPermissions,
        ),
      );
    }

    if (!provider.hasFilteredPermissions) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _emptyState(
          icon: Icons.search_off_rounded,
          title: 'No permissions found',
          description: provider.hasSearchQuery
              ? 'Try another search term.'
              : 'There are no permissions in this category.',
          buttonText: 'Clear filters',
          onPressed: () {
            _searchController.clear();
            provider.clearFilters();
          },
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
              (context, index) {
            final permission = provider.filteredPermissions[index];

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _PermissionCard(
                permission: permission,
                isBusy: provider.isPermissionBusy(permission.id),
                onAction: () => _handlePermissionAction(
                  provider,
                  permission,
                ),
                onRetry: () => provider.checkPermission(permission.id),
              ),
            );
          },
          childCount: provider.filteredPermissions.length,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Permission actions
  // ---------------------------------------------------------------------------

  Future<void> _handlePermissionAction(
      PermissionsProvider provider,
      AppPermissionModel permission,
      ) async {
    final action = permission.recommendedAction;

    if (action == AppPermissionAction.none) return;

    if (action == AppPermissionAction.request) {
      await provider.requestPermission(permission.id);
      return;
    }

    if (action == AppPermissionAction.openSettings) {
      await provider.openPermissionSettings(permission.id);
    }
  }

  // ---------------------------------------------------------------------------
  // Empty state
  // ---------------------------------------------------------------------------

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String description,
    required String buttonText,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: const BoxDecoration(
              color: AppColors.lavenderBackground,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: AppColors.primary,
              size: 30,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(buttonText),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Formatting
  // ---------------------------------------------------------------------------

  String _groupLabel(String group) {
    switch (group) {
      case AppPermissionGroup.assistant:
        return 'Assistant';
      case AppPermissionGroup.voice:
        return 'Voice';
      case AppPermissionGroup.communication:
        return 'Communication';
      case AppPermissionGroup.notifications:
        return 'Notifications';
      case AppPermissionGroup.scheduling:
        return 'Scheduling';
      case AppPermissionGroup.deviceControl:
        return 'Device control';
      case AppPermissionGroup.background:
        return 'Background';
      case AppPermissionGroup.privacy:
        return 'Privacy';
      case AppPermissionGroup.system:
        return 'System';
      default:
        return group
            .replaceAll('_', ' ')
            .split(' ')
            .map(
              (word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
            .join(' ');
    }
  }
}

// =============================================================================
// PERMISSION CARD
// =============================================================================

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.permission,
    required this.isBusy,
    required this.onAction,
    required this.onRetry,
  });

  final AppPermissionModel permission;
  final bool isBusy;
  final VoidCallback onAction;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(permission.status);
    final action = permission.recommendedAction;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.lavenderBackground,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  _permissionIcon(permission),
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      permission.title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      permission.description,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              _statusBadge(
                label: _statusLabel(permission.status),
                color: color,
              ),
            ],
          ),
          if (permission.reason != null &&
              permission.reason!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.inputBackground,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                permission.reason!,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10,
                  height: 1.4,
                ),
              ),
            ),
          ],
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: Text(
                  _importanceLabel(permission.importance),
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (isBusy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                )
              else if (action != AppPermissionAction.none)
                _actionButton(
                  action: action,
                  onPressed: onAction,
                )
              else if (permission.status ==
                    AppPermissionStatus.checking)
                  _actionButton(
                    action: AppPermissionAction.retry,
                    onPressed: onRetry,
                  )
                else
                  TextButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      size: 15,
                    ),
                    label: const Text('Check status'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      textStyle: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusBadge({
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _actionButton({
    required AppPermissionAction action,
    required VoidCallback onPressed,
  }) {
    final isSettings = action == AppPermissionAction.openSettings;

    final label = switch (action) {
      AppPermissionAction.request => 'Allow',
      AppPermissionAction.openSettings => 'Open settings',
      AppPermissionAction.retry => 'Retry',
      AppPermissionAction.none => '',
    };

    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 8,
        ),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isSettings) ...[
            const Icon(Icons.settings_outlined, size: 13),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(AppPermissionStatus status) {
    switch (status) {
      case AppPermissionStatus.granted:
        return AppColors.success;
      case AppPermissionStatus.denied:
        return const Color(0xFFE5A13B);
      case AppPermissionStatus.permanentlyDenied:
        return AppColors.error;
      case AppPermissionStatus.restricted:
        return const Color(0xFF9B6BC5);
      case AppPermissionStatus.notApplicable:
        return AppColors.secondary;
      case AppPermissionStatus.unavailable:
        return AppColors.textTertiary;
      case AppPermissionStatus.checking:
        return AppColors.primary;
    }
  }

  String _statusLabel(AppPermissionStatus status) {
    switch (status) {
      case AppPermissionStatus.granted:
        return 'Granted';
      case AppPermissionStatus.denied:
        return 'Not allowed';
      case AppPermissionStatus.permanentlyDenied:
        return 'Blocked';
      case AppPermissionStatus.restricted:
        return 'Restricted';
      case AppPermissionStatus.notApplicable:
        return 'Not needed';
      case AppPermissionStatus.unavailable:
        return 'Unavailable';
      case AppPermissionStatus.checking:
        return 'Checking';
    }
  }

  String _importanceLabel(AppPermissionImportance importance) {
    switch (importance) {
      case AppPermissionImportance.required:
        return 'REQUIRED FOR KUTTY';
      case AppPermissionImportance.recommended:
        return 'RECOMMENDED';
      case AppPermissionImportance.optional:
        return 'OPTIONAL';
    }
  }

  IconData _permissionIcon(AppPermissionModel permission) {
    switch (permission.id) {
      case AppPermissionIds.microphone:
      case AppPermissionIds.foregroundServiceMicrophone:
        return Icons.mic_none_rounded;

      case AppPermissionIds.contacts:
        return Icons.contacts_outlined;

      case AppPermissionIds.phone:
      case AppPermissionIds.callPhone:
        return Icons.call_outlined;

      case AppPermissionIds.sendSms:
        return Icons.sms_outlined;

      case AppPermissionIds.notificationListener:
      case AppPermissionIds.postNotifications:
        return Icons.notifications_none_rounded;

      case AppPermissionIds.exactAlarm:
        return Icons.alarm_outlined;

      case AppPermissionIds.batteryOptimization:
        return Icons.battery_saver_outlined;

      case AppPermissionIds.bluetoothConnect:
      case AppPermissionIds.bluetoothScan:
        return Icons.bluetooth_rounded;

      case AppPermissionIds.camera:
        return Icons.camera_alt_outlined;

      case AppPermissionIds.readCalendar:
      case AppPermissionIds.writeCalendar:
        return Icons.calendar_month_outlined;

      case AppPermissionIds.doNotDisturbAccess:
        return Icons.do_not_disturb_on_outlined;

      default:
        switch (permission.type) {
          case AppPermissionType.runtime:
            return Icons.security_outlined;
          case AppPermissionType.specialAccess:
            return Icons.settings_outlined;
          case AppPermissionType.notificationListener:
            return Icons.notifications_outlined;
          case AppPermissionType.exactAlarm:
            return Icons.alarm_outlined;
          case AppPermissionType.backgroundAccess:
            return Icons.settings_backup_restore_outlined;
          case AppPermissionType.systemSetting:
            return Icons.tune_rounded;
        }
    }
  }
}
