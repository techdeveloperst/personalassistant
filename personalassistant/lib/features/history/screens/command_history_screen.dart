import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/history_provider.dart';

class CommandHistoryScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const CommandHistoryScreen({
    super.key,
    this.onBack,
  });

  @override
  State<CommandHistoryScreen> createState() =>
      _CommandHistoryScreenState();
}

class _CommandHistoryScreenState
    extends State<CommandHistoryScreen> {
  static const Color _primary = Color(0xFF7655D9);
  static const Color _secondary = Color(0xFF9A7BEF);
  static const Color _background = Color(0xFFF8F7FC);
  static const Color _surface = Colors.white;
  static const Color _textPrimary = Color(0xFF242139);
  static const Color _textSecondary = Color(0xFF858198);
  static const Color _border = Color(0xFFECE9F3);
  static const Color _success = Color(0xFF269B70);
  static const Color _danger = Color(0xFFE45D68);
  static const Color _warning = Color(0xFFE6A23C);

  late final TextEditingController _searchController;
  final ScrollController _scrollController = ScrollController();

  bool _showSearch = false;
  bool _isClearing = false;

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

    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  // ===========================================================================
  // PAGINATION
  // ===========================================================================

  void _onScroll() {
    if (!_scrollController.hasClients) return;

    final position = _scrollController.position;

    if (position.pixels >= position.maxScrollExtent - 250) {
      context.read<HistoryProvider>().loadMore();
    }
  }

  // ===========================================================================
  // SEARCH
  // ===========================================================================

  void _onSearchChanged(String value) {
    context.read<HistoryProvider>().searchHistory(value);
  }

  // ===========================================================================
  // REFRESH
  // ===========================================================================

  Future<void> _refresh() async {
    await context.read<HistoryProvider>().refreshHistory();
  }

  // ===========================================================================
  // DELETE SINGLE ITEM
  // ===========================================================================

  Future<void> _confirmDelete(HistoryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Delete activity?',
            style: TextStyle(
              color: _textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            'Are you sure you want to delete "${item.title}" from your history?',
            style: const TextStyle(
              color: _textSecondary,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: _textSecondary),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _danger,
              ),
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final result = await context
        .read<HistoryProvider>()
        .deleteHistory(item.id);

    if (!mounted) return;

    _showMessage(
      result.message,
      isError: result.isFailure,
    );
  }

  // ===========================================================================
  // CLEAR ALL HISTORY
  // ===========================================================================

  Future<void> _confirmClearHistory() async {
    final provider = context.read<HistoryProvider>();

    if (!provider.hasItems || _isClearing) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Clear all history?',
            style: TextStyle(
              color: _textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: const Text(
            'This hides all saved command and activity history from the Activity History screens. Your account and other saved data are not affected.',
            style: TextStyle(
              color: _textSecondary,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: _textSecondary),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _danger,
              ),
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: const Text('Clear history'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isClearing = true);

    final result = await context
        .read<HistoryProvider>()
        .clearHistory();

    if (!mounted) return;

    setState(() => _isClearing = false);

    _showMessage(
      result.message,
      isError: result.isFailure,
    );
  }

  // ===========================================================================
  // MESSAGE
  // ===========================================================================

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
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? _danger : _success,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  // ===========================================================================
  // FILTER BOTTOM SHEET
  // ===========================================================================

  Future<void> _openFilterSheet() async {
    final provider = context.read<HistoryProvider>();

    var selectedType = provider.filter.activityType;
    var selectedStatus = provider.filter.resultStatus;
    var selectedDate = provider.filter.dateFilter;
    var selectedSort = provider.filter.sortOrder;

    DateTime? startDate = provider.filter.customStartDate;
    DateTime? endDate = provider.filter.customEndDate;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(26),
        ),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Filter history',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: _textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () =>
                                Navigator.pop(sheetContext),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),

                      const SizedBox(height: 20),

                      _filterHeading('Activity type'),

                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _filterChoice(
                            label: 'All',
                            selected: selectedType == null,
                            onTap: () {
                              setSheetState(
                                    () => selectedType = null,
                              );
                            },
                          ),
                          ...HistoryActivityType.values.map((type) {
                            return _filterChoice(
                              label: _activityLabel(type),
                              selected: selectedType == type,
                              onTap: () {
                                setSheetState(
                                      () => selectedType = type,
                                );
                              },
                            );
                          }),
                        ],
                      ),

                      const SizedBox(height: 22),

                      _filterHeading('Result status'),

                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: HistoryResultStatus.values.map((status) {
                          return _filterChoice(
                            label: _statusLabel(status),
                            selected: selectedStatus == status,
                            onTap: () {
                              setSheetState(
                                    () => selectedStatus = status,
                              );
                            },
                          );
                        }).toList(),
                      ),

                      const SizedBox(height: 22),

                      _filterHeading('Date range'),

                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: HistoryDateFilter.values.map((date) {
                          return _filterChoice(
                            label: _dateLabel(date),
                            selected: selectedDate == date,
                            onTap: () {
                              setSheetState(() {
                                selectedDate = date;
                                if (date != HistoryDateFilter.custom) {
                                  startDate = null;
                                  endDate = null;
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),

                      if (selectedDate == HistoryDateFilter.custom) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: sheetContext,
                                    initialDate: startDate ?? DateTime.now(),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime.now(),
                                  );

                                  if (picked != null) {
                                    setSheetState(
                                          () => startDate = picked,
                                    );
                                  }
                                },
                                icon: const Icon(Icons.calendar_today),
                                label: Text(
                                  startDate == null
                                      ? 'Start date'
                                      : _formatDate(startDate!),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: sheetContext,
                                    initialDate: endDate ?? DateTime.now(),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime.now(),
                                  );

                                  if (picked != null) {
                                    setSheetState(
                                          () => endDate = picked,
                                    );
                                  }
                                },
                                icon: const Icon(Icons.event),
                                label: Text(
                                  endDate == null
                                      ? 'End date'
                                      : _formatDate(endDate!),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 22),

                      _filterHeading('Sort order'),

                      Wrap(
                        spacing: 8,
                        children: [
                          _filterChoice(
                            label: 'Newest first',
                            selected:
                            selectedSort == HistorySortOrder.newestFirst,
                            onTap: () {
                              setSheetState(
                                    () => selectedSort =
                                    HistorySortOrder.newestFirst,
                              );
                            },
                          ),
                          _filterChoice(
                            label: 'Oldest first',
                            selected:
                            selectedSort == HistorySortOrder.oldestFirst,
                            onTap: () {
                              setSheetState(
                                    () => selectedSort =
                                    HistorySortOrder.oldestFirst,
                              );
                            },
                          ),
                        ],
                      ),

                      const SizedBox(height: 26),

                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                provider.clearFilters();
                              },
                              child: const Text('Reset filters'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: _primary,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () async {
                                Navigator.pop(sheetContext);

                                if (selectedDate ==
                                    HistoryDateFilter.custom) {
                                  if (startDate == null ||
                                      endDate == null) {
                                    _showMessage(
                                      'Select both custom dates.',
                                      isError: true,
                                    );
                                    return;
                                  }
                                }

                                await provider.updateFilter(
                                  HistoryFilter(
                                    searchQuery:
                                    provider.filter.searchQuery,
                                    activityType: selectedType,
                                    resultStatus: selectedStatus,
                                    dateFilter: selectedDate,
                                    customStartDate: startDate,
                                    customEndDate: endDate,
                                    sortOrder: selectedSort,
                                  ),
                                );
                              },
                              child: const Text('Apply filters'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _filterHeading(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: _textPrimary,
        ),
      ),
    );
  }

  Widget _filterChoice({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: _primary.withValues(alpha: 0.13),
      backgroundColor: _background,
      labelStyle: TextStyle(
        color: selected ? _primary : _textSecondary,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        fontSize: 12,
      ),
      side: BorderSide(
        color: selected ? _primary : _border,
      ),
      showCheckmark: false,
    );
  }

  // ===========================================================================
  // DETAILS BOTTOM SHEET
  // ===========================================================================

  Future<void> _showDetails(HistoryItem item) async {
    final provider = context.read<HistoryProvider>();

    final details = await provider.selectHistoryItem(item.id);

    if (!mounted || details == null) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(26),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      height: 4,
                      width: 42,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),

                  Row(
                    children: [
                      _activityIcon(details.type, size: 48),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              details.title,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: _textPrimary,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              _activityLabel(details.type),
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _statusBadge(details.status),
                    ],
                  ),

                  const SizedBox(height: 24),

                  _detailRow(
                    'Date',
                    _formatDate(details.createdAt),
                  ),

                  _detailRow(
                    'Time',
                    _formatTime(details.createdAt),
                  ),

                  if (details.completedAt != null)
                    _detailRow(
                      'Completed',
                      _formatDateTime(details.completedAt!),
                    ),

                  if (details.applicationName != null)
                    _detailRow(
                      'Application',
                      details.applicationName!,
                    ),

                  if (details.commandText != null)
                    _detailRow(
                      'Command',
                      details.commandText!,
                    ),

                  if (details.description.isNotEmpty)
                    _detailRow(
                      'Description',
                      details.description,
                    ),

                  if (details.resultMessage != null)
                    _detailRow(
                      'Result',
                      details.resultMessage!,
                    ),

                  if (details.errorMessage != null)
                    _detailRow(
                      'Error',
                      details.errorMessage!,
                      valueColor: _danger,
                    ),

                  if (details.duration != null)
                    _detailRow(
                      'Duration',
                      _formatDuration(details.duration!),
                    ),

                  const SizedBox(height: 22),

                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _confirmDelete(details);
                      },
                      icon: const Icon(
                        Icons.delete_outline,
                        color: _danger,
                      ),
                      label: const Text(
                        'Delete activity',
                        style: TextStyle(color: _danger),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    provider.clearSelectedItem();
  }

  Widget _detailRow(
      String label,
      String value, {
        Color valueColor = _textPrimary,
      }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: _textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: valueColor,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // MAIN BUILD
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Consumer<HistoryProvider>(
          builder: (context, provider, child) {
            return Column(
              children: [
                _buildHeader(provider),
                Expanded(
                  child: _buildBody(provider),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ===========================================================================
  // HEADER
  // ===========================================================================

  Widget _buildHeader(HistoryProvider provider) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      decoration: const BoxDecoration(
        color: _surface,
        border: Border(
          bottom: BorderSide(color: _border),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _iconButton(
                icon: Icons.arrow_back_rounded,
                onTap: () {
                  if (widget.onBack != null) {
                    widget.onBack!();
                  } else {
                    Navigator.maybePop(context);
                  }
                },
              ),

              const SizedBox(width: 13),

              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Command History',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Your activities with Kutty',
                      style: TextStyle(
                        fontSize: 12,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),

              _iconButton(
                icon: _showSearch
                    ? Icons.close_rounded
                    : Icons.search_rounded,
                onTap: () {
                  setState(() {
                    _showSearch = !_showSearch;

                    if (!_showSearch) {
                      _searchController.clear();
                    }
                  });

                  if (!_showSearch) {
                    provider.searchHistory('');
                  }
                },
              ),

              const SizedBox(width: 8),

              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: _textPrimary,
                ),
                color: _surface,
                onSelected: (value) {
                  if (value == 'clear') {
                    _confirmClearHistory();
                  } else if (value == 'refresh') {
                    _refresh();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'refresh',
                    child: Row(
                      children: [
                        Icon(Icons.refresh_rounded, size: 19),
                        SizedBox(width: 10),
                        Text('Refresh'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'clear',
                    enabled: provider.hasItems && !_isClearing,
                    child: const Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 19,
                          color: _danger,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Clear all history',
                          style: TextStyle(color: _danger),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          if (_showSearch) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              style: const TextStyle(
                color: _textPrimary,
                fontSize: 14,
              ),
              decoration: InputDecoration(
                hintText: 'Search commands and activities...',
                hintStyle: const TextStyle(
                  color: _textSecondary,
                  fontSize: 13,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: _primary,
                ),
                suffixIcon: IconButton(
                  onPressed: () {
                    _searchController.clear();
                    provider.searchHistory('');
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
                filled: true,
                fillColor: _background,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 13,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],

          const SizedBox(height: 15),

          Row(
            children: [
              Expanded(
                child: Text(
                  '${provider.totalActivities} recorded activities',
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _openFilterSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: provider.hasActiveFilters
                          ? _primary.withValues(alpha: 0.12)
                          : _background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: provider.hasActiveFilters
                            ? _primary.withValues(alpha: 0.35)
                            : _border,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.tune_rounded,
                          size: 16,
                          color: _primary,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'Filters',
                          style: TextStyle(
                            color: _primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        if (provider.hasActiveFilters) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.circle,
                            size: 6,
                            color: _primary,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // BODY
  // ===========================================================================

  Widget _buildBody(HistoryProvider provider) {
    if (provider.isLoading && !provider.hasItems) {
      return const Center(
        child: CircularProgressIndicator(color: _primary),
      );
    }

    if (provider.hasError && !provider.hasItems) {
      return _buildErrorState(provider);
    }

    if (provider.isEmpty) {
      return _buildEmptyState(provider);
    }

    return RefreshIndicator(
      color: _primary,
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _buildSummary(provider),
          ),

          if (provider.hasActiveFilters)
            SliverToBoxAdapter(
              child: _buildActiveFilters(provider),
            ),

          ..._buildHistoryGroups(provider),

          SliverToBoxAdapter(
            child: _buildPaginationFooter(provider),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // ERROR STATE
  // ===========================================================================

  Widget _buildErrorState(HistoryProvider provider) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _emptyIcon(Icons.error_outline_rounded),
            const SizedBox(height: 18),
            const Text(
              'Unable to load history',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              provider.errorMessage ??
                  'Something went wrong. Please try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
              ),
              onPressed: provider.loadHistory,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // EMPTY STATE
  // ===========================================================================

  Widget _buildEmptyState(HistoryProvider provider) {
    final filtered = provider.hasActiveFilters;

    return RefreshIndicator(
      color: _primary,
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.18,
          ),
          Center(
            child: Column(
              children: [
                _emptyIcon(
                  filtered
                      ? Icons.search_off_rounded
                      : Icons.history_rounded,
                ),
                const SizedBox(height: 20),
                Text(
                  filtered
                      ? 'No matching activities'
                      : 'No command history yet',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 38),
                  child: Text(
                    filtered
                        ? 'Try changing your search or filters.'
                        : 'Your voice commands and activities will appear here when you start using Kutty.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.6,
                      color: _textSecondary,
                    ),
                  ),
                ),
                if (filtered) ...[
                  const SizedBox(height: 20),
                  OutlinedButton(
                    onPressed: () {
                      _searchController.clear();
                      provider.clearFilters();
                    },
                    child: const Text('Clear filters'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyIcon(IconData icon) {
    return Container(
      height: 86,
      width: 86,
      decoration: BoxDecoration(
        color: _primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Icon(
        icon,
        color: _primary,
        size: 39,
      ),
    );
  }

  // ===========================================================================
  // SUMMARY
  // ===========================================================================

  Widget _buildSummary(HistoryProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 5),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Activity overview',
              style: TextStyle(
                color: _textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _summaryTile(
                  'Total',
                  provider.totalActivities,
                  Icons.history_rounded,
                  _primary,
                ),
                _summaryTile(
                  'Successful',
                  provider.successfulActivities,
                  Icons.check_circle_outline_rounded,
                  _success,
                ),
                _summaryTile(
                  'Failed',
                  provider.failedActivities,
                  Icons.error_outline_rounded,
                  _danger,
                ),
              ],
            ),
            const SizedBox(height: 13),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: _background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.today_rounded,
                    color: _secondary,
                    size: 17,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      "Today's activities",
                      style: TextStyle(
                        color: _textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${provider.todayActivities}',
                    style: const TextStyle(
                      color: _textPrimary,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryTile(
      String label,
      int value,
      IconData icon,
      Color color,
      ) {
    return Expanded(
      child: Column(
        children: [
          Container(
            height: 37,
            width: 37,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: color,
              size: 19,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$value',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: _textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // ACTIVE FILTERS
  // ===========================================================================

  Widget _buildActiveFilters(HistoryProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 13, 18, 3),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Filtered results',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              _searchController.clear();
              provider.clearFilters();
            },
            child: const Text(
              'Clear all',
              style: TextStyle(
                color: _primary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // HISTORY GROUPS
  // ===========================================================================

  List<Widget> _buildHistoryGroups(HistoryProvider provider) {
    final groups = provider.groupedItems;
    final widgets = <Widget>[];

    for (final entry in groups.entries) {
      widgets.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 9),
            child: Row(
              children: [
                Text(
                  _dateGroupLabel(entry.key),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Container(
                    height: 1,
                    color: _border,
                  ),
                ),
                const SizedBox(width: 9),
                Text(
                  '${entry.value.length} activities',
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      widgets.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
                  (context, index) {
                final item = entry.value[index];

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _historyCard(item),
                );
              },
              childCount: entry.value.length,
            ),
          ),
        ),
      );
    }

    return widgets;
  }

  // ===========================================================================
  // HISTORY CARD
  // ===========================================================================

  Widget _historyCard(HistoryItem item) {
    return Material(
      color: _surface,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: () => _showDetails(item),
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: _border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _activityIcon(item.type),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),

                    if (item.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.4,
                          color: _textSecondary,
                        ),
                      ),
                    ],

                    if (item.commandText != null &&
                        item.commandText!.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _background,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '"${item.commandText}"',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: _textSecondary,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 9),

                    Row(
                      children: [
                        Text(
                          _formatTime(item.createdAt),
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 3,
                          height: 3,
                          decoration: const BoxDecoration(
                            color: _textSecondary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _activityLabel(item.type),
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 10,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        _statusBadge(item.status),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 3),

              PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                iconSize: 19,
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: _textSecondary,
                ),
                onSelected: (value) {
                  if (value == 'details') {
                    _showDetails(item);
                  } else if (value == 'delete') {
                    _confirmDelete(item);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'details',
                    child: Text('View details'),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Delete',
                      style: TextStyle(color: _danger),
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

  // ===========================================================================
  // ACTIVITY ICON
  // ===========================================================================

  Widget _activityIcon(
      HistoryActivityType type, {
        double size = 42,
      }) {
    final config = _activityConfig(type);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: config.$2.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(size * 0.30),
      ),
      child: Icon(
        config.$1,
        color: config.$2,
        size: size * 0.48,
      ),
    );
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
        return (Icons.notifications_active_outlined, _secondary);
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
        return (Icons.volume_up_rounded, _secondary);
      case HistoryActivityType.brightness:
        return (Icons.brightness_6_rounded, _warning);
      case HistoryActivityType.other:
        return (Icons.history_rounded, _textSecondary);
    }
  }

  // ===========================================================================
  // STATUS BADGE
  // ===========================================================================

  Widget _statusBadge(HistoryResultStatus status) {
    final color = switch (status) {
      HistoryResultStatus.successful => _success,
      HistoryResultStatus.failed => _danger,
      HistoryResultStatus.pending => _warning,
      HistoryResultStatus.cancelled => _textSecondary,
      HistoryResultStatus.all => _primary,
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  // ===========================================================================
  // PAGINATION FOOTER
  // ===========================================================================

  Widget _buildPaginationFooter(HistoryProvider provider) {
    if (provider.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.all(22),
        child: Center(
          child: CircularProgressIndicator(
            color: _primary,
            strokeWidth: 2,
          ),
        ),
      );
    }

    if (provider.hasMore) {
      return Padding(
        padding: const EdgeInsets.all(18),
        child: Center(
          child: TextButton.icon(
            onPressed: provider.loadMore,
            icon: const Icon(Icons.expand_more_rounded),
            label: const Text('Load more'),
          ),
        ),
      );
    }

    if (provider.hasItems) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 30),
        child: Center(
          child: Text(
            "You've reached the end of your history",
            style: TextStyle(
              color: _textSecondary,
              fontSize: 11,
            ),
          ),
        ),
      );
    }

    return const SizedBox(height: 25);
  }

  // ===========================================================================
  // HEADER ICON BUTTON
  // ===========================================================================

  Widget _iconButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: _background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 40,
          width: 40,
          child: Icon(
            icon,
            color: _textPrimary,
            size: 20,
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // LABEL HELPERS
  // ===========================================================================

  String _activityLabel(HistoryActivityType type) {
    switch (type) {
      case HistoryActivityType.voiceCommand:
        return 'Voice command';
      case HistoryActivityType.appLaunch:
        return 'App launch';
      case HistoryActivityType.call:
        return 'Call';
      case HistoryActivityType.message:
        return 'Message';
      case HistoryActivityType.alarm:
        return 'Alarm';
      case HistoryActivityType.reminder:
        return 'Reminder';
      case HistoryActivityType.timer:
        return 'Timer';
      case HistoryActivityType.note:
        return 'Note';
      case HistoryActivityType.task:
        return 'Task';
      case HistoryActivityType.routine:
        return 'Routine';
      case HistoryActivityType.bluetooth:
        return 'Bluetooth';
      case HistoryActivityType.wifi:
        return 'Wi-Fi';
      case HistoryActivityType.flashlight:
        return 'Flashlight';
      case HistoryActivityType.doNotDisturb:
        return 'Do Not Disturb';
      case HistoryActivityType.volume:
        return 'Volume';
      case HistoryActivityType.brightness:
        return 'Brightness';
      case HistoryActivityType.other:
        return 'Other';
    }
  }

  String _statusLabel(HistoryResultStatus status) {
    switch (status) {
      case HistoryResultStatus.all:
        return 'All';
      case HistoryResultStatus.successful:
        return 'Success';
      case HistoryResultStatus.failed:
        return 'Failed';
      case HistoryResultStatus.pending:
        return 'Pending';
      case HistoryResultStatus.cancelled:
        return 'Cancelled';
    }
  }

  String _dateLabel(HistoryDateFilter date) {
    switch (date) {
      case HistoryDateFilter.all:
        return 'All time';
      case HistoryDateFilter.today:
        return 'Today';
      case HistoryDateFilter.yesterday:
        return 'Yesterday';
      case HistoryDateFilter.last7Days:
        return 'Last 7 days';
      case HistoryDateFilter.last30Days:
        return 'Last 30 days';
      case HistoryDateFilter.custom:
        return 'Custom range';
    }
  }

  // ===========================================================================
  // DATE/TIME FORMATTING
  // ===========================================================================

  String _dateGroupLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final value = DateTime(date.year, date.month, date.day);

    final difference = today.difference(value).inDays;

    if (difference == 0) return 'Today';
    if (difference == 1) return 'Yesterday';

    return _formatDate(date);
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String _formatTime(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  String _formatDateTime(DateTime date) {
    return '${_formatDate(date)} • ${_formatTime(date)}';
  }

  String _formatDuration(Duration duration) {
    if (duration.inHours > 0) {
      return '${duration.inHours}h ${duration.inMinutes.remainder(60)}m';
    }

    if (duration.inMinutes > 0) {
      return '${duration.inMinutes}m ${duration.inSeconds.remainder(60)}s';
    }

    return '${duration.inSeconds}s';
  }
}
