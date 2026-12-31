import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../organizer/models/reminder_model.dart';
import '../../organizer/providers/reminders_provider.dart';
import 'add_reminder_screen.dart';

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  static const Color _primary = Color(0xFF7254D8);
  static const Color _background = Color(0xFFF7F6FC);
  static const Color _dark = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);

  final TextEditingController _searchController =
  TextEditingController();

  bool _initializationStarted = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initializeReminders();
      }
    });
  }

  Future<void> _initializeReminders() async {
    if (_initializationStarted || !mounted) return;

    _initializationStarted = true;

    final provider = context.read<RemindersProvider>();

    if (!provider.isInitialized) {
      await provider.initialize();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------
  // MESSAGES
  // ------------------------------------------------------------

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

  // ------------------------------------------------------------
  // ADD REMINDER
  // ------------------------------------------------------------

  Future<void> _addReminder() async {
    context.read<RemindersProvider>().clearError();
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const AddReminderScreen(),
      ),
    );

    if (!mounted) return;

    if (result == true) {
      _showMessage('Reminder saved successfully.');
    }
  }

  // ------------------------------------------------------------
  // EDIT REMINDER
  // ------------------------------------------------------------

  Future<void> _editReminder(ReminderModel reminder) async {
    if (reminder.isDeleted) {
      _showMessage('This reminder is no longer available.');
      return;
    }

    context.read<RemindersProvider>().clearError();
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddReminderScreen(
          reminder: reminder,
        ),
      ),
    );

    if (!mounted) return;

    if (result == true) {
      _showMessage('Reminder updated successfully.');
    }
  }

  // ------------------------------------------------------------
  // REFRESH
  // ------------------------------------------------------------

  Future<void> _refreshReminders() async {
    final provider = context.read<RemindersProvider>();
    await provider.refreshReminders();
    if (!mounted) return;
    if (provider.hasError) {
      _showMessage(provider.errorMessage ?? 'Unable to refresh reminders.');
    }
  }

  // ------------------------------------------------------------
  // PROVIDER ACTIONS
  // ------------------------------------------------------------

  Future<void> _completeReminder(ReminderModel reminder) async {
    final provider = context.read<RemindersProvider>();
    if (provider.isReminderUpdating(reminder.id)) return;

    provider.clearError();
    final success =
    await provider.completeReminder(reminder.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Reminder marked as completed.'
          : provider.errorMessage ?? 'Unable to complete reminder.',
    );
  }

  Future<void> _cancelReminder(ReminderModel reminder) async {
    final confirmed = await _confirm(
      title: 'Cancel reminder?',
      message: 'Cancel "${reminder.displayTitle}"?',
      confirmText: 'Cancel reminder',
    );

    if (!confirmed || !mounted) return;

    final provider = context.read<RemindersProvider>();
    if (provider.isReminderUpdating(reminder.id)) return;

    provider.clearError();
    final success =
    await provider.cancelReminder(reminder.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Reminder cancelled.'
          : provider.errorMessage ?? 'Unable to cancel reminder.',
    );
  }

  Future<void> _reactivateReminder(ReminderModel reminder) async {
    final provider = context.read<RemindersProvider>();
    if (provider.isReminderUpdating(reminder.id)) return;

    provider.clearError();
    final success =
    await provider.reactivateReminder(reminder.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Reminder activated successfully.'
          : provider.errorMessage ?? 'Unable to activate reminder.',
    );
  }

  Future<void> _snoozeReminder(ReminderModel reminder) async {
    if (!reminder.canSnooze) {
      _showMessage('This reminder cannot be snoozed again.');
      return;
    }

    final duration = await _chooseSnoozeDuration(
      reminder.snoozeDurationMinutes,
    );

    if (duration == null || !mounted) return;

    final provider = context.read<RemindersProvider>();
    if (provider.isReminderUpdating(reminder.id)) return;

    provider.clearError();
    final success = await provider.snoozeReminder(
      reminder.id,
      durationMinutes: duration,
    );

    if (!mounted) return;

    _showMessage(
      success
          ? 'Reminder snoozed for $duration minutes.'
          : provider.errorMessage ?? 'Unable to snooze reminder.',
    );
  }

  Future<void> _deleteReminder(ReminderModel reminder) async {
    final confirmed = await _confirm(
      title: 'Delete reminder?',
      message:
      '"${reminder.displayTitle}" will be permanently deleted.',
      confirmText: 'Delete',
      destructive: true,
    );

    if (!confirmed || !mounted) return;

    final provider = context.read<RemindersProvider>();
    if (provider.isReminderUpdating(reminder.id)) return;

    provider.clearError();
    final success =
    await provider.deleteReminder(reminder.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Reminder deleted successfully.'
          : provider.errorMessage ?? 'Unable to delete reminder.',
    );
  }

  // ------------------------------------------------------------
  // DIALOGS
  // ------------------------------------------------------------

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmText,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('Keep'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: Text(
                confirmText,
                style: TextStyle(
                  color: destructive ? Colors.red : _primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );

    return result == true;
  }

  Future<int?> _chooseSnoozeDuration(int currentDuration) async {
    const durations = [5, 10, 15, 30, 60];

    return showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(22),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Snooze reminder',
                  style: TextStyle(
                    color: _dark,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Choose how long to postpone this reminder.',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 15),
                ...durations.map((minutes) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.snooze_rounded,
                      color: _primary,
                    ),
                    title: Text(
                      '$minutes minutes',
                      style: const TextStyle(
                        color: _dark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: minutes == currentDuration
                        ? const Icon(
                      Icons.check_circle,
                      color: _primary,
                    )
                        : null,
                    onTap: () =>
                        Navigator.pop(sheetContext, minutes),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------
  // SEARCH
  // ------------------------------------------------------------

  void _searchChanged(String value) {
    context.read<RemindersProvider>().searchReminders(value);
  }

  void _clearSearch() {
    _searchController.clear();
    context.read<RemindersProvider>().clearSearch();
  }

  // ------------------------------------------------------------
  // FILTER LABELS
  // ------------------------------------------------------------

  String _filterLabel(RemindersFilter filter) {
    switch (filter) {
      case RemindersFilter.all:
        return 'All';
      case RemindersFilter.active:
        return 'Active';
      case RemindersFilter.upcoming:
        return 'Upcoming';
      case RemindersFilter.overdue:
        return 'Overdue';
      case RemindersFilter.today:
        return 'Today';
      case RemindersFilter.completed:
        return 'Completed';
      case RemindersFilter.snoozed:
        return 'Snoozed';
      case RemindersFilter.cancelled:
        return 'Cancelled';
      case RemindersFilter.expired:
        return 'Expired';
      case RemindersFilter.personal:
        return 'Personal';
      case RemindersFilter.work:
        return 'Work';
      case RemindersFilter.study:
        return 'Study';
      case RemindersFilter.health:
        return 'Health';
      case RemindersFilter.shopping:
        return 'Shopping';
      case RemindersFilter.finance:
        return 'Finance';
      case RemindersFilter.birthday:
        return 'Birthday';
      case RemindersFilter.appointment:
        return 'Appointment';
      case RemindersFilter.medication:
        return 'Medication';
      case RemindersFilter.other:
        return 'Other';
      case RemindersFilter.lowPriority:
        return 'Low priority';
      case RemindersFilter.normalPriority:
        return 'Normal priority';
      case RemindersFilter.highPriority:
        return 'High priority';
      case RemindersFilter.urgentPriority:
        return 'Urgent';
      case RemindersFilter.repeating:
        return 'Repeating';
    }
  }

  IconData _filterIcon(RemindersFilter filter) {
    switch (filter) {
      case RemindersFilter.all:
        return Icons.notifications_none_rounded;
      case RemindersFilter.active:
        return Icons.notifications_active_outlined;
      case RemindersFilter.upcoming:
        return Icons.upcoming_outlined;
      case RemindersFilter.overdue:
        return Icons.warning_amber_rounded;
      case RemindersFilter.today:
        return Icons.today_rounded;
      case RemindersFilter.completed:
        return Icons.check_circle_outline_rounded;
      case RemindersFilter.snoozed:
        return Icons.snooze_rounded;
      case RemindersFilter.cancelled:
        return Icons.cancel_outlined;
      case RemindersFilter.expired:
        return Icons.timer_off_outlined;
      case RemindersFilter.personal:
        return Icons.person_outline_rounded;
      case RemindersFilter.work:
        return Icons.work_outline_rounded;
      case RemindersFilter.study:
        return Icons.school_outlined;
      case RemindersFilter.health:
        return Icons.favorite_border_rounded;
      case RemindersFilter.shopping:
        return Icons.shopping_bag_outlined;
      case RemindersFilter.finance:
        return Icons.account_balance_wallet_outlined;
      case RemindersFilter.birthday:
        return Icons.cake_outlined;
      case RemindersFilter.appointment:
        return Icons.event_outlined;
      case RemindersFilter.medication:
        return Icons.medication_outlined;
      case RemindersFilter.other:
        return Icons.category_outlined;
      case RemindersFilter.lowPriority:
        return Icons.flag_outlined;
      case RemindersFilter.normalPriority:
        return Icons.flag_rounded;
      case RemindersFilter.highPriority:
        return Icons.keyboard_double_arrow_up_rounded;
      case RemindersFilter.urgentPriority:
        return Icons.priority_high_rounded;
      case RemindersFilter.repeating:
        return Icons.repeat_rounded;
    }
  }

  // ------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Consumer<RemindersProvider>(
      builder: (context, provider, child) {
        final reminders = provider.filteredReminders;

        return Scaffold(
          backgroundColor: _background,
          appBar: _buildAppBar(provider),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: provider.isLoading ? null : _addReminder,
            backgroundColor: _primary,
            foregroundColor: Colors.white,
            elevation: 3,
            icon: const Icon(Icons.add_alert_rounded),
            label: const Text(
              'Add reminder',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          body: SafeArea(
            child: RefreshIndicator(
              color: _primary,
              onRefresh: _refreshReminders,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  18,
                  12,
                  18,
                  100,
                ),
                children: [
                  _buildSummary(provider),
                  if (provider.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    _buildWarning(provider),
                  ],
                  const SizedBox(height: 18),
                  _buildSearch(),
                  const SizedBox(height: 15),
                  _buildFilters(provider.selectedFilter),
                  const SizedBox(height: 20),
                  _buildListHeading(provider, reminders.length),
                  const SizedBox(height: 12),
                  if (provider.isLoading &&
                      !provider.isInitialized)
                    _buildLoading()
                  else if (provider.hasError &&
                      !provider.isInitialized)
                    _buildError(provider)
                  else if (reminders.isEmpty)
                      _buildEmptyState(provider)
                    else
                      ...reminders.map(
                            (reminder) => _buildReminderCard(
                          reminder,
                          provider,
                        ),
                      ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------
  // APP BAR
  // ------------------------------------------------------------

  PreferredSizeWidget _buildAppBar(
      RemindersProvider provider,
      ) {
    return AppBar(
      backgroundColor: _background,
      elevation: 0,
      titleSpacing: 20,
      title: const Text(
        'Reminders',
        style: TextStyle(
          color: _dark,
          fontSize: 21,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh reminders',
          onPressed: provider.isLoading || provider.isRefreshing
              ? null
              : _refreshReminders,
          icon: const Icon(
            Icons.refresh_rounded,
            color: _dark,
          ),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  // ------------------------------------------------------------
  // SUMMARY
  // ------------------------------------------------------------

  Widget _buildSummary(RemindersProvider provider) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF7659DA),
            Color(0xFF9B83ED),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(
                child: Text(
                  'Never miss what matters.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Icon(
                Icons.notifications_active_rounded,
                color: Colors.white,
                size: 37,
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Kutty will help you stay on track.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _summaryItem(
                '${provider.activeCount}',
                'Active',
              ),
              _summaryDivider(),
              _summaryItem(
                '${provider.todayCount}',
                'Today',
              ),
              _summaryDivider(),
              _summaryItem(
                '${provider.overdueCount}',
                'Overdue',
              ),
              _summaryDivider(),
              _summaryItem(
                '${provider.completedCount}',
                'Completed',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryItem(String value, String label) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryDivider() {
    return Container(
      width: 1,
      height: 34,
      margin: const EdgeInsets.symmetric(horizontal: 7),
      color: Colors.white30,
    );
  }

  Widget _buildWarning(RemindersProvider provider) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFFFE0B2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: Color(0xFFAD6B13),
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              provider.errorMessage!,
              style: const TextStyle(
                color: Color(0xFF87520E),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss message',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(
              minWidth: 28,
              minHeight: 28,
            ),
            onPressed: provider.clearError,
            icon: const Icon(Icons.close_rounded, size: 17),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // SEARCH
  // ------------------------------------------------------------

  Widget _buildSearch() {
    return TextField(
      controller: _searchController,
      onChanged: _searchChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search reminders...',
        hintStyle: const TextStyle(
          color: _muted,
          fontSize: 12,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: _primary,
        ),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
          onPressed: _clearSearch,
          icon: const Icon(Icons.close_rounded),
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(
            color: Color(0xFFECEAF3),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(
            color: _primary,
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // FILTERS
  // ------------------------------------------------------------

  Widget _buildFilters(RemindersFilter selectedFilter) {
    const filters = [
      RemindersFilter.all,
      RemindersFilter.active,
      RemindersFilter.today,
      RemindersFilter.upcoming,
      RemindersFilter.overdue,
      RemindersFilter.completed,
      RemindersFilter.snoozed,
      RemindersFilter.cancelled,
      RemindersFilter.repeating,
      RemindersFilter.personal,
      RemindersFilter.work,
      RemindersFilter.study,
      RemindersFilter.health,
      RemindersFilter.shopping,
      RemindersFilter.finance,
      RemindersFilter.birthday,
      RemindersFilter.appointment,
      RemindersFilter.medication,
      RemindersFilter.other,
      RemindersFilter.lowPriority,
      RemindersFilter.normalPriority,
      RemindersFilter.highPriority,
      RemindersFilter.urgentPriority,
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((filter) {
          final selected = selectedFilter == filter;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              avatar: Icon(
                _filterIcon(filter),
                size: 15,
                color: selected ? Colors.white : _muted,
              ),
              label: Text(_filterLabel(filter)),
              selected: selected,
              showCheckmark: false,
              selectedColor: _primary,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? Colors.white : _dark,
                fontWeight: FontWeight.w600,
                fontSize: 11,
              ),
              side: BorderSide(
                color: selected
                    ? _primary
                    : const Color(0xFFECEAF3),
              ),
              onSelected: (_) {
                context
                    .read<RemindersProvider>()
                    .setFilter(filter);
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  // ------------------------------------------------------------
  // LIST HEADING
  // ------------------------------------------------------------

  Widget _buildListHeading(
      RemindersProvider provider,
      int count,
      ) {
    return Row(
      children: [
        Expanded(
          child: Text(
            _filterLabel(provider.selectedFilter),
            style: const TextStyle(
              color: _dark,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          '$count ${count == 1 ? 'reminder' : 'reminders'}',
          style: const TextStyle(
            color: _muted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // REMINDER CARD
  // ------------------------------------------------------------

  Widget _buildReminderCard(
      ReminderModel reminder,
      RemindersProvider provider,
      ) {
    final updating = provider.isReminderUpdating(reminder.id);
    final overdue = reminder.isOverdue;

    final Color statusColor = overdue
        ? Colors.redAccent
        : _statusColor(reminder.status);

    return Opacity(
      opacity: updating ? 0.65 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(
            color: overdue
                ? Colors.redAccent.withValues(alpha: 0.3)
                : const Color(0xFFECEAF3),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 9,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _categoryIcon(reminder.category),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    reminder.categoryLabel,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _statusBadge(
                  overdue ? 'Overdue' : reminder.statusLabel,
                  statusColor,
                ),
                const SizedBox(width: 4),
                _reminderMenu(reminder, provider),
              ],
            ),
            const SizedBox(height: 13),
            Text(
              reminder.displayTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _dark,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (reminder.hasDescription) ...[
              const SizedBox(height: 6),
              Text(
                reminder.displayDescription,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  color: _primary,
                  size: 15,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    reminder.formattedDate,
                    style: const TextStyle(
                      color: _dark,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(
                  Icons.access_time_rounded,
                  color: _primary,
                  size: 16,
                ),
                const SizedBox(width: 5),
                Text(
                  reminder.formattedTime,
                  style: const TextStyle(
                    color: _dark,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                _smallInfo(
                  Icons.repeat_rounded,
                  reminder.repeatLabel,
                ),
                _smallInfo(
                  Icons.flag_outlined,
                  reminder.priorityLabel,
                ),
                if (reminder.hasLocation)
                  _smallInfo(
                    Icons.location_on_outlined,
                    reminder.location!,
                  ),
              ],
            ),
            if (reminder.status == ReminderStatus.snoozed &&
                reminder.nextOccurrenceAt != null) ...[
              const SizedBox(height: 10),
              _nextOccurrence(reminder),
            ],
            if (reminder.status == ReminderStatus.active ||
                reminder.status == ReminderStatus.snoozed)
              _activeActions(reminder, provider),
            if (reminder.status == ReminderStatus.completed ||
                reminder.status == ReminderStatus.cancelled ||
                reminder.status == ReminderStatus.expired)
              _inactiveActions(reminder, provider),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // CATEGORY ICON
  // ------------------------------------------------------------

  Widget _categoryIcon(ReminderCategory category) {
    late final IconData icon;
    late final Color color;
    late final Color background;

    switch (category) {
      case ReminderCategory.personal:
        icon = Icons.person_outline_rounded;
        color = const Color(0xFF7254D8);
        background = const Color(0xFFF0ECFF);
        break;
      case ReminderCategory.work:
        icon = Icons.work_outline_rounded;
        color = const Color(0xFF4E83D8);
        background = const Color(0xFFEDF3FF);
        break;
      case ReminderCategory.study:
        icon = Icons.school_outlined;
        color = const Color(0xFF279B78);
        background = const Color(0xFFE8F7F1);
        break;
      case ReminderCategory.health:
        icon = Icons.favorite_border_rounded;
        color = Colors.pink;
        background = const Color(0xFFFFEDF4);
        break;
      case ReminderCategory.shopping:
        icon = Icons.shopping_bag_outlined;
        color = const Color(0xFFE59A40);
        background = const Color(0xFFFFF4E7);
        break;
      case ReminderCategory.finance:
        icon = Icons.account_balance_wallet_outlined;
        color = const Color(0xFF279B78);
        background = const Color(0xFFE8F7F1);
        break;
      case ReminderCategory.birthday:
        icon = Icons.cake_outlined;
        color = Colors.deepOrange;
        background = const Color(0xFFFFF0E8);
        break;
      case ReminderCategory.appointment:
        icon = Icons.event_outlined;
        color = const Color(0xFF4E83D8);
        background = const Color(0xFFEDF3FF);
        break;
      case ReminderCategory.medication:
        icon = Icons.medication_outlined;
        color = Colors.redAccent;
        background = const Color(0xFFFFEEEE);
        break;
      case ReminderCategory.other:
        icon = Icons.category_outlined;
        color = _muted;
        background = const Color(0xFFF0EFF4);
        break;
    }

    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(
        icon,
        color: color,
        size: 18,
      ),
    );
  }

  // ------------------------------------------------------------
  // STATUS
  // ------------------------------------------------------------

  Color _statusColor(ReminderStatus status) {
    switch (status) {
      case ReminderStatus.active:
        return const Color(0xFF279B78);
      case ReminderStatus.completed:
        return const Color(0xFF279B78);
      case ReminderStatus.snoozed:
        return const Color(0xFFE59A40);
      case ReminderStatus.cancelled:
        return _muted;
      case ReminderStatus.expired:
        return Colors.redAccent;
    }
  }

  Widget _statusBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // SMALL INFORMATION CHIPS
  // ------------------------------------------------------------

  Widget _smallInfo(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F3FA),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: _muted,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: _muted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // NEXT OCCURRENCE
  // ------------------------------------------------------------

  Widget _nextOccurrence(ReminderModel reminder) {
    final next = reminder.nextOccurrenceAt!.toLocal();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.snooze_rounded,
            color: Color(0xFFE59A40),
            size: 16,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              'Next occurrence: ${_formatDateTime(next)}',
              style: const TextStyle(
                color: Color(0xFF9B6724),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // ACTIVE ACTIONS
  // ------------------------------------------------------------

  Widget _activeActions(
      ReminderModel reminder,
      RemindersProvider provider,
      ) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: provider.isReminderUpdating(reminder.id)
                  ? null
                  : () => _completeReminder(reminder),
              icon: const Icon(
                Icons.check_rounded,
                size: 16,
              ),
              label: const Text('Complete'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF279B78),
                side: const BorderSide(
                  color: Color(0xFFBCE5D7),
                ),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ),
          if (reminder.canSnooze) ...[
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: provider.isReminderUpdating(reminder.id)
                    ? null
                    : () => _snoozeReminder(reminder),
                icon: const Icon(
                  Icons.snooze_rounded,
                  size: 16,
                ),
                label: const Text('Snooze'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFE59A40),
                  side: const BorderSide(
                    color: Color(0xFFFFDDB5),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // INACTIVE ACTIONS
  // ------------------------------------------------------------

  Widget _inactiveActions(
      ReminderModel reminder,
      RemindersProvider provider,
      ) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: provider.isReminderUpdating(reminder.id)
                  ? null
                  : () => _reactivateReminder(reminder),
              icon: const Icon(
                Icons.refresh_rounded,
                size: 16,
              ),
              label: const Text('Reactivate'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _primary,
                side: const BorderSide(color: _primary),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Delete reminder',
            onPressed: provider.isReminderUpdating(reminder.id)
                ? null
                : () => _deleteReminder(reminder),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // MENU
  // ------------------------------------------------------------

  Widget _reminderMenu(
      ReminderModel reminder,
      RemindersProvider provider,
      ) {
    final isActive =
        reminder.status == ReminderStatus.active ||
            reminder.status == ReminderStatus.snoozed;

    return PopupMenuButton<String>(
      enabled: !provider.isReminderUpdating(reminder.id),
      tooltip: 'Reminder options',
      icon: const Icon(
        Icons.more_vert_rounded,
        color: _muted,
      ),
      onSelected: (value) {
        switch (value) {
          case 'edit':
            _editReminder(reminder);
            break;
          case 'complete':
            _completeReminder(reminder);
            break;
          case 'cancel':
            _cancelReminder(reminder);
            break;
          case 'reactivate':
            _reactivateReminder(reminder);
            break;
          case 'snooze':
            _snoozeReminder(reminder);
            break;
          case 'delete':
            _deleteReminder(reminder);
            break;
        }
      },
      itemBuilder: (context) {
        return [
          if (reminder.status != ReminderStatus.completed &&
              reminder.status != ReminderStatus.expired)
            const PopupMenuItem(
              value: 'edit',
              child: _ReminderMenuLabel(
                icon: Icons.edit_outlined,
                label: 'Edit',
              ),
            ),
          if (isActive)
            const PopupMenuItem(
              value: 'complete',
              child: _ReminderMenuLabel(
                icon: Icons.check_circle_outline_rounded,
                label: 'Mark completed',
              ),
            ),
          if (isActive && reminder.canSnooze)
            const PopupMenuItem(
              value: 'snooze',
              child: _ReminderMenuLabel(
                icon: Icons.snooze_rounded,
                label: 'Snooze',
              ),
            ),
          if (isActive)
            const PopupMenuItem(
              value: 'cancel',
              child: _ReminderMenuLabel(
                icon: Icons.cancel_outlined,
                label: 'Cancel reminder',
              ),
            ),
          if (!isActive &&
              reminder.status != ReminderStatus.completed)
            const PopupMenuItem(
              value: 'reactivate',
              child: _ReminderMenuLabel(
                icon: Icons.refresh_rounded,
                label: 'Reactivate',
              ),
            ),
          const PopupMenuItem(
            value: 'delete',
            child: _ReminderMenuLabel(
              icon: Icons.delete_outline_rounded,
              label: 'Delete',
              destructive: true,
            ),
          ),
        ];
      },
    );
  }

  // ------------------------------------------------------------
  // EMPTY STATE
  // ------------------------------------------------------------

  Widget _buildEmptyState(RemindersProvider provider) {
    final hasSearch = provider.hasSearchQuery;
    final filter = provider.selectedFilter;

    String title;
    String description;
    IconData icon;

    if (hasSearch) {
      title = 'No matching reminders';
      description = 'Try another title, description, category or tag.';
      icon = Icons.search_off_rounded;
    } else if (filter == RemindersFilter.overdue) {
      title = 'No overdue reminders';
      description = 'You are all caught up. Nice!';
      icon = Icons.check_circle_outline_rounded;
    } else if (filter == RemindersFilter.today) {
      title = 'Nothing scheduled today';
      description = 'Your reminders for today will appear here.';
      icon = Icons.today_outlined;
    } else if (filter == RemindersFilter.completed) {
      title = 'No completed reminders';
      description = 'Completed reminders will appear here.';
      icon = Icons.task_alt_rounded;
    } else if (filter == RemindersFilter.upcoming) {
      title = 'No upcoming reminders';
      description = 'Your future reminders will appear here.';
      icon = Icons.upcoming_outlined;
    } else {
      title = 'No reminders yet';
      description =
      'Create your first reminder and let Kutty help you remember.';
      icon = Icons.notifications_none_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 24,
        vertical: 35,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: 0.09),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: _primary,
              size: 37,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(
              color: _dark,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          if (!hasSearch &&
              filter == RemindersFilter.all) ...[
            const SizedBox(height: 17),
            ElevatedButton.icon(
              onPressed: _addReminder,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create reminder'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // LOADING / ERROR
  // ------------------------------------------------------------

  Widget _buildLoading() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 55),
      child: Center(
        child: CircularProgressIndicator(
          color: _primary,
        ),
      ),
    );
  }

  Widget _buildError(RemindersProvider provider) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 42,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 10),
          Text(
            provider.errorMessage ?? 'Unable to load reminders.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _refreshReminders,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _primary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // DATE FORMATTING
  // ------------------------------------------------------------

  String _formatDateTime(DateTime date) {
    final local = date.toLocal();

    final hour = local.hour % 12 == 0
        ? 12
        : local.hour % 12;

    final minute =
    local.minute.toString().padLeft(2, '0');

    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '${local.day}/${local.month}/${local.year} at $hour:$minute $period';
  }
}

class _ReminderMenuLabel extends StatelessWidget {
  const _ReminderMenuLabel({
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? Colors.redAccent
        : const Color(0xFF25213A);

    return Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 11),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}

