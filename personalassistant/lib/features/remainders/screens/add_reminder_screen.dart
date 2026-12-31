import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../organizer/models/reminder_model.dart';
import '../../organizer/providers/reminders_provider.dart';

class AddReminderScreen extends StatefulWidget {
  const AddReminderScreen({
    super.key,
    this.reminder,
  });

  final ReminderModel? reminder;

  @override
  State<AddReminderScreen> createState() => _AddReminderScreenState();
}

class _AddReminderScreenState extends State<AddReminderScreen> {
  static const Color _primary = Color(0xFF7254D8);
  static const Color _background = Color(0xFFF7F6FC);
  static const Color _text = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _locationController;

  late DateTime _scheduledAt;

  ReminderCategory _category = ReminderCategory.personal;
  ReminderPriority _priority = ReminderPriority.normal;
  ReminderRepeatType _repeatType = ReminderRepeatType.once;

  List<int> _repeatDays = [];

  bool _notificationEnabled = true;
  bool _soundEnabled = true;
  bool _vibrationEnabled = true;
  bool _snoozeEnabled = true;

  int _snoozeDuration = 5;
  int _maxSnoozeCount = 3;

  bool _isSaving = false;

  bool get _isEditing => widget.reminder != null;

  @override
  void initState() {
    super.initState();

    final reminder = widget.reminder;
    final now = DateTime.now();

    _titleController = TextEditingController(
      text: reminder?.title ?? '',
    );

    _descriptionController = TextEditingController(
      text: reminder?.description ?? '',
    );

    _locationController = TextEditingController(
      text: reminder?.location ?? '',
    );

    _scheduledAt = reminder?.scheduledAt ?? now.add(
      const Duration(hours: 1),
    );

    if (reminder != null) {
      _category = reminder.category;
      _priority = reminder.priority;
      _repeatType = reminder.repeatType;
      _repeatDays = List<int>.from(reminder.repeatDays);

      _notificationEnabled = reminder.notificationEnabled;
      _soundEnabled = reminder.soundEnabled;
      _vibrationEnabled = reminder.vibrationEnabled;
      _snoozeEnabled = reminder.snoozeEnabled;

      _snoozeDuration = reminder.snoozeDurationMinutes;
      _maxSnoozeCount = reminder.maxSnoozeCount;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------
  // DATE AND TIME
  // ------------------------------------------------------------

  Future<void> _selectDate() async {
    final now = DateTime.now();

    final selected = await showDatePicker(
      context: context,
      initialDate: _scheduledAt.isBefore(now)
          ? now
          : _scheduledAt,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 10),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _primary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (selected == null || !mounted) return;

    setState(() {
      _scheduledAt = DateTime(
        selected.year,
        selected.month,
        selected.day,
        _scheduledAt.hour,
        _scheduledAt.minute,
      );
    });
  }

  Future<void> _selectTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _primary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (selected == null || !mounted) return;

    setState(() {
      _scheduledAt = DateTime(
        _scheduledAt.year,
        _scheduledAt.month,
        _scheduledAt.day,
        selected.hour,
        selected.minute,
      );
    });
  }

  // ------------------------------------------------------------
  // REPEAT DAYS
  // ------------------------------------------------------------

  static const List<String> _weekdayNames = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  void _toggleRepeatDay(int day) {
    if (_isSaving) return;
    setState(() {
      if (_repeatDays.contains(day)) {
        _repeatDays.remove(day);
      } else {
        _repeatDays.add(day);
      }

      _repeatDays.sort();
    });
  }

  // ------------------------------------------------------------
  // SAVE
  // ------------------------------------------------------------

  Future<void> _saveReminder() async {
    if (_isSaving) return;

    if (!_formKey.currentState!.validate()) return;

    final provider = context.read<RemindersProvider>();
    provider.clearError();

    if (provider.userId.trim().isEmpty) {
      _showMessage('Please log in to save your reminder.');
      return;
    }

    if (_scheduledAt.isBefore(DateTime.now())) {
      _showMessage('Please select a future date and time.');
      return;
    }

    if (_repeatType == ReminderRepeatType.custom &&
        _repeatDays.isEmpty) {
      _showMessage('Select at least one repeat day.');
      return;
    }

    if (_repeatType == ReminderRepeatType.weekly) {
      // Weekly recurrence follows the weekday of the selected start date.
      // ReminderModel.calculateNextOccurrence uses scheduledAt.weekday.
      _repeatDays = [_scheduledAt.weekday];
    }

    if (_repeatType == ReminderRepeatType.weekdays) {
      _repeatDays = [1, 2, 3, 4, 5];
    } else if (_repeatType == ReminderRepeatType.weekends) {
      _repeatDays = [6, 7];
    }

    setState(() => _isSaving = true);

    try {
      final now = DateTime.now();
      final existing = widget.reminder;

      final draft = ReminderModel(
        id: existing?.id ?? now.microsecondsSinceEpoch.toString(),
        userId: provider.userId,
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        category: _category,
        priority: _priority,
        status: existing?.status ?? ReminderStatus.active,
        scheduledAt: _scheduledAt,
        repeatType: _repeatType,
        repeatDays: List<int>.unmodifiable(_repeatDays),
        notificationEnabled: _notificationEnabled,
        soundEnabled: _soundEnabled,
        vibrationEnabled: _vibrationEnabled,
        soundName: existing?.soundName,
        snoozeEnabled: _snoozeEnabled,
        snoozeDurationMinutes: _snoozeDuration,
        maxSnoozeCount: _maxSnoozeCount,
        currentSnoozeCount: existing == null
            ? 0
            : existing.currentSnoozeCount.clamp(0, _maxSnoozeCount).toInt(),
        location: _locationController.text.trim().isEmpty
            ? null
            : _locationController.text.trim(),
        linkedNoteId: existing?.linkedNoteId,
        linkedTaskId: existing?.linkedTaskId,
        platformNotificationId: existing?.platformNotificationId,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        completedAt: existing?.completedAt,
        lastTriggeredAt: existing?.lastTriggeredAt,
        nextOccurrenceAt: existing?.nextOccurrenceAt,
        isDeleted: existing?.isDeleted ?? false,
        deletedAt: existing?.deletedAt,
        tags: existing?.tags ?? const <String>[],
        metadata: existing?.metadata ?? const <String, dynamic>{},
      );

      // Keep the next recurrence in the model for recurring active reminders.
      // One-time reminders use scheduledAt as their due time.
      final DateTime? nextOccurrence;
      if (draft.status == ReminderStatus.active && draft.isRepeating) {
        // The selected scheduled date is the first occurrence. Subsequent
        // occurrences are calculated after the reminder is triggered.
        nextOccurrence = draft.scheduledAt;
      } else if (draft.status == ReminderStatus.active) {
        nextOccurrence = null;
      } else {
        nextOccurrence = existing?.nextOccurrenceAt;
      }

      final reminder = draft.copyWith(
        nextOccurrenceAt: nextOccurrence,
        clearNextOccurrenceAt: nextOccurrence == null,
      );

      if (!reminder.isValid) {
        _showMessage('Please check the reminder details and try again.');
        return;
      }

      final success = _isEditing
          ? await provider.updateReminder(reminder)
          : await provider.addReminder(reminder);

      if (!mounted) return;

      if (success) {
        Navigator.of(context).pop(true);
      } else {
        _showMessage(
          provider.errorMessage ?? 'Unable to save reminder.',
        );
      }
    } catch (e) {
      if (mounted) {
        _showMessage('Something went wrong: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  // ------------------------------------------------------------
  // MESSAGE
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
  // BUILD
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: _buildAppBar(),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 24),
                _buildTitleSection(),
                const SizedBox(height: 20),
                _buildDescriptionSection(),
                const SizedBox(height: 22),
                _buildScheduleSection(),
                const SizedBox(height: 22),
                _buildRepeatSection(),
                const SizedBox(height: 22),
                _buildCategorySection(),
                const SizedBox(height: 22),
                _buildPrioritySection(),
                const SizedBox(height: 22),
                _buildLocationSection(),
                const SizedBox(height: 22),
                _buildNotificationSection(),
                const SizedBox(height: 22),
                _buildSnoozeSection(),
                const SizedBox(height: 30),
                _buildSaveButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // APP BAR
  // ------------------------------------------------------------

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      elevation: 0,
      backgroundColor: _background,
      centerTitle: true,
      leading: IconButton(
        onPressed: _isSaving ? null : () => Navigator.of(context).maybePop(),
        icon: const Icon(
          Icons.arrow_back_rounded,
          color: _text,
        ),
      ),
      title: Text(
        _isEditing ? 'Edit Reminder' : 'Add Reminder',
        style: const TextStyle(
          color: _text,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // HEADER
  // ------------------------------------------------------------

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF7559D9),
            Color(0xFF9881EC),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEditing
                      ? 'Update your reminder'
                      : 'Never miss a moment',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Let Kutty remind you at the right time.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(
            Icons.notifications_active_rounded,
            color: Colors.white,
            size: 42,
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // TITLE
  // ------------------------------------------------------------

  Widget _buildTitleSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Reminder title'),
        const SizedBox(height: 10),
        TextFormField(
          controller: _titleController,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 100,
          decoration: _inputDecoration(
            hint: 'What should Kutty remind you about?',
            icon: Icons.edit_note_rounded,
          ).copyWith(counterText: ''),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter a reminder title.';
            }

            return null;
          },
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // DESCRIPTION
  // ------------------------------------------------------------

  Widget _buildDescriptionSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Description (optional)'),
        const SizedBox(height: 10),
        TextFormField(
          controller: _descriptionController,
          textCapitalization: TextCapitalization.sentences,
          maxLines: 4,
          minLines: 3,
          maxLength: 1000,
          decoration: _inputDecoration(
            hint: 'Add more details...',
            icon: Icons.notes_rounded,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // DATE AND TIME
  // ------------------------------------------------------------

  Widget _buildScheduleSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Date and time'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _scheduleCard(
                icon: Icons.calendar_month_rounded,
                label: 'Date',
                value:
                '${_scheduledAt.day.toString().padLeft(2, '0')}/'
                    '${_scheduledAt.month.toString().padLeft(2, '0')}/'
                    '${_scheduledAt.year}',
                onTap: _selectDate,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _scheduleCard(
                icon: Icons.access_time_rounded,
                label: 'Time',
                value: TimeOfDay.fromDateTime(
                  _scheduledAt,
                ).format(context),
                onTap: _selectTime,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _scheduleCard({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: const Color(0xFFEAE7F2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: _primary, size: 19),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 12,
                  ),
                ),
                const Spacer(),
                const Icon(
                  Icons.edit_calendar_rounded,
                  color: _muted,
                  size: 16,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(
                color: _text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // REPEAT
  // ------------------------------------------------------------

  Widget _buildRepeatSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Repeat'),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: _cardDecoration(),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<ReminderRepeatType>(
              value: _repeatType,
              isExpanded: true,
              items: ReminderRepeatType.values.map((type) {
                return DropdownMenuItem(
                  value: type,
                  child: Text(_repeatLabel(type)),
                );
              }).toList(),
              onChanged: (value) {
                if (value == null) return;

                setState(() {
                  _repeatType = value;

                  if (value == ReminderRepeatType.weekdays) {
                    _repeatDays = [1, 2, 3, 4, 5];
                  } else if (value == ReminderRepeatType.weekends) {
                    _repeatDays = [6, 7];
                  } else if (value == ReminderRepeatType.weekly) {
                    _repeatDays = [_scheduledAt.weekday];
                  } else if (value == ReminderRepeatType.custom) {
                    _repeatDays = [];
                  } else {
                    _repeatDays = [];
                  }
                });
              },
            ),
          ),
        ),
        if (_repeatType == ReminderRepeatType.weekly) ...[
          const SizedBox(height: 10),
          _repeatInfo(
            'Repeats every ${_weekdayNames[_scheduledAt.weekday - 1]}. '
                'Change the date above to choose another weekday.',
          ),
        ],
        if (_repeatType == ReminderRepeatType.custom) ...[
          const SizedBox(height: 12),
          const Text(
            'Repeat on',
            style: TextStyle(
              color: _muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: List.generate(7, (index) {
              final day = index + 1;
              final selected = _repeatDays.contains(day);

              return ChoiceChip(
                label: Text(_weekdayNames[index]),
                selected: selected,
                onSelected: (_) => _toggleRepeatDay(day),
                selectedColor: _primary.withValues(alpha: 0.15),
                backgroundColor: Colors.white,
                labelStyle: TextStyle(
                  color: selected ? _primary : _text,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
                side: BorderSide(
                  color: selected
                      ? _primary
                      : const Color(0xFFEAE7F2),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }

  Widget _repeatInfo(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: const TextStyle(
          color: _muted,
          fontSize: 11,
          height: 1.4,
        ),
      ),
    );
  }

  String _repeatLabel(ReminderRepeatType type) {
    switch (type) {
      case ReminderRepeatType.once:
        return 'Does not repeat';
      case ReminderRepeatType.daily:
        return 'Every day';
      case ReminderRepeatType.weekly:
        return 'Every week';
      case ReminderRepeatType.monthly:
        return 'Every month';
      case ReminderRepeatType.yearly:
        return 'Every year';
      case ReminderRepeatType.weekdays:
        return 'Weekdays';
      case ReminderRepeatType.weekends:
        return 'Weekends';
      case ReminderRepeatType.custom:
        return 'Custom days';
    }
  }

  // ------------------------------------------------------------
  // CATEGORY
  // ------------------------------------------------------------

  Widget _buildCategorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Category'),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: _cardDecoration(),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<ReminderCategory>(
              value: _category,
              isExpanded: true,
              items: ReminderCategory.values.map((category) {
                return DropdownMenuItem(
                  value: category,
                  child: Text(_categoryLabel(category)),
                );
              }).toList(),
              onChanged: (value) {
                if (value == null) return;

                setState(() => _category = value);
              },
            ),
          ),
        ),
      ],
    );
  }

  String _categoryLabel(ReminderCategory category) {
    switch (category) {
      case ReminderCategory.personal:
        return 'Personal';
      case ReminderCategory.work:
        return 'Work';
      case ReminderCategory.study:
        return 'Study';
      case ReminderCategory.health:
        return 'Health';
      case ReminderCategory.shopping:
        return 'Shopping';
      case ReminderCategory.finance:
        return 'Finance';
      case ReminderCategory.birthday:
        return 'Birthday';
      case ReminderCategory.appointment:
        return 'Appointment';
      case ReminderCategory.medication:
        return 'Medication';
      case ReminderCategory.other:
        return 'Other';
    }
  }

  // ------------------------------------------------------------
  // PRIORITY
  // ------------------------------------------------------------

  Widget _buildPrioritySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Priority'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: ReminderPriority.values.map((priority) {
            final selected = _priority == priority;

            return ChoiceChip(
              label: Text(_priorityLabel(priority)),
              selected: selected,
              onSelected: (_) {
                setState(() => _priority = priority);
              },
              selectedColor: _primary.withValues(alpha: 0.15),
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? _primary : _text,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
              side: BorderSide(
                color: selected
                    ? _primary
                    : const Color(0xFFEAE7F2),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  String _priorityLabel(ReminderPriority priority) {
    switch (priority) {
      case ReminderPriority.low:
        return 'Low';
      case ReminderPriority.normal:
        return 'Normal';
      case ReminderPriority.high:
        return 'High';
      case ReminderPriority.urgent:
        return 'Urgent';
    }
  }

  // ------------------------------------------------------------
  // LOCATION
  // ------------------------------------------------------------

  Widget _buildLocationSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Location (optional)'),
        const SizedBox(height: 10),
        TextFormField(
          controller: _locationController,
          textCapitalization: TextCapitalization.words,
          maxLength: 200,
          decoration: _inputDecoration(
            hint: 'e.g. Library, Office, Home',
            icon: Icons.location_on_outlined,
          ).copyWith(counterText: ''),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // NOTIFICATION SETTINGS
  // ------------------------------------------------------------

  Widget _buildNotificationSection() {
    return Container(
      decoration: _cardDecoration(),
      child: Column(
        children: [
          _settingTile(
            icon: Icons.notifications_active_outlined,
            title: 'Enable notification',
            subtitle: 'Show a notification at reminder time',
            value: _notificationEnabled,
            onChanged: (value) {
              setState(() {
                _notificationEnabled = value;
              });
            },
          ),
          const Divider(height: 1),
          _settingTile(
            icon: Icons.volume_up_outlined,
            title: 'Sound',
            subtitle: 'Play a notification sound',
            value: _soundEnabled,
            onChanged: (value) {
              setState(() => _soundEnabled = value);
            },
          ),
          const Divider(height: 1),
          _settingTile(
            icon: Icons.vibration_rounded,
            title: 'Vibration',
            subtitle: 'Vibrate when reminder triggers',
            value: _vibrationEnabled,
            onChanged: (value) {
              setState(() => _vibrationEnabled = value);
            },
          ),
        ],
      ),
    );
  }

  Widget _settingTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      value: value,
      activeThumbColor: _primary,
      secondary: Icon(icon, color: _primary),
      title: Text(
        title,
        style: const TextStyle(
          color: _text,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(
          color: _muted,
          fontSize: 11,
        ),
      ),
      onChanged: onChanged,
    );
  }

  // ------------------------------------------------------------
  // SNOOZE
  // ------------------------------------------------------------

  Widget _buildSnoozeSection() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _snoozeEnabled,
            activeThumbColor: _primary,
            title: const Text(
              'Allow snooze',
              style: TextStyle(
                color: _text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: const Text(
              'Allow Kutty to remind you again later',
              style: TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),
            onChanged: (value) {
              setState(() => _snoozeEnabled = value);
            },
          ),
          if (_snoozeEnabled) ...[
            const Divider(),
            _sliderSetting(
              title: 'Snooze duration',
              value: _snoozeDuration.toDouble(),
              min: 1,
              max: 60,
              divisions: 59,
              valueLabel: '$_snoozeDuration minutes',
              onChanged: (value) {
                setState(() => _snoozeDuration = value.round());
              },
            ),
            const SizedBox(height: 12),
            _sliderSetting(
              title: 'Maximum snooze count',
              value: _maxSnoozeCount.toDouble(),
              min: 1,
              max: 10,
              divisions: 9,
              valueLabel: '$_maxSnoozeCount times',
              onChanged: (value) {
                setState(() => _maxSnoozeCount = value.round());
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _sliderSetting({
    required String title,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String valueLabel,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: _text,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              valueLabel,
              style: const TextStyle(
                color: _primary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          activeColor: _primary,
          onChanged: onChanged,
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // SAVE BUTTON
  // ------------------------------------------------------------

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: _isSaving ? null : _saveReminder,
        style: ElevatedButton.styleFrom(
          backgroundColor: _primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isSaving
            ? const SizedBox(
          height: 22,
          width: 22,
          child: CircularProgressIndicator(
            color: Colors.white,
            strokeWidth: 2,
          ),
        )
            : Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.notifications_active_rounded),
            const SizedBox(width: 9),
            Text(
              _isEditing
                  ? 'Update Reminder'
                  : 'Save Reminder',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // COMMON WIDGETS
  // ------------------------------------------------------------

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: _text,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(
        color: const Color(0xFFEAE7F2),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 13,
        color: _muted,
      ),
      prefixIcon: Icon(
        icon,
        color: _muted,
        size: 20,
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFFEAE7F2),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFFEAE7F2),
        ),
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
}
