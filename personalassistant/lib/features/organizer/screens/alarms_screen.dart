import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/alarm_model.dart';
import '../providers/alarms_provider.dart';

class AlarmsScreen extends StatefulWidget {
  const AlarmsScreen({super.key});

  @override
  State<AlarmsScreen> createState() => _AlarmsScreenState();
}

class _AlarmsScreenState extends State<AlarmsScreen> {
  static const Color primary = Color(0xFF7456D8);
  static const Color background = Color(0xFFF7F6FC);
  static const Color dark = Color(0xFF29243D);
  static const Color muted = Color(0xFF89849B);

  final TextEditingController _searchController = TextEditingController();
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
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

  Future<void> _showAlarmEditor({AlarmModel? existing}) async {
    final provider = context.read<AlarmsProvider>();
    final titleController = TextEditingController(text: existing?.title ?? '');
    final descriptionController =
    TextEditingController(text: existing?.description ?? '');

    var selectedTime = existing == null
        ? TimeOfDay.now()
        : TimeOfDay.fromDateTime(existing.scheduledAt);
    var selectedDate = existing?.scheduledAt ?? DateTime.now();
    var repeatType = existing?.repeatType ?? AlarmRepeatType.once;
    final selectedDays = Set<int>.from(existing?.repeatDays ?? const <int>[]);
    var soundEnabled = existing?.soundEnabled ?? true;
    var vibrationEnabled = existing?.vibrationEnabled ?? true;
    var snoozeEnabled = existing?.snoozeEnabled ?? true;

    final result = await showModalBottomSheet<_AlarmDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Container(
          padding: EdgeInsets.fromLTRB(
            22,
            22,
            22,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  existing == null ? 'Create alarm' : 'Edit alarm',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: dark,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: titleController,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: 'Alarm title',
                    hintText: 'Wake up, Study time...',
                    prefixIcon: const Icon(Icons.label_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: descriptionController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Description (optional)',
                    prefixIcon: const Icon(Icons.notes_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.access_time_rounded, color: primary),
                  title: const Text('Alarm time'),
                  subtitle: Text(selectedTime.format(context)),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: selectedTime,
                    );
                    if (picked != null) {
                      setSheetState(() => selectedTime = picked);
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_month_rounded, color: primary),
                  title: const Text('Alarm date'),
                  subtitle: Text(
                    '${selectedDate.day}/${selectedDate.month}/${selectedDate.year}',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () async {
                    final today = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: selectedDate.isBefore(
                        DateTime(today.year, today.month, today.day),
                      ) ? today : selectedDate,
                      firstDate: DateTime(today.year, today.month, today.day),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setSheetState(() => selectedDate = picked);
                    }
                  },
                ),
                const SizedBox(height: 8),
                const Text('Repeat', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                DropdownButtonFormField<AlarmRepeatType>(
                  value: repeatType,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: AlarmRepeatType.once, child: Text('Once')),
                    DropdownMenuItem(value: AlarmRepeatType.daily, child: Text('Every day')),
                    DropdownMenuItem(value: AlarmRepeatType.weekdays, child: Text('Weekdays')),
                    DropdownMenuItem(value: AlarmRepeatType.weekends, child: Text('Weekends')),
                    DropdownMenuItem(value: AlarmRepeatType.custom, child: Text('Custom days')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setSheetState(() {
                      repeatType = value;
                      if (value != AlarmRepeatType.custom) selectedDays.clear();
                      if (value == AlarmRepeatType.custom && selectedDays.isEmpty) {
                        selectedDays.add(DateTime.now().weekday);
                      }
                    });
                  },
                ),
                if (repeatType == AlarmRepeatType.custom) ...[
                  const SizedBox(height: 12),
                  const Text('Repeat on', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                        .asMap()
                        .entries
                        .map((entry) {
                      final day = entry.key + 1;
                      return FilterChip(
                        label: Text(entry.value),
                        selected: selectedDays.contains(day),
                        selectedColor: primary.withValues(alpha: .18),
                        onSelected: (selected) {
                          setSheetState(() {
                            if (selected) {
                              selectedDays.add(day);
                            } else {
                              selectedDays.remove(day);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
                const Divider(height: 24),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sound'),
                  value: soundEnabled,
                  activeTrackColor: primary,
                  onChanged: (value) => setSheetState(() => soundEnabled = value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vibration'),
                  value: vibrationEnabled,
                  activeTrackColor: primary,
                  onChanged: (value) => setSheetState(() => vibrationEnabled = value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow snooze'),
                  value: snoozeEnabled,
                  activeTrackColor: primary,
                  onChanged: (value) => setSheetState(() => snoozeEnabled = value),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      final title = titleController.text.trim();
                      if (title.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter an alarm title.')),
                        );
                        return;
                      }
                      if (repeatType == AlarmRepeatType.custom && selectedDays.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Select at least one repeat day.')),
                        );
                        return;
                      }
                      final scheduledAt = DateTime(
                        selectedDate.year,
                        selectedDate.month,
                        selectedDate.day,
                        selectedTime.hour,
                        selectedTime.minute,
                      );
                      Navigator.pop(
                        sheetContext,
                        _AlarmDraft(
                          title: title,
                          description: descriptionController.text.trim(),
                          scheduledAt: scheduledAt,
                          repeatType: repeatType,
                          repeatDays: selectedDays.toList()..sort(),
                          soundEnabled: soundEnabled,
                          vibrationEnabled: vibrationEnabled,
                          snoozeEnabled: snoozeEnabled,
                        ),
                      );
                    },
                    child: Text(existing == null ? 'Save alarm' : 'Update alarm'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    titleController.dispose();
    descriptionController.dispose();
    if (result == null || !mounted) return;

    final now = DateTime.now();
    final alarm = existing == null
        ? AlarmModel(
      id: 'alarm_${now.microsecondsSinceEpoch}',
      userId: provider.userId,
      title: result.title,
      description: result.description,
      scheduledAt: result.scheduledAt,
      repeatType: result.repeatType,
      repeatDays: result.repeatType == AlarmRepeatType.custom
          ? result.repeatDays
          : const <int>[],
      status: AlarmStatus.active,
      soundEnabled: result.soundEnabled,
      vibrationEnabled: result.vibrationEnabled,
      snoozeEnabled: result.snoozeEnabled,
      createdAt: now,
      updatedAt: now,
    )
        : existing.copyWith(
      title: result.title,
      description: result.description,
      scheduledAt: result.scheduledAt,
      repeatType: result.repeatType,
      repeatDays: result.repeatType == AlarmRepeatType.custom
          ? result.repeatDays
          : const <int>[],
      soundEnabled: result.soundEnabled,
      vibrationEnabled: result.vibrationEnabled,
      snoozeEnabled: result.snoozeEnabled,
      updatedAt: now,
      clearNextOccurrenceAt: true,
    );

    final success = existing == null
        ? await provider.addAlarm(alarm)
        : await provider.updateAlarm(alarm);
    if (!mounted) return;
    _showProviderResult(success, existing == null ? 'Alarm saved.' : 'Alarm updated.');
  }

  Future<void> _deleteAlarm(AlarmModel alarm) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete alarm?'),
        content: Text('Delete "${alarm.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final success = await context.read<AlarmsProvider>().deleteAlarm(alarm.id);
    if (mounted) _showProviderResult(success, 'Alarm deleted.');
  }

  void _showProviderResult(bool success, String successMessage) {
    final provider = context.read<AlarmsProvider>();
    final message = success
        ? successMessage
        : (provider.errorMessage ?? 'Unable to complete the alarm operation.');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _setFilter(AlarmsProvider provider, String filter) {
    final mapped = switch (filter) {
      'Active' => AlarmsFilter.active,
      'Disabled' => AlarmsFilter.disabled,
      'Ringing' => AlarmsFilter.ringing,
      'Snoozed' => AlarmsFilter.snoozed,
      'Completed' => AlarmsFilter.completed,
      'Cancelled' => AlarmsFilter.cancelled,
      _ => AlarmsFilter.all,
    };
    provider.setFilter(mapped);
  }

  String _formatDate(DateTime date) => '${date.day}/${date.month}/${date.year}';

  @override
  Widget build(BuildContext context) {
    return Consumer<AlarmsProvider>(
      builder: (context, provider, _) {
        final alarms = provider.filteredAlarms;
        return Scaffold(
          backgroundColor: background,
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            title: const Text(
              'Alarms',
              style: TextStyle(color: dark, fontWeight: FontWeight.bold),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: provider.isUpdating ? null : () => _showAlarmEditor(),
            backgroundColor: primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_alarm_rounded),
            label: const Text('Add alarm'),
          ),
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: provider.refreshAlarms,
              color: primary,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(18),
                children: [
                  _summaryCard(provider),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _searchController,
                    onChanged: provider.searchAlarms,
                    decoration: InputDecoration(
                      hintText: 'Search alarms...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchController.text.isEmpty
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
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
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
                            fontWeight: FontWeight.bold,
                            color: dark,
                          ),
                        ),
                      ),
                      Text('${alarms.length} alarms', style: const TextStyle(color: muted)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (provider.isLoading && !provider.isInitialized)
                    const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(child: CircularProgressIndicator(color: primary)),
                    )
                  else if (provider.hasError && !provider.isInitialized)
                    _errorState(provider)
                  else if (alarms.isEmpty)
                      _emptyState()
                    else
                      ...alarms.map((alarm) => _alarmCard(alarm, provider)),
                  if (provider.isRefreshing)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Center(child: LinearProgressIndicator(minHeight: 2)),
                    ),
                  if (provider.hasError && provider.isInitialized)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        provider.errorMessage!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _summaryCard(AlarmsProvider provider) {
    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF8064E8), Color(0xFF5878D8)],
        ),
        borderRadius: BorderRadius.circular(22),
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
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text('${provider.activeCount} active alarms',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 5),
                Text('${provider.totalAlarms} total alarms',
                    style: const TextStyle(color: Colors.white)),
                if (provider.repeatingCount > 0) ...[
                  const SizedBox(height: 5),
                  Text('${provider.repeatingCount} repeating',
                      style: const TextStyle(color: Colors.white70)),
                ],
              ],
            ),
          ),
          const Icon(Icons.alarm_rounded, color: Colors.white, size: 52),
        ],
      ),
    );
  }

  Widget _filterBar(AlarmsProvider provider) {
    const filters = [
      'All', 'Active', 'Disabled', 'Ringing', 'Snoozed', 'Completed', 'Cancelled',
    ];
    final selected = switch (provider.selectedFilter) {
      AlarmsFilter.active => 'Active',
      AlarmsFilter.disabled => 'Disabled',
      AlarmsFilter.ringing => 'Ringing',
      AlarmsFilter.snoozed => 'Snoozed',
      AlarmsFilter.completed => 'Completed',
      AlarmsFilter.cancelled => 'Cancelled',
      AlarmsFilter.all => 'All',
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((filter) {
          final isSelected = selected == filter;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(filter),
              selected: isSelected,
              selectedColor: primary,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : muted,
                fontWeight: FontWeight.w600,
              ),
              showCheckmark: false,
              onSelected: (_) => _setFilter(provider, filter),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _alarmCard(AlarmModel alarm, AlarmsProvider provider) {
    final statusColor = alarm.isCompleted
        ? Colors.green
        : alarm.isActive
        ? primary
        : muted;
    final statusLabel = alarm.isActive
        ? 'Active'
        : alarm.isDisabled
        ? 'Disabled'
        : alarm.isRinging
        ? 'Ringing'
        : alarm.isSnoozed
        ? 'Snoozed'
        : alarm.isCompleted
        ? 'Completed'
        : 'Cancelled';
    final updating = provider.isAlarmUpdating(alarm.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFFECEAF3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alarm.formattedTime,
                      style: const TextStyle(
                        fontSize: 29,
                        fontWeight: FontWeight.bold,
                        color: dark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      alarm.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: dark,
                      ),
                    ),
                    if (alarm.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(alarm.description, style: const TextStyle(color: muted)),
                    ],
                    const SizedBox(height: 4),
                    Text(_formatDate(alarm.scheduledAt),
                        style: const TextStyle(color: muted, fontSize: 12)),
                  ],
                ),
              ),
              if (updating)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2, color: primary),
                )
              else
                Switch.adaptive(
                  value: alarm.isActive,
                  activeTrackColor: primary,
                  onChanged: alarm.isRinging || alarm.isSnoozed ||
                      alarm.isCompleted || alarm.isCancelled
                      ? null
                      : (value) async {
                    final success = value
                        ? await provider.enableAlarm(alarm.id)
                        : await provider.disableAlarm(alarm.id);
                    if (mounted) {
                      _showProviderResult(
                        success,
                        value ? 'Alarm enabled.' : 'Alarm disabled.',
                      );
                    }
                  },
                ),
            ],
          ),
          const Divider(height: 25),
          Row(
            children: [
              const Icon(Icons.repeat_rounded, color: muted, size: 17),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  alarm.repeatLabel,
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ),
              Text(
                statusLabel,
                style: TextStyle(
                  color: statusColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
              PopupMenuButton<String>(
                enabled: !updating,
                onSelected: (value) async {
                  if (value == 'edit') {
                    await _showAlarmEditor(existing: alarm);
                  } else if (value == 'complete') {
                    final success = await provider.completeAlarm(alarm.id);
                    if (mounted) _showProviderResult(success, 'Alarm completed.');
                  } else if (value == 'snooze') {
                    final success = await provider.snoozeAlarm(alarm.id);
                    if (mounted) _showProviderResult(success, 'Alarm snoozed.');
                  } else if (value == 'delete') {
                    await _deleteAlarm(alarm);
                  }
                },
                itemBuilder: (_) => [
                  if (!alarm.isRinging && !alarm.isSnoozed && !alarm.isCompleted && !alarm.isCancelled)
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  if (alarm.canSnooze)
                    const PopupMenuItem(value: 'snooze', child: Text('Snooze')),
                  if (!alarm.isCompleted && !alarm.isCancelled)
                    const PopupMenuItem(value: 'complete', child: Text('Mark completed')),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _errorState(AlarmsProvider provider) {
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent, size: 42),
          const SizedBox(height: 12),
          const Text('Unable to load alarms',
              style: TextStyle(fontWeight: FontWeight.bold, color: dark)),
          const SizedBox(height: 8),
          Text(provider.errorMessage ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: provider.loadAlarms,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Icon(Icons.alarm_add_rounded, size: 50, color: primary),
          const SizedBox(height: 14),
          const Text(
            'No alarms found',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: dark),
          ),
          const SizedBox(height: 7),
          const Text(
            'Create an alarm to get started with Kutty.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 15),
          OutlinedButton.icon(
            onPressed: () => _showAlarmEditor(),
            icon: const Icon(Icons.add),
            label: const Text('Create alarm'),
          ),
        ],
      ),
    );
  }
}

class _AlarmDraft {
  const _AlarmDraft({
    required this.title,
    required this.description,
    required this.scheduledAt,
    required this.repeatType,
    required this.repeatDays,
    required this.soundEnabled,
    required this.vibrationEnabled,
    required this.snoozeEnabled,
  });

  final String title;
  final String description;
  final DateTime scheduledAt;
  final AlarmRepeatType repeatType;
  final List<int> repeatDays;
  final bool soundEnabled;
  final bool vibrationEnabled;
  final bool snoozeEnabled;
}
