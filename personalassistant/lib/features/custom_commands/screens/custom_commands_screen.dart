import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/custom_command_model.dart';
import '../providers/custom_commands_provider.dart';
import 'add_command_screen.dart';

/// Main management screen for Kutty's local custom commands.
///
/// This screen only manages command definitions. It does not execute actions.
/// The command executor must independently re-check the trusted action
/// registry, Approved Apps access, Android permissions and confirmation rules.
class CustomCommandsScreen extends StatefulWidget {
  const CustomCommandsScreen({super.key});

  @override
  State<CustomCommandsScreen> createState() => _CustomCommandsScreenState();
}

class _CustomCommandsScreenState extends State<CustomCommandsScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _statusFilter = 'all';
  CustomCommandCategory? _categoryFilter;
  bool _showArchived = false;
  bool _didScheduleInitialLoad = false;
  final Set<String> _busyCommandIds = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didScheduleInitialLoad) return;

    _didScheduleInitialLoad = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CustomCommandsProvider>();
      if (!provider.isLoading && !provider.isLoaded) {
        provider.loadCommands();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // FILTERING
  // ---------------------------------------------------------------------------

  List<CustomCommandModel> _visibleCommands(
      CustomCommandsProvider provider,
      ) {
    final source = _showArchived
        ? provider.archivedCommandsList
        : provider.filteredCommands;

    Iterable<CustomCommandModel> result = source;

    if (_showArchived && provider.searchQuery.trim().isNotEmpty) {
      final query = CustomCommandModel.normalizePhrase(
        provider.searchQuery,
      );
      result = result.where((command) {
        final searchable = <String>[
          command.name,
          command.phrase,
          ...command.alternativePhrases,
          command.description,
          command.actionId,
          ...command.tags,
        ];
        return searchable.any(
              (value) => CustomCommandModel.normalizePhrase(value).contains(query),
        );
      });
    }

    if (!_showArchived) {
      switch (_statusFilter) {
        case 'enabled':
          result = result.where((command) => command.isEnabled);
          break;
        case 'disabled':
          result = result.where((command) => !command.isEnabled);
          break;
        case 'confirmation':
          result = result.where((command) => command.needsConfirmation);
          break;
      }
    }

    if (_categoryFilter != null) {
      result = result.where(
            (command) => command.category == _categoryFilter,
      );
    }

    final commands = result.toList(growable: false);
    commands.sort((a, b) {
      final dateComparison = b.updatedAt.compareTo(a.updatedAt);
      if (dateComparison != 0) return dateComparison;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return commands;
  }

  // ---------------------------------------------------------------------------
  // NAVIGATION
  // ---------------------------------------------------------------------------

  Future<void> _openAddCommand() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const AddCommandScreen(),
      ),
    );
    if (!mounted) return;
    await context.read<CustomCommandsProvider>().loadCommands();
  }

  Future<void> _openEditCommand(CustomCommandModel command) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddCommandScreen(command: command),
      ),
    );
    if (!mounted) return;
    await context.read<CustomCommandsProvider>().loadCommands();
  }

  // ---------------------------------------------------------------------------
  // SEARCH / REFRESH
  // ---------------------------------------------------------------------------

  void _onSearchChanged(String value) {
    context.read<CustomCommandsProvider>().searchCommands(value);
  }

  void _clearSearch() {
    _searchController.clear();
    context.read<CustomCommandsProvider>().clearSearch();
    setState(() {});
  }

  Future<void> _refresh() async {
    await context.read<CustomCommandsProvider>().loadCommands();
  }

  // ---------------------------------------------------------------------------
  // OPERATION HELPERS
  // ---------------------------------------------------------------------------

  Future<void> _runCommandOperation(
      CustomCommandModel command,
      Future<CustomCommandOperationResult<CustomCommandModel>> Function()
      operation, {
        required String successMessage,
      }) async {
    if (_busyCommandIds.contains(command.commandId)) return;

    setState(() => _busyCommandIds.add(command.commandId));
    try {
      final result = await operation();
      if (!mounted) return;
      _showMessage(result.isSuccess ? successMessage : result.message);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Something went wrong. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _busyCommandIds.remove(command.commandId));
      }
    }
  }

  Future<void> _toggleCommand(
      CustomCommandModel command,
      bool enabled,
      ) async {
    await _runCommandOperation(
      command,
          () => enabled
          ? context.read<CustomCommandsProvider>().enableCommand(
        command.commandId,
      )
          : context.read<CustomCommandsProvider>().disableCommand(
        command.commandId,
        reason: 'Disabled by user.',
      ),
      successMessage: enabled ? 'Command enabled.' : 'Command disabled.',
    );
  }

  Future<void> _toggleVoice(
      CustomCommandModel command,
      bool enabled,
      ) async {
    await _runCommandOperation(
      command,
          () => context.read<CustomCommandsProvider>().setVoiceEnabled(
        command.commandId,
        enabled,
      ),
      successMessage: enabled
          ? 'Voice trigger enabled.'
          : 'Voice trigger disabled.',
    );
  }

  Future<void> _toggleText(
      CustomCommandModel command,
      bool enabled,
      ) async {
    await _runCommandOperation(
      command,
          () => context.read<CustomCommandsProvider>().setTextEnabled(
        command.commandId,
        enabled,
      ),
      successMessage: enabled
          ? 'Text trigger enabled.'
          : 'Text trigger disabled.',
    );
  }

  Future<void> _toggleRoutine(
      CustomCommandModel command,
      bool allowed,
      ) async {
    await _runCommandOperation(
      command,
          () => context.read<CustomCommandsProvider>().setRoutineAllowed(
        command.commandId,
        allowed,
      ),
      successMessage: allowed
          ? 'Command can be used in routines.'
          : 'Command removed from routine use.',
    );
  }

  // ---------------------------------------------------------------------------
  // ARCHIVE / RESTORE / DELETE
  // ---------------------------------------------------------------------------

  Future<bool> _confirmAction({
    required String title,
    required String message,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(
          destructive ? Icons.warning_amber_rounded : Icons.info_outline,
          color: destructive ? colors.error : colors.primary,
          size: 30,
        ),
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            )
                : null,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _archiveCommand(CustomCommandModel command) async {
    final confirmed = await _confirmAction(
      title: 'Archive command?',
      message:
      '"${command.name}" will be disabled and moved to Archived. '
          'You can restore it later.',
      confirmLabel: 'Archive',
    );
    if (!confirmed || !mounted) return;

    await _runCommandOperation(
      command,
          () => context.read<CustomCommandsProvider>().archiveCommand(
        command.commandId,
      ),
      successMessage: 'Command archived.',
    );
  }

  Future<void> _restoreCommand(CustomCommandModel command) async {
    await _runCommandOperation(
      command,
          () => context.read<CustomCommandsProvider>().restoreCommand(
        command.commandId,
      ),
      successMessage:
      'Command restored. It remains disabled until you enable it.',
    );
  }

  Future<void> _deleteCommand(CustomCommandModel command) async {
    final confirmed = await _confirmAction(
      title: 'Permanently delete command?',
      message:
      'Are you sure you want to permanently delete "${command.name}"? '
          'This cannot be undone.',
      confirmLabel: 'Delete permanently',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final provider = context.read<CustomCommandsProvider>();
    final result = await provider.deleteCommand(command.commandId);
    if (!mounted) return;
    _showMessage(
      result.isSuccess ? 'Command permanently deleted.' : result.message,
    );
  }

  Future<void> _deleteAllCommands() async {
    final provider = context.read<CustomCommandsProvider>();
    if (provider.totalCommands == 0) return;

    final confirmed = await _confirmAction(
      title: 'Delete all custom commands?',
      message:
      'This permanently deletes all custom commands belonging to your '
          'current local account, including archived commands. '
          'This action cannot be undone.',
      confirmLabel: 'Delete all',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final result = await provider.deleteAllCommands();
    if (!mounted) return;

    _searchController.clear();
    provider.clearSearch();
    setState(() {
      _statusFilter = 'all';
      _categoryFilter = null;
      _showArchived = false;
    });
    _showMessage(
      result.isSuccess ? 'All custom commands deleted.' : result.message,
    );
  }

  void _showMessage(String message) {
    if (!mounted || message.trim().isEmpty) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CustomCommandsProvider>();
    final colors = Theme.of(context).colorScheme;
    final commands = _visibleCommands(provider);

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text(
          'Custom Commands',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: colors.surface,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Refresh commands',
            onPressed: provider.isLoading ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (provider.totalCommands > 0)
            PopupMenuButton<String>(
              tooltip: 'More options',
              onSelected: (value) {
                if (value == 'delete_all') _deleteAllCommands();
                if (value == 'archived') {
                  setState(() => _showArchived = !_showArchived);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'archived',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.archive_outlined),
                    title: Text(
                      _showArchived ? 'Show active commands' : 'View archived',
                    ),
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete_all',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_sweep_outlined),
                    title: Text('Delete all commands'),
                  ),
                ),
              ],
            ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: _showArchived
          ? null
          : FloatingActionButton.extended(
        onPressed: provider.isCreating ? null : _openAddCommand,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Add Command',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: _buildBody(provider, commands),
        ),
      ),
    );
  }

  Widget _buildBody(
      CustomCommandsProvider provider,
      List<CustomCommandModel> commands,
      ) {
    if (provider.isLoading && provider.commands.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.hasError && provider.commands.isEmpty) {
      return _buildErrorState(provider);
    }

    if (provider.commands.isEmpty) {
      return _buildEmptyState();
    }

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: _buildHeader(provider)),
        SliverToBoxAdapter(child: _buildSearchField()),
        SliverToBoxAdapter(child: _buildViewSelector(provider)),
        if (!_showArchived)
          SliverToBoxAdapter(child: _buildStatusFilters()),
        SliverToBoxAdapter(child: _buildCategoryFilter()),
        SliverToBoxAdapter(
          child: _buildResultsHeader(commands.length),
        ),
        if (provider.isLoading)
          const SliverToBoxAdapter(
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (commands.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _buildNoResultsState(),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 104),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                    (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 13),
                  child: _buildCommandCard(commands[index]),
                ),
                childCount: commands.length,
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // HEADER / STATISTICS
  // ---------------------------------------------------------------------------

  Widget _buildHeader(CustomCommandsProvider provider) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [colors.primary, colors.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Container(
                  height: 54,
                  width: 54,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.record_voice_over_rounded,
                    color: Colors.white,
                    size: 29,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Make Kutty yours',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'Create your own voice and text shortcuts for '
                            'trusted assistant actions.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  'Active',
                  (provider.enabledCommands + provider.disabledCommands)
                      .toString(),
                  Icons.dashboard_customize_outlined,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _buildStatCard(
                  'Enabled',
                  provider.enabledCommands.toString(),
                  Icons.check_circle_outline_rounded,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _buildStatCard(
                  'Archived',
                  provider.archivedCommands.toString(),
                  Icons.archive_outlined,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: colors.primary),
          const SizedBox(height: 9),
          Text(
            value,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SEARCH / VIEW / FILTERS
  // ---------------------------------------------------------------------------

  Widget _buildSearchField() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search commands, phrases, actions...',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
            tooltip: 'Clear search',
            onPressed: _clearSearch,
            icon: const Icon(Icons.close_rounded),
          )
              : null,
          filled: true,
          fillColor:
          colors.surfaceContainerHighest.withValues(alpha: 0.35),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(color: colors.outlineVariant),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(color: colors.outlineVariant),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(color: colors.primary, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _buildViewSelector(CustomCommandsProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 2),
      child: SegmentedButton<bool>(
        segments: [
          ButtonSegment<bool>(
            value: false,
            icon: const Icon(Icons.bolt_rounded),
            label: Text('Active (${provider.enabledCommands + provider.disabledCommands})'),
          ),
          ButtonSegment<bool>(
            value: true,
            icon: const Icon(Icons.archive_outlined),
            label: Text('Archived (${provider.archivedCommands})'),
          ),
        ],
        selected: {_showArchived},
        onSelectionChanged: (selection) {
          setState(() {
            _showArchived = selection.first;
            _statusFilter = 'all';
          });
        },
      ),
    );
  }

  Widget _buildStatusFilters() {
    const filters = <(String, String)>[
      ('all', 'All'),
      ('enabled', 'Enabled'),
      ('disabled', 'Disabled'),
      ('confirmation', 'Needs confirmation'),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 5),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: filters.map((filter) {
            final selected = _statusFilter == filter.$1;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(filter.$2),
                selected: selected,
                onSelected: (_) {
                  setState(() => _statusFilter = filter.$1);
                },
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCategoryFilter() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
      child: DropdownButtonFormField<CustomCommandCategory?>(
        value: _categoryFilter,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Filter by category',
          prefixIcon: const Icon(Icons.category_outlined),
          filled: true,
          fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.3),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: colors.outlineVariant),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: colors.outlineVariant),
          ),
        ),
        items: [
          const DropdownMenuItem<CustomCommandCategory?>(
            value: null,
            child: Text('All categories'),
          ),
          ...CustomCommandCategory.values.map(
                (category) => DropdownMenuItem<CustomCommandCategory?>(
              value: category,
              child: Text(_categoryLabel(category)),
            ),
          ),
        ],
        onChanged: (value) => setState(() => _categoryFilter = value),
      ),
    );
  }

  Widget _buildResultsHeader(int count) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Row(
        children: [
          Text(
            _showArchived ? 'Archived commands' : 'Your commands',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          Text(
            '$count found',
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // COMMAND CARD
  // ---------------------------------------------------------------------------

  Widget _buildCommandCard(CustomCommandModel command) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final archived = command.isArchived;
    final busy = _busyCommandIds.contains(command.commandId);

    return Opacity(
      opacity: archived ? 0.92 : 1,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.7),
          ),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: 0.035),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 45,
                    width: 45,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      _categoryIcon(command.category),
                      color: colors.primary,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          command.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          command.actionId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    enabled: !busy,
                    tooltip: 'Command options',
                    onSelected: (value) {
                      switch (value) {
                        case 'edit':
                          _openEditCommand(command);
                          break;
                        case 'archive':
                          _archiveCommand(command);
                          break;
                        case 'restore':
                          _restoreCommand(command);
                          break;
                        case 'delete':
                          _deleteCommand(command);
                          break;
                      }
                    },
                    itemBuilder: (_) => [
                      if (!archived)
                        const PopupMenuItem(
                          value: 'edit',
                          child: ListTile(
                            leading: Icon(Icons.edit_outlined),
                            title: Text('Edit'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      if (!archived)
                        const PopupMenuItem(
                          value: 'archive',
                          child: ListTile(
                            leading: Icon(Icons.archive_outlined),
                            title: Text('Archive'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      if (archived)
                        const PopupMenuItem(
                          value: 'restore',
                          child: ListTile(
                            leading: Icon(Icons.unarchive_outlined),
                            title: Text('Restore'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          leading: Icon(Icons.delete_forever_outlined),
                          title: Text('Delete permanently'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildPhrasePanel(command),
              if (command.alternativePhrases.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  '${command.alternativePhrases.length} alternative '
                      'phrase${command.alternativePhrases.length == 1 ? '' : 's'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              if (command.description.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  command.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _buildTag(
                    _categoryLabel(command.category),
                    colors.primaryContainer,
                    colors.onPrimaryContainer,
                  ),
                  _buildRiskTag(command.risk),
                  if (command.needsConfirmation)
                    _buildTag(
                      'Confirmation required',
                      colors.tertiaryContainer,
                      colors.onTertiaryContainer,
                    ),
                  if (command.requiredPermissions.isNotEmpty)
                    _buildTag(
                      '${command.requiredPermissions.length} permission'
                          '${command.requiredPermissions.length == 1 ? '' : 's'}',
                      colors.surfaceContainerHighest,
                      colors.onSurfaceVariant,
                    ),
                  if (command.allowInRoutines)
                    _buildTag(
                      'Routine allowed',
                      colors.secondaryContainer,
                      colors.onSecondaryContainer,
                    ),
                  if (archived)
                    _buildTag(
                      'Archived',
                      colors.surfaceContainerHighest,
                      colors.onSurfaceVariant,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(
                color: colors.outlineVariant.withValues(alpha: 0.6),
                height: 1,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.bar_chart_rounded,
                    size: 17,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '${command.usageCount} successful uses',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (busy)
                    const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Text(
                      archived
                          ? 'Archived'
                          : command.isEnabled
                          ? 'Enabled'
                          : 'Disabled',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: command.isEnabled && !archived
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  if (!archived) ...[
                    const SizedBox(width: 4),
                    Switch.adaptive(
                      value: command.isEnabled,
                      onChanged: busy
                          ? null
                          : (value) => _toggleCommand(command, value),
                    ),
                  ],
                ],
              ),
              if (!archived) ...[
                const SizedBox(height: 5),
                _buildCapabilityControls(command, busy),
              ] else ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => _restoreCommand(command),
                    icon: const Icon(Icons.unarchive_outlined),
                    label: const Text('Restore command'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhrasePanel(CustomCommandModel command) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.record_voice_over_outlined,
            size: 18,
            color: colors.primary,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Main trigger phrase',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '"${command.phrase}"',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilityControls(
      CustomCommandModel command,
      bool busy,
      ) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildMiniToggle(
                icon: Icons.mic_none_rounded,
                label: 'Voice',
                value: command.voiceEnabled,
                onChanged: busy ? null : (value) => _toggleVoice(command, value),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildMiniToggle(
                icon: Icons.keyboard_alt_outlined,
                label: 'Text',
                value: command.textEnabled,
                onChanged: busy ? null : (value) => _toggleText(command, value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: command.allowInRoutines,
          onChanged: busy
              ? null
              : (value) => _toggleRoutine(command, value),
          title: const Text(
            'Allow in routines',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Let routines use this command',
            style: TextStyle(
              fontSize: 11,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: busy ? null : () => _openEditCommand(command),
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: const Text('Edit command'),
          ),
        ),
      ],
    );
  }

  Widget _buildMiniToggle({
    required IconData icon,
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 17,
            color: value ? colors.primary : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: value ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
          ),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }

  Widget _buildTag(String label, Color background, Color foreground) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildRiskTag(CustomCommandRisk risk) {
    final colors = Theme.of(context).colorScheme;
    switch (risk) {
      case CustomCommandRisk.low:
        return _buildTag(
          'Low risk',
          colors.surfaceContainerHighest,
          colors.onSurfaceVariant,
        );
      case CustomCommandRisk.medium:
        return _buildTag(
          'Medium risk',
          colors.secondaryContainer,
          colors.onSecondaryContainer,
        );
      case CustomCommandRisk.high:
        return _buildTag(
          'High risk',
          colors.errorContainer,
          colors.onErrorContainer,
        );
      case CustomCommandRisk.critical:
        return _buildTag('Critical risk', colors.error, colors.onError);
    }
  }

  // ---------------------------------------------------------------------------
  // EMPTY / ERROR STATES
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState() {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 105,
                    width: 105,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.record_voice_over_rounded,
                      size: 48,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'No custom commands yet',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    'Create your first custom command and teach Kutty '
                        'your own voice or text phrase.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _openAddCommand,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Create first command'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoResultsState() {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _showArchived
                  ? Icons.archive_outlined
                  : Icons.search_off_rounded,
              size: 52,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              _showArchived
                  ? 'No archived commands'
                  : 'No matching commands',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _showArchived
                  ? 'Commands you archive will appear here.'
                  : 'Try another search or change your filters.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            TextButton(
              onPressed: () {
                _clearSearch();
                setState(() {
                  _statusFilter = 'all';
                  _categoryFilter = null;
                });
              },
              child: const Text('Clear filters'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(CustomCommandsProvider provider) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: colors.error,
              size: 48,
            ),
            const SizedBox(height: 12),
            const Text(
              'Unable to load commands',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 7),
            Text(
              provider.errorMessage ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 15),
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

  // ---------------------------------------------------------------------------
  // CATEGORY LABELS / ICONS
  // ---------------------------------------------------------------------------

  String _categoryLabel(CustomCommandCategory category) {
    switch (category) {
      case CustomCommandCategory.apps:
        return 'Apps';
      case CustomCommandCategory.communication:
        return 'Communication';
      case CustomCommandCategory.organizer:
        return 'Organizer';
      case CustomCommandCategory.deviceControls:
        return 'Device Controls';
      case CustomCommandCategory.routines:
        return 'Routines';
      case CustomCommandCategory.navigation:
        return 'Navigation';
      case CustomCommandCategory.general:
        return 'General';
    }
  }

  IconData _categoryIcon(CustomCommandCategory category) {
    switch (category) {
      case CustomCommandCategory.apps:
        return Icons.apps_rounded;
      case CustomCommandCategory.communication:
        return Icons.forum_outlined;
      case CustomCommandCategory.organizer:
        return Icons.event_note_rounded;
      case CustomCommandCategory.deviceControls:
        return Icons.devices_rounded;
      case CustomCommandCategory.routines:
        return Icons.auto_awesome_motion_rounded;
      case CustomCommandCategory.navigation:
        return Icons.navigation_rounded;
      case CustomCommandCategory.general:
        return Icons.bolt_rounded;
    }
  }
}
