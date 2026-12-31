import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../organizer/models/alarm_model.dart';
import '../../organizer/providers/alarms_provider.dart';

/// Create or edit an alarm using the shared Kutty alarm flow.
///
/// This screen only collects and validates alarm settings. Persistence and
/// Android scheduling are performed by [AlarmsProvider] and its
/// [AlarmDataSource] implementation.
class AddAlarmScreen extends StatefulWidget {
  final AlarmModel? alarm;

  const AddAlarmScreen({
    super.key,
    this.alarm,
  });

  bool get isEditing => alarm != null;

  @override
  State<AddAlarmScreen> createState() => _AddAlarmScreenState();
}

class _AddAlarmScreenState extends State<AddAlarmScreen> {
  static const Color _primary = Color(0xFF7456D8);
  static const Color _ink = Color(0xFF29243D);
  static const Color _muted = Color(0xFF89849B);

  final _formKey = GlobalKey<FormState>();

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

  late int _snoozeDurationMinutes;
  late int _maxSnoozeCount;
  late int _volume;

  bool _isSaving = false;
  String? _formError;

  bool get _isEditing => widget.isEditing;

  @override
  void initState() {
    super.initState();

    final existing = widget.alarm;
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

    final initialDate = existing?.scheduledAt ?? defaultTime;
    _selectedDate = DateTime(
      initialDate.year,
      initialDate.month,
      initialDate.day,
    );
    _selectedTime = existing == null
        ? TimeOfDay.fromDateTime(defaultTime)
        : TimeOfDay.fromDateTime(existing.scheduledAt);

    _repeatType = existing?.repeatType ?? AlarmRepeatType.once;
    _repeatDays = Set<int>.from(
      existing?.repeatDays ?? const <int>[],
    );

    _soundEnabled = existing?.soundEnabled ?? true;
    _vibrationEnabled = existing?.vibrationEnabled ?? true;
    _snoozeEnabled = existing?.snoozeEnabled ?? true;
    _gradualVolume = existing?.gradualVolume ?? false;

    _snoozeDurationMinutes =
        existing?.snoozeDurationMinutes ?? 5;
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

  DateTime get _scheduledAt => DateTime(
    _selectedDate.year,
    _selectedDate.month,
    _selectedDate.day,
    _selectedTime.hour,
    _selectedTime.minute,
  );

  Future<void> _selectDate() async {
    final today = DateTime.now();
    final firstDate = DateTime(today.year, today.month, today.day);
    final initialDate =
    _selectedDate.isBefore(firstDate) ? firstDate : _selectedDate;

    final result = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: DateTime(2100, 12, 31),
    );

    if (result == null || !mounted) return;

    setState(() {
      _selectedDate = DateTime(
        result.year,
        result.month,
        result.day,
      );
      _formError = null;
    });
  }

  Future<void> _selectTime() async {
    final result = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );

    if (result == null || !mounted) return;

    setState(() {
      _selectedTime = result;
      _formError = null;
    });
  }

  void _setRepeatType(AlarmRepeatType? value) {
    if (value == null) return;

    setState(() {
      _repeatType = value;
      if (value != AlarmRepeatType.custom) {
        _repeatDays.clear();
      }
      _formError = null;
    });
  }

  void _toggleRepeatDay(int weekday, bool selected) {
    setState(() {
      if (selected) {
        _repeatDays.add(weekday);
      } else {
        _repeatDays.remove(weekday);
      }
      _formError = null;
    });
  }

  Future<void> _saveAlarm() async {
    if (_isSaving) return;

    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    if (_repeatType == AlarmRepeatType.custom && _repeatDays.isEmpty) {
      setState(() {
        _formError = 'Select at least one day for a custom repeat alarm.';
      });
      return;
    }

    final scheduledAt = _scheduledAt;
    if (_repeatType == AlarmRepeatType.once &&
        !scheduledAt.isAfter(DateTime.now())) {
      setState(() {
        _formError = 'Choose a future date and time for this alarm.';
      });
      return;
    }

    final provider = context.read<AlarmsProvider>();
    final existing = widget.alarm;
    final now = DateTime.now();

    final alarm = AlarmModel(
      id: existing?.id ?? 'alarm_${now.microsecondsSinceEpoch}',
      userId: provider.userId,
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      scheduledAt: scheduledAt,
      repeatType: _repeatType,
      repeatDays: _repeatType == AlarmRepeatType.custom
          ? (_repeatDays.toList()..sort())
          : const <int>[],
      status: existing?.status ?? AlarmStatus.active,
      soundEnabled: _soundEnabled,
      vibrationEnabled: _vibrationEnabled,
      soundName: _soundEnabled &&
          _soundNameController.text.trim().isNotEmpty
          ? _soundNameController.text.trim()
          : null,
      snoozeEnabled: _snoozeEnabled,
      snoozeDurationMinutes: _snoozeDurationMinutes,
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
        _formError = 'Some alarm settings are invalid. Please review them.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _formError = null;
    });

    try {
      final success = existing == null
          ? await provider.addAlarm(alarm)
          : await provider.updateAlarm(alarm);

      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              existing == null
                  ? 'Alarm created successfully.'
                  : 'Alarm updated successfully.',
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _formError =
              provider.errorMessage ?? 'Unable to save this alarm.';
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _formError = 'Unable to save this alarm: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Edit alarm' : 'Add alarm',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: colors.surface,
        elevation: 0,
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.only(right: 18),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              _buildIntroCard(),
              const SizedBox(height: 22),
              _sectionTitle(
                'Alarm details',
                'Choose when Kutty should alert you.',
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 60,
                decoration: _inputDecoration(
                  label: 'Alarm title',
                  hint: 'Example: Wake up, Study time',
                  icon: Icons.label_outline_rounded,
                ).copyWith(counterText: ''),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter an alarm title.';
                  }
                  if (value.trim().length > 60) {
                    return 'Alarm title must be 60 characters or less.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descriptionController,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 160,
                maxLines: 2,
                decoration: _inputDecoration(
                  label: 'Description (optional)',
                  hint: 'Add a short note',
                  icon: Icons.notes_rounded,
                ),
              ),
              const SizedBox(height: 12),
              _dateTimeCard(),
              const SizedBox(height: 22),
              _sectionTitle(
                'Repeat',
                'Choose how often this alarm should repeat.',
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<AlarmRepeatType>(
                initialValue: _repeatType,
                decoration: _inputDecoration(
                  label: 'Repeat schedule',
                  icon: Icons.repeat_rounded,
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
                onChanged: _isSaving ? null : _setRepeatType,
              ),
              if (_repeatType == AlarmRepeatType.custom) ...[
                const SizedBox(height: 16),
                const Text(
                  'Repeat on these days',
                  style: TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                _buildWeekdaySelector(),
              ],
              const SizedBox(height: 22),
              _sectionTitle(
                'Alarm behaviour',
                'Choose how the alarm should alert you.',
              ),
              const SizedBox(height: 8),
              _buildSwitchTile(
                title: 'Sound',
                subtitle: 'Play an alarm tone',
                icon: Icons.volume_up_outlined,
                value: _soundEnabled,
                onChanged: (value) {
                  setState(() => _soundEnabled = value);
                },
              ),
              if (_soundEnabled) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: _soundNameController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 80,
                  decoration: _inputDecoration(
                    label: 'Sound name (optional)',
                    hint: 'Use the default alarm sound if empty',
                    icon: Icons.music_note_outlined,
                  ).copyWith(counterText: ''),
                ),
              ],
              _buildSwitchTile(
                title: 'Vibration',
                subtitle: 'Vibrate while the alarm is active',
                icon: Icons.vibration_rounded,
                value: _vibrationEnabled,
                onChanged: (value) {
                  setState(() => _vibrationEnabled = value);
                },
              ),
              _buildSwitchTile(
                title: 'Snooze',
                subtitle: 'Allow this alarm to be snoozed',
                icon: Icons.snooze_rounded,
                value: _snoozeEnabled,
                onChanged: (value) {
                  setState(() => _snoozeEnabled = value);
                },
              ),
              if (_snoozeEnabled) ...[
                const SizedBox(height: 8),
                _buildDropdownSetting<int>(
                  title: 'Snooze duration',
                  value: _snoozeDurationMinutes,
                  values: const [1, 5, 10, 15, 20, 30],
                  labelBuilder: (value) => '$value minutes',
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _snoozeDurationMinutes = value);
                    }
                  },
                ),
                _buildDropdownSetting<int>(
                  title: 'Maximum snoozes',
                  value: _maxSnoozeCount,
                  values: const [1, 2, 3, 4, 5, 6],
                  labelBuilder: (value) => '$value times',
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _maxSnoozeCount = value);
                    }
                  },
                ),
              ],
              _buildSwitchTile(
                title: 'Gradually increase volume',
                subtitle: 'Start softly and increase the volume',
                icon: Icons.trending_up_rounded,
                value: _gradualVolume,
                onChanged: (value) {
                  setState(() => _gradualVolume = value);
                },
              ),
              const SizedBox(height: 14),
              _buildVolumeControl(),
              if (_formError != null) ...[
                const SizedBox(height: 18),
                _errorCard(_formError!),
              ],
              const SizedBox(height: 24),
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: _isSaving ? null : _saveAlarm,
                  icon: Icon(
                    _isEditing
                        ? Icons.save_rounded
                        : Icons.add_alarm_rounded,
                  ),
                  label: Text(
                    _isSaving
                        ? 'Saving...'
                        : _isEditing
                        ? 'Save changes'
                        : 'Create alarm',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIntroCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF8064E8),
            Color(0xFF5878D8),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.alarm_rounded,
            color: Colors.white,
            size: 42,
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your time, your routine',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Set a reminder that fits your day.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateTimeCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F5FD),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFEAE5FA)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: _isSaving ? null : _selectTime,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 10,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.access_time_rounded,
                    color: _primary,
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Alarm time',
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    _selectedTime.format(context),
                    style: const TextStyle(
                      color: _primary,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.edit_outlined,
                    color: _muted,
                    size: 17,
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 18),
          InkWell(
            onTap: _isSaving ? null : _selectDate,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 10,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_month_rounded,
                    color: _primary,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Alarm date',
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    _formatDate(_selectedDate),
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.edit_outlined,
                    color: _muted,
                    size: 17,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekdaySelector() {
    const days = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(days.length, (index) {
        final weekday = index + 1;
        final selected = _repeatDays.contains(weekday);

        return FilterChip(
          label: Text(days[index]),
          selected: selected,
          showCheckmark: false,
          selectedColor: const Color(0xFFEAE4FF),
          labelStyle: TextStyle(
            color: selected ? _primary : _muted,
            fontWeight: FontWeight.w700,
          ),
          onSelected: _isSaving
              ? null
              : (value) => _toggleRepeatDay(weekday, value),
        );
      }),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 2),
      secondary: Icon(icon, color: _primary),
      title: Text(
        title,
        style: const TextStyle(
          color: _ink,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(
          color: _muted,
          fontSize: 11,
        ),
      ),
      value: value,
      activeTrackColor: _primary,
      onChanged: _isSaving ? null : onChanged,
    );
  }

  Widget _buildDropdownSetting<T>({
    required String title,
    required T value,
    required List<T> values,
    required String Function(T value) labelBuilder,
    required ValueChanged<T?> onChanged,
  }) {
    final effectiveValues = <T>{...values, value}.toList();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: _ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          DropdownButton<T>(
            value: value,
            items: effectiveValues.map((item) {
              return DropdownMenuItem<T>(
                value: item,
                child: Text(labelBuilder(item)),
              );
            }).toList(),
            onChanged: _isSaving ? null : onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildVolumeControl() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F7FB),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.volume_up_rounded,
                color: _primary,
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'Alarm volume',
                  style: TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '$_volume%',
                style: const TextStyle(
                  color: _primary,
                  fontWeight: FontWeight.w800,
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
            onChanged: _isSaving
                ? null
                : (value) {
              setState(() => _volume = value.round());
            },
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: _ink,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    String? hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: _primary),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE6E3ED)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: _primary,
          width: 1.5,
        ),
      ),
    );
  }

  Widget _errorCard(String message) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEEEE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Colors.redAccent,
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF9E3333),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    const months = <String>[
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
}
