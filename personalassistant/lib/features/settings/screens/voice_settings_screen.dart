import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../providers/settings_provider.dart';

class VoiceSettingsScreen extends StatefulWidget {
  const VoiceSettingsScreen({super.key});

  @override
  State<VoiceSettingsScreen> createState() =>
      _VoiceSettingsScreenState();
}

class _VoiceSettingsScreenState extends State<VoiceSettingsScreen> {
  bool _initialized = false;
  bool _loadingSettings = false;

  bool _savingVoice = false;
  bool _savingPreferences = false;

  String _voiceGender = 'male';
  String? _voiceId;

  double _speechSpeed = 1.0;
  double _speechVolume = 1.0;

  bool _voiceEnabled = true;
  bool _interruptibleSpeechEnabled = true;

  String _textToSpeechLanguage = 'en';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_initialized) return;
    _initialized = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initializeScreen();
    });
  }

  Future<void> _initializeScreen() async {
    if (!mounted || _loadingSettings) return;

    setState(() => _loadingSettings = true);

    final provider = context.read<SettingsProvider>();

    try {
      final success = provider.isInitialized
          ? true
          : await provider.initialize();

      if (!mounted) return;

      if (success && provider.settings != null) {
        _loadSettings(provider);
      } else {
        _showMessage(
          provider.errorMessage ?? 'Unable to load voice settings.',
          isError: true,
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Unable to load voice settings: $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loadingSettings = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Load saved settings
  // ---------------------------------------------------------------------------

  void _loadSettings(SettingsProvider provider) {
    _voiceGender = provider.voiceGender;
    _voiceId = provider.settings?.voiceId;

    _speechSpeed = provider.speechSpeed
        .clamp(0.5, 2.0)
        .toDouble();

    _speechVolume = provider.speechVolume
        .clamp(0.0, 1.0)
        .toDouble();

    _voiceEnabled = provider.voiceEnabled;
    _interruptibleSpeechEnabled =
        provider.interruptibleSpeechEnabled;

    _textToSpeechLanguage =
        provider.settings?.textToSpeechLanguage ?? provider.languageCode;

    if (mounted) {
      setState(() {});
    }
  }

  // ---------------------------------------------------------------------------
  // Message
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
  // Save voice configuration
  // ---------------------------------------------------------------------------

  Future<void> _saveVoiceSettings() async {
    if (_savingVoice || _savingPreferences) return;

    final provider = context.read<SettingsProvider>();
    if (provider.isBusy) return;

    if (_speechSpeed < 0.5 || _speechSpeed > 2.0) {
      _showMessage(
        'Speech speed must be between 0.5x and 2.0x.',
        isError: true,
      );
      return;
    }

    if (_speechVolume < 0.0 || _speechVolume > 1.0) {
      _showMessage(
        'Speech volume must be between 0% and 100%.',
        isError: true,
      );
      return;
    }

    setState(() => _savingVoice = true);

    try {
      final success = await provider.updateVoiceSettings(
        voiceGender: _voiceGender,
        voiceId: _voiceId,
        speechSpeed: _speechSpeed,
        speechVolume: _speechVolume,
      );

      if (!mounted) return;

      if (success) {
        _showMessage('Voice settings saved successfully.');
      } else {
        _showMessage(
          provider.errorMessage ?? 'Unable to save voice settings.',
          isError: true,
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Unable to save voice settings: $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _savingVoice = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Save voice response preferences
  // ---------------------------------------------------------------------------

  Future<void> _saveVoicePreferences() async {
    if (_savingVoice || _savingPreferences) return;

    final provider = context.read<SettingsProvider>();
    if (provider.isBusy) return;

    setState(() => _savingPreferences = true);

    var voicePreferenceSaved = false;

    try {
      voicePreferenceSaved =
      await provider.updateVoiceEnabled(_voiceEnabled);

      if (!mounted) return;

      if (!voicePreferenceSaved) {
        _showMessage(
          provider.errorMessage ??
              'Unable to update spoken response preference.',
          isError: true,
        );
        return;
      }

      final interruptibleSuccess =
      await provider.updateSpeechInterruptible(
        _interruptibleSpeechEnabled,
      );

      if (!mounted) return;

      if (interruptibleSuccess) {
        _showMessage('Voice response preferences saved.');
      } else {
        _showMessage(
          'Spoken responses were saved, but the interruption preference could not be saved. '
              '${provider.errorMessage ?? ''}'.trim(),
          isError: true,
        );
      }
    } catch (error) {
      if (mounted) {
        final prefix = voicePreferenceSaved
            ? 'Spoken responses were saved, but the interruption preference failed'
            : 'Unable to save voice response preferences';
        _showMessage('$prefix: $error', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _savingPreferences = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Refresh
  // ---------------------------------------------------------------------------

  Future<void> _refreshSettings() async {
    if (_savingVoice || _savingPreferences || _loadingSettings) return;

    final provider = context.read<SettingsProvider>();
    if (provider.isBusy) return;

    setState(() => _loadingSettings = true);

    try {
      final success = await provider.refreshSettings();

      if (!mounted) return;

      if (success && provider.settings != null) {
        _loadSettings(provider);
        _showMessage('Voice settings refreshed.');
      } else {
        _showMessage(
          provider.errorMessage ?? 'Unable to refresh voice settings.',
          isError: true,
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Unable to refresh voice settings: $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loadingSettings = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Main screen
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsProvider>(
      builder: (context, provider, child) {
        if (_loadingSettings || (provider.isLoading && !provider.isInitialized)) {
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
                  _buildCurrentLanguageCard(),
                  const SizedBox(height: 15),
                  _buildVoiceTypeCard(),
                  const SizedBox(height: 15),
                  _buildSpeechSpeedCard(),
                  const SizedBox(height: 15),
                  _buildSpeechVolumeCard(),
                  const SizedBox(height: 15),
                  _buildVoiceResponseCard(),
                  const SizedBox(height: 15),
                  _buildVoiceInformationCard(),
                ],
              ),
              if (_savingVoice || _savingPreferences || _loadingSettings)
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
        'Voice Settings',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh settings',
          onPressed: _savingVoice || _savingPreferences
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
                  'Kutty’s voice',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'Choose how your assistant sounds and responds to you.',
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
              Icons.record_voice_over_rounded,
              color: Colors.white,
              size: 34,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Current TTS language
  // ---------------------------------------------------------------------------

  Widget _buildCurrentLanguageCard() {
    final language = _languageName(_textToSpeechLanguage);

    return _sectionCard(
      icon: Icons.language_rounded,
      title: 'Speaking language',
      subtitle: 'Language currently selected for spoken responses.',
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.lavenderBackground,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.translate_rounded,
              color: AppColors.primary,
              size: 23,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Change this in Language Settings.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.check_circle_rounded,
              color: AppColors.primary,
              size: 19,
            ),
          ],
        ),
      ),
    );
  }

  String _languageName(String code) {
    switch (code.toLowerCase()) {
      case 'ta':
        return 'Tamil (தமிழ்)';
      case 'hi':
        return 'Hindi (हिन्दी)';
      case 'ml':
        return 'Malayalam (മലയാളം)';
      case 'te':
        return 'Telugu (తెలుగు)';
      case 'en':
      default:
        return 'English';
    }
  }

  // ---------------------------------------------------------------------------
  // Voice type
  // ---------------------------------------------------------------------------

  Widget _buildVoiceTypeCard() {
    return _sectionCard(
      icon: Icons.person_outline_rounded,
      title: 'Voice type',
      subtitle: 'Choose your preferred assistant voice.',
      child: Column(
        children: [
          Row(
            children: [
              _voiceOption(
                label: 'Male',
                subtitle: 'Male voice',
                icon: Icons.male_rounded,
                value: 'male',
              ),
              const SizedBox(width: 11),
              _voiceOption(
                label: 'Female',
                subtitle: 'Female voice',
                icon: Icons.female_rounded,
                value: 'female',
              ),
            ],
          ),
          const SizedBox(height: 14),
          _saveButton(
            label: 'Save voice type',
            loading: _savingVoice,
            onPressed:
            _savingVoice ? null : _saveVoiceSettings,
          ),
        ],
      ),
    );
  }

  Widget _voiceOption({
    required String label,
    required String subtitle,
    required IconData icon,
    required String value,
  }) {
    final selected = _voiceGender == value;

    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            _voiceGender = value;

            // A voice ID belongs to a particular installed TTS voice.
            // Clear it when changing gender so the native layer can
            // resolve a matching voice from the installed engine.
            _voiceId = null;
          });
        },
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 17,
          ),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.lavenderBackground
                : AppColors.inputBackground,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : AppColors.border,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            children: [
              Container(
                height: 45,
                width: 45,
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.12)
                      : AppColors.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: selected
                      ? AppColors.primary
                      : AppColors.textSecondary,
                  size: 26,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? AppColors.primary
                      : AppColors.textPrimary,
                  fontSize: 13,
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
              const SizedBox(height: 7),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected
                    ? AppColors.primary
                    : AppColors.textTertiary,
                size: 19,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Speech speed
  // ---------------------------------------------------------------------------

  Widget _buildSpeechSpeedCard() {
    return _sectionCard(
      icon: Icons.speed_rounded,
      title: 'Speech speed',
      subtitle: 'Adjust how quickly Kutty speaks.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Speaking rate',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _valueBadge(
                '${_speechSpeed.toStringAsFixed(1)}x',
              ),
            ],
          ),
          Slider(
            value: _speechSpeed,
            min: 0.5,
            max: 2.0,
            divisions: 15,
            activeColor: AppColors.primary,
            inactiveColor: AppColors.border,
            onChanged: (value) {
              setState(() => _speechSpeed = value);
            },
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _ScaleLabel(
                icon: Icons.slow_motion_video_rounded,
                text: 'Slow',
              ),
              _ScaleLabel(
                icon: Icons.graphic_eq_rounded,
                text: 'Normal',
              ),
              _ScaleLabel(
                icon: Icons.fast_forward_rounded,
                text: 'Fast',
              ),
            ],
          ),
          const SizedBox(height: 13),
          _saveButton(
            label: 'Save speech speed',
            loading: _savingVoice,
            onPressed:
            _savingVoice ? null : _saveVoiceSettings,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Speech volume
  // ---------------------------------------------------------------------------

  Widget _buildSpeechVolumeCard() {
    return _sectionCard(
      icon: Icons.volume_up_rounded,
      title: 'Speech volume',
      subtitle: 'Adjust the volume of Kutty’s spoken responses.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Voice volume',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _valueBadge(
                '${(_speechVolume * 100).round()}%',
              ),
            ],
          ),
          Slider(
            value: _speechVolume,
            min: 0,
            max: 1,
            divisions: 20,
            activeColor: AppColors.primary,
            inactiveColor: AppColors.border,
            onChanged: (value) {
              setState(() => _speechVolume = value);
            },
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _ScaleLabel(
                icon: Icons.volume_mute_rounded,
                text: 'Mute',
              ),
              _ScaleLabel(
                icon: Icons.volume_down_rounded,
                text: 'Medium',
              ),
              _ScaleLabel(
                icon: Icons.volume_up_rounded,
                text: 'Maximum',
              ),
            ],
          ),
          const SizedBox(height: 13),
          _saveButton(
            label: 'Save speech volume',
            loading: _savingVoice,
            onPressed:
            _savingVoice ? null : _saveVoiceSettings,
          ),
        ],
      ),
    );
  }

  Widget _valueBadge(String value) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: AppColors.lavenderBackground,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        value,
        style: const TextStyle(
          color: AppColors.primary,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Spoken response preferences
  // ---------------------------------------------------------------------------

  Widget _buildVoiceResponseCard() {
    return _sectionCard(
      icon: Icons.forum_outlined,
      title: 'Voice response preferences',
      subtitle: 'Control how Kutty speaks during conversations.',
      child: Column(
        children: [
          _switchTile(
            title: 'Spoken responses',
            subtitle:
            'Allow Kutty to read its responses aloud.',
            value: _voiceEnabled,
            onChanged: (value) {
              setState(() {
                _voiceEnabled = value;
              });
            },
          ),
          const Divider(
            height: 1,
            color: AppColors.divider,
          ),
          _switchTile(
            title: 'Interruptible speech',
            subtitle:
            'Allow the next user speech input to interrupt a spoken response.',
            value: _interruptibleSpeechEnabled,
            enabled: _voiceEnabled,
            onChanged: (value) {
              setState(() {
                _interruptibleSpeechEnabled = value;
              });
            },
          ),
          const SizedBox(height: 14),
          _saveButton(
            label: 'Save response preferences',
            loading: _savingPreferences,
            onPressed: _savingPreferences
                ? null
                : _saveVoicePreferences,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Information card
  // ---------------------------------------------------------------------------

  Widget _buildVoiceInformationCard() {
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
            Icons.info_outline_rounded,
            color: AppColors.secondary,
            size: 20,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'The selected voice gender, speed and volume are preferences. The actual voice depends on the voices supported by the Android text-to-speech engine and the installed language pack. Kutty must apply these settings to the native TTS engine when speaking.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 10,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section card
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
  // Save button
  // ---------------------------------------------------------------------------

  Widget _saveButton({
    required String label,
    required bool loading,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 45,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor:
          AppColors.primary.withValues(alpha: 0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        child: loading
            ? const SizedBox(
          height: 19,
          width: 19,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white,
          ),
        )
            : Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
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
              Icons.record_voice_over_outlined,
              size: 48,
              color: AppColors.error,
            ),
            const SizedBox(height: 13),
            const Text(
              'Unable to load voice settings',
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
              onPressed: _loadingSettings ? null : _refreshSettings,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SLIDER SCALE LABEL
// ============================================================================

class _ScaleLabel extends StatelessWidget {
  const _ScaleLabel({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          color: AppColors.textTertiary,
          size: 13,
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            color: AppColors.textTertiary,
            fontSize: 9,
          ),
        ),
      ],
    );
  }
}
