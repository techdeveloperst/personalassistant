import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/alarm_model.dart';
import '../providers/alarm_provider.dart';

/// Main alarm management screen for Kutty.
///
/// The screen reads an already-configured [AlarmsProvider] from the widget
/// tree. The provider must be created with the signed-in local user's ID and
/// a configured local alarm data source. No cloud service or AI API is used here.
class AlarmsScreen extends StatefulWidget {
  const AlarmsScreen({super.key});

  @override
  State<AlarmsScreen> createState() => _AlarmsScreenState();
}

class _AlarmsScreenState extends State<AlarmsScreen> {
  static const Color _primary = Color(0xFF7456D8);
  static const Color _background = Color(0xFFF7F6FC);
  static const Color _dark = Color(0xFF29243D);
  static const Color _muted = Color(0xFF89849B);

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AlarmsProvider>().initialize();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openEditor({
    AlarmModel? alarm,
  }) async {
    final provider = context.read<AlarmsProvider>();

    final result = await showModalBottomSheet<AlarmModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AlarmEditorSheet(
        userId: provider.userId,
        existing: alarm,
      ),
    );

    if (!mounted || result == null) return;

    final success = alarm == null
        ? await provider.addAlarm(result)
        : await provider.updateAlarm(result);

    if (!mounted) return;

    _showProviderResult(
      success,
      successMessage:
      alarm == null ? 'Alarm saved.' : 'Alarm updated.',
    );
  }

  Future<void> _toggleAlarm(
      AlarmModel alarm,
      bool enabled,
      ) async {
    final provider = context.read<AlarmsProvider>();
    final success = enabled
        ? await provider.enableAlarm(alarm.id)
        : await provider.disableAlarm(alarm.id);

    if (!mounted) return;

    _showProviderResult(
      success,
      successMessage: enabled ? 'Alarm enabled.' : 'Alarm disabled.',
    );
  }

  Future<void> _snoozeAlarm(AlarmModel alarm) async {
    final success =
    await context.read<AlarmsProvider>().snoozeAlarm(alarm.id);

    if (!mounted) return;

    _showProviderResult(
      success,
      successMessage: 'Alarm snoozed.',
    );
  }

  Future<void> _completeAlarm(AlarmModel alarm) async {
    final success =
    await context.read<AlarmsProvider>().completeAlarm(alarm.id);

    if (!mounted) return;

    _showProviderResult(
      success,
      successMessage: 'Alarm marked as completed.',
    );
  }

  Future<void> _deleteAlarm(AlarmModel alarm) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete alarm?'),
          content: Text('Delete "${alarm.displayTitle}"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final success =
    await context.read<AlarmsProvider>().deleteAlarm(alarm.id);

    if (!mounted) return;

    _showProviderResult(
      success,
      successMessage: 'Alarm deleted.',
    );
  }

  void _showProviderResult(
      bool success, {
        required String successMessage,
      }) {
    if (success) {
      _showMessage(successMessage);
      return;
    }

    final error = context.read<AlarmsProvider>().errorMessage;
    _showMessage(
      error ?? 'The operation could not be completed.',
      isError: true,
    );
  }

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
          backgroundColor: isError ? Colors.red.shade700 : _dark,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AlarmsProvider>();

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Alarms',
          style: TextStyle(
            color: _dark,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh alarms',
            onPressed: provider.isLoading || provider.isRefreshing
                ? null
                : provider.refreshAlarms,
            icon: const Icon(
              Icons.refresh_rounded,
              color: _dark,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: provider.isLoading
            ? null
            : () => _openEditor(),
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('Add alarm'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: _primary,
          onRefresh: provider.refreshAlarms,
          child: _buildBody(provider),
        ),
      ),
    );
  }

  Widget _buildBody(AlarmsProvider provider) {
    if (provider.isLoading && !provider.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: _primary),
      );
    }

    if (provider.hasError && !provider.isInitialized) {
      return _InitialErrorState(
        message: provider.errorMessage ?? 'Unable to load alarms.',
        onRetry: provider.loadAlarms,
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 100),
      children: [
        _summaryCard(provider),
        const SizedBox(height: 14),
        _schedulingWarning(),
        if (provider.errorMessage != null &&
            provider.isInitialized) ...[
          const SizedBox(height: 12),
          _errorBanner(provider),
        ],
        const SizedBox(height: 20),
        _searchField(provider),
        const SizedBox(height: 16),
        _filterBar(provider),
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Your alarms',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _dark,
                ),
              ),
            ),
            Text(
              '${provider.filteredAlarms.length} alarms',
              style: const TextStyle(
                color: _muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (provider.filteredAlarms.isEmpty)
          _emptyState(provider)
        else
          ...provider.filteredAlarms.map(
                (alarm) => _alarmCard(provider, alarm),
          ),
      ],
    );
  }

  Widget _summaryCard(AlarmsProvider provider) {
    final nextAlarm = provider.nextUpcomingAlarm;
    final nextTime = nextAlarm?.calculateNextOccurrence();

    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF8064E8),
            Color(0xFF5878D8),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: _primary.withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Stay on schedule',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${provider.activeCount} active alarms',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 5),
                Text(
                  '${provider.totalAlarms} total alarms',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (nextAlarm != null && nextTime != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Next: ${nextAlarm.displayTitle} · ${_formatTime(nextTime)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(
            Icons.alarm_rounded,
            color: Colors.white,
            size: 52,
          ),
        ],
      ),
    );
  }

  Widget _schedulingWarning() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFFFE0B2)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: Color(0xFFAD6B13),
          ),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Alarms are saved on this device. Android exact-alarm and '
                  'notification permissions are required for reliable '
                  'triggering. If a required permission is missing or native '
                  'alarm scheduling is unavailable, Kutty will report an error '
                  'when you save or enable an alarm.',
              style: TextStyle(
                color: Color(0xFF87520E),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorBanner(AlarmsProvider provider) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEEEE),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              provider.errorMessage!,
              style: const TextStyle(
                color: Color(0xFF9E3333),
                fontSize: 12,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: provider.clearError,
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _searchField(AlarmsProvider provider) {
    return TextField(
      controller: _searchController,
      onChanged: provider.searchAlarms,
      decoration: InputDecoration(
        hintText: 'Search alarms...',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: provider.searchQuery.isEmpty
            ? null
            : IconButton(
          onPressed: () {
            _searchController.clear();
            provider.clearSearch();
          },
          icon: const Icon(Icons.close),
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _filterBar(AlarmsProvider provider) {
    const filters = <(String, AlarmsFilter)>[
      ('All', AlarmsFilter.all),
      ('Active', AlarmsFilter.active),
      ('Disabled', AlarmsFilter.disabled),
      ('Ringing', AlarmsFilter.ringing),
      ('Snoozed', AlarmsFilter.snoozed),
      ('Completed', AlarmsFilter.completed),
      ('Cancelled', AlarmsFilter.cancelled),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((entry) {
          final selected = provider.selectedFilter == entry.$2;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(entry.$1),
              selected: selected,
              selectedColor: _primary,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? Colors.white : _muted,
                fontWeight: FontWeight.w700,
              ),
              showCheckmark: false,
              onSelected: (_) => provider.setFilter(entry.$2),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _alarmCard(
      AlarmsProvider provider,
      AlarmModel alarm,
      ) {
    final isUpdating = provider.isAlarmUpdating(alarm.id);
    final statusColor = _statusColor(alarm.status);
    final nextOccurrence = alarm.calculateNextOccurrence();

    return Opacity(
      opacity: isUpdating ? 0.65 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 13),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(
            color: alarm.isRinging
                ? Colors.redAccent.withValues(alpha: 0.35)
                : const Color(0xFFECEAF3),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 39,
                  height: 39,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _statusIcon(alarm.status),
                    color: statusColor,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        alarm.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _dark,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      _statusBadge(alarm.status, statusColor),
                    ],
                  ),
                ),
                if (alarm.status == AlarmStatus.active ||
                    alarm.status == AlarmStatus.disabled)
                  Switch.adaptive(
                    value: alarm.isActive,
                    activeTrackColor: _primary,
                    onChanged: isUpdating
                        ? null
                        : (value) => _toggleAlarm(alarm, value),
                  )
                else
                  const Icon(
                    Icons.more_time_rounded,
                    color: _muted,
                    size: 22,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  alarm.formattedTime,
                  style: const TextStyle(
                    color: _dark,
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  ),
                ),
                const Spacer(),
                if (alarm.isRepeating)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0ECFF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.repeat_rounded,
                          color: _primary,
                          size: 14,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Repeating',
                          style: TextStyle(
                            color: _primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              alarm.formattedDate,
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (alarm.hasDescription) ...[
              const SizedBox(height: 9),
              Text(
                alarm.displayDescription,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 13),
            Row(
              children: [
                const Icon(
                  Icons.calendar_month_outlined,
                  color: _primary,
                  size: 16,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    alarm.repeatLabel,
                    style: const TextStyle(
                      color: _dark,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                _settingChip(
                  icon: alarm.soundEnabled
                      ? Icons.volume_up_rounded
                      : Icons.volume_off_rounded,
                  label: alarm.soundEnabled
                      ? (alarm.soundName?.trim().isNotEmpty == true
                      ? alarm.soundName!
                      : 'Sound on')
                      : 'Sound off',
                  enabled: alarm.soundEnabled,
                ),
                _settingChip(
                  icon: alarm.vibrationEnabled
                      ? Icons.vibration_rounded
                      : Icons.mobile_off_rounded,
                  label: alarm.vibrationEnabled
                      ? 'Vibration'
                      : 'No vibration',
                  enabled: alarm.vibrationEnabled,
                ),
                _settingChip(
                  icon: Icons.snooze_rounded,
                  label: alarm.snoozeEnabled
                      ? '${alarm.snoozeDurationMinutes} min snooze'
                      : 'Snooze off',
                  enabled: alarm.snoozeEnabled,
                ),
                if (alarm.gradualVolume)
                  _settingChip(
                    icon: Icons.trending_up_rounded,
                    label: 'Gradual volume',
                    enabled: true,
                  ),
              ],
            ),
            if (alarm.isSnoozed && alarm.nextOccurrenceAt != null) ...[
              const SizedBox(height: 12),
              _infoStrip(
                icon: Icons.snooze_rounded,
                color: const Color(0xFFE59A40),
                background: const Color(0xFFFFF4E7),
                text:
                'Snoozed until ${_formatTime(alarm.nextOccurrenceAt!)}',
              ),
            ],
            if (alarm.isRinging) ...[
              const SizedBox(height: 12),
              _infoStrip(
                icon: Icons.notifications_active_rounded,
                color: Colors.redAccent,
                background: const Color(0xFFFFEEEE),
                text: 'Alarm is ringing',
              ),
            ],
            if (alarm.isActive && nextOccurrence == null) ...[
              const SizedBox(height: 8),
              const Text(
                'No upcoming occurrence could be calculated.',
                style: TextStyle(
                  color: Colors.orange,
                  fontSize: 11,
                ),
              ),
            ],
            const SizedBox(height: 13),
            const Divider(height: 1, color: Color(0xFFEFEFF4)),
            const SizedBox(height: 10),
            Row(
              children: [
                if (alarm.canSnooze)
                  TextButton.icon(
                    onPressed: isUpdating
                        ? null
                        : () => _snoozeAlarm(alarm),
                    icon: const Icon(Icons.snooze_rounded, size: 17),
                    label: const Text('Snooze'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFE59A40),
                    ),
                  ),
                if (alarm.isActive || alarm.isDisabled)
                  TextButton(
                    onPressed: isUpdating
                        ? null
                        : () => _completeAlarm(alarm),
                    child: const Text('Complete'),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: 'Edit alarm',
                  visualDensity: VisualDensity.compact,
                  onPressed: isUpdating
                      ? null
                      : () => _openEditor(alarm: alarm),
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: _primary,
                    size: 20,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete alarm',
                  visualDensity: VisualDensity.compact,
                  onPressed: isUpdating
                      ? null
                      : () => _deleteAlarm(alarm),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                    size: 20,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingChip({
    required IconData icon,
    required String label,
    required bool enabled,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: enabled
            ? const Color(0xFFF5F3FA)
            : const Color(0xFFF0EFF3),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: enabled ? _primary : _muted,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: enabled ? _dark : _muted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoStrip({
    required IconData icon,
    required Color color,
    required Color background,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(AlarmStatus status, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _emptyState(AlarmsProvider provider) {
    final hasSearchOrFilter =
        provider.searchQuery.isNotEmpty ||
            provider.selectedFilter != AlarmsFilter.all;

    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.alarm_add_rounded,
            size: 50,
            color: _primary,
          ),
          const SizedBox(height: 14),
          Text(
            hasSearchOrFilter ? 'No matching alarms' : 'No alarms yet',
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _dark,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            hasSearchOrFilter
                ? 'Try another search or choose a different filter.'
                : 'Create an alarm to get started with Kutty.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 15),
          if (hasSearchOrFilter)
            OutlinedButton.icon(
              onPressed: () {
                _searchController.clear();
                provider.resetFilter();
              },
              icon: const Icon(Icons.filter_alt_off_outlined),
              label: const Text('Clear filters'),
            )
          else
            OutlinedButton.icon(
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add),
              label: const Text('Create alarm'),
            ),
        ],
      ),
    );
  }

  Color _statusColor(AlarmStatus status) {
    switch (status) {
      case AlarmStatus.active:
        return const Color(0xFF279B78);
      case AlarmStatus.disabled:
        return _muted;
      case AlarmStatus.ringing:
        return Colors.redAccent;
      case AlarmStatus.snoozed:
        return const Color(0xFFE59A40);
      case AlarmStatus.completed:
        return const Color(0xFF4E83D8);
      case AlarmStatus.cancelled:
        return Colors.redAccent;
    }
  }

  IconData _statusIcon(AlarmStatus status) {
    switch (status) {
      case AlarmStatus.active:
        return Icons.alarm_rounded;
      case AlarmStatus.disabled:
        return Icons.alarm_off_rounded;
      case AlarmStatus.ringing:
        return Icons.notifications_active_rounded;
      case AlarmStatus.snoozed:
        return Icons.snooze_rounded;
      case AlarmStatus.completed:
        return Icons.check_circle_outline_rounded;
      case AlarmStatus.cancelled:
        return Icons.cancel_outlined;
    }
  }

  String _statusLabel(AlarmStatus status) {
    switch (status) {
      case AlarmStatus.active:
        return 'Active';
      case AlarmStatus.disabled:
        return 'Disabled';
      case AlarmStatus.ringing:
        return 'Ringing';
      case AlarmStatus.snoozed:
        return 'Snoozed';
      case AlarmStatus.completed:
        return 'Completed';
      case AlarmStatus.cancelled:
        return 'Cancelled';
    }
  }

  String _formatTime(DateTime dateTime) {
    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final period = dateTime.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }
}

class _InitialErrorState extends StatelessWidget {
  const _InitialErrorState({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.redAccent,
              size: 44,
            ),
            const SizedBox(height: 14),
            const Text(
              'Could not load alarms',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// ALARM EDITOR
// =============================================================================

class _AlarmEditorSheet extends StatefulWidget {
  const _AlarmEditorSheet({
    required this.userId,
    this.existing,
  });

  final String userId;
  final AlarmModel? existing;

  @override
  State<_AlarmEditorSheet> createState() => _AlarmEditorSheetState();
}

class _AlarmEditorSheetState extends State<_AlarmEditorSheet> {
  static const Color _primary = Color(0xFF7456D8);
  static const Color _dark = Color(0xFF29243D);
  static const Color _muted = Color(0xFF89849B);

  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _soundNameController;

  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  late AlarmRepeatType _repeatType;
  late Set<int> _repeatDays;

  late bool _soundEnabled;
  late bool _vibrationEnabled;
  late bool _snoozeEnabled;
  late bool _gradualVolume;

  late int _snoozeDuration;
  late int _maxSnoozeCount;
  late int _volume;

  bool _saving = false;
  String? _validationMessage;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();

    final existing = widget.existing;
    final now = DateTime.now();
    final defaultTime = now.add(const Duration(minutes: 5));

    _titleController = TextEditingController(
      text: existing?.title ?? '',
    );
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _soundNameController = TextEditingController(
      text: existing?.soundName ?? '',
    );

    _selectedDate = existing?.scheduledAt ??
        DateTime(now.year, now.month, now.day);
    _selectedTime = existing == null
        ? TimeOfDay.fromDateTime(defaultTime)
        : TimeOfDay.fromDateTime(existing.scheduledAt);

    _repeatType = existing?.repeatType ?? AlarmRepeatType.once;
    _repeatDays = Set<int>.from(existing?.repeatDays ?? const <int>[]);

    _soundEnabled = existing?.soundEnabled ?? true;
    _vibrationEnabled = existing?.vibrationEnabled ?? true;
    _snoozeEnabled = existing?.snoozeEnabled ?? true;
    _gradualVolume = existing?.gradualVolume ?? false;

    _snoozeDuration = existing?.snoozeDurationMinutes ?? 5;
    _maxSnoozeCount = existing?.maxSnoozeCount ?? 3;
    _volume = existing?.volume ?? 80;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _soundNameController.dispose();
    super.dispose();
  }

  DateTime get _combinedDateTime {
    return DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final minimumDate = DateTime(today.year, today.month, today.day);
    final initialDate = _selectedDate.isBefore(minimumDate)
        ? minimumDate
        : _selectedDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: minimumDate,
      lastDate: DateTime(2100),
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
        _validationMessage = null;
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedTime = picked;
        _validationMessage = null;
      });
    }
  }

  void _toggleDay(int day, bool selected) {
    setState(() {
      if (selected) {
        _repeatDays.add(day);
      } else {
        _repeatDays.remove(day);
      }
      _validationMessage = null;
    });
  }

  void _save() {
    if (_saving) return;

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _validationMessage = 'Enter an alarm title.');
      return;
    }

    if (_repeatType == AlarmRepeatType.custom && _repeatDays.isEmpty) {
      setState(() {
        _validationMessage = 'Select at least one repeat day.';
      });
      return;
    }

    final scheduledAt = _combinedDateTime;
    if (_repeatType == AlarmRepeatType.once &&
        !scheduledAt.isAfter(DateTime.now())) {
      setState(() {
        _validationMessage = 'Choose a future date and time.';
      });
      return;
    }

    final now = DateTime.now();
    final existing = widget.existing;

    final alarm = AlarmModel(
      id: existing?.id ??
          'alarm_${now.microsecondsSinceEpoch}',
      userId: widget.userId,
      title: title,
      description: _descriptionController.text.trim(),
      scheduledAt: scheduledAt,
      repeatType: _repeatType,
      repeatDays: _repeatType == AlarmRepeatType.custom
          ? (_repeatDays.toList()..sort())
          : const <int>[],
      status: existing?.status ?? AlarmStatus.active,
      soundEnabled: _soundEnabled,
      vibrationEnabled: _vibrationEnabled,
      soundName: _soundNameController.text.trim().isEmpty
          ? null
          : _soundNameController.text.trim(),
      snoozeEnabled: _snoozeEnabled,
      snoozeDurationMinutes: _snoozeDuration,
      maxSnoozeCount: _maxSnoozeCount,
      currentSnoozeCount: existing?.currentSnoozeCount ?? 0,
      gradualVolume: _gradualVolume,
      volume: _volume,
      platformAlarmId: existing?.platformAlarmId,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      lastTriggeredAt: existing?.lastTriggeredAt,
      nextOccurrenceAt: existing?.nextOccurrenceAt,
      isDeleted: false,
      metadata: existing?.metadata ?? const <String, dynamic>{},
    );

    if (!alarm.isValid) {
      setState(() {
        _validationMessage = 'Some alarm settings are invalid.';
      });
      return;
    }

    Navigator.of(context).pop(alarm);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(26),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 17, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing ? 'Edit alarm' : 'Create alarm',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: _dark,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                child: _buildForm(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(_isEditing ? 'Update alarm' : 'Save alarm'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _titleController,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 60,
          decoration: InputDecoration(
            labelText: 'Alarm title',
            hintText: 'Wake up, Study time...',
            prefixIcon: const Icon(Icons.label_outline),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            counterText: '',
          ),
          onChanged: (_) {
            if (_validationMessage != null) {
              setState(() => _validationMessage = null);
            }
          },
        ),
        const SizedBox(height: 13),
        TextField(
          controller: _descriptionController,
          textCapitalization: TextCapitalization.sentences,
          maxLines: 2,
          maxLength: 160,
          decoration: InputDecoration(
            labelText: 'Description (optional)',
            hintText: 'Add a short note',
            prefixIcon: const Icon(Icons.notes_rounded),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        const SizedBox(height: 5),
        _pickerTile(
          icon: Icons.access_time_rounded,
          title: 'Alarm time',
          subtitle: _selectedTime.format(context),
          onTap: _pickTime,
        ),
        _pickerTile(
          icon: Icons.calendar_month_rounded,
          title: 'Alarm date',
          subtitle:
          '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
          onTap: _pickDate,
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<AlarmRepeatType>(
          initialValue: _repeatType,
          decoration: InputDecoration(
            labelText: 'Repeat',
            prefixIcon: const Icon(Icons.repeat_rounded),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          items: const [
            DropdownMenuItem(
              value: AlarmRepeatType.once,
              child: Text('Once'),
            ),
            DropdownMenuItem(
              value: AlarmRepeatType.daily,
              child: Text('Every day'),
            ),
            DropdownMenuItem(
              value: AlarmRepeatType.weekdays,
              child: Text('Weekdays'),
            ),
            DropdownMenuItem(
              value: AlarmRepeatType.weekends,
              child: Text('Weekends'),
            ),
            DropdownMenuItem(
              value: AlarmRepeatType.custom,
              child: Text('Custom days'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              _repeatType = value;
              _validationMessage = null;
            });
          },
        ),
        if (_repeatType == AlarmRepeatType.custom) ...[
          const SizedBox(height: 14),
          const Text(
            'Repeat on',
            style: TextStyle(
              color: _dark,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: const [
              'Mon',
              'Tue',
              'Wed',
              'Thu',
              'Fri',
              'Sat',
              'Sun',
            ].asMap().entries.map((entry) {
              final day = entry.key + 1;
              return _DayChoice(
                day: day,
                label: entry.value,
                selectedDays: _repeatDays,
                onChanged: _toggleDay,
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'Alarm behaviour',
          style: TextStyle(
            color: _dark,
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Alarm sound'),
          secondary: const Icon(Icons.volume_up_outlined),
          value: _soundEnabled,
          activeTrackColor: _primary,
          onChanged: (value) => setState(() => _soundEnabled = value),
        ),
        if (_soundEnabled)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _soundNameController,
              decoration: InputDecoration(
                labelText: 'Sound name (optional)',
                hintText: 'Default alarm sound',
                prefixIcon: const Icon(Icons.music_note_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Vibration'),
          secondary: const Icon(Icons.vibration_rounded),
          value: _vibrationEnabled,
          activeTrackColor: _primary,
          onChanged: (value) => setState(() => _vibrationEnabled = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Snooze'),
          secondary: const Icon(Icons.snooze_rounded),
          value: _snoozeEnabled,
          activeTrackColor: _primary,
          onChanged: (value) => setState(() => _snoozeEnabled = value),
        ),
        if (_snoozeEnabled) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Snooze duration',
                  style: TextStyle(
                    color: _dark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              DropdownButton<int>(
                value: _snoozeDuration,
                items: ([1, 5, 10, 15, 20, 30, _snoozeDuration]..sort())
                    .toSet()
                    .map(
                      (minutes) => DropdownMenuItem(
                    value: minutes,
                    child: Text('$minutes min'),
                  ),
                )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _snoozeDuration = value);
                  }
                },
              ),
            ],
          ),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Maximum snoozes',
                  style: TextStyle(
                    color: _dark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              DropdownButton<int>(
                value: _maxSnoozeCount,
                items: ([1, 2, 3, 4, 5, 6, _maxSnoozeCount]..sort())
                    .toSet()
                    .map(
                      (count) => DropdownMenuItem(
                    value: count,
                    child: Text('$count'),
                  ),
                )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _maxSnoozeCount = value);
                  }
                },
              ),
            ],
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Gradually increase volume'),
          secondary: const Icon(Icons.trending_up_rounded),
          value: _gradualVolume,
          activeTrackColor: _primary,
          onChanged: (value) => setState(() => _gradualVolume = value),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Alarm volume',
                style: TextStyle(
                  color: _dark,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '$_volume%',
              style: const TextStyle(
                color: _muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        Slider(
          value: _volume.toDouble(),
          min: 0,
          max: 100,
          divisions: 20,
          activeColor: _primary,
          label: '$_volume%',
          onChanged: (value) {
            setState(() => _volume = value.round());
          },
        ),
        if (_validationMessage != null) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xFFFFEEEE),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _validationMessage!,
              style: const TextStyle(
                color: Colors.redAccent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _pickerTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: _primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.edit_outlined),
      onTap: onTap,
    );
  }
}

class _DayChoice extends StatelessWidget {
  const _DayChoice({
    required this.day,
    required this.label,
    required this.selectedDays,
    required this.onChanged,
  });

  final int day;
  final String label;
  final Set<int> selectedDays;
  final void Function(int day, bool selected) onChanged;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selectedDays.contains(day),
      selectedColor: const Color(0xFFEAE4FF),
      onSelected: (selected) => onChanged(day, selected),
    );
  }
}

