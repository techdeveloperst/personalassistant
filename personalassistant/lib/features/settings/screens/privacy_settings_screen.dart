
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../history/providers/history_provider.dart';
import '../providers/settings_provider.dart';

class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() =>
      _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  bool _initialized = false;

  bool _saveCommandHistory = true;
  bool _saveVoiceTranscripts = false;
  bool _hideSensitiveHistory = true;
  bool _autoClearHistory = false;

  int _historyRetentionDays = 30;

  bool _saving = false;
  bool _clearingHistory = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_initialized) {
      _initialized = true;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        final provider = context.read<SettingsProvider>();

        if (!provider.isInitialized) {
          provider.initialize();
        } else {
          _loadSettings(provider);
        }
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Load preferences
  // ---------------------------------------------------------------------------

  void _loadSettings(SettingsProvider provider) {
    _saveCommandHistory = provider.saveCommandHistory;
    _saveVoiceTranscripts = provider.saveVoiceTranscripts;
    _hideSensitiveHistory = provider.hideSensitiveHistory;
    _autoClearHistory = provider.autoClearHistory;

    _historyRetentionDays = provider.historyRetentionDays
        .clamp(1, 3650)
        .toInt();

    if (mounted) {
      setState(() {});
    }
  }

  // ---------------------------------------------------------------------------
  // Messages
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

  // ---------------------------------------------------------------------------
  // Save all privacy preferences
  // ---------------------------------------------------------------------------

  Future<void> _savePrivacySettings() async {
    if (!_saveCommandHistory && _saveVoiceTranscripts) {
      _showMessage(
        'Voice transcripts require command history to be enabled.',
        isError: true,
      );
      return;
    }

    if (_historyRetentionDays < 1 ||
        _historyRetentionDays > 3650) {
      _showMessage(
        'Choose a retention period between 1 and 3650 days.',
        isError: true,
      );
      return;
    }

    setState(() => _saving = true);

    final provider = context.read<SettingsProvider>();

    final success = await provider.updateHistorySettings(
      saveCommandHistory: _saveCommandHistory,
      saveVoiceTranscripts: _saveVoiceTranscripts,
      hideSensitiveHistory: _hideSensitiveHistory,
      autoClearHistory: _autoClearHistory,
      historyRetentionDays: _historyRetentionDays,
    );

    if (!mounted) return;

    setState(() => _saving = false);

    if (success) {
      _showMessage('Privacy settings saved.');
    } else {
      _showMessage(
        provider.errorMessage ?? 'Unable to save privacy settings.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Command history switch
  // ---------------------------------------------------------------------------

  void _onCommandHistoryChanged(bool value) {
    setState(() {
      _saveCommandHistory = value;

      // Repository rule: transcripts cannot be saved without history.
      if (!value) {
        _saveVoiceTranscripts = false;
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Voice transcript switch
  // ---------------------------------------------------------------------------

  void _onVoiceTranscriptChanged(bool value) {
    if (value && !_saveCommandHistory) {
      _showMessage(
        'Enable command history before saving voice transcripts.',
        isError: true,
      );
      return;
    }

    setState(() => _saveVoiceTranscripts = value);
  }

  // ---------------------------------------------------------------------------
  // Clear all history
  // ---------------------------------------------------------------------------

  Future<void> _confirmClearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(19),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.delete_sweep_outlined,
                color: AppColors.error,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Clear command history?',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'This permanently deletes the local command and activity history for the current account. This action cannot be undone.\n\nYour notes, reminders, routines, account and saved settings will not be deleted.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () =>
                  Navigator.of(dialogContext).pop(true),
              child: const Text('Clear history'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    await _clearHistory();
  }

  Future<void> _clearHistory() async {
    setState(() => _clearingHistory = true);

    try {
      final historyProvider = context.read<HistoryProvider>();

      final result = await historyProvider.clearHistory();

      if (!mounted) return;

      setState(() => _clearingHistory = false);

      if (result.isSuccess) {
        _showMessage('Command history cleared successfully.');
      } else {
        _showMessage(
          result.message,
          isError: true,
        );
      }
    } catch (error) {
      if (!mounted) return;

      setState(() => _clearingHistory = false);

      _showMessage(
        'Unable to clear command history. Make sure HistoryProvider is registered.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Refresh settings
  // ---------------------------------------------------------------------------

  Future<void> _refreshSettings() async {
    final provider = context.read<SettingsProvider>();

    final success = await provider.refreshSettings();

    if (!mounted) return;

    if (success) {
      _loadSettings(provider);
      _showMessage('Privacy settings refreshed.');
    } else {
      _showMessage(
        provider.errorMessage ?? 'Unable to refresh settings.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Main screen
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsProvider>(
      builder: (context, provider, child) {
        if (provider.isLoading && !provider.isInitialized) {
          return Scaffold(
            backgroundColor: AppColors.scaffoldBackground,
            appBar: _buildAppBar(),
            body: const Center(
              child: CircularProgressIndicator(
                color: AppColors.primary,
              ),
            ),
          );
        }

        if (provider.hasError && !provider.isInitialized) {
          return Scaffold(
            backgroundColor: AppColors.scaffoldBackground,
            appBar: _buildAppBar(),
            body: _buildErrorState(provider),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          appBar: _buildAppBar(),
          body: Stack(
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(
                  18,
                  8,
                  18,
                  35,
                ),
                children: [
                  _buildHeader(),
                  const SizedBox(height: 17),
                  _buildPrivacyOverview(),
                  const SizedBox(height: 15),
                  _buildHistorySettings(),
                  const SizedBox(height: 15),
                  _buildRetentionSettings(),
                  const SizedBox(height: 15),
                  _buildDataManagement(),
                  const SizedBox(height: 15),
                  _buildLocalPrivacyInformation(),
                  const SizedBox(height: 17),
                  _buildSaveButton(),
                ],
              ),
              if (_saving || _clearingHistory)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    color: AppColors.primary,
                    backgroundColor: AppColors.lavenderBackground,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.scaffoldBackground,
      elevation: 0,
      title: const Text(
        'Privacy & Data',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh settings',
          onPressed: _saving || _clearingHistory
              ? null
              : _refreshSettings,
          icon: const Icon(
            Icons.refresh_rounded,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 5),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Header
  // ---------------------------------------------------------------------------

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: AppColors.assistantGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your privacy matters',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'Control what Kutty stores locally and when old activity is cleared.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            height: 62,
            width: 62,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.17),
              borderRadius: BorderRadius.circular(19),
            ),
            child: const Icon(
              Icons.shield_outlined,
              color: Colors.white,
              size: 34,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Overview
  // ---------------------------------------------------------------------------

  Widget _buildPrivacyOverview() {
    final historyStatus =
    _saveCommandHistory ? 'Enabled' : 'Disabled';

    final transcriptStatus =
    _saveVoiceTranscripts ? 'Enabled' : 'Disabled';

    return _sectionCard(
      icon: Icons.privacy_tip_outlined,
      title: 'Privacy overview',
      subtitle: 'Your current storage preferences.',
      child: Column(
        children: [
          _overviewRow(
            icon: Icons.history_rounded,
            label: 'Command history',
            value: historyStatus,
            enabled: _saveCommandHistory,
          ),
          const Divider(
            height: 18,
            color: AppColors.divider,
          ),
          _overviewRow(
            icon: Icons.mic_none_rounded,
            label: 'Voice transcripts',
            value: transcriptStatus,
            enabled: _saveVoiceTranscripts,
          ),
          const Divider(
            height: 18,
            color: AppColors.divider,
          ),
          _overviewRow(
            icon: Icons.visibility_off_outlined,
            label: 'Sensitive information masking',
            value: _hideSensitiveHistory ? 'On' : 'Off',
            enabled: _hideSensitiveHistory,
          ),
        ],
      ),
    );
  }

  Widget _overviewRow({
    required IconData icon,
    required String label,
    required String value,
    required bool enabled,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          size: 19,
          color: AppColors.textSecondary,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: enabled
                ? AppColors.success
                : AppColors.textTertiary,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // History settings
  // ---------------------------------------------------------------------------

  Widget _buildHistorySettings() {
    return _sectionCard(
      icon: Icons.history_rounded,
      title: 'Activity history',
      subtitle: 'Choose which assistant activities are stored.',
      child: Column(
        children: [
          _switchTile(
            title: 'Save command history',
            subtitle:
            'Store your assistant activity on this device.',
            value: _saveCommandHistory,
            onChanged: _onCommandHistoryChanged,
          ),
          const Divider(
            height: 1,
            color: AppColors.divider,
          ),
          _switchTile(
            title: 'Save voice transcripts',
            subtitle:
            'Store recognized speech alongside command history.',
            value: _saveVoiceTranscripts,
            enabled: _saveCommandHistory,
            onChanged: _onVoiceTranscriptChanged,
          ),
          const Divider(
            height: 1,
            color: AppColors.divider,
          ),
          _switchTile(
            title: 'Hide sensitive history',
            subtitle:
            'Mask sensitive command content when displaying history.',
            value: _hideSensitiveHistory,
            onChanged: (value) {
              setState(() => _hideSensitiveHistory = value);
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Retention settings
  // ---------------------------------------------------------------------------

  Widget _buildRetentionSettings() {
    return _sectionCard(
      icon: Icons.auto_delete_outlined,
      title: 'Automatic cleanup',
      subtitle: 'Choose how long activity history is retained.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _switchTile(
            title: 'Automatically clear old history',
            subtitle:
            'Enable cleanup of activity older than your selected retention period.',
            value: _autoClearHistory,
            onChanged: (value) {
              setState(() => _autoClearHistory = value);
            },
          ),
          const SizedBox(height: 15),
          Opacity(
            opacity: _autoClearHistory ? 1 : 0.5,
            child: IgnorePointer(
              ignoring: !_autoClearHistory,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'History retention period',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '$_historyRetentionDays days',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: _historyRetentionDays.toDouble(),
                    min: 1,
                    max: 3650,
                    divisions: 3649,
                    activeColor: AppColors.primary,
                    inactiveColor: AppColors.border,
                    onChanged: (value) {
                      setState(() {
                        _historyRetentionDays = value.round();
                      });
                    },
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _retentionPreset(7),
                      _retentionPreset(30),
                      _retentionPreset(90),
                      _retentionPreset(180),
                      _retentionPreset(365),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'The cleanup service must run this policy periodically. Saving this preference alone does not delete old records immediately.',
                    style: TextStyle(
                      color: AppColors.textTertiary,
                      fontSize: 10,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _retentionPreset(int days) {
    final selected = _historyRetentionDays == days;

    return InkWell(
      onTap: () {
        setState(() => _historyRetentionDays = days);
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.lavenderBackground
              : AppColors.inputBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? AppColors.primary
                : AppColors.border,
          ),
        ),
        child: Text(
          '$days days',
          style: TextStyle(
            color: selected
                ? AppColors.primary
                : AppColors.textSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Data management
  // ---------------------------------------------------------------------------

  Widget _buildDataManagement() {
    return _sectionCard(
      icon: Icons.storage_outlined,
      title: 'Manage stored data',
      subtitle: 'Remove saved command and activity history.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.inputBackground,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: AppColors.borderLight,
              ),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.secondary,
                  size: 19,
                ),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Clearing history does not delete your notes, reminders, routines, installed-app permissions, account or personalization settings.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 45,
            child: OutlinedButton.icon(
              onPressed: _clearingHistory || _saving
                  ? null
                  : _confirmClearHistory,
              icon: _clearingHistory
                  ? const SizedBox(
                height: 17,
                width: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.error,
                ),
              )
                  : const Icon(
                Icons.delete_sweep_outlined,
                size: 19,
              ),
              label: Text(
                _clearingHistory
                    ? 'Clearing history...'
                    : 'Clear all command history',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(
                  color: AppColors.error,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
                textStyle: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Privacy information
  // ---------------------------------------------------------------------------

  Widget _buildLocalPrivacyInformation() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.blueBackground,
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            color: AppColors.secondary,
            size: 20,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Local-first privacy',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Kutty is designed to keep account and assistant data on your device. These preferences control local history storage; they do not change Android permissions, microphone access, notification access or network connectivity.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Save button
  // ---------------------------------------------------------------------------

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton(
        onPressed: _saving || _clearingHistory
            ? null
            : _savePrivacySettings,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: _saving
            ? const SizedBox(
          height: 19,
          width: 19,
          child: CircularProgressIndicator(
            color: Colors.white,
            strokeWidth: 2,
          ),
        )
            : const Text(
          'Save privacy settings',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Reusable section card
  // ---------------------------------------------------------------------------

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 38,
                width: 38,
                decoration: BoxDecoration(
                  color: AppColors.lavenderBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: AppColors.primary,
                  size: 20,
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
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          child,
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Switch tile
  // ---------------------------------------------------------------------------

  Widget _switchTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    bool enabled = true,
  }) {
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        value: value,
        onChanged: enabled ? onChanged : null,
        activeTrackColor: AppColors.primary,
        title: Text(
          title,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            subtitle,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 10,
              height: 1.4,
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Error state
  // ---------------------------------------------------------------------------

  Widget _buildErrorState(SettingsProvider provider) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.privacy_tip_outlined,
              size: 48,
              color: AppColors.error,
            ),
            const SizedBox(height: 13),
            const Text(
              'Unable to load privacy settings',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              provider.errorMessage ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _refreshSettings,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
