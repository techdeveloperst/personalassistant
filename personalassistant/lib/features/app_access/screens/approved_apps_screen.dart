
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../models/app_access_model.dart';
import '../providers/app_access_provider.dart';
import 'app_access_details_screen.dart';

enum ApprovedAppsFilter {
  all,
  fullyAllowed,
  partiallyAllowed,
  systemApps,
  userApps,
}

class ApprovedAppsScreen extends StatefulWidget {
  const ApprovedAppsScreen({
    super.key,
    required this.provider,
    required this.userId,
  });

  final AppAccessProvider provider;
  final int userId;

  @override
  State<ApprovedAppsScreen> createState() =>
      _ApprovedAppsScreenState();
}

class _ApprovedAppsScreenState extends State<ApprovedAppsScreen> {
  final TextEditingController _searchController =
  TextEditingController();

  ApprovedAppsFilter _selectedFilter = ApprovedAppsFilter.all;

  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  Future<void> _loadApps() async {
    await widget.provider.loadForUser(
      userId: widget.userId,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Approved app selection
  // -------------------------------------------------------------------------

  List<AppAccessModel> get _approvedApps {
    return widget.provider.accessRecords.where((app) {
      return app.isAllowed && !app.isRevoked;
    }).toList();
  }

  List<AppAccessModel> get _filteredApprovedApps {
    Iterable<AppAccessModel> apps = _approvedApps;

    final query = _searchQuery.trim().toLowerCase();

    if (query.isNotEmpty) {
      apps = apps.where((app) {
        return app.appName.toLowerCase().contains(query) ||
            app.packageName.toLowerCase().contains(query);
      });
    }

    switch (_selectedFilter) {
      case ApprovedAppsFilter.all:
        break;

      case ApprovedAppsFilter.fullyAllowed:
        apps = apps.where(
              (app) => app.status == AppAccessModelStatus.allowed,
        );
        break;

      case ApprovedAppsFilter.partiallyAllowed:
        apps = apps.where(
              (app) =>
          app.status == AppAccessModelStatus.partiallyAllowed,
        );
        break;

      case ApprovedAppsFilter.systemApps:
        apps = apps.where((app) => app.isSystemApp);
        break;

      case ApprovedAppsFilter.userApps:
        apps = apps.where((app) => !app.isSystemApp);
        break;
    }

    final result = apps.toList()
      ..sort(
            (a, b) => a.appName.toLowerCase().compareTo(
          b.appName.toLowerCase(),
        ),
      );

    return result;
  }

  int get _fullyAllowedCount {
    return _approvedApps
        .where(
          (app) => app.status == AppAccessModelStatus.allowed,
    )
        .length;
  }

  int get _partiallyAllowedCount {
    return _approvedApps
        .where(
          (app) =>
      app.status == AppAccessModelStatus.partiallyAllowed,
    )
        .length;
  }

  int get _systemAppsCount {
    return _approvedApps.where((app) => app.isSystemApp).length;
  }

  int get _userAppsCount {
    return _approvedApps.where((app) => !app.isSystemApp).length;
  }

  int get _enabledCapabilitiesCount {
    return _approvedApps.fold<int>(
      0,
          (total, app) => total + app.enabledCapabilityCount,
    );
  }

  // -------------------------------------------------------------------------
  // Navigation
  // -------------------------------------------------------------------------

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

  // -------------------------------------------------------------------------
  // Refresh
  // -------------------------------------------------------------------------

  Future<void> _refresh() async {
    await widget.provider.refresh();
  }

  // -------------------------------------------------------------------------
  // Search
  // -------------------------------------------------------------------------

  void _onSearchChanged(String value) {
    setState(() {
      _searchQuery = value;
    });
  }

  void _clearSearch() {
    _searchController.clear();

    setState(() {
      _searchQuery = '';
    });
  }

  // -------------------------------------------------------------------------
  // Filter
  // -------------------------------------------------------------------------

  void _selectFilter(ApprovedAppsFilter filter) {
    setState(() {
      _selectedFilter = filter;
    });
  }

  // -------------------------------------------------------------------------
  // Revoke access
  // -------------------------------------------------------------------------

  Future<void> _revokeAccess(AppAccessModel app) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Revoke app access?'),
          content: Text(
            'Are you sure you want to revoke Kutty access to '
                '${app.appName}?\n\n'
                'The app will move back to the blocked state. '
                'Android permissions will not be changed.',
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
                backgroundColor:
                Theme.of(context).colorScheme.error,
              ),
              child: const Text('Revoke access'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final result = await widget.provider.revokeApp(
      packageName: app.packageName,
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.message ??
              (result.isSuccess
                  ? '${app.appName} access revoked.'
                  : 'Unable to revoke app access.'),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Capability update
  // -------------------------------------------------------------------------

  Future<void> _updateCapability({
    required AppAccessModel app,
    required AppAccessCapabilityModel capability,
    required bool enabled,
  }) async {
    if (widget.provider.isAppUpdating(app.packageName)) {
      return;
    }

    final result = await widget.provider.updateCapability(
      packageName: app.packageName,
      capabilityId: capability.capabilityId,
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
  // Build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.provider,
      builder: (context, _) {
        return Scaffold(
          backgroundColor:
          Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            title: const Text('Approved Apps'),
            actions: [
              IconButton(
                tooltip: 'Refresh',
                onPressed: widget.provider.isBusy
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

    if (widget.provider.errorMessage != null &&
        widget.provider.accessRecords.isEmpty) {
      return _buildErrorState();
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _buildHeader(),
          const SizedBox(height: 18),
          _buildSummary(),
          const SizedBox(height: 20),
          _buildSearch(),
          const SizedBox(height: 16),
          _buildFilters(),
          const SizedBox(height: 20),
          _buildResultsHeader(),
          const SizedBox(height: 12),
          if (widget.provider.errorMessage != null) ...[
            _buildInlineError(widget.provider.errorMessage!),
            const SizedBox(height: 12),
          ],
          _buildAppList(),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Header
  // -------------------------------------------------------------------------

  Widget _buildHeader() {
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
                  'Approved applications',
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
                  'These are the apps you have approved for Kutty. '
                      'You can manage their individual capabilities '
                      'or revoke access at any time.',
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
            Icons.verified_user_rounded,
            color: Colors.white,
            size: 44,
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Summary
  // -------------------------------------------------------------------------

  Widget _buildSummary() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Approval Summary',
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
              title: 'Approved apps',
              count: _approvedApps.length,
              icon: Icons.verified_rounded,
              color: AppColors.success,
            ),
            _SummaryCard(
              title: 'Fully allowed',
              count: _fullyAllowedCount,
              icon: Icons.check_circle_outline_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            _SummaryCard(
              title: 'Partially allowed',
              count: _partiallyAllowedCount,
              icon: Icons.tune_rounded,
              color: AppColors.warning,
            ),
            _SummaryCard(
              title: 'Enabled capabilities',
              count: _enabledCapabilitiesCount,
              icon: Icons.extension_rounded,
              color: Theme.of(context).colorScheme.secondary,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _SmallCountCard(
                title: 'System apps',
                count: _systemAppsCount,
                icon: Icons.settings_suggest_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SmallCountCard(
                title: 'User apps',
                count: _userAppsCount,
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

  Widget _buildSearch() {
    final colorScheme = Theme.of(context).colorScheme;

    return TextField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      decoration: InputDecoration(
        hintText: 'Search approved apps',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
          tooltip: 'Clear search',
          onPressed: _clearSearch,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Filter applications',
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildFilterChip(
              label: 'All approved',
              filter: ApprovedAppsFilter.all,
            ),
            _buildFilterChip(
              label: 'Fully allowed',
              filter: ApprovedAppsFilter.fullyAllowed,
            ),
            _buildFilterChip(
              label: 'Partially allowed',
              filter: ApprovedAppsFilter.partiallyAllowed,
            ),
            _buildFilterChip(
              label: 'System apps',
              filter: ApprovedAppsFilter.systemApps,
            ),
            _buildFilterChip(
              label: 'User apps',
              filter: ApprovedAppsFilter.userApps,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilterChip({
    required String label,
    required ApprovedAppsFilter filter,
  }) {
    final selected = _selectedFilter == filter;
    final colorScheme = Theme.of(context).colorScheme;

    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => _selectFilter(filter),
      showCheckmark: false,
      backgroundColor: colorScheme.surface,
      selectedColor: colorScheme.primaryContainer,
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
    return Row(
      children: [
        Expanded(
          child: Text(
            'Approved Applications',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Text(
          '${_filteredApprovedApps.length} found',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // App list
  // -------------------------------------------------------------------------

  Widget _buildAppList() {
    final apps = _filteredApprovedApps;

    if (apps.isEmpty) {
      return _buildEmptyState();
    }

    return Column(
      children: [
        for (final app in apps) ...[
          _buildAppCard(app),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildAppCard(AppAccessModel app) {
    final expanded =
    widget.provider.isExpanded(app.packageName);

    final updating =
    widget.provider.isAppUpdating(app.packageName);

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
              widget.provider.toggleExpanded(app.packageName);
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  _buildAppIcon(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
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
                            _buildBadge(
                              _statusLabel(app),
                              statusColor,
                            ),
                            if (app.isSystemApp)
                              _buildNeutralBadge('System app')
                            else
                              _buildNeutralBadge('User app'),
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
            _buildExpandedContent(app),
          ],
        ],
      ),
    );
  }

  Widget _buildAppIcon() {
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

  // -------------------------------------------------------------------------
  // Expanded app content
  // -------------------------------------------------------------------------

  Widget _buildExpandedContent(AppAccessModel app) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCapabilityCount(app),
          const SizedBox(height: 10),
          _buildCapabilities(app),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openDetails(app),
                  icon: const Icon(Icons.info_outline_rounded),
                  label: const Text('View details'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: widget.provider
                      .isAppUpdating(app.packageName)
                      ? null
                      : () => _revokeAccess(app),
                  icon: const Icon(Icons.block_rounded),
                  label: const Text('Revoke'),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                    Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilityCount(AppAccessModel app) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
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
          const Expanded(
            child: Text('Enabled capabilities'),
          ),
          Text(
            '${app.enabledCapabilityCount}/${app.availableCapabilityCount}',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilities(AppAccessModel app) {
    if (app.capabilities.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'No capabilities are registered for this application yet.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }

    return Column(
      children: [
        for (final capability in app.capabilities)
          _buildCapabilityTile(
            app: app,
            capability: capability,
          ),
      ],
    );
  }

  Widget _buildCapabilityTile({
    required AppAccessModel app,
    required AppAccessCapabilityModel capability,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    final canChange = app.isAllowed &&
        !app.isRevoked &&
        capability.isSupported &&
        capability.isAvailable &&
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
            .bodyMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        capability.description?.trim().isNotEmpty == true
            ? capability.description!
            : !capability.isSupported
            ? 'Not implemented yet.'
            : !capability.isAvailable
            ? 'Not available on this device.'
            : 'Manage this capability for Kutty.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Status helpers
  // -------------------------------------------------------------------------

  String _statusLabel(AppAccessModel app) {
    switch (app.status) {
      case AppAccessModelStatus.allowed:
        return 'Fully allowed';
      case AppAccessModelStatus.partiallyAllowed:
        return 'Partially allowed';
      case AppAccessModelStatus.blocked:
        return 'Blocked';
      case AppAccessModelStatus.unavailable:
        return 'Unavailable';
    }
  }

  Color _statusColor(AppAccessModel app) {
    switch (app.status) {
      case AppAccessModelStatus.allowed:
        return AppColors.success;
      case AppAccessModelStatus.partiallyAllowed:
        return AppColors.warning;
      case AppAccessModelStatus.blocked:
        return Theme.of(context).colorScheme.error;
      case AppAccessModelStatus.unavailable:
        return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  Widget _buildBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildNeutralBadge(String label) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Empty and error states
  // -------------------------------------------------------------------------

  Widget _buildEmptyState() {
    final hasSearch = _searchQuery.trim().isNotEmpty;
    final hasFilter = _selectedFilter != ApprovedAppsFilter.all;
    final colorScheme = Theme.of(context).colorScheme;

    final title = hasSearch || hasFilter
        ? 'No matching approved apps'
        : 'No approved apps yet';

    final description = hasSearch || hasFilter
        ? 'Try changing your search or selected filter.'
        : 'Apps you approve from App Access will appear here.';

    return Container(
      width: double.infinity,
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
            hasSearch || hasFilter
                ? Icons.search_off_rounded
                : Icons.verified_user_outlined,
            size: 48,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 7),
          Text(
            description,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          if (hasSearch || hasFilter) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () {
                _clearSearch();
                _selectFilter(ApprovedAppsFilter.all);
              },
              child: const Text('Clear filters'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: colorScheme.error,
            ),
            const SizedBox(height: 14),
            Text(
              'Unable to load approved apps',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              widget.provider.errorMessage ??
                  'Please try again.',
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
// Summary widgets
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
    required this.title,
    required this.count,
    required this.icon,
  });

  final String title;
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
              title,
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
