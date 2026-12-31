import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/custom_command_model.dart';
import '../providers/custom_commands_provider.dart';

/// Creates and edits local custom-command definitions for Kutty.
///
/// Saving a command does not grant app access, Android permissions, or
/// permission to bypass the trusted action registry. Those checks must happen
/// again in the command execution layer immediately before an action runs.
class AddCommandScreen extends StatefulWidget {
  final CustomCommandModel? command;

  const AddCommandScreen({
    super.key,
    this.command,
  });

  bool get isEditing => command != null;

  @override
  State<AddCommandScreen> createState() => _AddCommandScreenState();
}

class _AddCommandScreenState extends State<AddCommandScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _phraseController;
  late final TextEditingController _alternativePhrasesController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _argumentsController;
  late final TextEditingController _tagsController;

  late CustomCommandCategory _category;
  late CustomCommandRisk _risk;
  late String _actionId;

  bool _isEnabled = false;
  bool _voiceEnabled = true;
  bool _textEnabled = true;
  bool _requiresConfirmation = false;
  bool _allowInRoutines = true;
  bool _isSaving = false;
  String? _formError;

  final List<_ActionOption> _availableActions = const [
    _ActionOption(
      id: 'app.launch',
      title: 'Launch an approved app',
      description:
      'Launches an app only when the user has approved that app and '
          'the launch capability in App Access Manager.',
      category: CustomCommandCategory.apps,
      minimumRisk: CustomCommandRisk.low,
      requiredCapabilities: ['launchApp'],
      requiredPermissions: [],
      argumentsExample: {'packageName': 'com.example.approvedapp'},
    ),
    _ActionOption(
      id: 'communication.open_dialer',
      title: 'Open phone dialer',
      description:
      'Opens the Android dialer with a number. The execution handler '
          'must validate the number and use supported Android intents.',
      category: CustomCommandCategory.communication,
      minimumRisk: CustomCommandRisk.medium,
      requiredCapabilities: [],
      requiredPermissions: ['phone'],
      argumentsExample: {'phoneNumber': '+919876543210'},
    ),
    _ActionOption(
      id: 'communication.open_whatsapp',
      title: 'Open WhatsApp chat',
      description:
      'Opens a WhatsApp chat through a supported intent. It does not '
          'send a message automatically or bypass user confirmation.',
      category: CustomCommandCategory.communication,
      minimumRisk: CustomCommandRisk.medium,
      requiredCapabilities: ['launchApp', 'openSupportedContent'],
      requiredPermissions: [],
      argumentsExample: {
        'phoneNumber': '+919876543210',
        'message': 'Hello!',
      },
    ),
    _ActionOption(
      id: 'organizer.create_alarm',
      title: 'Create alarm',
      description:
      'Requests alarm creation through the Android alarm handler. '
          'Exact-alarm access may be required on some Android versions.',
      category: CustomCommandCategory.organizer,
      minimumRisk: CustomCommandRisk.medium,
      requiredCapabilities: [],
      requiredPermissions: ['exactAlarm'],
      argumentsExample: {
        'hour': 6,
        'minute': 0,
        'label': 'Morning alarm',
      },
    ),
    _ActionOption(
      id: 'organizer.create_reminder',
      title: 'Create local reminder',
      description:
      'Creates a reminder stored locally by Kutty. Notification '
          'permission and scheduling support are checked at runtime.',
      category: CustomCommandCategory.organizer,
      minimumRisk: CustomCommandRisk.low,
      requiredCapabilities: [],
      requiredPermissions: ['notifications'],
      argumentsExample: {
        'title': 'My reminder',
        'dateTime': '2026-12-01T09:00:00',
      },
    ),
    _ActionOption(
      id: 'device.bluetooth',
      title: 'Bluetooth control',
      description:
      'Requests a supported Bluetooth operation. Android version, '
          'device policy and runtime permissions determine what is allowed.',
      category: CustomCommandCategory.deviceControls,
      minimumRisk: CustomCommandRisk.high,
      requiredCapabilities: [],
      requiredPermissions: ['bluetooth'],
      argumentsExample: {'enabled': true},
    ),
    _ActionOption(
      id: 'routine.run',
      title: 'Run an existing routine',
      description:
      'Requests a previously configured routine by ID. Every action '
          'inside that routine must be checked independently.',
      category: CustomCommandCategory.routines,
      minimumRisk: CustomCommandRisk.medium,
      requiredCapabilities: [],
      requiredPermissions: [],
      argumentsExample: {'routineId': 'your_routine_id'},
    ),
  ];

  @override
  void initState() {
    super.initState();

    final existing = widget.command;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _phraseController = TextEditingController(text: existing?.phrase ?? '');
    _alternativePhrasesController = TextEditingController(
      text: existing?.alternativePhrases.join('\n') ?? '',
    );
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _argumentsController = TextEditingController(
      text: existing == null
          ? _formatJson(_availableActions.first.argumentsExample)
          : _formatJson(existing.actionArguments),
    );
    _tagsController = TextEditingController(
      text: existing?.tags.join(', ') ?? '',
    );

    _category = existing?.category ?? _availableActions.first.category;
    _risk = existing?.risk ?? _availableActions.first.minimumRisk;
    _actionId = existing?.actionId ?? _availableActions.first.id;

    // New commands start disabled. The user must explicitly enable them after
    // saving; this still does not grant Approved Apps access or permissions.
    _isEnabled = existing?.isEnabled ?? false;
    _voiceEnabled = existing?.voiceEnabled ?? true;
    _textEnabled = existing?.textEnabled ?? true;
    _requiresConfirmation =
        existing?.requiresConfirmation ?? false;
    _allowInRoutines = existing?.allowInRoutines ?? true;

    final action = _selectedAction;
    if (action != null && _riskRank(_risk) < _riskRank(action.minimumRisk)) {
      _risk = action.minimumRisk;
    }
    if (_risk == CustomCommandRisk.high ||
        _risk == CustomCommandRisk.critical) {
      _requiresConfirmation = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phraseController.dispose();
    _alternativePhrasesController.dispose();
    _descriptionController.dispose();
    _argumentsController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // HELPERS
  // ---------------------------------------------------------------------------

  static String _formatJson(Map<String, dynamic> value) =>
      const JsonEncoder.withIndent('  ').convert(value);

  _ActionOption? get _selectedAction {
    for (final action in _availableActions) {
      if (action.id == _actionId) return action;
    }
    return null;
  }

  bool get _hasUnsupportedExistingAction =>
      widget.command != null && _selectedAction == null;

  List<String> _parseLines(String value) {
    final seen = <String>{};
    final result = <String>[];
    for (final line in value.split('\n')) {
      final phrase = line.trim();
      if (phrase.isEmpty) continue;
      final normalized = CustomCommandModel.normalizePhrase(phrase);
      if (normalized.isNotEmpty && seen.add(normalized)) {
        result.add(phrase);
      }
    }
    return result;
  }

  List<String> _parseCommaSeparated(String value) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in value.split(',')) {
      final value = item.trim();
      if (value.isEmpty) continue;
      final normalized = value.toLowerCase();
      if (seen.add(normalized)) result.add(value);
    }
    return result;
  }

  String _generateCommandId() {
    final randomPart = Random.secure().nextInt(1 << 32);
    return 'custom_${DateTime.now().microsecondsSinceEpoch}_$randomPart';
  }

  Map<String, dynamic>? _parseArguments() {
    try {
      final decoded = jsonDecode(_argumentsController.text.trim());
      if (decoded is! Map) return null;
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
  }

  int _riskRank(CustomCommandRisk risk) {
    switch (risk) {
      case CustomCommandRisk.low:
        return 0;
      case CustomCommandRisk.medium:
        return 1;
      case CustomCommandRisk.high:
        return 2;
      case CustomCommandRisk.critical:
        return 3;
    }
  }

  void _onActionChanged(String? value) {
    if (value == null) return;
    final action = _availableActions.firstWhere((item) => item.id == value);

    setState(() {
      _actionId = action.id;
      _category = action.category;
      if (_riskRank(_risk) < _riskRank(action.minimumRisk)) {
        _risk = action.minimumRisk;
      }
      _argumentsController.text = _formatJson(action.argumentsExample);
      if (_risk == CustomCommandRisk.high ||
          _risk == CustomCommandRisk.critical) {
        _requiresConfirmation = true;
      }
    });
  }

  void _onRiskChanged(CustomCommandRisk? value) {
    if (value == null) return;
    final action = _selectedAction;
    final minimumRisk = action?.minimumRisk ?? CustomCommandRisk.low;
    final effectiveRisk = _riskRank(value) < _riskRank(minimumRisk)
        ? minimumRisk
        : value;

    setState(() {
      _risk = effectiveRisk;
      if (effectiveRisk == CustomCommandRisk.high ||
          effectiveRisk == CustomCommandRisk.critical) {
        _requiresConfirmation = true;
      }
    });
  }

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  String? _validateName(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter a command name.';
    if (text.length > 80) return 'Name cannot exceed 80 characters.';
    return null;
  }

  String? _validatePhrase(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter the main command phrase.';
    if (text.length > 200) return 'Phrase cannot exceed 200 characters.';
    if (CustomCommandModel.normalizePhrase(text).isEmpty) {
      return 'Enter a phrase containing letters or numbers.';
    }
    return null;
  }

  String? _validateAlternativePhrases(String? value) {
    final phrases = _parseLines(value ?? '');
    if (phrases.length > 20) {
      return 'You can add up to 20 alternative phrases.';
    }
    final primary = CustomCommandModel.normalizePhrase(
      _phraseController.text,
    );
    final seen = <String>{primary};
    for (final phrase in phrases) {
      final normalized = CustomCommandModel.normalizePhrase(phrase);
      if (!seen.add(normalized)) {
        return 'An alternative phrase duplicates another phrase.';
      }
    }
    return null;
  }

  String? _validateArguments(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter a JSON object for the action arguments.';
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) return 'Arguments must be a JSON object.';
      jsonEncode(decoded);
    } catch (_) {
      return 'Enter valid JSON. Example: {"key": "value"}';
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // SAVE
  // ---------------------------------------------------------------------------

  Future<void> _saveCommand() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    if (!_voiceEnabled && !_textEnabled) {
      setState(() {
        _formError = 'Enable at least one input method: voice or text.';
      });
      return;
    }

    if (_hasUnsupportedExistingAction) {
      setState(() {
        _formError =
        'This command uses an action that is not in the current '
            'supported-action list. Choose a supported action before saving.';
      });
      return;
    }

    final arguments = _parseArguments();
    if (arguments == null) {
      setState(() {
        _formError = 'Action arguments must be a valid JSON object.';
      });
      return;
    }

    final now = DateTime.now();
    final existing = widget.command;
    final selectedAction = _selectedAction;

    // Do not allow a user-editable risk value to understate the action's
    // minimum risk from this screen's action catalog.
    final effectiveRisk = selectedAction != null &&
        _riskRank(_risk) < _riskRank(selectedAction.minimumRisk)
        ? selectedAction.minimumRisk
        : _risk;

    final requiresConfirmation = _requiresConfirmation ||
        effectiveRisk == CustomCommandRisk.high ||
        effectiveRisk == CustomCommandRisk.critical;

    final command = CustomCommandModel(
      commandId: existing?.commandId ?? _generateCommandId(),
      userId: existing?.userId ?? '',
      name: _nameController.text.trim(),
      phrase: _phraseController.text.trim(),
      alternativePhrases: _parseLines(
        _alternativePhrasesController.text,
      ),
      actionId: _actionId,
      actionArguments: arguments,
      description: _descriptionController.text.trim(),
      category: _category,
      risk: effectiveRisk,
      requiredPermissions: selectedAction?.requiredPermissions ??
          (existing?.requiredPermissions ?? const <String>[]),
      isEnabled: _isEnabled,
      requiresConfirmation: requiresConfirmation,
      voiceEnabled: _voiceEnabled,
      textEnabled: _textEnabled,
      routineId: existing?.routineId,
      tags: _parseCommaSeparated(_tagsController.text),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      lastUsedAt: existing?.lastUsedAt,
      usageCount: existing?.usageCount ?? 0,
      disabledReason: _isEnabled ? null : existing?.disabledReason,
      allowInRoutines: _allowInRoutines,
      lastExecutionStatus:
      existing?.lastExecutionStatus ??
          CustomCommandExecutionStatus.neverUsed,
      lastExecutionErrorCode: existing?.lastExecutionErrorCode,
      deletedAt: existing?.deletedAt,
    );

    final errors = command.validate();
    if (errors.isNotEmpty) {
      setState(() => _formError = errors.join('\n'));
      return;
    }

    setState(() {
      _isSaving = true;
      _formError = null;
    });

    try {
      final provider = context.read<CustomCommandsProvider>();
      final result = existing == null
          ? await provider.createCommand(command)
          : await provider.updateCommand(command);

      if (!mounted) return;

      if (result.isSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              existing == null
                  ? 'Custom command created successfully.'
                  : 'Custom command updated successfully.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pop(result.data ?? command);
      } else {
        setState(() {
          _formError = result.errors.isNotEmpty
              ? '${result.message}\n${result.errors.join('\n')}'
              : result.message;
        });
      }
    } catch (error, stackTrace) {
      debugPrint('Custom command save failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _formError = 'Unable to save the command. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ---------------------------------------------------------------------------
  // SCREEN
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: Text(
          widget.isEditing ? 'Edit Command' : 'Add Custom Command',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: colors.surface,
        elevation: 0,
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              _buildIntroCard(colors),
              const SizedBox(height: 24),
              _buildSectionTitle(
                'Command details',
                'Choose a name and the phrases Kutty should recognise.',
              ),
              const SizedBox(height: 14),
              _buildTextField(
                controller: _nameController,
                label: 'Command name',
                hint: 'Example: Open YouTube',
                icon: Icons.label_outline_rounded,
                maxLength: 80,
                validator: _validateName,
              ),
              const SizedBox(height: 14),
              _buildTextField(
                controller: _phraseController,
                label: 'Main trigger phrase',
                hint: 'Example: Open YouTube',
                icon: Icons.record_voice_over_rounded,
                maxLength: 200,
                validator: _validatePhrase,
                onChanged: (_) {
                  if (_formKey.currentState != null) {
                    _formKey.currentState!.validate();
                  }
                },
              ),
              const SizedBox(height: 14),
              _buildTextField(
                controller: _alternativePhrasesController,
                label: 'Alternative phrases',
                hint: 'Launch YouTube\nStart YouTube\nOpen my video app',
                icon: Icons.format_list_bulleted_rounded,
                maxLines: 4,
                helper:
                'Enter one phrase per line. Maximum 20. Phrases must '
                    'be unique across your commands.',
                validator: _validateAlternativePhrases,
              ),
              const SizedBox(height: 14),
              _buildTextField(
                controller: _descriptionController,
                label: 'Description (optional)',
                hint: 'Describe what this command does.',
                icon: Icons.description_outlined,
                maxLines: 3,
                maxLength: 500,
              ),
              const SizedBox(height: 26),
              _buildSectionTitle(
                'Action configuration',
                'Choose an action supported by Kutty. The action registry '
                    'and its argument schema remain authoritative.',
              ),
              const SizedBox(height: 14),
              _buildActionDropdown(),
              const SizedBox(height: 14),
              _buildActionDescription(colors),
              const SizedBox(height: 14),
              _buildDropdown<CustomCommandCategory>(
                label: 'Category',
                value: _category,
                icon: Icons.category_outlined,
                items: CustomCommandCategory.values
                    .map(
                      (category) => DropdownMenuItem(
                    value: category,
                    child: Text(_categoryLabel(category)),
                  ),
                )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _category = value);
                },
              ),
              const SizedBox(height: 14),
              _buildTextField(
                controller: _argumentsController,
                label: 'Action arguments (JSON)',
                hint: '{\n  "packageName": "com.example.app"\n}',
                icon: Icons.data_object_rounded,
                maxLines: 7,
                helper:
                'These values are parameters only, not executable code. '
                    'The trusted handler must validate every key and value.',
                validator: _validateArguments,
              ),
              const SizedBox(height: 14),
              _buildRequiredCapabilities(),
              const SizedBox(height: 26),
              _buildSectionTitle(
                'Safety and confirmation',
                'Risk and confirmation are enforced again when a command '
                    'is executed.',
              ),
              const SizedBox(height: 14),
              _buildDropdown<CustomCommandRisk>(
                label: 'Action risk',
                value: _risk,
                icon: Icons.shield_outlined,
                items: CustomCommandRisk.values
                    .map(
                      (risk) => DropdownMenuItem(
                    value: risk,
                    child: Text(_riskLabel(risk)),
                  ),
                )
                    .toList(),
                onChanged: _onRiskChanged,
              ),
              const SizedBox(height: 10),
              _buildSwitchTile(
                title: 'Require confirmation',
                subtitle: 'Ask before Kutty performs this action.',
                value: _requiresConfirmation ||
                    _risk == CustomCommandRisk.high ||
                    _risk == CustomCommandRisk.critical,
                icon: Icons.verified_user_outlined,
                onChanged: (value) {
                  if ((_risk == CustomCommandRisk.high ||
                      _risk == CustomCommandRisk.critical) &&
                      !value) {
                    setState(() => _requiresConfirmation = true);
                    return;
                  }
                  setState(() => _requiresConfirmation = value);
                },
              ),
              _buildSafetyNote(colors),
              const SizedBox(height: 26),
              _buildSectionTitle(
                'Trigger and routine settings',
                'Choose how and where this command can be selected.',
              ),
              const SizedBox(height: 12),
              _buildSwitchTile(
                title: 'Voice activation',
                subtitle: 'Allow this phrase through voice input.',
                value: _voiceEnabled,
                icon: Icons.mic_none_rounded,
                onChanged: (value) {
                  setState(() {
                    _voiceEnabled = value;
                    if (!value && !_textEnabled) _textEnabled = true;
                  });
                },
              ),
              _buildSwitchTile(
                title: 'Text activation',
                subtitle: 'Allow this command through typed input.',
                value: _textEnabled,
                icon: Icons.keyboard_alt_outlined,
                onChanged: (value) {
                  setState(() {
                    _textEnabled = value;
                    if (!value && !_voiceEnabled) _voiceEnabled = true;
                  });
                },
              ),
              _buildSwitchTile(
                title: 'Allow in routines',
                subtitle:
                'Permit a routine to reference this command. Each '
                    'routine action still requires its own safety checks.',
                value: _allowInRoutines,
                icon: Icons.auto_awesome_motion_rounded,
                onChanged: (value) =>
                    setState(() => _allowInRoutines = value),
              ),
              _buildSwitchTile(
                title: 'Enable command',
                subtitle:
                'Allow matching after save. This does not grant app '
                    'approval or Android permissions.',
                value: _isEnabled,
                icon: Icons.power_settings_new_rounded,
                onChanged: (value) => setState(() => _isEnabled = value),
              ),
              const SizedBox(height: 22),
              _buildTextField(
                controller: _tagsController,
                label: 'Tags (optional)',
                hint: 'daily, favourite, personal',
                icon: Icons.sell_outlined,
                helper: 'Separate tags using commas. Maximum 20 tags.',
              ),
              if (_formError != null) ...[
                const SizedBox(height: 18),
                _buildErrorCard(colors, _formError!),
              ],
              const SizedBox(height: 26),
              _buildSaveButton(colors),
              const SizedBox(height: 12),
              Text(
                'Custom commands are stored locally on this device. '
                    'No AI API is used to create or execute them.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // UI COMPONENTS
  // ---------------------------------------------------------------------------

  Widget _buildIntroCard(ColorScheme colors) {
    return Container(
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
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 29,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.isEditing
                      ? 'Personalise your command'
                      : 'Teach Kutty a new command',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Connect your own phrases to supported assistant actions.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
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

  Widget _buildSectionTitle(String title, String subtitle) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    int? maxLength,
    String? helper,
    String? Function(String?)? validator,
    ValueChanged<String>? onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      validator: validator,
      onChanged: onChanged,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 3,
        prefixIcon: Padding(
          padding: const EdgeInsets.only(bottom: 1),
          child: Icon(icon),
        ),
        alignLabelWithHint: maxLines > 1,
        filled: true,
        fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.35),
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
          borderSide: BorderSide(color: colors.primary, width: 1.7),
        ),
      ),
    );
  }

  Widget _buildActionDropdown() {
    final currentActionExists =
    _availableActions.any((action) => action.id == _actionId);

    return DropdownButtonFormField<String>(
      value: currentActionExists ? _actionId : null,
      isExpanded: true,
      decoration: _dropdownDecoration(
        'Supported action',
        Icons.bolt_rounded,
      ),
      hint: const Text('Select a supported action'),
      items: _availableActions
          .map(
            (action) => DropdownMenuItem<String>(
          value: action.id,
          child: Text(
            action.title,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      )
          .toList(),
      onChanged: _onActionChanged,
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Select a supported action.';
        }
        return null;
      },
    );
  }

  Widget _buildActionDescription(ColorScheme colors) {
    final action = _selectedAction;

    if (action == null) {
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Text(
          'This saved command uses an action that is not in the current '
              'action list. Choose a currently supported action before saving. '
              'The old action will not be executed merely because it is stored.',
          style: TextStyle(color: colors.onErrorContainer),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  action.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  action.description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Action ID: ${action.id}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequiredCapabilities() {
    final colors = Theme.of(context).colorScheme;
    final action = _selectedAction;
    final capabilities = action?.requiredCapabilities ?? const <String>[];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.security_rounded, color: colors.primary, size: 19),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Required app capabilities',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            capabilities.isEmpty
                ? 'No app capability is declared by this screen for the '
                'selected action. Runtime Android permissions may still '
                'be required.'
                : capabilities.join(', '),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'These labels do not grant access. For app actions, the user '
                'must separately approve the app and the specific capability '
                'in App Access Manager. Notification reading is always a '
                'separate approval.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSafetyNote(ColorScheme colors) {
    final effectiveConfirmation = _requiresConfirmation ||
        _risk == CustomCommandRisk.high ||
        _risk == CustomCommandRisk.critical;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.verified_user_outlined,
            color: colors.onTertiaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              effectiveConfirmation
                  ? 'Confirmation is required for this command. The trusted '
                  'execution layer must enforce it even if a stored '
                  'record is changed.'
                  : 'The execution layer still checks the action registry, '
                  'Approved Apps settings, Android permissions and '
                  'action-specific confirmation requirements.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onTertiaryContainer,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown<T>({
    required String label,
    required T value,
    required IconData icon,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return DropdownButtonFormField<T>(
      value: value,
      isExpanded: true,
      decoration: _dropdownDecoration(label, icon),
      items: items,
      onChanged: onChanged,
    );
  }

  InputDecoration _dropdownDecoration(String label, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.35),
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
        borderSide: BorderSide(color: colors.primary, width: 1.7),
      ),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required bool value,
    required IconData icon,
    required ValueChanged<bool> onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(15),
      ),
      child: SwitchListTile.adaptive(
        value: value,
        onChanged: onChanged,
        secondary: Icon(icon, color: colors.primary),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 5,
        ),
      ),
    );
  }

  Widget _buildErrorCard(ColorScheme colors, String message) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: colors.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: colors.onErrorContainer,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton(ColorScheme colors) {
    return SizedBox(
      height: 54,
      child: FilledButton.icon(
        onPressed: _isSaving ? null : _saveCommand,
        icon: _isSaving
            ? const SizedBox(
          height: 19,
          width: 19,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white,
          ),
        )
            : Icon(
          widget.isEditing ? Icons.save_rounded : Icons.add_rounded,
        ),
        label: Text(
          _isSaving
              ? 'Saving...'
              : widget.isEditing
              ? 'Save Changes'
              : 'Create Command',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // LABELS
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

  String _riskLabel(CustomCommandRisk risk) {
    switch (risk) {
      case CustomCommandRisk.low:
        return 'Low';
      case CustomCommandRisk.medium:
        return 'Medium';
      case CustomCommandRisk.high:
        return 'High';
      case CustomCommandRisk.critical:
        return 'Critical';
    }
  }
}

class _ActionOption {
  final String id;
  final String title;
  final String description;
  final CustomCommandCategory category;
  final CustomCommandRisk minimumRisk;
  final List<String> requiredCapabilities;
  final List<String> requiredPermissions;
  final Map<String, dynamic> argumentsExample;

  const _ActionOption({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.minimumRisk,
    required this.requiredCapabilities,
    required this.requiredPermissions,
    required this.argumentsExample,
  });
}
