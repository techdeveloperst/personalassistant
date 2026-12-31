
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../providers/settings_provider.dart';
import '../../voice_assistant/providers/voice_assistant_provider.dart';

class AssistantPersonalizationScreen extends StatefulWidget {
  const AssistantPersonalizationScreen({super.key});

  @override
  State<AssistantPersonalizationScreen> createState() =>
      _AssistantPersonalizationScreenState();
}

class _AssistantPersonalizationScreenState
    extends State<AssistantPersonalizationScreen> {
  final _formKey = GlobalKey<FormState>();

  final _assistantNameController = TextEditingController();
  final _wakePhraseController = TextEditingController();
  final _greetingController = TextEditingController();

  bool _initialized = false;
  bool _loadingSettings = false;
  bool _savingIdentity = false;
  bool _savingGreeting = false;
  bool _savingWakeSettings = false;
  bool _savingAppearance = false;

  bool _greetingEnabled = true;
  bool _spokenGreetingEnabled = true;
  bool _useCustomGreeting = false;

  bool _wakeWordEnabled = false;
  bool _backgroundListeningEnabled = false;
  bool _autoResumeListening = false;
  bool _activationFeedbackEnabled = true;

  String _themeMode = 'light';
  String _accentColor = '#7657E8';

  static const List<_AccentOption> _accentOptions = [
    _AccentOption('Purple', '#7657E8'),
    _AccentOption('Blue', '#3977E8'),
    _AccentOption('Pink', '#E45B9A'),
    _AccentOption('Teal', '#159C91'),
    _AccentOption('Orange', '#E68A36'),
    _AccentOption('Green', '#4D9A65'),
    _AccentOption('Indigo', '#5856D6'),
    _AccentOption('Rose', '#D95770'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_initialized) {
      _initialized = true;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _initializeScreen();
      });
    }
  }

  @override
  void dispose() {
    _assistantNameController.dispose();
    _wakePhraseController.dispose();
    _greetingController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Load settings
  // ---------------------------------------------------------------------------

  Future<void> _initializeScreen() async {
    if (!mounted || _loadingSettings) return;

    final provider = context.read<SettingsProvider>();

    if (provider.isInitialized && provider.settings != null) {
      _loadSettings(provider);
      return;
    }

    setState(() => _loadingSettings = true);

    final success = await provider.initialize();

    if (!mounted) return;

    setState(() => _loadingSettings = false);

    if (success && provider.settings != null) {
      _loadSettings(provider);
    } else {
      _showMessage(
        provider.errorMessage ?? 'Unable to load personalization settings.',
        isError: true,
      );
    }
  }

  void _loadSettings(SettingsProvider provider) {
    _assistantNameController.text = provider.assistantName;
    _wakePhraseController.text = provider.wakePhrase;
    _greetingController.text = provider.customGreeting ?? '';

    _greetingEnabled = provider.greetingEnabled;
    _spokenGreetingEnabled = provider.spokenGreetingEnabled;
    _useCustomGreeting = provider.useCustomGreeting;

    _wakeWordEnabled = provider.wakeWordEnabled;
    _backgroundListeningEnabled =
        provider.backgroundListeningEnabled;
    _autoResumeListening = provider.autoResumeListening;
    _activationFeedbackEnabled =
        provider.activationFeedbackEnabled;

    _themeMode = provider.themeMode;
    _accentColor = provider.accentColor.toUpperCase();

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
  // Validation
  // ---------------------------------------------------------------------------

  String? _validateAssistantName(String? value) {
    final name = value?.trim() ?? '';

    if (name.isEmpty) {
      return 'Enter an assistant name.';
    }

    if (name.length > 40) {
      return 'Name cannot exceed 40 characters.';
    }

    return null;
  }

  String? _validateWakePhrase(String? value) {
    final phrase = value?.trim() ?? '';

    if (phrase.isEmpty) {
      return 'Enter a wake phrase.';
    }

    if (phrase.length > 100) {
      return 'Wake phrase cannot exceed 100 characters.';
    }

    if (phrase.split(RegExp(r'\s+')).length < 2) {
      return 'Use at least two words.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Save assistant identity
  // ---------------------------------------------------------------------------

  Future<void> _saveIdentity() async {
    if (!mounted) return;
    final settingsProvider = context.read<SettingsProvider>();
    if (settingsProvider.isBusy) return;
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _savingIdentity = true);

    final provider = context.read<SettingsProvider>();

    final success = await provider.updateAssistantIdentity(
      assistantName: _assistantNameController.text.trim(),
      wakePhrase: _wakePhraseController.text.trim(),
    );

    if (!mounted) return;

    setState(() => _savingIdentity = false);

    if (success) {
      _showMessage('Assistant identity updated.');
    } else {
      _showMessage(
        provider.errorMessage ?? 'Unable to update assistant identity.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Save greeting
  // ---------------------------------------------------------------------------

  Future<void> _saveGreeting() async {
    if (!mounted) return;
    final settingsProvider = context.read<SettingsProvider>();
    if (settingsProvider.isBusy) return;
    FocusScope.of(context).unfocus();

    if (_useCustomGreeting &&
        _greetingController.text.trim().isEmpty) {
      _showMessage(
        'Enter a custom greeting first.',
        isError: true,
      );
      return;
    }

    if (_greetingController.text.trim().length > 250) {
      _showMessage(
        'Greeting cannot exceed 250 characters.',
        isError: true,
      );
      return;
    }

    setState(() => _savingGreeting = true);

    final provider = context.read<SettingsProvider>();

    final success = await provider.updateGreetingSettings(
      greetingEnabled: _greetingEnabled,
      spokenGreetingEnabled: _spokenGreetingEnabled,
      useCustomGreeting: _useCustomGreeting,
      customGreeting: _greetingController.text.trim(),
    );

    if (!mounted) return;

    setState(() => _savingGreeting = false);

    if (success) {
      _showMessage('Greeting preferences saved.');
    } else {
      _showMessage(
        provider.errorMessage ?? 'Unable to save greeting.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Save wake-word settings
  // ---------------------------------------------------------------------------

  /// The Background Listening switch is the direct service control.
  /// Persist the preference first, then reconcile Android's foreground service.
  Future<void> _setWakeWordEnabled(bool enabled) async {
    if (!mounted || _savingWakeSettings) return;

    final settingsProvider = context.read<SettingsProvider>();
    final voiceProvider = context.read<VoiceAssistantProvider>();
    if (settingsProvider.isBusy) return;

    final previousWake = _wakeWordEnabled;
    final previousBackground = _backgroundListeningEnabled;
    final previousAutoResume = _autoResumeListening;

    setState(() {
      _wakeWordEnabled = enabled;
      if (!enabled) {
        _backgroundListeningEnabled = false;
        _autoResumeListening = false;
      }
      _savingWakeSettings = true;
    });

    try {
      final saved = await settingsProvider.updateWakeWordSettings(
        wakeWordEnabled: enabled,
        backgroundListeningEnabled:
        enabled ? previousBackground : false,
        autoResumeListening: enabled ? previousAutoResume : false,
        activationFeedbackEnabled: _activationFeedbackEnabled,
      );

      if (!mounted) return;

      if (!saved) {
        setState(() {
          _wakeWordEnabled = previousWake;
          _backgroundListeningEnabled = previousBackground;
          _autoResumeListening = previousAutoResume;
          _savingWakeSettings = false;
        });
        _showMessage(
          settingsProvider.errorMessage ??
              'Unable to update wake-word settings.',
          isError: true,
        );
        return;
      }

      // Synchronization is authoritative: the UI preference alone must never
      // be treated as proof that Android's microphone service is running.
      final serviceSynced = await voiceProvider.synchronizeWakeWordService();
      if (!mounted) return;

      if (!serviceSynced && enabled && previousBackground) {
        // Wake-word was re-enabled but Android could not resume the service.
        // Keep the saved wake-word preference, but safely turn background
        // listening off so the UI does not claim that it is active.
        await settingsProvider.updateWakeWordSettings(
          wakeWordEnabled: true,
          backgroundListeningEnabled: false,
          autoResumeListening: false,
          activationFeedbackEnabled: _activationFeedbackEnabled,
        );
        if (!mounted) return;
        await voiceProvider.synchronizeWakeWordService();
        if (!mounted) return;
        setState(() {
          _backgroundListeningEnabled = false;
          _autoResumeListening = false;
          _savingWakeSettings = false;
        });
        _showMessage(
          voiceProvider.state.errorMessage ??
              'Wake-word activation was saved, but background listening could not start.',
          isError: true,
        );
        return;
      }

      setState(() => _savingWakeSettings = false);
      _showMessage(
        enabled
            ? 'Wake-word activation enabled.'
            : 'Wake-word activation and background listening disabled.',
        isError: !serviceSynced,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _wakeWordEnabled = previousWake;
        _backgroundListeningEnabled = previousBackground;
        _autoResumeListening = previousAutoResume;
        _savingWakeSettings = false;
      });
      _showMessage(
        'Unable to update wake-word settings: $error',
        isError: true,
      );
    }
  }

  /// The service coordinator performs the final readiness checks (including
  /// native engine/profile restoration and microphone permission) before it
  /// reports a successful start. A saved preference alone is not readiness.
  Future<void> _setBackgroundListening(bool enabled) async {
    if (!mounted || _savingWakeSettings) return;

    final settingsProvider = context.read<SettingsProvider>();
    final voiceProvider = context.read<VoiceAssistantProvider>();
    if (settingsProvider.isBusy) return;

    if (enabled && !_wakeWordEnabled) {
      _showMessage(
        'Enable wake-word activation before background listening.',
        isError: true,
      );
      return;
    }

    final previousValue = _backgroundListeningEnabled;
    final previousAutoResume = _autoResumeListening;
    setState(() {
      _backgroundListeningEnabled = enabled;
      if (!enabled) _autoResumeListening = false;
      _savingWakeSettings = true;
    });

    try {
      final saved = await settingsProvider.updateWakeWordSettings(
        wakeWordEnabled: _wakeWordEnabled,
        backgroundListeningEnabled: enabled,
        autoResumeListening: enabled ? _autoResumeListening : false,
        activationFeedbackEnabled: _activationFeedbackEnabled,
      );

      if (!mounted) return;

      if (!saved) {
        setState(() {
          _backgroundListeningEnabled = previousValue;
          _autoResumeListening = previousAutoResume;
          _savingWakeSettings = false;
        });
        _showMessage(
          settingsProvider.errorMessage ??
              'Unable to update background listening.',
          isError: true,
        );
        return;
      }

      final serviceSynced = await voiceProvider.synchronizeWakeWordService();
      if (!mounted) return;

      if (!serviceSynced && enabled) {
        // Roll back the preference when native startup/readiness fails.
        final rollbackSaved = await settingsProvider.updateWakeWordSettings(
          wakeWordEnabled: _wakeWordEnabled,
          backgroundListeningEnabled: false,
          autoResumeListening: false,
          activationFeedbackEnabled: _activationFeedbackEnabled,
        );
        if (!mounted) return;

        // Best-effort reconciliation with the now-disabled persisted setting.
        await voiceProvider.synchronizeWakeWordService();
        if (!mounted) return;

        setState(() {
          _backgroundListeningEnabled = false;
          _autoResumeListening = false;
          _savingWakeSettings = false;
        });
        _showMessage(
          rollbackSaved
              ? (voiceProvider.state.errorMessage ??
              'Background listening could not start. Check microphone permission, speaker enrollment and wake-word engine availability.')
              : (settingsProvider.errorMessage ??
              'Startup failed and the preference could not be rolled back. Please retry saving settings.'),
          isError: true,
        );
        return;
      }

      setState(() => _savingWakeSettings = false);
      if (!serviceSynced) {
        _showMessage(
          voiceProvider.state.errorMessage ??
              'Background listening preference was saved, but Android could not confirm the service state.',
          isError: true,
        );
      } else {
        _showMessage(
          enabled
              ? 'Background listening started.'
              : 'Background listening stopped.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _backgroundListeningEnabled = previousValue;
        _autoResumeListening = previousAutoResume;
        _savingWakeSettings = false;
      });
      _showMessage(
        'Unable to update background listening: $error',
        isError: true,
      );
    }
  }

  Future<void> _saveWakeSettings() async {
    if (!mounted || _savingWakeSettings) return;
    final settingsProvider = context.read<SettingsProvider>();
    if (settingsProvider.isBusy) return;

    if (_backgroundListeningEnabled && !_wakeWordEnabled) {
      _showMessage(
        'Enable wake-word activation before background listening.',
        isError: true,
      );
      return;
    }

    if (_autoResumeListening && !_backgroundListeningEnabled) {
      _showMessage(
        'Enable background listening before automatic resume.',
        isError: true,
      );
      return;
    }

    setState(() => _savingWakeSettings = true);
    final previousBackground = _backgroundListeningEnabled;

    try {
      final saved = await settingsProvider.updateWakeWordSettings(
        wakeWordEnabled: _wakeWordEnabled,
        backgroundListeningEnabled: _backgroundListeningEnabled,
        autoResumeListening: _autoResumeListening,
        activationFeedbackEnabled: _activationFeedbackEnabled,
      );

      if (!mounted) return;
      if (!saved) {
        setState(() => _savingWakeSettings = false);
        _showMessage(
          settingsProvider.errorMessage ?? 'Unable to save activation settings.',
          isError: true,
        );
        return;
      }

      final voiceProvider = context.read<VoiceAssistantProvider>();
      final serviceSynced = await voiceProvider.synchronizeWakeWordService();
      if (!mounted) return;

      if (!serviceSynced && previousBackground) {
        final rollbackSaved = await settingsProvider.updateWakeWordSettings(
          wakeWordEnabled: _wakeWordEnabled,
          backgroundListeningEnabled: false,
          autoResumeListening: false,
          activationFeedbackEnabled: _activationFeedbackEnabled,
        );
        if (!mounted) return;
        await voiceProvider.synchronizeWakeWordService();
        if (!mounted) return;
        setState(() {
          _backgroundListeningEnabled = false;
          _autoResumeListening = false;
          _savingWakeSettings = false;
        });
        _showMessage(
          rollbackSaved
              ? (voiceProvider.state.errorMessage ??
              'Background listening could not be confirmed and was disabled.')
              : (settingsProvider.errorMessage ??
              'Could not roll back the background-listening preference.'),
          isError: true,
        );
        return;
      }

      setState(() => _savingWakeSettings = false);
      _showMessage(
        serviceSynced
            ? 'Activation preferences saved.'
            : (voiceProvider.state.errorMessage ??
            'Preferences saved, but Android could not confirm the service state.'),
        isError: !serviceSynced,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _savingWakeSettings = false);
      _showMessage('Unable to save activation settings: $error', isError: true);
    }
  }

  // ---------------------------------------------------------------------------
  // Save appearance
  // ---------------------------------------------------------------------------

  Future<void> _saveAppearance() async {
    if (!mounted) return;
    final settingsProvider = context.read<SettingsProvider>();
    if (settingsProvider.isBusy) return;
    setState(() => _savingAppearance = true);

    final provider = context.read<SettingsProvider>();

    // Use the repository's individual update methods. This avoids the
    // compactLayout/animations companion field mismatch in its combined
    // updateThemeSettings method.
    final themeSuccess = await provider.updateThemeMode(_themeMode);

    if (!mounted) return;

    if (!themeSuccess) {
      setState(() => _savingAppearance = false);
      _showMessage(
        provider.errorMessage ?? 'Unable to update theme.',
        isError: true,
      );
      return;
    }

    final colorSuccess =
    await provider.updateAccentColor(_accentColor);

    if (!mounted) return;

    setState(() => _savingAppearance = false);

    if (colorSuccess) {
      _showMessage('Appearance preferences saved.');
    } else {
      _showMessage(
        provider.errorMessage ?? 'Unable to update accent colour.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Theme helpers
  // ---------------------------------------------------------------------------

  Color _parseAccent(String hex) {
    var value = hex.replaceFirst('#', '');

    if (value.length == 6) {
      value = 'FF$value';
    }

    final parsed = int.tryParse(value, radix: 16);

    return parsed == null
        ? AppColors.primary
        : Color(parsed);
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
            appBar: AppBar(
              title: const Text('Personalization'),
              backgroundColor: AppColors.scaffoldBackground,
            ),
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
            appBar: AppBar(
              title: const Text('Personalization'),
              backgroundColor: AppColors.scaffoldBackground,
            ),
            body: _buildErrorState(provider),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          appBar: AppBar(
            backgroundColor: AppColors.scaffoldBackground,
            elevation: 0,
            title: const Text(
              'Personalization',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh settings',
                onPressed: provider.isBusy
                    ? null
                    : () async {
                  final success = await provider.refreshSettings();

                  if (!mounted) return;

                  if (success && provider.settings != null) {
                    _loadSettings(provider);
                    _showMessage('Settings refreshed.');
                  } else {
                    _showMessage(
                      provider.errorMessage ?? 'Unable to refresh settings.',
                      isError: true,
                    );
                  }
                },
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 5),
            ],
          ),
          body: Stack(
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 35),
                children: [
                  _buildHeader(),
                  const SizedBox(height: 18),
                  _buildIdentitySection(),
                  const SizedBox(height: 15),
                  _buildGreetingSection(),
                  const SizedBox(height: 15),
                  _buildActivationSection(),
                  const SizedBox(height: 15),
                  _buildAppearanceSection(),
                  const SizedBox(height: 18),
                  _buildInformationNote(),
                ],
              ),
              if (_loadingSettings ||
                  _savingIdentity ||
                  _savingGreeting ||
                  _savingWakeSettings ||
                  _savingAppearance)
                Positioned(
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Make Kutty yours',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Personalise your assistant name, greeting, activation and appearance.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.17),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'YOUR ASSISTANT, YOUR STYLE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            height: 65,
            width: 65,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.17),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              color: Colors.white,
              size: 36,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Assistant identity
  // ---------------------------------------------------------------------------

  Widget _buildIdentitySection() {
    return _sectionCard(
      icon: Icons.badge_outlined,
      title: 'Assistant identity',
      subtitle: 'Choose how Kutty introduces itself.',
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            _textField(
              controller: _assistantNameController,
              label: 'Assistant name',
              hint: 'Kutty',
              icon: Icons.smart_toy_outlined,
              validator: _validateAssistantName,
              maxLength: 40,
            ),
            const SizedBox(height: 13),
            _textField(
              controller: _wakePhraseController,
              label: 'Wake phrase',
              hint: 'Hey Kutty',
              icon: Icons.mic_none_rounded,
              validator: _validateWakePhrase,
              maxLength: 100,
            ),
            const SizedBox(height: 8),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Example: Hey Kutty, Hello Kutty',
                style: TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 10,
                ),
              ),
            ),
            const SizedBox(height: 17),
            _saveButton(
              label: 'Save identity',
              loading: _savingIdentity,
              onPressed: _savingIdentity ? null : _saveIdentity,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Greeting
  // ---------------------------------------------------------------------------

  Widget _buildGreetingSection() {
    return _sectionCard(
      icon: Icons.waving_hand_outlined,
      title: 'Greeting',
      subtitle: 'Decide how Kutty welcomes you.',
      child: Column(
        children: [
          _switchTile(
            title: 'Enable greeting',
            subtitle: 'Show a greeting when the assistant starts.',
            value: _greetingEnabled,
            onChanged: (value) {
              setState(() => _greetingEnabled = value);
            },
          ),
          const Divider(height: 1, color: AppColors.divider),
          _switchTile(
            title: 'Speak greeting aloud',
            subtitle: 'Use the configured voice to speak the greeting.',
            value: _spokenGreetingEnabled,
            onChanged: (value) {
              setState(() => _spokenGreetingEnabled = value);
            },
          ),
          const Divider(height: 1, color: AppColors.divider),
          _switchTile(
            title: 'Use custom greeting',
            subtitle: 'Replace the default greeting with your own message.',
            value: _useCustomGreeting,
            onChanged: (value) {
              setState(() => _useCustomGreeting = value);
            },
          ),
          if (_useCustomGreeting) ...[
            const SizedBox(height: 13),
            _textField(
              controller: _greetingController,
              label: 'Your greeting',
              hint: 'Hello! How can I help you today?',
              icon: Icons.chat_bubble_outline_rounded,
              maxLength: 250,
              maxLines: 3,
            ),
          ],
          const SizedBox(height: 15),
          _saveButton(
            label: 'Save greeting',
            loading: _savingGreeting,
            onPressed: _savingGreeting ? null : _saveGreeting,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Wake-word activation
  // ---------------------------------------------------------------------------

  Widget _buildActivationSection() {
    return _sectionCard(
      icon: Icons.hearing_rounded,
      title: 'Activation preferences',
      subtitle: 'Control how Kutty responds to your wake phrase.',
      child: Column(
        children: [
          _switchTile(
            title: 'Wake-word activation',
            subtitle: 'Allow Kutty to use its configured wake phrase.',
            value: _wakeWordEnabled,
            onChanged: _setWakeWordEnabled,
          ),
          const Divider(height: 1, color: AppColors.divider),
          _switchTile(
            title: 'Background listening',
            subtitle:
            "Turn this on to start Kutty's background wake-word service; turn it off to stop the service. Android restrictions apply.",
            value: _backgroundListeningEnabled,
            enabled: _wakeWordEnabled && !_savingWakeSettings,
            onChanged: _setBackgroundListening,
          ),
          const Divider(height: 1, color: AppColors.divider),
          _switchTile(
            title: 'Resume listening automatically',
            subtitle:
            'Request listening to resume after the app restarts.',
            value: _autoResumeListening,
            enabled: _wakeWordEnabled && _backgroundListeningEnabled,
            onChanged: (value) {
              setState(() => _autoResumeListening = value);
            },
          ),
          const Divider(height: 1, color: AppColors.divider),
          _switchTile(
            title: 'Activation feedback',
            subtitle: 'Play feedback when Kutty detects activation.',
            value: _activationFeedbackEnabled,
            onChanged: (value) {
              setState(() => _activationFeedbackEnabled = value);
            },
          ),
          const SizedBox(height: 15),
          _saveButton(
            label: 'Save activation settings',
            loading: _savingWakeSettings,
            onPressed:
            _savingWakeSettings ? null : _saveWakeSettings,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Appearance
  // ---------------------------------------------------------------------------

  Widget _buildAppearanceSection() {
    return _sectionCard(
      icon: Icons.palette_outlined,
      title: 'Appearance',
      subtitle: 'Choose the look and feel of Kutty.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Theme mode',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _themeOption(
                label: 'Light',
                icon: Icons.light_mode_outlined,
                value: 'light',
              ),
              const SizedBox(width: 8),
              _themeOption(
                label: 'Dark',
                icon: Icons.dark_mode_outlined,
                value: 'dark',
              ),
              const SizedBox(width: 8),
              _themeOption(
                label: 'System',
                icon: Icons.settings_suggest_outlined,
                value: 'system',
              ),
            ],
          ),
          const SizedBox(height: 19),
          const Text(
            'Accent colour',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 13,
            runSpacing: 13,
            children: _accentOptions.map((option) {
              final selected =
                  _accentColor.toUpperCase() ==
                      option.hex.toUpperCase();

              final color = _parseAccent(option.hex);

              return GestureDetector(
                onTap: () {
                  setState(() => _accentColor = option.hex);
                },
                child: Tooltip(
                  message: option.name,
                  child: Container(
                    height: 39,
                    width: 39,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? AppColors.textPrimary
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 20,
                    )
                        : null,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 19),
          _buildAppearancePreview(),
          const SizedBox(height: 15),
          _saveButton(
            label: 'Save appearance',
            loading: _savingAppearance,
            onPressed:
            _savingAppearance ? null : _saveAppearance,
          ),
        ],
      ),
    );
  }

  Widget _themeOption({
    required String label,
    required IconData icon,
    required String value,
  }) {
    final selected = _themeMode == value;

    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() => _themeMode = value);
        },
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 5,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.lavenderBackground
                : AppColors.inputBackground,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : AppColors.border,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: selected
                    ? AppColors.primary
                    : AppColors.textSecondary,
                size: 20,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? AppColors.primary
                      : AppColors.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppearancePreview() {
    final color = _parseAccent(_accentColor);

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.inputBackground,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Row(
        children: [
          Container(
            height: 38,
            width: 38,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kutty preview',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Your selected accent colour',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'Preview',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Information note
  // ---------------------------------------------------------------------------

  Widget _buildInformationNote() {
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
              'Wake-word and background-listening options are preferences only. Android microphone permissions, foreground-service restrictions and the installed wake-word engine must also be available before listening can start.',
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
        border: Border.all(color: AppColors.borderLight),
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
  // Text field
  // ---------------------------------------------------------------------------

  Widget _textField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
    int? maxLength,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      maxLength: maxLength,
      maxLines: maxLines,
      textCapitalization: TextCapitalization.sentences,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 13,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
        ),
        hintStyle: const TextStyle(
          color: AppColors.textTertiary,
          fontSize: 12,
        ),
        prefixIcon: Icon(
          icon,
          color: AppColors.textSecondary,
          size: 19,
        ),
        counterText: '',
        filled: true,
        fillColor: AppColors.inputBackground,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(
            color: AppColors.primary,
            width: 1.4,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.error),
        ),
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
              Icons.settings_outlined,
              size: 48,
              color: AppColors.error,
            ),
            const SizedBox(height: 13),
            const Text(
              'Unable to load personalization',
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
              onPressed: () async {
                final success = await provider.refreshSettings();

                if (!mounted) return;

                if (success) {
                  _loadSettings(provider);
                }
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccentOption {
  const _AccentOption(this.name, this.hex);

  final String name;
  final String hex;
}
