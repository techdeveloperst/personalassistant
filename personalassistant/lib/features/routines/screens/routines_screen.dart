import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/database/app_database.dart';
import '../providers/routines_provider.dart';
import 'create_routine_screen.dart';
import 'routine_details_screen.dart';

class RoutinesScreen extends StatefulWidget {
  const RoutinesScreen({super.key});

  @override
  State<RoutinesScreen> createState() => _RoutinesScreenState();
}

class _RoutinesScreenState extends State<RoutinesScreen> {
  final TextEditingController _searchController =
  TextEditingController();

  bool _initialized = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _initialized) return;

      _initialized = true;
      context.read<RoutinesProvider>().initialize();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------------

  void _onSearchChanged(String value) {
    context.read<RoutinesProvider>().searchRoutines(value);
  }

  void _clearSearch() {
    _searchController.clear();
    context.read<RoutinesProvider>().clearSearch();
    FocusScope.of(context).unfocus();
  }

  // ---------------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------------

  Future<void> _openCreateRoutine() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const CreateRoutineScreen(),
      ),
    );

    if (!mounted) return;

    if (result == true) {
      await context.read<RoutinesProvider>().refreshRoutines();
    }
  }

  Future<void> _openDetails(Routine routine) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RoutineDetailsScreen(
          routineId: routine.id,
        ),
      ),
    );

    if (!mounted) return;

    if (result == true) {
      await context.read<RoutinesProvider>().refreshRoutines();
    }
  }

  // ---------------------------------------------------------------------------
  // Routine actions
  // ---------------------------------------------------------------------------

  Future<void> _toggleRoutine(Routine routine) async {
    final provider = context.read<RoutinesProvider>();

    final result = await provider.setRoutineEnabled(
      routineId: routine.id,
      enabled: !routine.isEnabled,
    );

    if (!mounted) return;

    _showMessage(
      result.isSuccess
          ? (routine.isEnabled
          ? 'Routine disabled.'
          : 'Routine enabled.')
          : (result.message ?? 'Unable to update routine.'),
      isError: !result.isSuccess,
    );
  }

  Future<void> _toggleFavourite(Routine routine) async {
    final provider = context.read<RoutinesProvider>();

    final result = await provider.setFavourite(
      routineId: routine.id,
      favourite: !routine.isFavourite,
    );

    if (!mounted) return;

    _showMessage(
      result.isSuccess
          ? (routine.isFavourite
          ? 'Removed from favourites.'
          : 'Added to favourites.')
          : (result.message ?? 'Unable to update favourite.'),
      isError: !result.isSuccess,
    );
  }

  // ---------------------------------------------------------------------------
  // UI helpers
  // ---------------------------------------------------------------------------

  void _showMessage(
      String message, {
        bool isError = false,
      }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
          isError ? AppColors.error : AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // Main screen
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Consumer<RoutinesProvider>(
      builder: (context, provider, child) {
        return Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          appBar: AppBar(
            backgroundColor: AppColors.scaffoldBackground,
            elevation: 0,
            title: const Text(
              'My Routines',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh routines',
                onPressed: provider.isLoading || provider.isRefreshing
                    ? null
                    : provider.refreshRoutines,
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 5),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _openCreateRoutine,
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Create routine',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          body: _buildBody(provider),
        );
      },
    );
  }

  Widget _buildBody(RoutinesProvider provider) {
    if (provider.isLoading && !provider.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppColors.primary,
        ),
      );
    }

    if (provider.hasError && !provider.hasRoutines) {
      return _buildErrorState(provider);
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: provider.refreshRoutines,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            sliver: SliverList(
              delegate: SliverChildListDelegate(
                [
                  _buildWelcomeBanner(),
                  const SizedBox(height: 17),
                  _buildSummary(provider),
                  const SizedBox(height: 20),
                  _buildSearch(),
                  const SizedBox(height: 17),
                  _buildFilterSection(provider),
                  const SizedBox(height: 16),
                  _buildListHeader(provider),
                ],
              ),
            ),
          ),
          _buildRoutineList(provider),
          const SliverToBoxAdapter(
            child: SizedBox(height: 105),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Welcome banner
  // ---------------------------------------------------------------------------

  Widget _buildWelcomeBanner() {
    final hour = DateTime.now().hour;

    final greeting = hour < 12
        ? 'Good morning!'
        : hour < 17
        ? 'Good afternoon!'
        : 'Good evening!';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: AppColors.assistantGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Make your everyday tasks easier with Kutty routines.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 13),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.17),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Your day, simplified ✨',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.17),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 38,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Summary cards
  // ---------------------------------------------------------------------------

  Widget _buildSummary(RoutinesProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Routine overview',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 11),
        Row(
          children: [
            Expanded(
              child: _summaryCard(
                title: 'Total',
                value: provider.totalRoutineCount,
                icon: Icons.dashboard_outlined,
                color: AppColors.primary,
                background: AppColors.lavenderBackground,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _summaryCard(
                title: 'Enabled',
                value: provider.enabledRoutineCount,
                icon: Icons.check_circle_outline_rounded,
                color: AppColors.success,
                background: AppColors.successLight,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _summaryCard(
                title: 'Pinned',
                value: provider.pinnedCount,
                icon: Icons.push_pin_outlined,
                color: AppColors.secondary,
                background: AppColors.blueBackground,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _smallSummary(
                'Scheduled',
                provider.scheduledCount,
                Icons.schedule_rounded,
                AppColors.warning,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _smallSummary(
                'Favourites',
                provider.favoriteCount,
                Icons.favorite_border_rounded,
                AppColors.error,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _summaryCard({
    required String title,
    required int value,
    required IconData icon,
    required Color color,
    required Color background,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 34,
            width: 34,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 19),
          ),
          const SizedBox(height: 12),
          Text(
            '$value',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            title,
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

  Widget _smallSummary(
      String title,
      int value,
      IconData icon,
      Color color,
      ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderLight),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '$value',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------------

  Widget _buildSearch() {
    return TextField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search routines...',
        hintStyle: const TextStyle(
          color: AppColors.textHint,
          fontSize: 13,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppColors.textSecondary,
        ),
        suffixIcon: _searchController.text.isNotEmpty
            ? IconButton(
          onPressed: _clearSearch,
          icon: const Icon(Icons.close_rounded),
        )
            : null,
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(
            color: AppColors.primary,
            width: 1.4,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Filters
  // ---------------------------------------------------------------------------

  Widget _buildFilterSection(RoutinesProvider provider) {
    final filters = <_RoutineFilterOption>[
      _RoutineFilterOption('All', RoutinesFilter.all),
      _RoutineFilterOption('Enabled', RoutinesFilter.enabled),
      _RoutineFilterOption('Disabled', RoutinesFilter.disabled),
      _RoutineFilterOption('Pinned', RoutinesFilter.pinned),
      _RoutineFilterOption('Favourites', RoutinesFilter.favorites),
      _RoutineFilterOption('Scheduled', RoutinesFilter.scheduled),
      _RoutineFilterOption('Manual', RoutinesFilter.manual),
      _RoutineFilterOption('Voice', RoutinesFilter.voice),
      _RoutineFilterOption('Failed', RoutinesFilter.failed),
      _RoutineFilterOption('Running', RoutinesFilter.running),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Filter routines',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 39,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: filters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final option = filters[index];
              final selected =
                  provider.selectedFilter == option.filter;

              return ChoiceChip(
                label: Text(option.label),
                selected: selected,
                onSelected: (_) => provider.setFilter(option.filter),
                showCheckmark: false,
                backgroundColor: AppColors.surface,
                selectedColor: AppColors.lavenderBackground,
                side: BorderSide(
                  color: selected
                      ? AppColors.primary
                      : AppColors.border,
                ),
                labelStyle: TextStyle(
                  color: selected
                      ? AppColors.primary
                      : AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // List header
  // ---------------------------------------------------------------------------

  Widget _buildListHeader(RoutinesProvider provider) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Your routines',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          '${provider.filteredRoutinesCount} found',
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Routine list
  // ---------------------------------------------------------------------------

  Widget _buildRoutineList(RoutinesProvider provider) {
    if (provider.isRefreshing) {
      return const SliverToBoxAdapter(
        child: LinearProgressIndicator(
          color: AppColors.primary,
          backgroundColor: AppColors.lavenderBackground,
        ),
      );
    }

    final routines = provider.filteredRoutines;

    if (routines.isEmpty) {
      return SliverToBoxAdapter(
        child: _buildEmptyState(provider),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      sliver: SliverList.separated(
        itemCount: routines.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final routine = routines[index];

          return _RoutineCard(
            routine: routine,
            isUpdating: provider.isRoutineUpdating(routine.id),
            onTap: () => _openDetails(routine),
            onToggle: () => _toggleRoutine(routine),
            onFavourite: () => _toggleFavourite(routine),
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Empty state
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState(RoutinesProvider provider) {
    final isSearching = provider.hasSearchQuery;
    final isFiltered =
        provider.selectedFilter != RoutinesFilter.all;

    String title;
    String subtitle;

    if (isSearching) {
      title = 'No matching routines';
      subtitle =
      'Try another keyword or clear your search.';
    } else if (isFiltered) {
      title = 'No routines in this filter';
      subtitle =
      'Choose another filter to see your routines.';
    } else {
      title = 'No routines yet';
      subtitle =
      'Create your first routine and let Kutty help simplify your day.';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 45, 25, 35),
      child: Column(
        children: [
          Container(
            height: 76,
            width: 76,
            decoration: const BoxDecoration(
              color: AppColors.lavenderBackground,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              size: 36,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 17),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          if (isSearching)
            OutlinedButton.icon(
              onPressed: _clearSearch,
              icon: const Icon(Icons.close_rounded),
              label: const Text('Clear search'),
            )
          else if (isFiltered)
            OutlinedButton.icon(
              onPressed: provider.resetFilter,
              icon: const Icon(Icons.filter_alt_off_rounded),
              label: const Text('Clear filter'),
            )
          else
            FilledButton.icon(
              onPressed: _openCreateRoutine,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create your first routine'),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Error state
  // ---------------------------------------------------------------------------

  Widget _buildErrorState(RoutinesProvider provider) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 52,
              color: AppColors.error,
            ),
            const SizedBox(height: 15),
            const Text(
              'Unable to load routines',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              provider.errorMessage ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: provider.loadRoutines,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Filter option
// -----------------------------------------------------------------------------

class _RoutineFilterOption {
  const _RoutineFilterOption(
      this.label,
      this.filter,
      );

  final String label;
  final RoutinesFilter filter;
}

// -----------------------------------------------------------------------------
// Routine card
// -----------------------------------------------------------------------------

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({
    required this.routine,
    required this.isUpdating,
    required this.onTap,
    required this.onToggle,
    required this.onFavourite,
  });

  final Routine routine;
  final bool isUpdating;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback onFavourite;

  @override
  Widget build(BuildContext context) {
    final color = _routineColor(routine.colorHex);

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: AppColors.borderLight),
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
                children: [
                  Container(
                    height: 48,
                    width: 48,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _routineIcon(routine.iconKey),
                      color: color,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          routine.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _capitalize(routine.category),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: routine.isFavourite
                        ? 'Remove favourite'
                        : 'Add favourite',
                    onPressed: isUpdating ? null : onFavourite,
                    icon: Icon(
                      routine.isFavourite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: routine.isFavourite
                          ? AppColors.error
                          : AppColors.textTertiary,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textTertiary,
                  ),
                ],
              ),
              if (routine.description?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 11),
                Text(
                  routine.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 13),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _tag(
                    icon: Icons.circle,
                    label: routine.isEnabled ? 'Enabled' : 'Disabled',
                    color: routine.isEnabled
                        ? AppColors.success
                        : AppColors.textSecondary,
                  ),
                  if (routine.allowManualActivation)
                    _tag(
                      icon: Icons.touch_app_outlined,
                      label: 'Manual',
                      color: AppColors.secondary,
                    ),
                  if (routine.allowVoiceActivation)
                    _tag(
                      icon: Icons.mic_none_rounded,
                      label: 'Voice',
                      color: AppColors.primary,
                    ),
                  if (routine.allowScheduledActivation)
                    _tag(
                      icon: Icons.schedule_rounded,
                      label: 'Scheduled',
                      color: AppColors.warning,
                    ),
                  if (routine.isPinned)
                    _tag(
                      icon: Icons.push_pin_rounded,
                      label: 'Pinned',
                      color: AppColors.secondary,
                    ),
                ],
              ),
              const SizedBox(height: 13),
              const Divider(
                height: 1,
                color: AppColors.divider,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _statusLabel(
                      routine.executionStatus,
                    ),
                  ),
                  if (isUpdating)
                    const SizedBox(
                      height: 19,
                      width: 19,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    )
                  else
                    InkWell(
                      onTap: onToggle,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: routine.isEnabled
                              ? AppColors.successLight
                              : AppColors.lavenderBackground,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          routine.isEnabled ? 'Disable' : 'Enable',
                          style: TextStyle(
                            color: routine.isEnabled
                                ? AppColors.successDark
                                : AppColors.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tag({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusLabel(String status) {
    final color = _statusColor(status);

    return Row(
      children: [
        Container(
          height: 7,
          width: 7,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            _statusText(status),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'running':
        return AppColors.info;
      case 'completed':
        return AppColors.success;
      case 'failed':
        return AppColors.error;
      case 'scheduled':
        return AppColors.warning;
      case 'cancelled':
        return AppColors.textSecondary;
      default:
        return AppColors.textTertiary;
    }
  }

  String _statusText(String status) {
    switch (status) {
      case 'idle':
        return 'Not executed yet';
      case 'running':
        return 'Running';
      case 'completed':
        return 'Last run completed';
      case 'failed':
        return 'Last run failed';
      case 'scheduled':
        return 'Scheduled';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status;
    }
  }

  Color _routineColor(String? hex) {
    if (hex == null || hex.trim().isEmpty) {
      return AppColors.primary;
    }

    var value = hex.trim().replaceFirst('#', '');

    if (value.length == 6) {
      value = 'FF$value';
    }

    final parsed = int.tryParse(value, radix: 16);

    return parsed == null ? AppColors.primary : Color(parsed);
  }

  IconData _routineIcon(String? key) {
    switch (key) {
      case 'sunrise':
        return Icons.wb_twilight_rounded;
      case 'moon':
        return Icons.nightlight_round;
      case 'book':
        return Icons.menu_book_rounded;
      case 'briefcase':
        return Icons.work_outline_rounded;
      case 'heart':
        return Icons.favorite_border_rounded;
      case 'shopping':
        return Icons.shopping_bag_outlined;
      case 'coffee':
        return Icons.coffee_rounded;
      case 'home':
        return Icons.home_outlined;
      case 'calendar':
        return Icons.calendar_month_outlined;
      default:
        return Icons.auto_awesome_rounded;
    }
  }

  String _capitalize(String value) {
    if (value.isEmpty) return value;

    return value
        .split('_')
        .map(
          (part) => part.isEmpty
          ? part
          : '${part[0].toUpperCase()}${part.substring(1)}',
    )
        .join(' ');
  }
}
