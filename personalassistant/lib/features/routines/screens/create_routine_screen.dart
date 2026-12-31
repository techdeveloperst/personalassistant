
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/routines_repository.dart';
import '../providers/routines_provider.dart';

/// An action option supplied by Kutty's trusted action registry.
///
/// Only pass actions that are already registered and supported by
/// the command execution system. Do not populate this list from
/// arbitrary user-entered executable commands.
class RoutineActionOption {
  const RoutineActionOption({
    required this.actionId,
    required this.name,
    this.description,
    this.category = 'general',
    this.icon = Icons.bolt_rounded,
    this.defaultArguments = const {},
    this.requiresConfirmation = false,
    this.requiresUnlockedDevice = false,
    this.isOptional = false,
  });

  final String actionId;
  final String name;
  final String? description;
  final String category;
  final IconData icon;
  final Map<String, dynamic> defaultArguments;
  final bool requiresConfirmation;
  final bool requiresUnlockedDevice;
  final bool isOptional;
}

class CreateRoutineScreen extends StatefulWidget {
  const CreateRoutineScreen({
    super.key,
    this.availableActions = const [],
    this.initialCategory = 'personal',
  });

  /// Registered action definitions from the trusted action registry.
  final List<RoutineActionOption> availableActions;

  final String initialCategory;

  @override
  State<CreateRoutineScreen> createState() =>
      _CreateRoutineScreenState();
}

class _CreateRoutineScreenState extends State<CreateRoutineScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _activationPhraseController = TextEditingController();
  final _startMessageController = TextEditingController();
  final _completionMessageController = TextEditingController();

  final List<_SelectedRoutineAction> _selectedActions = [];

  String _category = 'personal';
  String _executionMode = RoutineExecutionMode.sequential;
  String _failurePolicy = RoutineFailurePolicy.stop;
  String _recurrenceType = RoutineRecurrence.once;

  String? _selectedIcon = 'routine';

  Color _selectedColor = AppColors.primary;

  bool _isEnabled = true;
  bool _isPinned = false;
  bool _isFavourite = false;

  bool _requiresConfirmation = false;
  bool _requiresUnlockedDevice = false;

  bool _allowVoiceActivation = true;
  bool _allowManualActivation = true;
  bool _allowScheduledActivation = false;

  bool _isScheduled = false;
  bool _speakBeforeExecution = false;
  bool _speakAfterExecution = true;
  bool _notificationsEnabled = true;

  DateTime? _scheduledAt;
  DateTime? _recurrenceEndsAt;

  TimeOfDay? _selectedTime;

  final Set<int> _selectedWeekdays = {
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
  };

  bool _isSaving = false;

  static const List<String> _categories = [
    'personal',
    'morning',
    'night',
    'study',
    'work',
    'health',
    'shopping',
    'custom',
  ];

  static const List<String> _icons = [
    'routine',
    'sunrise',
    'moon',
    'book',
    'briefcase',
    'heart',
    'shopping',
    'coffee',
    'home',
    'calendar',
  ];

  static const List<Color> _colors = [
    Color(0xFF7657E8),
    Color(0xFF4D83E8),
    Color(0xFF20A875),
    Color(0xFFE8A23A),
    Color(0xFFE05260),
    Color(0xFF9B78F5),
    Color(0xFF2196A6),
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _activationPhraseController.dispose();
    _startMessageController.dispose();
    _completionMessageController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Save routine
  // ---------------------------------------------------------------------------

  Future<void> _saveRoutine() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (!_allowManualActivation &&
        !_allowVoiceActivation &&
        !_allowScheduledActivation) {
      _showMessage(
        'Select at least one activation method.',
        isError: true,
      );
      return;
    }

    if (_allowScheduledActivation) {
      if (!_isScheduled || _scheduledAt == null) {
        _showMessage(
          'Choose a schedule before enabling scheduled activation.',
          isError: true,
        );
        return;
      }
    }

    if (_recurrenceType == RoutineRecurrence.custom &&
        _selectedWeekdays.isEmpty) {
      _showMessage(
        'Select at least one repeat day.',
        isError: true,
      );
      return;
    }

    if (_recurrenceEndsAt != null &&
        _scheduledAt != null &&
        _recurrenceEndsAt!.isBefore(_scheduledAt!)) {
      _showMessage(
        'The repeat end date cannot be before the start date.',
        isError: true,
      );
      return;
    }

    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      final provider = context.read<RoutinesProvider>();

      final actionInputs = _selectedActions.map((item) {
        final option = item.option;

        return RoutineActionInput(
          actionId: option.actionId,
          actionName: option.name,
          description: option.description,
          category: option.category,
          arguments: option.defaultArguments,
          isEnabled: item.isEnabled,
          isOptional: item.isOptional,
          requiresConfirmation: item.requiresConfirmation,
          requiresUnlockedDevice: item.requiresUnlockedDevice,
          waitForPreviousAction: true,
          delayBeforeMs: item.delayBeforeMs,
          timeoutMilliseconds: item.timeoutMilliseconds,
          isCancellable: true,
          stopRoutineOnFailure:
          _failurePolicy == RoutineFailurePolicy.stop,
        );
      }).toList();

      final recurrenceConfig = <String, dynamic>{};

      if (_recurrenceType == RoutineRecurrence.custom) {
        recurrenceConfig['weekdays'] =
        _selectedWeekdays.toList()..sort();
      }

      if (_recurrenceType == RoutineRecurrence.weekly) {
        recurrenceConfig['weekdays'] =
        _selectedWeekdays.toList()..sort();
      }

      final result = await provider.createRoutine(
        name: _nameController.text.trim(),
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        iconKey: _selectedIcon,
        colorHex: _colorToHex(_selectedColor),
        category: _category,
        activationPhrase:
        _allowVoiceActivation &&
            _activationPhraseController.text.trim().isNotEmpty
            ? _activationPhraseController.text.trim()
            : null,
        actions: actionInputs,
        isEnabled: _isEnabled,
        isPinned: _isPinned,
        isFavourite: _isFavourite,
        executionMode: _executionMode,
        failurePolicy: _failurePolicy,
        requiresConfirmation: _requiresConfirmation,
        requiresUnlockedDevice: _requiresUnlockedDevice,
        allowVoiceActivation: _allowVoiceActivation,
        allowManualActivation: _allowManualActivation,
        allowScheduledActivation: _allowScheduledActivation,
        recurrenceType: _allowScheduledActivation
            ? _recurrenceType
            : RoutineRecurrence.once,
        recurrenceConfig: recurrenceConfig,
        scheduledAt:
        _allowScheduledActivation ? _scheduledAt : null,
        recurrenceEndsAt:
        _allowScheduledActivation ? _recurrenceEndsAt : null,
        timezoneId: DateTime.now().timeZoneName,
        isScheduled: _allowScheduledActivation && _isScheduled,
        speakBeforeExecution: _speakBeforeExecution,
        startMessage: _speakBeforeExecution
            ? _startMessageController.text.trim()
            : null,
        speakAfterExecution: _speakAfterExecution,
        completionMessage: _speakAfterExecution
            ? _completionMessageController.text.trim()
            : null,
        notificationsEnabled: _notificationsEnabled,
        source: 'manual',
      );

      if (!mounted) return;

      if (result.isSuccess) {
        _showMessage(
          result.message ?? 'Routine created successfully.',
        );

        Navigator.of(context).pop(true);
      } else {
        _showMessage(
          result.message ?? 'Unable to create routine.',
          isError: true,
        );
      }
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        'Something went wrong while creating the routine.',
        isError: true,
      );

      debugPrint('CreateRoutineScreen._saveRoutine: $error');
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Add registered action
  // ---------------------------------------------------------------------------

  Future<void> _showActionPicker() async {
    if (widget.availableActions.isEmpty) {
      _showMessage(
        'No registered actions are available. Connect the action registry first.',
        isError: true,
      );
      return;
    }

    final selected = await showModalBottomSheet<RoutineActionOption>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _ActionPickerSheet(
          actions: widget.availableActions
              .where(
                (option) => !_selectedActions.any(
                  (selected) =>
              selected.option.actionId == option.actionId,
            ),
          )
              .toList(),
        );
      },
    );

    if (selected == null || !mounted) return;

    setState(() {
      _selectedActions.add(
        _SelectedRoutineAction(
          option: selected,
          isEnabled: true,
          isOptional: selected.isOptional,
          requiresConfirmation: selected.requiresConfirmation,
          requiresUnlockedDevice: selected.requiresUnlockedDevice,
        ),
      );
    });
  }

  void _removeAction(int index) {
    setState(() {
      _selectedActions.removeAt(index);
    });
  }

  void _moveAction(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) {
        newIndex--;
      }

      final action = _selectedActions.removeAt(oldIndex);
      _selectedActions.insert(newIndex, action);
    });
  }

  // ---------------------------------------------------------------------------
  // Schedule selection
  // ---------------------------------------------------------------------------

  Future<void> _selectSchedule() async {
    final now = DateTime.now();

    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
      builder: (context, child) => _datePickerTheme(child!),
    );

    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: _selectedTime ??
          TimeOfDay.fromDateTime(
            _scheduledAt ?? now.add(const Duration(minutes: 5)),
          ),
      builder: (context, child) => _datePickerTheme(child!),
    );

    if (time == null || !mounted) return;

    final combined = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );

    if (!combined.isAfter(DateTime.now())) {
      _showMessage(
        'Choose a future date and time.',
        isError: true,
      );
      return;
    }

    setState(() {
      _scheduledAt = combined;
      _selectedTime = time;
      _isScheduled = true;
    });
  }

  Future<void> _selectRecurrenceEndDate() async {
    final now = DateTime.now();

    final initial = _recurrenceEndsAt ??
        _scheduledAt ??
        now.add(const Duration(days: 30));

    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(
        (_scheduledAt ?? now).year,
        (_scheduledAt ?? now).month,
        (_scheduledAt ?? now).day,
      ),
      lastDate: DateTime(now.year + 10),
      builder: (context, child) => _datePickerTheme(child!),
    );

    if (date == null || !mounted) return;

    setState(() {
      _recurrenceEndsAt = DateTime(
        date.year,
        date.month,
        date.day,
        23,
        59,
      );
    });
  }

  Widget _datePickerTheme(Widget child) {
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(context).colorScheme.copyWith(
          primary: AppColors.primary,
          surface: Colors.white,
        ),
      ),
      child: child,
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

  String _colorToHex(Color color) {
    return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
  }

  String _formatDateTime(DateTime dateTime) {
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(dateTime);

    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(
      TimeOfDay.fromDateTime(dateTime),
    );

    return '$date • $time';
  }

  // ---------------------------------------------------------------------------
  // Main screen
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        title: const Text(
          'Create Routine',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        backgroundColor: AppColors.scaffoldBackground,
        elevation: 0,
        iconTheme: const IconThemeData(
          color: AppColors.textPrimary,
        ),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                children: [
                  _buildIntro(),
                  const SizedBox(height: 20),
                  _buildBasicDetails(),
                  const SizedBox(height: 16),
                  _buildAppearance(),
                  const SizedBox(height: 16),
                  _buildActions(),
                  const SizedBox(height: 16),
                  _buildActivation(),
                  const SizedBox(height: 16),
                  if (_allowScheduledActivation) ...[
                    _buildSchedule(),
                    const SizedBox(height: 16),
                  ],
                  _buildExecutionSettings(),
                  const SizedBox(height: 16),
                  _buildVoiceMessages(),
                  const SizedBox(height: 16),
                  _buildPreferences(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
            _buildBottomButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildIntro() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.assistantGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Container(
            height: 54,
            width: 54,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(17),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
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
                  'Create your own routine',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Bring multiple Kutty actions together into one useful workflow.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBasicDetails() {
    return _section(
      title: 'Basic details',
      subtitle: 'Give your routine a name and purpose.',
      icon: Icons.edit_note_rounded,
      children: [
        _input(
          controller: _nameController,
          label: 'Routine name',
          hint: 'Example: Morning Routine',
          icon: Icons.drive_file_rename_outline_rounded,
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Enter a routine name.';
            }

            if (value.trim().length > 100) {
              return 'Routine name cannot exceed 100 characters.';
            }

            return null;
          },
        ),
        const SizedBox(height: 13),
        _input(
          controller: _descriptionController,
          label: 'Description (optional)',
          hint: 'What should this routine do?',
          icon: Icons.notes_rounded,
          maxLines: 3,
          validator: (value) {
            if (value != null && value.length > 2000) {
              return 'Description cannot exceed 2000 characters.';
            }

            return null;
          },
        ),
        const SizedBox(height: 13),
        DropdownButtonFormField<String>(
          value: _category,
          decoration: _decoration(
            label: 'Category',
            icon: Icons.category_outlined,
          ),
          items: _categories
              .map(
                (category) => DropdownMenuItem(
              value: category,
              child: Text(_capitalize(category)),
            ),
          )
              .toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() => _category = value);
            }
          },
        ),
      ],
    );
  }

  Widget _buildAppearance() {
    return _section(
      title: 'Appearance',
      subtitle: 'Choose how the routine appears in Kutty.',
      icon: Icons.palette_outlined,
      children: [
        const Text(
          'Icon',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: _icons.map((icon) {
            final selected = _selectedIcon == icon;

            return GestureDetector(
              onTap: () => setState(() => _selectedIcon = icon),
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.lavenderBackground
                      : AppColors.inputBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected
                        ? AppColors.primary
                        : AppColors.border,
                    width: selected ? 1.6 : 1,
                  ),
                ),
                child: Icon(
                  _iconFor(icon),
                  color: selected
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
        const Text(
          'Card colour',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          children: _colors.map((color) {
            final selected = _selectedColor == color;

            return GestureDetector(
              onTap: () => setState(() => _selectedColor = color),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? AppColors.textPrimary : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: selected
                    ? const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 19,
                )
                    : null,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildActions() {
    return _section(
      title: 'Routine actions',
      subtitle: 'Add registered actions in the order Kutty should perform them.',
      icon: Icons.account_tree_outlined,
      trailing: Text(
        '${_selectedActions.length}/50',
        style: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
      children: [
        if (_selectedActions.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 22,
            ),
            decoration: BoxDecoration(
              color: AppColors.inputBackground,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: const Column(
              children: [
                Icon(
                  Icons.playlist_add_rounded,
                  size: 35,
                  color: AppColors.textTertiary,
                ),
                SizedBox(height: 8),
                Text(
                  'No actions added yet',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Add at least one registered action to create a useful routine.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _selectedActions.length,
            onReorder: _moveAction,
            itemBuilder: (context, index) {
              final item = _selectedActions[index];

              return _ActionEditorTile(
                key: ValueKey(item.option.actionId),
                index: index,
                item: item,
                onChanged: () => setState(() {}),
                onRemove: () => _removeAction(index),
              );
            },
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _selectedActions.length >= 50
              ? null
              : _showActionPicker,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add action'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.primary),
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActivation() {
    return _section(
      title: 'Activation methods',
      subtitle: 'Choose how you want to start this routine.',
      icon: Icons.touch_app_rounded,
      children: [
        _switchTile(
          title: 'Manual activation',
          subtitle: 'Start from the routines screen.',
          icon: Icons.touch_app_outlined,
          value: _allowManualActivation,
          onChanged: (value) =>
              setState(() => _allowManualActivation = value),
        ),
        _switchTile(
          title: 'Voice activation',
          subtitle: 'Start using a custom spoken phrase.',
          icon: Icons.mic_none_rounded,
          value: _allowVoiceActivation,
          onChanged: (value) =>
              setState(() => _allowVoiceActivation = value),
        ),
        if (_allowVoiceActivation) ...[
          const SizedBox(height: 10),
          _input(
            controller: _activationPhraseController,
            label: 'Activation phrase',
            hint: 'Example: Start my study routine',
            icon: Icons.record_voice_over_rounded,
            validator: (value) {
              if (_allowVoiceActivation &&
                  value != null &&
                  value.length > 150) {
                return 'Phrase cannot exceed 150 characters.';
              }

              return null;
            },
          ),
          const SizedBox(height: 6),
          const Text(
            'This phrase activates the routine through Kutty. It does not change the Android wake phrase.',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        const Divider(height: 24, color: AppColors.divider),
        _switchTile(
          title: 'Scheduled activation',
          subtitle: 'Run the routine at a chosen time.',
          icon: Icons.schedule_rounded,
          value: _allowScheduledActivation,
          onChanged: (value) {
            setState(() {
              _allowScheduledActivation = value;
              _isScheduled = value;

              if (!value) {
                _scheduledAt = null;
                _recurrenceEndsAt = null;
              }
            });
          },
        ),
      ],
    );
  }

  Widget _buildSchedule() {
    return _section(
      title: 'Schedule',
      subtitle: 'Configure when Kutty should start this routine.',
      icon: Icons.calendar_month_rounded,
      children: [
        InkWell(
          onTap: _selectSchedule,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: AppColors.inputBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.event_available_rounded,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Start date and time',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _scheduledAt == null
                            ? 'Choose date and time'
                            : _formatDateTime(_scheduledAt!),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: _recurrenceType,
          decoration: _decoration(
            label: 'Repeat',
            icon: Icons.repeat_rounded,
          ),
          items: const [
            DropdownMenuItem(
              value: RoutineRecurrence.once,
              child: Text('Does not repeat'),
            ),
            DropdownMenuItem(
              value: RoutineRecurrence.daily,
              child: Text('Every day'),
            ),
            DropdownMenuItem(
              value: RoutineRecurrence.weekly,
              child: Text('Every week'),
            ),
            DropdownMenuItem(
              value: RoutineRecurrence.monthly,
              child: Text('Every month'),
            ),
            DropdownMenuItem(
              value: RoutineRecurrence.yearly,
              child: Text('Every year'),
            ),
            DropdownMenuItem(
              value: RoutineRecurrence.custom,
              child: Text('Custom weekdays'),
            ),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _recurrenceType = value);
            }
          },
        ),
        if (_recurrenceType == RoutineRecurrence.weekly ||
            _recurrenceType == RoutineRecurrence.custom) ...[
          const SizedBox(height: 14),
          const Text(
            'Repeat on',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: List.generate(7, (index) {
              final day = index + 1;
              final labels = [
                'Mon',
                'Tue',
                'Wed',
                'Thu',
                'Fri',
                'Sat',
                'Sun',
              ];

              final selected = _selectedWeekdays.contains(day);

              return FilterChip(
                label: Text(labels[index]),
                selected: selected,
                onSelected: (value) {
                  setState(() {
                    if (value) {
                      _selectedWeekdays.add(day);
                    } else {
                      _selectedWeekdays.remove(day);
                    }
                  });
                },
                selectedColor: AppColors.lavenderBackground,
                checkmarkColor: AppColors.primary,
              );
            }),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _selectRecurrenceEndDate,
          icon: const Icon(Icons.event_busy_rounded),
          label: Text(
            _recurrenceEndsAt == null
                ? 'Set repeat end date (optional)'
                : 'Ends: ${MaterialLocalizations.of(context).formatMediumDate(_recurrenceEndsAt!)}',
          ),
        ),
        if (_recurrenceEndsAt != null)
          TextButton(
            onPressed: () =>
                setState(() => _recurrenceEndsAt = null),
            child: const Text('Remove end date'),
          ),
      ],
    );
  }

  Widget _buildExecutionSettings() {
    return _section(
      title: 'Execution settings',
      subtitle: 'Control how Kutty handles the routine.',
      icon: Icons.settings_suggest_rounded,
      children: [
        DropdownButtonFormField<String>(
          value: _executionMode,
          decoration: _decoration(
            label: 'Execution mode',
            icon: Icons.account_tree_outlined,
          ),
          items: const [
            DropdownMenuItem(
              value: RoutineExecutionMode.sequential,
              child: Text('Sequential — one action at a time'),
            ),
            DropdownMenuItem(
              value: RoutineExecutionMode.conditional,
              child: Text('Conditional — evaluate supported conditions'),
            ),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _executionMode = value);
            }
          },
        ),
        const SizedBox(height: 13),
        DropdownButtonFormField<String>(
          value: _failurePolicy,
          decoration: _decoration(
            label: 'When an action fails',
            icon: Icons.error_outline_rounded,
          ),
          items: const [
            DropdownMenuItem(
              value: RoutineFailurePolicy.stop,
              child: Text('Stop the routine'),
            ),
            DropdownMenuItem(
              value: RoutineFailurePolicy.continueRemaining,
              child: Text('Continue remaining actions'),
            ),
            DropdownMenuItem(
              value: RoutineFailurePolicy.askUser,
              child: Text('Ask me what to do'),
            ),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _failurePolicy = value);
            }
          },
        ),
        const SizedBox(height: 12),
        _switchTile(
          title: 'Ask before execution',
          subtitle: 'Confirm before starting the complete routine.',
          icon: Icons.verified_user_outlined,
          value: _requiresConfirmation,
          onChanged: (value) =>
              setState(() => _requiresConfirmation = value),
        ),
        _switchTile(
          title: 'Require unlocked device',
          subtitle: 'Do not start while the device is locked.',
          icon: Icons.lock_outline_rounded,
          value: _requiresUnlockedDevice,
          onChanged: (value) =>
              setState(() => _requiresUnlockedDevice = value),
        ),
      ],
    );
  }

  Widget _buildVoiceMessages() {
    return _section(
      title: 'Kutty voice messages',
      subtitle: 'Choose what Kutty should say during this routine.',
      icon: Icons.record_voice_over_rounded,
      children: [
        _switchTile(
          title: 'Speak before execution',
          subtitle: 'Say a message before starting.',
          icon: Icons.volume_up_outlined,
          value: _speakBeforeExecution,
          onChanged: (value) =>
              setState(() => _speakBeforeExecution = value),
        ),
        if (_speakBeforeExecution) ...[
          const SizedBox(height: 10),
          _input(
            controller: _startMessageController,
            label: 'Starting message',
            hint: 'Example: Let us start your study routine.',
            icon: Icons.chat_bubble_outline_rounded,
            maxLines: 2,
          ),
        ],
        const Divider(height: 22, color: AppColors.divider),
        _switchTile(
          title: 'Speak after execution',
          subtitle: 'Say a message after successful completion.',
          icon: Icons.campaign_outlined,
          value: _speakAfterExecution,
          onChanged: (value) =>
              setState(() => _speakAfterExecution = value),
        ),
        if (_speakAfterExecution) ...[
          const SizedBox(height: 10),
          _input(
            controller: _completionMessageController,
            label: 'Completion message',
            hint: 'Example: Your routine is complete!',
            icon: Icons.chat_rounded,
            maxLines: 2,
          ),
        ],
      ],
    );
  }

  Widget _buildPreferences() {
    return _section(
      title: 'Preferences',
      subtitle: 'Manage how this routine is displayed.',
      icon: Icons.tune_rounded,
      children: [
        _switchTile(
          title: 'Enable routine',
          subtitle: 'Allow this routine to be activated.',
          icon: Icons.power_settings_new_rounded,
          value: _isEnabled,
          onChanged: (value) => setState(() => _isEnabled = value),
        ),
        _switchTile(
          title: 'Pin to dashboard',
          subtitle: 'Keep this routine easy to access.',
          icon: Icons.push_pin_outlined,
          value: _isPinned,
          onChanged: (value) => setState(() => _isPinned = value),
        ),
        _switchTile(
          title: 'Add to favourites',
          subtitle: 'Show this routine in your favourites.',
          icon: Icons.favorite_border_rounded,
          value: _isFavourite,
          onChanged: (value) => setState(() => _isFavourite = value),
        ),
        _switchTile(
          title: 'Execution notifications',
          subtitle: 'Show routine execution notifications.',
          icon: Icons.notifications_none_rounded,
          value: _notificationsEnabled,
          onChanged: (value) =>
              setState(() => _notificationsEnabled = value),
        ),
      ],
    );
  }

  Widget _buildBottomButton() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: FilledButton.icon(
            onPressed: _isSaving ? null : _saveRoutine,
            icon: _isSaving
                ? const SizedBox(
              height: 19,
              width: 19,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : const Icon(Icons.check_circle_outline_rounded),
            label: Text(
              _isSaving ? 'Saving routine...' : 'Create routine',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Reusable widgets
  // ---------------------------------------------------------------------------

  Widget _section({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Widget> children,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 12,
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
                  color: AppColors.lavenderBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: AppColors.primary,
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    );
  }

  Widget _input({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      validator: validator,
      textCapitalization: TextCapitalization.sentences,
      decoration: _decoration(
        label: label,
        hint: hint,
        icon: icon,
      ),
    );
  }

  InputDecoration _decoration({
    required String label,
    String? hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20),
      filled: true,
      fillColor: AppColors.inputBackground,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.error),
      ),
    );
  }

  Widget _switchTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      secondary: Icon(
        icon,
        color: AppColors.primary,
        size: 21,
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
          fontSize: 13,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 11,
        ),
      ),
      value: value,
      activeTrackColor: AppColors.primary,
      onChanged: onChanged,
    );
  }

  String _capitalize(String value) {
    if (value.isEmpty) return value;

    return value[0].toUpperCase() + value.substring(1);
  }

  IconData _iconFor(String key) {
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
}

// -----------------------------------------------------------------------------
// Selected action state
// -----------------------------------------------------------------------------

class _SelectedRoutineAction {
  _SelectedRoutineAction({
    required this.option,
    required this.isEnabled,
    required this.isOptional,
    required this.requiresConfirmation,
    required this.requiresUnlockedDevice,
    this.delayBeforeMs = 0,
    this.timeoutMilliseconds = 10000,
  });

  final RoutineActionOption option;

  bool isEnabled;
  bool isOptional;
  bool requiresConfirmation;
  bool requiresUnlockedDevice;

  int delayBeforeMs;
  int timeoutMilliseconds;
}

// -----------------------------------------------------------------------------
// Action editor tile
// -----------------------------------------------------------------------------

class _ActionEditorTile extends StatelessWidget {
  const _ActionEditorTile({
    super.key,
    required this.index,
    required this.item,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final _SelectedRoutineAction item;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.inputBackground,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: const Icon(
                  Icons.drag_indicator_rounded,
                  color: AppColors.textTertiary,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                  color: AppColors.lavenderBackground,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  item.option.icon,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${index + 1}. ${item.option.name}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                    if (item.option.description != null)
                      Text(
                        item.option.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRemove,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.error,
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: AppColors.divider),
          _smallSwitch(
            'Enable this action',
            item.isEnabled,
                (value) {
              item.isEnabled = value;
              onChanged();
            },
          ),
          _smallSwitch(
            'Optional action',
            item.isOptional,
                (value) {
              item.isOptional = value;
              onChanged();
            },
          ),
          _smallSwitch(
            'Require confirmation',
            item.requiresConfirmation,
                (value) {
              item.requiresConfirmation = value;
              onChanged();
            },
          ),
          _smallSwitch(
            'Require unlocked device',
            item.requiresUnlockedDevice,
                (value) {
              item.requiresUnlockedDevice = value;
              onChanged();
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Delay before action',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              SizedBox(
                width: 105,
                child: DropdownButtonFormField<int>(
                  value: item.delayBeforeMs,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('None')),
                    DropdownMenuItem(value: 1000, child: Text('1 sec')),
                    DropdownMenuItem(value: 3000, child: Text('3 sec')),
                    DropdownMenuItem(value: 5000, child: Text('5 sec')),
                    DropdownMenuItem(value: 10000, child: Text('10 sec')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    item.delayBeforeMs = value;
                    onChanged();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _smallSwitch(
      String title,
      bool value,
      ValueChanged<bool> onChanged,
      ) {
    return SwitchListTile.adaptive(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        title,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 12,
        ),
      ),
      value: value,
      activeTrackColor: AppColors.primary,
      onChanged: onChanged,
    );
  }
}

// -----------------------------------------------------------------------------
// Registered action picker
// -----------------------------------------------------------------------------

class _ActionPickerSheet extends StatelessWidget {
  const _ActionPickerSheet({
    required this.actions,
  });

  final List<RoutineActionOption> actions;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(24),
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              height: 4,
              width: 42,
              decoration: BoxDecoration(
                color: AppColors.borderDark,
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Choose an action',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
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
            const Divider(height: 1, color: AppColors.divider),
            Expanded(
              child: actions.isEmpty
                  ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'All available registered actions have already been added.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              )
                  : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: actions.length,
                separatorBuilder: (_, __) =>
                const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final action = actions[index];

                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(
                        color: AppColors.border,
                      ),
                    ),
                    tileColor: AppColors.inputBackground,
                    leading: CircleAvatar(
                      backgroundColor:
                      AppColors.lavenderBackground,
                      child: Icon(
                        action.icon,
                        color: AppColors.primary,
                      ),
                    ),
                    title: Text(
                      action.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      action.description ??
                          action.category,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(
                      Icons.add_circle_outline_rounded,
                      color: AppColors.primary,
                    ),
                    onTap: () => Navigator.pop(context, action),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
