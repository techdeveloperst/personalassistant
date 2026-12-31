import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../providers/settings_provider.dart';

class LanguageSettingsScreen extends StatefulWidget {
  const LanguageSettingsScreen({super.key});

  @override
  State<LanguageSettingsScreen> createState() =>
      _LanguageSettingsScreenState();
}

class _LanguageSettingsScreenState extends State<LanguageSettingsScreen> {
  bool _initialized = false;

  bool _savingLanguage = false;
  bool _savingVoice = false;
  bool _savingVoicePreferences = false;

  String _assistantLanguage = 'en';
  String _recognitionLanguage = 'en';
  String _speechLanguage = 'en';
  String _voiceGender = 'male';

  // The repository accepts values between 0.5 and 2.0.
  double _speechSpeed = 1.0;

  // The repository accepts values between 0.0 and 1.0.
  double _speechVolume = 1.0;

  String? _voiceId;

  bool _voiceEnabled = true;
  bool _interruptibleSpeechEnabled = true;

  static const List<_LanguageOption> _languages = [
    _LanguageOption(
      code: 'en',
      name: 'English',
      nativeName: 'English',
      flag: '🌐',
    ),
    _LanguageOption(
      code: 'ta',
      name: 'Tamil',
      nativeName: 'தமிழ்',
      flag: '🇮🇳',
    ),
    _LanguageOption(
      code: 'hi',
      name: 'Hindi',
      nativeName: 'हिन्दी',
      flag: '🇮🇳',
    ),
    _LanguageOption(
      code: 'ml',
      name: 'Malayalam',
      nativeName: 'മലയാളം',
      flag: '🇮🇳',
    ),
    _LanguageOption(
      code: 'te',
      name: 'Telugu',
      nativeName: 'తెలుగు',
      flag: '🇮🇳',
    ),
  ];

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

  void _loadSettings(SettingsProvider provider) {
    _assistantLanguage = provider.languageCode;
    _recognitionLanguage =
        provider.settings?.speechRecognitionLanguage ?? _assistantLanguage;
    _speechLanguage =
        provider.settings?.textToSpeechLanguage ?? _assistantLanguage;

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

    if (mounted) {
      setState(() {});
    }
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
          backgroundColor:
          isError ? AppColors.error : AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  _LanguageOption _languageFor(String code) {
    return _languages.firstWhere(
          (language) => language.code == code,
      orElse: () => _languages.first,
    );
  }

  // ---------------------------------------------------------------------------
  // Save assistant language
  // ---------------------------------------------------------------------------

  Future<void> _saveAssistantLanguage() async {
    setState(() => _savingLanguage = true);

    final provider = context.read<SettingsProvider>();

    final success = await provider.updateLanguage(
      languageCode: _assistantLanguage,
    );

    if (!mounted) return;

    setState(() => _savingLanguage = false);

    if (success) {
      // updateLanguage in the repository also updates both speech languages.
      _recognitionLanguage = _assistantLanguage;
      _speechLanguage = _assistantLanguage;

      setState(() {});
      _showMessage('Assistant language updated.');
    } else {
      _showMessage(
        provider.errorMessage ?? 'Unable to update language.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Save speech recognition and TTS languages independently
  // ---------------------------------------------------------------------------

  Future<void> _saveSpeechLanguages() async {
    setState(() => _savingLanguage = true);

    final provider = context.read<SettingsProvider>();

    final success = await provider.updateSpeechLanguages(
      recognitionLanguage: _recognitionLanguage,
      textToSpeechLanguage: _speechLanguage,
    );

    if (!mounted) return;

    setState(() => _savingLanguage = false);

    if (success) {
      _showMessage('Speech language preferences saved.');
    } else {
      _showMessage(
        provider.errorMessage ??
            'Unable to save speech language preferences.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Save voice configuration
  // ---------------------------------------------------------------------------

  Future<void> _saveVoiceSettings() async {
    setState(() => _savingVoice = true);

    final provider = context.read<SettingsProvider>();

    final success = await provider.updateVoiceSettings(
      voiceGender: _voiceGender,
      voiceId: _voiceId,
      speechSpeed: _speechSpeed,
      speechVolume: _speechVolume,
    );

    if (!mounted) return;

    setState(() => _savingVoice = false);

    if (success) {
      _showMessage('Voice settings saved.');
    } else {
      _showMessage(
        provider.errorMessage ?? 'Unable to save voice settings.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Save voice response preferences
  // ---------------------------------------------------------------------------

  Future<void> _saveVoicePreferences() async {
    setState(() => _savingVoicePreferences = true);

    final provider = context.read<SettingsProvider>();

    final voiceSuccess =
    await provider.updateVoiceEnabled(_voiceEnabled);

    if (!mounted) return;

    if (!voiceSuccess) {
      setState(() => _savingVoicePreferences = false);

      _showMessage(
        provider.errorMessage ?? 'Unable to update voice preference.',
        isError: true,
      );
      return;
    }

    final interruptibleSuccess =
    await provider.updateSpeechInterruptible(
      _interruptibleSpeechEnabled,
    );

    if (!mounted) return;

    setState(() => _savingVoicePreferences = false);

    if (interruptibleSuccess) {
      _showMessage('Voice response preferences saved.');
    } else {
      _showMessage(
        provider.errorMessage ??
            'Unable to update speech interruption preference.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Refresh
  // ---------------------------------------------------------------------------

  Future<void> _refreshSettings() async {
    final provider = context.read<SettingsProvider>();

    final success = await provider.refreshSettings();

    if (!mounted) return;

    if (success) {
      _loadSettings(provider);
      _showMessage('Language settings refreshed.');
    } else {
      _showMessage(
        provider.errorMessage ?? 'Unable to refresh settings.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Screen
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
                  _buildAssistantLanguageCard(),
                  const SizedBox(height: 15),
                  _buildSpeechLanguageCard(),
                  const SizedBox(height: 15),
                  _buildVoiceCard(),
                  const SizedBox(height: 15),
                  _buildVoicePreferencesCard(),
                  const SizedBox(height: 15),
                  _buildOfflineInformationCard(),
                ],
              ),
              if (_savingLanguage ||
                  _savingVoice ||
                  _savingVoicePreferences)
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
        'Language & Voice',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh settings',
          onPressed: _refreshSettings,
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
                  'Speak your language',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'Choose how Kutty understands you and how it speaks back.',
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
              Icons.translate_rounded,
              color: Colors.white,
              size: 33,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Assistant language
  // ---------------------------------------------------------------------------

  Widget _buildAssistantLanguageCard() {
    return _sectionCard(
      icon: Icons.language_rounded,
      title: 'Assistant language',
      subtitle: 'The primary language selected for Kutty.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _selectedLanguagePreview(_assistantLanguage),
          const SizedBox(height: 13),
          ..._languages.map(
                (language) => _languageTile(
              language: language,
              selected: _assistantLanguage == language.code,
              onTap: () {
                setState(() {
                  _assistantLanguage = language.code;
                });
              },
            ),
          ),
          const SizedBox(height: 12),
          _saveButton(
            label: 'Save assistant language',
            loading: _savingLanguage,
            onPressed:
            _savingLanguage ? null : _saveAssistantLanguage,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Speech recognition and TTS languages
  // ---------------------------------------------------------------------------

  Widget _buildSpeechLanguageCard() {
    return _sectionCard(
      icon: Icons.record_voice_over_rounded,
      title: 'Speech languages',
      subtitle:
      'Recognition and spoken responses can use different languages.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _languageDropdown(
            label: 'Speech recognition language',
            subtitle: 'Language Kutty listens for.',
            value: _recognitionLanguage,
            onChanged: (value) {
              if (value == null) return;
              setState(() => _recognitionLanguage = value);
            },
          ),
          const SizedBox(height: 15),
          _languageDropdown(
            label: 'Text-to-speech language',
            subtitle: 'Language Kutty uses when speaking.',
            value: _speechLanguage,
            onChanged: (value) {
              if (value == null) return;
              setState(() => _speechLanguage = value);
            },
          ),
          const SizedBox(height: 15),
          _saveButton(
            label: 'Save speech languages',
            loading: _savingLanguage,
            onPressed:
            _savingLanguage ? null : _saveSpeechLanguages,
          ),
        ],
      ),
    );
  }

  Widget _languageDropdown({
    required String label,
    required String subtitle,
    required String value,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _languages.any((item) => item.code == value)
              ? value
              : 'en',
          isExpanded: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.inputBackground,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 5,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(
                color: AppColors.border,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(
                color: AppColors.border,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(
                color: AppColors.primary,
                width: 1.4,
              ),
            ),
          ),
          items: _languages.map((language) {
            return DropdownMenuItem<String>(
              value: language.code,
              child: Text(
                '${language.flag}  ${language.name} (${language.nativeName})',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                ),
              ),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Voice configuration
  // ---------------------------------------------------------------------------

  Widget _buildVoiceCard() {
    return _sectionCard(
      icon: Icons.record_voice_over_outlined,
      title: 'Voice configuration',
      subtitle: 'Choose Kutty’s voice and speaking style.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Voice type',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _voiceOption(
                label: 'Male voice',
                icon: Icons.male_rounded,
                value: 'male',
              ),
              const SizedBox(width: 10),
              _voiceOption(
                label: 'Female voice',
                icon: Icons.female_rounded,
                value: 'female',
              ),
            ],
          ),
          const SizedBox(height: 19),
          _sliderHeader(
            title: 'Speech speed',
            value: '${_speechSpeed.toStringAsFixed(1)}x',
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
              Text(
                'Slow',
                style: TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 10,
                ),
              ),
              Text(
                'Normal',
                style: TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 10,
                ),
              ),
              Text(
                'Fast',
                style: TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _sliderHeader(
            title: 'Speech volume',
            value: '${(_speechVolume * 100).round()}%',
          ),
          Slider(
            value: _speechVolume,
            min: 0.0,
            max: 1.0,
            divisions: 20,
            activeColor: AppColors.primary,
            inactiveColor: AppColors.border,
            onChanged: (value) {
              setState(() => _speechVolume = value);
            },
          ),
          const SizedBox(height: 10),
          _saveButton(
            label: 'Save voice settings',
            loading: _savingVoice,
            onPressed: _savingVoice ? null : _saveVoiceSettings,
          ),
        ],
      ),
    );
  }

  Widget _voiceOption({
    required String label,
    required IconData icon,
    required String value,
  }) {
    final selected = _voiceGender == value;

    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            _voiceGender = value;
            // The selected Android TTS voice ID must be discovered from
            // the installed engine. Clear an old ID when gender changes.
            _voiceId = null;
          });
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: 15,
            horizontal: 8,
          ),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.lavenderBackground
                : AppColors.inputBackground,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : AppColors.border,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: selected
                    ? AppColors.primary
                    : AppColors.textSecondary,
                size: 25,
              ),
              const SizedBox(height: 7),
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? AppColors.primary
                      : AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (selected) ...[
                const SizedBox(height: 5),
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.primary,
                  size: 15,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _sliderHeader({
    required String title,
    required String value,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Voice response preferences
  // ---------------------------------------------------------------------------

  Widget _buildVoicePreferencesCard() {
    return _sectionCard(
      icon: Icons.volume_up_outlined,
      title: 'Voice response preferences',
      subtitle: 'Control how Kutty responds to your commands.',
      child: Column(
        children: [
          _switchTile(
            title: 'Enable spoken responses',
            subtitle: 'Allow Kutty to speak its replies aloud.',
            value: _voiceEnabled,
            onChanged: (value) {
              setState(() => _voiceEnabled = value);
            },
          ),
          const Divider(
            height: 1,
            color: AppColors.divider,
          ),
          _switchTile(
            title: 'Interruptible speech',
            subtitle:
            'Allow your next speech input to interrupt a spoken response.',
            value: _interruptibleSpeechEnabled,
            enabled: _voiceEnabled,
            onChanged: (value) {
              setState(() {
                _interruptibleSpeechEnabled = value;
              });
            },
          ),
          const SizedBox(height: 15),
          _saveButton(
            label: 'Save response preferences',
            loading: _savingVoicePreferences,
            onPressed: _savingVoicePreferences
                ? null
                : _saveVoicePreferences,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Language preview
  // ---------------------------------------------------------------------------

  Widget _selectedLanguagePreview(String code) {
    final language = _languageFor(code);

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.lavenderBackground,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Text(
            language.flag,
            style: const TextStyle(fontSize: 25),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  language.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  language.nativeName,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.check_circle_rounded,
            color: AppColors.primary,
            size: 20,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Language selection tile
  // ---------------------------------------------------------------------------

  Widget _languageTile({
    required _LanguageOption language,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 5,
          vertical: 10,
        ),
        child: Row(
          children: [
            Text(
              language.flag,
              style: const TextStyle(fontSize: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.name,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    language.nativeName,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected
                  ? AppColors.primary
                  : AppColors.textTertiary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Offline information
  // ---------------------------------------------------------------------------

  Widget _buildOfflineInformationCard() {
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
            size: 19,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Language selection saves your preferences. Actual speech recognition and spoken output depend on the speech engine and language packs installed on your device. Download the required offline language packs in Android speech settings if your chosen engine supports them.',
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
              Icons.language_rounded,
              size: 48,
              color: AppColors.error,
            ),
            const SizedBox(height: 13),
            const Text(
              'Unable to load language settings',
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

class _LanguageOption {
  const _LanguageOption({
    required this.code,
    required this.name,
    required this.nativeName,
    required this.flag,
  });

  final String code;
  final String name;
  final String nativeName;
  final String flag;
}
