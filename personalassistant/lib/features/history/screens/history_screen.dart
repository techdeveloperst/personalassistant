import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/history_provider.dart';
import 'command_history_screen.dart';

/// Displays the current local user's activity records loaded by HistoryProvider
/// from the Drift-backed HistoryService.
class HistoryScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final VoidCallback? onOpenCommandHistory;
  final VoidCallback? onOpenSettings;

  const HistoryScreen({
    super.key,
    this.onBack,
    this.onOpenCommandHistory,
    this.onOpenSettings,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const Color _primary = Color(0xFF7655D9);
  static const Color _background = Color(0xFFF8F7FC);
  static const Color _surface = Colors.white;
  static const Color _textPrimary = Color(0xFF242139);
  static const Color _textSecondary = Color(0xFF858198);
  static const Color _border = Color(0xFFECE9F3);
  static const Color _success = Color(0xFF269B70);
  static const Color _danger = Color(0xFFE45D68);
  static const Color _warning = Color(0xFFE6A23C);

  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<HistoryProvider>();
      if (!provider.isInitialized) {
        provider.initialize();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _goBack() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.maybePop(context);
    }
  }

  Future<void> _refresh() =>
      context.read<HistoryProvider>().refreshHistory();

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? _danger : _success,
        ),
      );
  }

  Future<void> _confirmClearHistory() async {
    final provider = context.read<HistoryProvider>();
    if (!provider.hasItems) {
      _showMessage('There is no history to clear.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear all history?'),
        content: const Text(
          'This hides this user’s saved activity history from the Activity History '
              'screens. Your account, notes, tasks, alarms and reminders are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear history'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final result = await provider.clearHistory();
    if (!mounted) return;
    _showMessage(result.message, isError: result.isFailure);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Consumer<HistoryProvider>(
          builder: (context, provider, _) {
            return Column(
              children: [
                _buildHeader(provider),
                Expanded(child: _buildBody(provider)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(HistoryProvider provider) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
      decoration: const BoxDecoration(
        color: _surface,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          _iconButton(Icons.arrow_back_rounded, _goBack),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Activity History',
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Your activity with Kutty',
                  style: TextStyle(color: _textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          _iconButton(Icons.refresh_rounded, _refresh),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'clear') {
                _confirmClearHistory();
              } else if (value == 'commands') {
                if (widget.onOpenCommandHistory != null) {
                  widget.onOpenCommandHistory!();
                } else {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CommandHistoryScreen(),
                    ),
                  );
                }
              } else if (value == 'settings') {
                widget.onOpenSettings?.call();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'commands',
                child: Text('Command history'),
              ),
              PopupMenuItem(
                value: 'clear',
                enabled: provider.hasItems,
                child: const Text(
                  'Clear all history',
                  style: TextStyle(color: _danger),
                ),
              ),
              if (widget.onOpenSettings != null)
                const PopupMenuItem(
                  value: 'settings',
                  child: Text('History settings'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _iconButton(IconData icon, VoidCallback onTap) {
    return Material(
      color: _background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: _textPrimary, size: 20),
        ),
      ),
    );
  }

  Widget _buildBody(HistoryProvider provider) {
    if (provider.isLoading && !provider.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: _primary),
      );
    }

    if (provider.hasError && !provider.hasItems) {
      return _errorState(provider);
    }

    return RefreshIndicator(
      color: _primary,
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _summarySection(provider)),
          SliverToBoxAdapter(child: _searchAndFilters(provider)),
          if (provider.isRefreshing)
            const SliverToBoxAdapter(
              child: LinearProgressIndicator(
                minHeight: 2,
                color: _primary,
              ),
            ),
          if (provider.items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _emptyState(provider),
            )
          else ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                      (context, index) {
                    final entries = provider.items;
                    if (index >= entries.length) return null;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: _historyCard(entries[index]),
                    );
                  },
                  childCount: provider.items.length,
                ),
              ),
            ),
            if (provider.hasMore)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
                  child: OutlinedButton.icon(
                    onPressed: provider.isLoadingMore
                        ? null
                        : provider.loadMore,
                    icon: provider.isLoadingMore
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : const Icon(Icons.expand_more_rounded),
                    label: Text(
                      provider.isLoadingMore ? 'Loading…' : 'Load more',
                    ),
                  ),
                ),
              ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 18)),
        ],
      ),
    );
  }

  Widget _summarySection(HistoryProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF7655D9), Color(0xFF9C7DEB)],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your activity timeline',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '${provider.totalActivities} activities recorded with Kutty',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.86),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                _summaryValue('Successful', provider.successfulActivities),
                _summaryValue('Failed', provider.failedActivities),
                _summaryValue('Pending', provider.pendingActivities),
                _summaryValue('Cancelled', provider.cancelledActivities),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryValue(String label, int value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.82),
              fontSize: 9,
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchAndFilters(HistoryProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _searchController,
            onChanged: provider.searchHistory,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search activities…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                onPressed: () {
                  _searchController.clear();
                  provider.searchHistory('');
                  setState(() {});
                },
                icon: const Icon(Icons.close_rounded),
              ),
              filled: true,
              fillColor: _surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _border),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _dropdown<HistoryActivityType?>(
                  label: 'Activity',
                  value: provider.filter.activityType,
                  items: [
                    const DropdownMenuItem<HistoryActivityType?>(
                      value: null,
                      child: Text('All activities'),
                    ),
                    ...HistoryActivityType.values.map(
                          (type) => DropdownMenuItem<HistoryActivityType?>(
                        value: type,
                        child: Text(_typeLabel(type)),
                      ),
                    ),
                  ],
                  onChanged: provider.filterByType,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _dropdown<HistoryResultStatus>(
                  label: 'Status',
                  value: provider.filter.resultStatus,
                  items: HistoryResultStatus.values
                      .map(
                        (status) => DropdownMenuItem(
                      value: status,
                      child: Text(_statusLabel(status)),
                    ),
                  )
                      .toList(),
                  onChanged: provider.filterByStatus,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _dropdown<HistoryDateFilter>(
                  label: 'Date',
                  value: provider.filter.dateFilter,
                  items: HistoryDateFilter.values
                      .map(
                        (date) => DropdownMenuItem(
                      value: date,
                      child: Text(_dateLabel(date)),
                    ),
                  )
                      .toList(),
                  onChanged: (date) async {
                    if (date == HistoryDateFilter.custom) {
                      final range = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now().add(
                          const Duration(days: 365),
                        ),
                      );
                      if (range != null && mounted) {
                        provider.filterByDate(
                          date,
                          startDate: range.start,
                          endDate: range.end,
                        );
                      }
                    } else {
                      provider.filterByDate(date);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _dropdown<HistorySortOrder>(
                  label: 'Sort',
                  value: provider.filter.sortOrder,
                  items: const [
                    DropdownMenuItem(
                      value: HistorySortOrder.newestFirst,
                      child: Text('Newest first'),
                    ),
                    DropdownMenuItem(
                      value: HistorySortOrder.oldestFirst,
                      child: Text('Oldest first'),
                    ),
                  ],
                  onChanged: provider.setSortOrder,
                ),
              ),
            ],
          ),
          if (provider.hasActiveFilters)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () {
                  _searchController.clear();
                  provider.clearFilters();
                  setState(() {});
                },
                icon: const Icon(Icons.filter_alt_off_rounded, size: 17),
                label: const Text('Clear filters'),
              ),
            ),
          if (provider.errorMessage != null && provider.hasItems)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                provider.errorMessage!,
                style: const TextStyle(color: _danger, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _dropdown<T>({
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T> onChanged,
  }) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: _surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 11,
          vertical: 9,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: _border),
        ),
      ),
      items: items,
      onChanged: (next) {
        if (next != null) onChanged(next);
      },
    );
  }

  Widget _historyCard(HistoryItem item) {
    final config = _activityConfig(item.type);
    final statusColor = _statusColor(item.status);

    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Row(
          children: [
            Container(
              height: 43,
              width: 43,
              decoration: BoxDecoration(
                color: config.$2.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(config.$1, color: config.$2, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (item.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    '${_typeLabel(item.type)}  •  ${_formatDateTime(item.createdAt)}',
                    style: const TextStyle(
                      color: _textSecondary,
                      fontSize: 10,
                    ),
                  ),
                  if ((item.resultMessage ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.resultMessage!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _statusLabel(item.status),
                style: TextStyle(
                  color: statusColor,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(HistoryProvider provider) {
    final filtered = provider.hasActiveFilters;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              filtered ? Icons.search_off_rounded : Icons.history_rounded,
              size: 54,
              color: _primary,
            ),
            const SizedBox(height: 14),
            Text(
              filtered ? 'No matching activities' : 'No activity yet',
              style: const TextStyle(
                color: _textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              filtered
                  ? 'Try changing your search or filters.'
                  : 'Your commands, app launches, reminders and other activities will appear here.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _textSecondary,
                fontSize: 12,
                height: 1.5,
              ),
            ),
            if (filtered) ...[
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () {
                  _searchController.clear();
                  provider.clearFilters();
                  setState(() {});
                },
                child: const Text('Clear filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _errorState(HistoryProvider provider) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 52, color: _danger),
            const SizedBox(height: 14),
            const Text(
              'Unable to load history',
              style: TextStyle(
                color: _textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              provider.errorMessage ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: provider.loadHistory,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
              style: FilledButton.styleFrom(backgroundColor: _primary),
            ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(HistoryResultStatus status) {
    switch (status) {
      case HistoryResultStatus.successful:
        return _success;
      case HistoryResultStatus.failed:
        return _danger;
      case HistoryResultStatus.pending:
        return _warning;
      case HistoryResultStatus.cancelled:
        return _textSecondary;
      case HistoryResultStatus.all:
        return _primary;
    }
  }

  (IconData, Color) _activityConfig(HistoryActivityType type) {
    switch (type) {
      case HistoryActivityType.voiceCommand:
        return (Icons.mic_none_rounded, _primary);
      case HistoryActivityType.appLaunch:
        return (Icons.apps_rounded, const Color(0xFF5E83C9));
      case HistoryActivityType.call:
        return (Icons.call_rounded, _success);
      case HistoryActivityType.message:
        return (Icons.message_outlined, const Color(0xFF2E9A9A));
      case HistoryActivityType.alarm:
        return (Icons.alarm_rounded, _warning);
      case HistoryActivityType.reminder:
        return (Icons.notifications_active_outlined, _primary);
      case HistoryActivityType.timer:
        return (Icons.timer_outlined, _warning);
      case HistoryActivityType.note:
        return (Icons.note_alt_outlined, const Color(0xFFB77B49));
      case HistoryActivityType.task:
        return (Icons.task_alt_rounded, _success);
      case HistoryActivityType.routine:
        return (Icons.auto_awesome_rounded, _primary);
      case HistoryActivityType.bluetooth:
        return (Icons.bluetooth_rounded, const Color(0xFF4777C9));
      case HistoryActivityType.wifi:
        return (Icons.wifi_rounded, const Color(0xFF4777C9));
      case HistoryActivityType.flashlight:
        return (Icons.flashlight_on_rounded, _warning);
      case HistoryActivityType.doNotDisturb:
        return (Icons.do_not_disturb_on_rounded, _danger);
      case HistoryActivityType.volume:
        return (Icons.volume_up_rounded, _primary);
      case HistoryActivityType.brightness:
        return (Icons.brightness_6_rounded, _warning);
      case HistoryActivityType.other:
        return (Icons.history_rounded, _textSecondary);
    }
  }

  String _typeLabel(HistoryActivityType type) {
    switch (type) {
      case HistoryActivityType.voiceCommand: return 'Voice command';
      case HistoryActivityType.appLaunch: return 'App launch';
      case HistoryActivityType.call: return 'Call';
      case HistoryActivityType.message: return 'Message';
      case HistoryActivityType.alarm: return 'Alarm';
      case HistoryActivityType.reminder: return 'Reminder';
      case HistoryActivityType.timer: return 'Timer';
      case HistoryActivityType.note: return 'Note';
      case HistoryActivityType.task: return 'Task';
      case HistoryActivityType.routine: return 'Routine';
      case HistoryActivityType.bluetooth: return 'Bluetooth';
      case HistoryActivityType.wifi: return 'Wi-Fi';
      case HistoryActivityType.flashlight: return 'Flashlight';
      case HistoryActivityType.doNotDisturb: return 'Do Not Disturb';
      case HistoryActivityType.volume: return 'Volume';
      case HistoryActivityType.brightness: return 'Brightness';
      case HistoryActivityType.other: return 'Other';
    }
  }

  String _statusLabel(HistoryResultStatus status) {
    switch (status) {
      case HistoryResultStatus.all: return 'All';
      case HistoryResultStatus.successful: return 'Success';
      case HistoryResultStatus.failed: return 'Failed';
      case HistoryResultStatus.pending: return 'Pending';
      case HistoryResultStatus.cancelled: return 'Cancelled';
    }
  }

  String _dateLabel(HistoryDateFilter filter) {
    switch (filter) {
      case HistoryDateFilter.all: return 'Any time';
      case HistoryDateFilter.today: return 'Today';
      case HistoryDateFilter.yesterday: return 'Yesterday';
      case HistoryDateFilter.last7Days: return 'Last 7 days';
      case HistoryDateFilter.last30Days: return 'Last 30 days';
      case HistoryDateFilter.custom: return 'Custom range';
    }
  }

  String _formatDateTime(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';
    return '${date.day}/${date.month}/${date.year}  $hour:$minute $period';
  }
}
