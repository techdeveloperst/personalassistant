import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../models/installed_app_model.dart';
import '../providers/installed_apps_provider.dart';
import '../widgets/installed_app_card.dart';

/// Approved Apps / App Access Manager.
///
/// The screen only manages app-level approval. It does not grant Android
/// runtime permissions or approve individual capabilities such as notification
/// reading. Those permissions are handled by their dedicated flows.
class InstalledAppsScreen extends StatefulWidget {
  const InstalledAppsScreen({super.key});

  @override
  State<InstalledAppsScreen> createState() => _InstalledAppsScreenState();
}

class _InstalledAppsScreenState extends State<InstalledAppsScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<InstalledAppsProvider>();
      if (provider.loadStatus == InstalledAppsLoadStatus.initial) {
        provider.initialize();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<InstalledAppsProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            titleSpacing: 20,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Approved Apps',
                  style: AppTextStyles.titleLarge.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Choose which apps Kutty can use',
                  style: AppTextStyles.bodySmall,
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh installed apps',
                onPressed: provider.isLoading || provider.isRefreshing
                    ? null
                    : provider.refreshInstalledApps,
                icon: provider.isRefreshing
                    ? const SizedBox(
                  width: 19,
                  height: 19,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : const Icon(Icons.refresh_rounded),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: provider.refreshInstalledApps,
                    color: AppColors.primary,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                          sliver: SliverToBoxAdapter(
                            child: _buildSecurityNotice(),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                          sliver: SliverToBoxAdapter(
                            child: _buildSummary(provider),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          sliver: SliverToBoxAdapter(
                            child: _buildSearch(provider),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          sliver: SliverToBoxAdapter(
                            child: _buildFilters(provider),
                          ),
                        ),
                        if (provider.errorMessage != null)
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            sliver: SliverToBoxAdapter(
                              child: _buildError(provider),
                            ),
                          ),
                        ..._buildAppList(provider),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: 28),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSecurityNotice() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: AppColors.softGradient,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.shield_outlined,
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
                  'Your apps. Your control.',
                  style: AppTextStyles.titleSmall.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Newly discovered apps are blocked by default. Allowing an '
                      'app does not automatically grant access to its individual '
                      'features or notifications.',
                  style: AppTextStyles.bodySmall.copyWith(height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary(InstalledAppsProvider provider) {
    return Row(
      children: [
        Expanded(
          child: _SummaryTile(
            label: 'Installed',
            value: provider.totalApps,
            icon: Icons.apps_rounded,
            color: AppColors.secondary,
            background: AppColors.blueBackground,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _SummaryTile(
            label: 'Allowed',
            value: provider.totalAllowedApps,
            icon: Icons.check_circle_outline_rounded,
            color: AppColors.success,
            background: AppColors.successLight,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _SummaryTile(
            label: 'Blocked',
            value: provider.totalNotAllowedApps +
                provider.totalRestrictedApps,
            icon: Icons.block_rounded,
            color: AppColors.error,
            background: AppColors.errorLight,
          ),
        ),
      ],
    );
  }

  Widget _buildSearch(InstalledAppsProvider provider) {
    return TextField(
      controller: _searchController,
      onChanged: provider.searchApps,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search app name or package',
        hintStyle: AppTextStyles.inputHint,
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppColors.textSecondary,
        ),
        suffixIcon: provider.hasSearchQuery
            ? IconButton(
          tooltip: 'Clear search',
          onPressed: () {
            _searchController.clear();
            provider.clearSearch();
          },
          icon: const Icon(Icons.close_rounded),
        )
            : null,
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: AppColors.primary,
            width: 1.4,
          ),
        ),
      ),
    );
  }

  Widget _buildFilters(InstalledAppsProvider provider) {
    const filters = <_FilterOption>[
      _FilterOption('All', InstalledAppsFilter.all),
      _FilterOption('Allowed', InstalledAppsFilter.allowed),
      _FilterOption('Blocked', InstalledAppsFilter.notAllowed),
      _FilterOption('User apps', InstalledAppsFilter.userApps),
      _FilterOption('System', InstalledAppsFilter.systemApps),
      _FilterOption('Restricted', InstalledAppsFilter.restricted),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((filter) {
          final selected = provider.selectedFilter == filter.value;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(filter.label),
              selected: selected,
              onSelected: (_) => provider.setFilter(filter.value),
              selectedColor: AppColors.primary.withValues(alpha: 0.12),
              backgroundColor: AppColors.surface,
              side: BorderSide(
                color: selected ? AppColors.primary : AppColors.border,
              ),
              labelStyle: TextStyle(
                color: selected ? AppColors.primary : AppColors.textSecondary,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              showCheckmark: false,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildError(InstalledAppsProvider provider) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.errorLight,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              provider.errorMessage!,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.errorDark,
              ),
            ),
          ),
          TextButton(
            onPressed: provider.clearError,
            child: const Text('Dismiss'),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildAppList(InstalledAppsProvider provider) {
    if (provider.isLoading && !provider.hasApps) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    if (provider.loadStatus == InstalledAppsLoadStatus.error &&
        !provider.hasApps) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _EmptyState(
            icon: Icons.phone_android_rounded,
            title: 'Could not load installed apps',
            message: provider.errorMessage ??
                'Please try refreshing the app list.',
            actionLabel: 'Try again',
            onAction: provider.refreshInstalledApps,
          ),
        ),
      ];
    }

    if (!provider.hasApps) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: _EmptyState(
            icon: Icons.apps_rounded,
            title: 'No installed apps found',
            message: 'Pull down to refresh the list of apps on this device.',
          ),
        ),
      ];
    }

    if (!provider.hasFilteredApps) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _EmptyState(
            icon: Icons.search_off_rounded,
            title: 'No matching apps',
            message: provider.hasSearchQuery
                ? 'Try another app name or package.'
                : 'There are no apps in this filter.',
            actionLabel: provider.hasSearchQuery ? 'Clear search' : 'Show all',
            onAction: () {
              if (provider.hasSearchQuery) {
                _searchController.clear();
                provider.clearSearch();
              }
              provider.showAllApps();
            },
          ),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        sliver: SliverToBoxAdapter(
          child: Row(
            children: [
              Text(
                'Applications',
                style: AppTextStyles.titleMedium,
              ),
              const Spacer(),
              Text(
                '${provider.filteredApps.length} shown',
                style: AppTextStyles.bodySmall,
              ),
            ],
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 10)),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
                (context, index) {
              final app = provider.filteredApps[index];
              final updating = provider.isPackageUpdating(app.packageName);

              return InstalledAppCard(
                app: app,
                isUpdating: updating,
                onAllow: () => _allowApp(provider, app),
                onRevoke: () => _revokeApp(provider, app),
                onRestrict: () => _restrictApp(provider, app),
              );
            },
            childCount: provider.filteredApps.length,
          ),
        ),
      ),
    ];
  }

  Future<void> _allowApp(
      InstalledAppsProvider provider,
      InstalledAppModel app,
      ) async {
    if (!app.isEnabled) {
      _showMessage('This app is disabled on Android and cannot be approved.');
      return;
    }

    final success = await provider.allowAppAccess(app.packageName);
    if (!mounted) return;
    _showMessage(
      success
          ? '${app.displayName} is approved for Kutty.'
          : provider.errorMessage ?? 'Could not approve this app.',
    );
  }

  Future<void> _revokeApp(
      InstalledAppsProvider provider,
      InstalledAppModel app,
      ) async {
    final confirmed = await _confirm(
      title: 'Revoke app access?',
      message:
      'Kutty will no longer be allowed to use ${app.displayName}. '
          'Its app-level approval will be removed.',
      confirmLabel: 'Revoke access',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final success = await provider.revokeAppAccess(app.packageName);
    if (!mounted) return;
    _showMessage(
      success
          ? 'Access to ${app.displayName} has been revoked.'
          : provider.errorMessage ?? 'Could not revoke app access.',
    );
  }

  Future<void> _restrictApp(
      InstalledAppsProvider provider,
      InstalledAppModel app,
      ) async {
    final confirmed = await _confirm(
      title: 'Restrict this app?',
      message:
      '${app.displayName} will be blocked from Kutty. '
          'You can allow it again later.',
      confirmLabel: 'Restrict app',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final success = await provider.restrictAppAccess(app.packageName);
    if (!mounted) return;
    _showMessage(
      success
          ? '${app.displayName} is now restricted.'
          : provider.errorMessage ?? 'Could not restrict this app.',
    );
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    return await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor:
              destructive ? AppColors.error : AppColors.primary,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
        false;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 13),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 29,
                height: 29,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const Spacer(),
              Text(
                value.toString(),
                style: AppTextStyles.titleLarge.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.labelSmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterOption {
  const _FilterOption(this.label, this.value);

  final String label;
  final InstalledAppsFilter value;
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(30, 34, 30, 34),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(icon, color: AppColors.primary, size: 32),
            ),
            const SizedBox(height: 17),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTextStyles.titleMedium,
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 17),
              OutlinedButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
