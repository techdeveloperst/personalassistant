
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../models/app_access_model.dart';
import '../providers/app_access_provider.dart';
import 'app_access_details_screen.dart';

class AppAccessScreen extends StatefulWidget {
  const AppAccessScreen({
    super.key,
    required this.provider,
    required this.userId,
  });

  final AppAccessProvider provider;
  final int userId;

  @override
  State<AppAccessScreen> createState() => _AppAccessScreenState();
}

class _AppAccessScreenState extends State<AppAccessScreen> {
  final TextEditingController _searchController =
  TextEditingController();

  bool _initialLoadStarted = false;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    if (_initialLoadStarted) return;
    _initialLoadStarted = true;

    await widget.provider.loadForUser(
      userId: widget.userId,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await widget.provider.refresh();
  }

  void _onSearchChanged(String value) {
    widget.provider.setSearchQuery(value);
  }

  void _openDetails(AppAccessModel app) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AppAccessDetailsScreen(
          provider: widget.provider,
          packageName: app.packageName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.provider,
      builder: (context, _) {
        return Scaffold(
          backgroundColor:
          Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            title: const Text('App Access'),
            centerTitle: false,
            actions: [
              IconButton(
                tooltip: 'Refresh apps',
                onPressed: widget.provider.isLoading ||
                    widget.provider.isRefreshing
                    ? null
                    : _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: _buildBody(),
        );
      },
    );
  }

  Widget _buildBody() {
    if (widget.provider.isLoading &&
        widget.provider.accessRecords.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (widget.provider.accessRecords.isEmpty &&
        widget.provider.errorMessage != null) {
      return _buildErrorState();
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _buildIntroduction(),
          const SizedBox(height: 18),
          _buildSummary(),
          const SizedBox(height: 20),
          _buildSearchField(),
          const SizedBox(height: 14),
          _buildFilters(),
          const SizedBox(height: 18),
          _buildResultsHeader(),
          const SizedBox(height: 12),
          if (widget.provider.errorMessage != null) ...[
            _buildInlineError(
              widget.provider.errorMessage!,
            ),
            const SizedBox(height: 12),
          ],
          _buildAppList(),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Introduction
  // -------------------------------------------------------------------------

  Widget _buildIntroduction() {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primary,
            colorScheme.secondary,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Manage app access',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose which installed apps Kutty can access '
                      'and which supported actions it can perform.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(
            Icons.admin_panel_settings_rounded,
            color: Colors.white,
            size: 46,
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Summary
  // -------------------------------------------------------------------------

  Widget _buildSummary() {
    final provider = widget.provider;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Access Overview',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.85,
          children: [
            _SummaryCard(
              title: 'Total apps',
              count: provider.totalCount,
              icon: Icons.apps_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            _SummaryCard(
              title: 'Allowed',
              count: provider.allowedCount,
              icon: Icons.check_circle_outline_rounded,
              color: AppColors.success,
            ),
            _SummaryCard(
              title: 'Blocked',
              count: provider.blockedCount,
              icon: Icons.block_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            _SummaryCard(
              title: 'Partially allowed',
              count: provider.partiallyAllowedCount,
              icon: Icons.tune_rounded,
              color: AppColors.warning,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _SmallCountCard(
                label: 'System apps',
                count: provider.systemAppCount,
                icon: Icons.settings_suggest_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SmallCountCard(
                label: 'User apps',
                count: provider.userAppCount,
                icon: Icons.person_outline_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Search
  // -------------------------------------------------------------------------

  Widget _buildSearchField() {
    final colorScheme = Theme.of(context).colorScheme;

    return TextField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search apps or package names',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
          tooltip: 'Clear search',
          onPressed: () {
            _searchController.clear();
            widget.provider.clearSearch();
            setState(() {});
          },
          icon: const Icon(Icons.close_rounded),
        ),
        filled: true,
        fillColor: colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colorScheme.outlineVariant,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colorScheme.outlineVariant,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colorScheme.primary,
            width: 1.5,
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Filters
  // -------------------------------------------------------------------------

  Widget _buildFilters() {
    final provider = widget.provider;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Access status',
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _filterChip(
              label: 'All',
              selected: provider.activeStatusFilter ==
                  null,
              onSelected: () => provider.setStatusFilter(
                null,
              ),
            ),
            _filterChip(
              label: 'Allowed',
              selected: provider.activeStatusFilter ==
                  AppAccessModelStatus.allowed,
              onSelected: () => provider.setStatusFilter(
                AppAccessModelStatus.allowed,
              ),
            ),
            _filterChip(
              label: 'Blocked',
              selected: provider.activeStatusFilter ==
                  AppAccessModelStatus.blocked,
              onSelected: () => provider.setStatusFilter(
                AppAccessModelStatus.blocked,
              ),
            ),
            _filterChip(
              label: 'Partial',
              selected: provider.activeStatusFilter ==
                  AppAccessModelStatus.partiallyAllowed,
              onSelected: () => provider.setStatusFilter(
                AppAccessModelStatus.partiallyAllowed,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Application type',
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _filterChip(
              label: 'All apps',
              selected: provider.systemAppFilter == null,
              onSelected: () {
                provider.setSystemAppFilter(null);
              },
            ),
            _filterChip(
              label: 'System apps',
              selected: provider.systemAppFilter == true,
              onSelected: () {
                provider.setSystemAppFilter(true);
              },
            ),
            _filterChip(
              label: 'User apps',
              selected: provider.systemAppFilter == false,
              onSelected: () {
                provider.setSystemAppFilter(false);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      selectedColor: colorScheme.primaryContainer,
      backgroundColor: colorScheme.surface,
      side: BorderSide(
        color: selected
            ? colorScheme.primary
            : colorScheme.outlineVariant,
      ),
      labelStyle: TextStyle(
        color: selected
            ? colorScheme.onPrimaryContainer
            : colorScheme.onSurface,
        fontWeight:
        selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Results header
  // -------------------------------------------------------------------------

  Widget _buildResultsHeader() {
    final records = widget.provider.filteredAccessRecords;

    return Row(
      children: [
        Expanded(
          child: Text(
            'Installed Applications',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Text(
          '${records.length} found',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // App list
  // -------------------------------------------------------------------------

  Widget _buildAppList() {
    final records = widget.provider.filteredAccessRecords;

    if (records.isEmpty) {
      return _buildEmptyState();
    }

    return Column(
      children: [
        for (final app in records) ...[
          _buildAppCard(app),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildAppCard(AppAccessModel app) {
    final provider = widget.provider;
    final expanded = provider.isExpanded(app.packageName);
    final updating = provider.isAppUpdating(app.packageName);

    final colorScheme = Theme.of(context).colorScheme;
    final statusColor = _statusColor(app);

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: () {
              provider.toggleExpanded(app.packageName);
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  _buildAppIcon(app),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.appName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          app.packageName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                            color:
                            colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          children: [
                            _statusBadge(app, statusColor),
                            if (app.isSystemApp)
                              _simpleBadge('System app'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    children: [
                      Icon(
                        expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      if (updating)
                        const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Divider(
              height: 1,
              color: colorScheme.outlineVariant,
            ),
            _buildExpandedAppContent(app),
          ],
        ],
      ),
    );
  }

  Widget _buildAppIcon(AppAccessModel app) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        Icons.apps_rounded,
        color: colorScheme.onPrimaryContainer,
        size: 27,
      ),
    );
  }

  Color _statusColor(AppAccessModel app) {
    switch (app.status) {
      case AppAccessModelStatus.allowed:
        return AppColors.success;
      case AppAccessModelStatus.blocked:
        return Theme.of(context).colorScheme.error;
      case AppAccessModelStatus.partiallyAllowed:
        return AppColors.warning;
      case AppAccessModelStatus.unavailable:
        return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  Widget _statusBadge(
      AppAccessModel app,
      Color color,
      ) {
    final label = switch (app.status) {
      AppAccessModelStatus.allowed => 'Allowed',
      AppAccessModelStatus.blocked => 'Blocked',
      AppAccessModelStatus.partiallyAllowed => 'Partially allowed',
      AppAccessModelStatus.unavailable => 'Unavailable',
    };

    return _simpleBadge(
      label,
      foreground: color,
      background: color.withValues(alpha: 0.10),
    );
  }

  Widget _simpleBadge(
      String label, {
        Color? foreground,
        Color? background,
      }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: background ??
            colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(
          color: foreground ??
              colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Expanded card
  // -------------------------------------------------------------------------

  Widget _buildExpandedAppContent(AppAccessModel app) {
    final provider = widget.provider;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCapabilitySummary(app),
          const SizedBox(height: 12),
          _buildCapabilitySwitches(app),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _openDetails(app),
                  child: const Text('View details'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: app.canEnableAccess &&
                      !app.isAllowed &&
                      !app.isRevoked &&
                      !provider.isAppUpdating(app.packageName)
                      ? () => _approveApp(app)
                      : (app.isAllowed && !app.isRevoked)
                      ? () => _revokeApp(app)
                      : null,
                  child: Text(
                    app.isAllowed && !app.isRevoked
                        ? 'Revoke access'
                        : 'Approve access',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilitySummary(AppAccessModel app) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.extension_rounded,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Enabled capabilities',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          Text(
            '${app.enabledCapabilityCount}',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilitySwitches(AppAccessModel app) {
    final capabilities = [
      _CapabilityEntry(
        id: 'launch',
        title: 'Launch application',
        description: 'Allow Kutty to open this app.',
      ),
      _CapabilityEntry(
        id: 'open_content',
        title: 'Open supported content',
        description: 'Allow supported links and content to open.',
      ),
      _CapabilityEntry(
        id: 'supported_actions',
        title: 'Supported actions',
        description: 'Allow registered actions for this app.',
      ),
      _CapabilityEntry(
        id: 'read_notifications',
        title: 'Read notifications',
        description:
        'Requires separate Android Notification Listener access.',
      ),
    ];

    return Column(
      children: [
        for (final entry in capabilities)
          _buildCapabilitySwitch(
            app: app,
            entry: entry,
          ),
      ],
    );
  }

  Widget _buildCapabilitySwitch({
    required AppAccessModel app,
    required _CapabilityEntry entry,
  }) {
    final capability = app.getCapability(entry.id);

    final canChange = app.isAllowed &&
        !app.isRevoked &&
        capability != null &&
        capability.isSupported &&
        capability.isAvailable &&
        !widget.provider.isAppUpdating(app.packageName);

    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      value: capability?.isEnabled ?? false,
      onChanged: canChange
          ? (enabled) {
        _updateCapability(
          app: app,
          capabilityId: entry.id,
          enabled: enabled,
        );
      }
          : null,
      title: Text(
        entry.title,
        style: Theme.of(context)
            .textTheme
            .bodyMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        capability == null
            ? 'Capability not registered.'
            : !capability.isSupported
            ? 'Not implemented yet.'
            : !capability.isAvailable
            ? 'Not available on this device.'
            : entry.description,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }

  Future<void> _updateCapability({
    required AppAccessModel app,
    required String capabilityId,
    required bool enabled,
  }) async {
    final result = await widget.provider.updateCapability(
      packageName: app.packageName,
      capabilityId: capabilityId,
      enabled: enabled,
    );

    if (!mounted) return;

    if (!result.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.message ?? 'Unable to update capability.',
          ),
        ),
      );
    }
  }

  // -------------------------------------------------------------------------
  // Approve / revoke
  // -------------------------------------------------------------------------

  Future<void> _approveApp(AppAccessModel app) async {
    final result = await widget.provider.approveApp(
      packageName: app.packageName,
      allowLaunch: true,
      allowOpenContent: false,
      allowSupportedActions: false,
      allowNotificationReading: false,
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.message ??
              (result.isSuccess
                  ? 'App access approved.'
                  : 'Unable to approve app access.'),
        ),
      ),
    );
  }

  Future<void> _revokeApp(AppAccessModel app) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Revoke app access?'),
        content: Text(
          'Kutty will no longer be able to use the approved '
              'capabilities of ${app.appName}. Android permissions '
              'will remain unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final result = await widget.provider.revokeApp(
      packageName: app.packageName,
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.message ??
              (result.isSuccess
                  ? 'App access revoked.'
                  : 'Unable to revoke app access.'),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Empty and error states
  // -------------------------------------------------------------------------

  Widget _buildEmptyState() {
    final hasSearch = widget.provider.searchQuery.trim().isNotEmpty;
    final hasFilters =
        widget.provider.activeStatusFilter != null ||
            widget.provider.systemAppFilter != null;

    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 32,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        children: [
          Icon(
            hasSearch || hasFilters
                ? Icons.search_off_rounded
                : Icons.phone_android_rounded,
            size: 48,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            hasSearch || hasFilters
                ? 'No matching applications'
                : 'No applications found',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            hasSearch || hasFilters
                ? 'Try another search term or clear the filters.'
                : 'Refresh to discover installed applications.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (hasSearch || hasFilters) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () {
                _searchController.clear();
                widget.provider.clearFilters();
                setState(() {});
              },
              child: const Text('Clear filters'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 14),
            Text(
              'Unable to load app access',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              widget.provider.errorMessage ??
                  'Something went wrong while loading app access.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineError(String message) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Small reusable UI widgets
// ---------------------------------------------------------------------------

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.count,
    required this.icon,
    required this.color,
  });

  final String title;
  final int count;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icon,
              color: color,
              size: 21,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  count.toString(),
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallCountCard extends StatelessWidget {
  const _SmallCountCard({
    required this.label,
    required this.count,
    required this.icon,
  });

  final String label;
  final int count;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: colorScheme.primary,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Text(
            count.toString(),
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _CapabilityEntry {
  const _CapabilityEntry({
    required this.id,
    required this.title,
    required this.description,
  });

  final String id;
  final String title;
  final String description;
}