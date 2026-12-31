import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Repository result status.
enum SettingsRepositoryStatus {
  success,
  notAuthenticated,
  settingsNotFound,
  invalidInput,
  error,
}

/// Generic settings repository result.
class SettingsRepositoryResult<T> {
  const SettingsRepositoryResult({
    required this.status,
    this.data,
    this.message,
  });

  final SettingsRepositoryStatus status;
  final T? data;
  final String? message;

  bool get isSuccess =>
      status == SettingsRepositoryStatus.success;

  bool get isFailure => !isSuccess;

  factory SettingsRepositoryResult.success(
      T data, {
        String? message,
      }) {
    return SettingsRepositoryResult<T>(
      status: SettingsRepositoryStatus.success,
      data: data,
      message: message ?? 'Settings updated successfully.',
    );
  }

  factory SettingsRepositoryResult.failure(
      SettingsRepositoryStatus status,
      String message,
      ) {
    return SettingsRepositoryResult<T>(
      status: status,
      message: message,
    );
  }
}

/// Voice-related preferences used by wake-word setup and assistant startup.
class WakeWordPreferences {
  const WakeWordPreferences({
    required this.assistantName,
    required this.wakePhrase,
    required this.languageCode,
    required this.speechRecognitionLanguage,
    required this.textToSpeechLanguage,
    required this.wakeWordEnabled,
    required this.backgroundListeningEnabled,
    required this.autoResumeListening,
    required this.activationFeedbackEnabled,
  });

  final String assistantName;
  final String wakePhrase;
  final String languageCode;
  final String speechRecognitionLanguage;
  final String textToSpeechLanguage;
  final bool wakeWordEnabled;
  final bool backgroundListeningEnabled;
  final bool autoResumeListening;
  final bool activationFeedbackEnabled;

  factory WakeWordPreferences.fromSettings(AssistantSettings settings) {
    return WakeWordPreferences(
      assistantName: settings.assistantName,
      wakePhrase: settings.wakePhrase,
      languageCode: settings.languageCode,
      speechRecognitionLanguage: settings.speechRecognitionLanguage,
      textToSpeechLanguage: settings.textToSpeechLanguage,
      wakeWordEnabled: settings.wakeWordEnabled,
      backgroundListeningEnabled: settings.backgroundListeningEnabled,
      autoResumeListening: settings.autoResumeListening,
      activationFeedbackEnabled: settings.activationFeedbackEnabled,
    );
  }
}

/// Kutty assistant settings repository.
///
/// Settings are stored locally in SQLite.
/// Every local user has a separate settings row.
///
/// This repository does not directly:
/// - Request Android permissions.
/// - Start or stop microphone services.
/// - Change Android system settings.
/// - Schedule alarms or notifications.
/// - Change the Android device theme.
class SettingsRepository {
  SettingsRepository({
    required AppDatabase database,
    required int? Function() currentUserId,
  })  : _database = database,
        _currentUserId = currentUserId;

  final AppDatabase _database;
  final int? Function() _currentUserId;

  // ==========================================================
  // DEFAULT SETTINGS
  // ==========================================================

  static const String defaultAssistantName = 'Kutty';
  static const String defaultWakePhrase = 'Hey Kutty';

  /// General application UI language (language-only code).
  static const String defaultLanguageCode = 'en';

  /// Speech services use BCP-47 locale tags, not UI language codes.
  static const String defaultSpeechRecognitionLanguage = 'en-IN';
  static const String defaultTextToSpeechLanguage = 'en-IN';

  static const String defaultVoiceGender = 'male';

  static const double defaultSpeechSpeed = 1.0;
  static const double defaultSpeechVolume = 1.0;

  static const String defaultThemeMode = 'light';
  static const String defaultAccentColor = '#7657E8';

  static const int defaultHistoryRetentionDays = 30;

  /// Language codes supported by the application interface.
  static const List<String> supportedLanguages = [
    'en',
    'ta',
    'hi',
    'ml',
    'te',
  ];

  /// Canonical BCP-47 locales supported by speech recognition and TTS.
  static const List<String> supportedSpeechLocales = [
    'en-IN',
    'ta-IN',
    'hi-IN',
    'ml-IN',
    'te-IN',
  ];

  /// Accept legacy language-only values and convert them to a usable
  /// Indian locale. This keeps older settings/UI callers compatible.
  static const Map<String, String> _legacySpeechLanguageAliases = {
    'en': 'en-IN',
    'ta': 'ta-IN',
    'hi': 'hi-IN',
    'ml': 'ml-IN',
    'te': 'te-IN',
  };

  static const List<String> supportedVoiceGenders = [
    'male',
    'female',
  ];

  static const List<String> supportedThemeModes = [
    'light',
    'dark',
    'system',
  ];

  static const double minimumSpeechSpeed = 0.5;
  static const double maximumSpeechSpeed = 2.0;

  static const double minimumSpeechVolume = 0.0;
  static const double maximumSpeechVolume = 1.0;

  static const int minimumHistoryRetentionDays = 1;
  static const int maximumHistoryRetentionDays = 3650;

  // ==========================================================
  // CURRENT USER
  // ==========================================================

  int? get _userId {
    final id = _currentUserId();

    if (id == null || id <= 0) {
      return null;
    }

    return id;
  }

  // ==========================================================
  // INITIALIZE SETTINGS
  // ==========================================================

  /// Creates default settings for the current user if they
  /// do not already have a settings record.
  ///
  /// Existing preferences are never overwritten.
  Future<SettingsRepositoryResult<AssistantSettings>>
  initializeSettings() async {
    final userId = _userId;

    if (userId == null) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final result = await _database.transaction(() async {
        final existing = await _getSettingsForUser(userId);

        if (existing != null) {
          return (
          settings: existing,
          created: false,
          );
        }

        final now = DateTime.now();

        await _database.into(
          _database.assistantSettingsTable,
        ).insert(
          AssistantSettingsTableCompanion.insert(
            id: 'settings_$userId',
            userId: userId,
            createdAt: now,
            updatedAt: now,
          ),
        );

        final created = await _getSettingsForUser(userId);
        return (
        settings: created,
        created: true,
        );
      });

      if (result.settings == null) {
        return SettingsRepositoryResult.failure(
          SettingsRepositoryStatus.error,
          'Unable to initialize assistant settings.',
        );
      }

      return SettingsRepositoryResult.success(
        result.settings!,
        message: result.created
            ? 'Default settings created.'
            : 'Existing settings loaded.',
      );
    } catch (_) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.error,
        'Unable to initialize settings.',
      );
    }
  }

  // ==========================================================
  // GET SETTINGS
  // ==========================================================

  Future<AssistantSettings?> _getSettingsForUser(
      int userId,
      ) {
    return (_database.select(
      _database.assistantSettingsTable,
    )..where((table) {
      return table.userId.equals(userId);
    })).getSingleOrNull();
  }

  /// Returns settings for the currently authenticated user.
  Future<AssistantSettings?> getSettings() async {
    final userId = _userId;

    if (userId == null) {
      return null;
    }

    return _getSettingsForUser(userId);
  }

  /// Returns settings, creating defaults when missing.
  Future<SettingsRepositoryResult<AssistantSettings>>
  getOrCreateSettings() async {
    return initializeSettings();
  }

  /// Loads the voice and wake-word preferences for the current user.
  ///
  /// Defaults are created when this user does not yet have a settings row.
  /// The returned preferences include the configured assistant name, wake
  /// phrase, speech locales and wake-word/background-listening options.
  Future<SettingsRepositoryResult<WakeWordPreferences>>
  getWakeWordPreferences() async {
    final result = await getOrCreateSettings();

    if (!result.isSuccess || result.data == null) {
      return SettingsRepositoryResult.failure(
        result.status,
        result.message ?? 'Unable to load wake-word preferences.',
      );
    }

    return SettingsRepositoryResult.success(
      WakeWordPreferences.fromSettings(result.data!),
      message: 'Wake-word preferences loaded.',
    );
  }

  // ==========================================================
  // GENERAL UPDATE HELPER
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  _updateSettings(
      AssistantSettingsTableCompanion companion,
      ) async {
    final userId = _userId;

    if (userId == null) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final updated = await _database.transaction(() async {
        var existing = await _getSettingsForUser(userId);

        // Create defaults inside the same transaction so a first preference
        // update cannot be lost between initialization and the actual write.
        if (existing == null) {
          final now = DateTime.now();

          await _database.into(
            _database.assistantSettingsTable,
          ).insert(
            AssistantSettingsTableCompanion.insert(
              id: 'settings_$userId',
              userId: userId,
              createdAt: now,
              updatedAt: now,
            ),
          );

          existing = await _getSettingsForUser(userId);
        }

        if (existing == null) {
          return null;
        }

        final updatedCompanion = companion.copyWith(
          updatedAt: Value(DateTime.now()),
        );

        await (_database.update(
          _database.assistantSettingsTable,
        )..where((table) {
          return table.userId.equals(userId);
        })).write(updatedCompanion);

        return _getSettingsForUser(userId);
      });

      if (updated == null) {
        return SettingsRepositoryResult.failure(
          SettingsRepositoryStatus.settingsNotFound,
          'Settings could not be retrieved after saving.',
        );
      }

      return SettingsRepositoryResult.success(updated);
    } catch (_) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.error,
        'Unable to save settings.',
      );
    }
  }

  // ==========================================================
  // ASSISTANT IDENTITY
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateAssistantIdentity({
    required String assistantName,
    required String wakePhrase,
  }) async {
    final cleanName = assistantName.trim();
    final cleanPhrase = wakePhrase.trim().replaceAll(RegExp(r'\s+'), ' ');

    if (cleanName.isEmpty || cleanName.length > 40) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Assistant name must contain between 1 and 40 characters.',
      );
    }

    if (cleanPhrase.isEmpty || cleanPhrase.length > 100) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Wake phrase must contain between 1 and 100 characters.',
      );
    }

    if (cleanPhrase.split(RegExp(r'\s+')).length < 2) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Wake phrase must contain at least two words.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        assistantName: Value(cleanName),
        wakePhrase: Value(cleanPhrase),
      ),
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateAssistantName(String name) async {
    final cleanName = name.trim();

    if (cleanName.isEmpty || cleanName.length > 40) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Enter a valid assistant name.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        assistantName: Value(cleanName),
      ),
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateWakePhrase(String phrase) async {
    final cleanPhrase = phrase.trim().replaceAll(RegExp(r'\s+'), ' ');

    if (cleanPhrase.isEmpty ||
        cleanPhrase.length > 100 ||
        cleanPhrase.split(RegExp(r'\s+')).length < 2) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Enter a valid wake phrase containing at least two words.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        wakePhrase: Value(cleanPhrase),
      ),
    );
  }

  // ==========================================================
  // LANGUAGE SETTINGS
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateLanguage({
    required String languageCode,
  }) async {
    // The app UI language is independent of the locale used by Android's
    // speech recognizer and text-to-speech engine.
    final language = languageCode.trim().toLowerCase();

    if (!supportedLanguages.contains(language)) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'This language is not supported by the app configuration.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        languageCode: Value(language),
      ),
    );
  }

  /// Converts a supported language code or locale into its canonical
  /// BCP-47 form (for example, en -> en-IN and EN-in -> en-IN).
  static String? _normalizeSpeechLocale(String value) {
    final cleaned = value.trim().replaceAll('_', '-');

    if (cleaned.isEmpty) {
      return null;
    }

    final lower = cleaned.toLowerCase();
    final alias = _legacySpeechLanguageAliases[lower];
    if (alias != null) {
      return alias;
    }

    for (final locale in supportedSpeechLocales) {
      if (locale.toLowerCase() == lower) {
        return locale;
      }
    }

    return null;
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateSpeechLanguages({
    required String recognitionLanguage,
    required String textToSpeechLanguage,
  }) async {
    final recognition = _normalizeSpeechLocale(recognitionLanguage);
    final speech = _normalizeSpeechLocale(textToSpeechLanguage);

    if (recognition == null || speech == null) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Select a supported speech locale: ${supportedSpeechLocales.join(', ')}.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        speechRecognitionLanguage: Value(recognition),
        textToSpeechLanguage: Value(speech),
      ),
    );
  }

  // ==========================================================
  // VOICE SETTINGS
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateVoiceSettings({
    required String voiceGender,
    String? voiceId,
    required double speechSpeed,
    required double speechVolume,
  }) async {
    final gender = voiceGender.trim().toLowerCase();

    if (!supportedVoiceGenders.contains(gender)) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Select a valid voice gender.',
      );
    }

    if (speechSpeed < minimumSpeechSpeed ||
        speechSpeed > maximumSpeechSpeed) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Speech speed must be between 0.5 and 2.0.',
      );
    }

    if (speechVolume < minimumSpeechVolume ||
        speechVolume > maximumSpeechVolume) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Speech volume must be between 0 and 1.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        voiceGender: Value(gender),
        voiceId: Value(voiceId?.trim()),
        speechSpeed: Value(speechSpeed),
        speechVolume: Value(speechVolume),
      ),
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateVoiceEnabled(bool enabled) async {
    return _updateSettings(
      AssistantSettingsTableCompanion(
        voiceEnabled: Value(enabled),
      ),
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateSpeechInterruptible(bool enabled) async {
    return _updateSettings(
      AssistantSettingsTableCompanion(
        interruptibleSpeechEnabled: Value(enabled),
      ),
    );
  }

  // ==========================================================
  // WAKE WORD AND BACKGROUND LISTENING
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateWakeWordSettings({
    required bool wakeWordEnabled,
    required bool backgroundListeningEnabled,
    required bool autoResumeListening,
    required bool activationFeedbackEnabled,
  }) async {
    if (backgroundListeningEnabled && !wakeWordEnabled) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Enable wake-word listening before enabling background listening.',
      );
    }

    if (autoResumeListening && !backgroundListeningEnabled) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Automatic resume requires background listening.',
      );
    }

    // _updateSettings performs the write in a SQLite transaction. Keep all
    // four related preferences in one update so the stored state cannot
    // contain a partially-applied wake-word configuration.
    return _updateSettings(
      AssistantSettingsTableCompanion(
        wakeWordEnabled: Value(wakeWordEnabled),
        backgroundListeningEnabled:
        Value(backgroundListeningEnabled),
        autoResumeListening: Value(autoResumeListening),
        activationFeedbackEnabled:
        Value(activationFeedbackEnabled),
      ),
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  setWakeWordEnabled(bool enabled) async {
    final userId = _userId;

    if (userId == null) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      return await _database.transaction(() async {
        var current = await _getSettingsForUser(userId);

        if (current == null) {
          final now = DateTime.now();
          await _database.into(
            _database.assistantSettingsTable,
          ).insert(
            AssistantSettingsTableCompanion.insert(
              id: 'settings_$userId',
              userId: userId,
              createdAt: now,
              updatedAt: now,
            ),
          );
          current = await _getSettingsForUser(userId);
        }

        if (current == null) {
          return SettingsRepositoryResult.failure(
            SettingsRepositoryStatus.settingsNotFound,
            'Settings not found.',
          );
        }

        // Disabling wake-word activation must atomically disable the
        // dependent background-listening and auto-resume preferences.
        final companion = AssistantSettingsTableCompanion(
          wakeWordEnabled: Value(enabled),
          backgroundListeningEnabled: Value(
            enabled ? current.backgroundListeningEnabled : false,
          ),
          autoResumeListening: Value(
            enabled ? current.autoResumeListening : false,
          ),
          updatedAt: Value(DateTime.now()),
        );

        await (_database.update(
          _database.assistantSettingsTable,
        )..where((table) {
          return table.userId.equals(userId);
        })).write(companion);

        final updated = await _getSettingsForUser(userId);
        if (updated == null) {
          return SettingsRepositoryResult.failure(
            SettingsRepositoryStatus.settingsNotFound,
            'Settings could not be retrieved after saving.',
          );
        }

        return SettingsRepositoryResult.success(updated);
      });
    } catch (_) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.error,
        'Unable to save wake-word settings.',
      );
    }
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  setBackgroundListeningEnabled(bool enabled) async {
    final userId = _userId;

    if (userId == null) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      // Keep the read, validation and write in one transaction. This prevents
      // a concurrent wake-word setting change from leaving background
      // listening enabled while wake-word activation is disabled.
      return await _database.transaction(() async {
        var current = await _getSettingsForUser(userId);

        if (current == null) {
          final now = DateTime.now();

          await _database.into(
            _database.assistantSettingsTable,
          ).insert(
            AssistantSettingsTableCompanion.insert(
              id: 'settings_$userId',
              userId: userId,
              createdAt: now,
              updatedAt: now,
            ),
          );

          current = await _getSettingsForUser(userId);
        }

        if (current == null) {
          return SettingsRepositoryResult.failure(
            SettingsRepositoryStatus.settingsNotFound,
            'Settings not found.',
          );
        }

        if (enabled && !current.wakeWordEnabled) {
          return SettingsRepositoryResult.failure(
            SettingsRepositoryStatus.invalidInput,
            'Enable wake-word listening first.',
          );
        }

        final companion = AssistantSettingsTableCompanion(
          backgroundListeningEnabled: Value(enabled),
          autoResumeListening: Value(
            enabled ? current.autoResumeListening : false,
          ),
          updatedAt: Value(DateTime.now()),
        );

        await (_database.update(
          _database.assistantSettingsTable,
        )..where((table) {
          return table.userId.equals(userId);
        })).write(companion);

        final updated = await _getSettingsForUser(userId);

        if (updated == null) {
          return SettingsRepositoryResult.failure(
            SettingsRepositoryStatus.settingsNotFound,
            'Settings could not be retrieved after saving.',
          );
        }

        return SettingsRepositoryResult.success(updated);
      });
    } catch (_) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.error,
        'Unable to save background-listening settings.',
      );
    }
  }

  // ==========================================================
  // GREETING SETTINGS
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateGreetingSettings({
    required bool greetingEnabled,
    required bool spokenGreetingEnabled,
    required bool useCustomGreeting,
    String? customGreeting,
  }) async {
    final cleanGreeting = customGreeting?.trim();

    if (useCustomGreeting &&
        (cleanGreeting == null || cleanGreeting.isEmpty)) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Enter a custom greeting before enabling it.',
      );
    }

    if ((cleanGreeting?.length ?? 0) > 250) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Custom greeting must not exceed 250 characters.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        greetingEnabled: Value(greetingEnabled),
        spokenGreetingEnabled: Value(spokenGreetingEnabled),
        useCustomGreeting: Value(useCustomGreeting),
        customGreeting: Value(cleanGreeting),
      ),
    );
  }

  // ==========================================================
  // THEME SETTINGS
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateThemeSettings({
    required String themeMode,
    required String accentColor,
    required bool compactLayout,
    required bool animations,
  }) async {
    final theme = themeMode.trim().toLowerCase();
    final color = accentColor.trim().toUpperCase();

    if (!supportedThemeModes.contains(theme)) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Select a valid theme mode.',
      );
    }

    if (!_isValidHexColor(color)) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Enter a valid hexadecimal accent colour.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        themeMode: Value(theme),
        accentColor: Value(color),
        compactLayoutEnabled: Value(compactLayout),
        animationsEnabled: Value(animations),
      ),
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateThemeMode(String themeMode) async {
    final theme = themeMode.trim().toLowerCase();

    if (!supportedThemeModes.contains(theme)) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Invalid theme mode.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        themeMode: Value(theme),
      ),
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateAccentColor(String accentColor) async {
    final color = accentColor.trim().toUpperCase();

    if (!_isValidHexColor(color)) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Enter a valid hexadecimal accent colour.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        accentColor: Value(color),
      ),
    );
  }

  bool _isValidHexColor(String color) {
    return RegExp(r'^#[0-9A-F]{6}$').hasMatch(color);
  }

  // ==========================================================
  // CONNECTIVITY PREFERENCES
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateConnectivitySettings({
    required bool preferOfflineMode,
    required bool allowInternetFeatures,
    required bool announceConnectivityChanges,
  }) async {
    return _updateSettings(
      AssistantSettingsTableCompanion(
        preferOfflineMode: Value(preferOfflineMode),
        allowInternetFeatures: Value(allowInternetFeatures),
        announceConnectivityChanges:
        Value(announceConnectivityChanges),
      ),
    );
  }

  // ==========================================================
  // HISTORY AND PRIVACY SETTINGS
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateHistorySettings({
    required bool saveCommandHistory,
    required bool saveVoiceTranscripts,
    required bool hideSensitiveHistory,
    required bool autoClearHistory,
    required int historyRetentionDays,
  }) async {
    if (historyRetentionDays < minimumHistoryRetentionDays ||
        historyRetentionDays > maximumHistoryRetentionDays) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'History retention must be between 1 and 3650 days.',
      );
    }

    if (!saveCommandHistory && saveVoiceTranscripts) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Voice transcripts cannot be saved when command history is disabled.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        saveCommandHistory: Value(saveCommandHistory),
        saveVoiceTranscripts: Value(saveVoiceTranscripts),
        hideSensitiveHistory: Value(hideSensitiveHistory),
        autoClearHistory: Value(autoClearHistory),
        historyRetentionDays: Value(historyRetentionDays),
      ),
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  setSaveCommandHistory(bool enabled) async {
    return _updateSettings(
      AssistantSettingsTableCompanion(
        saveCommandHistory: Value(enabled),
        saveVoiceTranscripts: enabled
            ? const Value.absent()
            : const Value(false),
      ),
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>>
  setSaveVoiceTranscripts(bool enabled) async {
    final initialized = await getOrCreateSettings();

    if (!initialized.isSuccess) {
      return SettingsRepositoryResult.failure(
        initialized.status,
        initialized.message ?? 'Unable to load settings.',
      );
    }

    final current = initialized.data;

    if (current == null) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.settingsNotFound,
        'Settings not found.',
      );
    }

    if (enabled && !current.saveCommandHistory) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Enable command history before saving voice transcripts.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        saveVoiceTranscripts: Value(enabled),
      ),
    );
  }

  // ==========================================================
  // ACTION CONFIRMATION SETTINGS
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateConfirmationSettings({
    required bool confirmCalls,
    required bool confirmMessages,
    required bool confirmSensitiveActions,
    required bool confirmCustomCommands,
    required bool rejectUnknownCommands,
  }) async {
    return _updateSettings(
      AssistantSettingsTableCompanion(
        confirmCalls: Value(confirmCalls),
        confirmMessages: Value(confirmMessages),
        confirmSensitiveActions: Value(confirmSensitiveActions),
        confirmCustomCommands: Value(confirmCustomCommands),
        rejectUnknownCommands: Value(rejectUnknownCommands),
      ),
    );
  }

  // ==========================================================
  // NOTIFICATION PREFERENCES
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateNotificationSettings({
    required bool notificationAnnouncementsEnabled,
    required bool readNotificationsAloud,
    required bool hideSensitiveNotifications,
  }) async {
    return _updateSettings(
      AssistantSettingsTableCompanion(
        notificationAnnouncementsEnabled:
        Value(notificationAnnouncementsEnabled),
        readNotificationsAloud: Value(readNotificationsAloud),
        hideSensitiveNotifications:
        Value(hideSensitiveNotifications),
      ),
    );
  }

  // ==========================================================
  // DASHBOARD PREFERENCES
  // ==========================================================

  Future<SettingsRepositoryResult<AssistantSettings>>
  updateDashboardSettings({
    required String lastDashboardTab,
    required bool showAssistantSuggestions,
  }) async {
    final tab = lastDashboardTab.trim().toLowerCase();

    const validTabs = {
      'home',
      'apps',
      'assistant',
      'history',
      'more',
    };

    if (!validTabs.contains(tab)) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.invalidInput,
        'Invalid dashboard tab.',
      );
    }

    return _updateSettings(
      AssistantSettingsTableCompanion(
        lastDashboardTab: Value(tab),
        showAssistantSuggestions:
        Value(showAssistantSuggestions),
      ),
    );
  }

  // ==========================================================
  // RESET SETTINGS
  // ==========================================================

  /// Resets preferences to defaults for the current user.
  ///
  /// This does not delete the local account, notes, routines,
  /// command history or other user data.
  ///
  /// The wake-word and background-listening preferences are
  /// reset to disabled. The caller must also stop any active
  /// native listening service.
  Future<SettingsRepositoryResult<AssistantSettings>>
  resetSettings() async {
    final userId = _userId;

    if (userId == null) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await _getSettingsForUser(userId);

      if (existing == null) {
        return initializeSettings();
      }

      final reset = await _database.transaction(() async {
        await (_database.update(
          _database.assistantSettingsTable,
        )..where((table) {
          return table.userId.equals(userId);
        })).write(
          AssistantSettingsTableCompanion(
            assistantName: const Value(defaultAssistantName),
            wakePhrase: const Value(defaultWakePhrase),
            customGreeting: const Value(null),

            languageCode: const Value(defaultLanguageCode),
            speechRecognitionLanguage:
            const Value(defaultSpeechRecognitionLanguage),
            textToSpeechLanguage:
            const Value(defaultTextToSpeechLanguage),

            voiceGender: const Value(defaultVoiceGender),
            voiceId: const Value(null),
            speechSpeed: const Value(defaultSpeechSpeed),
            speechVolume: const Value(defaultSpeechVolume),

            voiceEnabled: const Value(true),
            interruptibleSpeechEnabled: const Value(true),

            wakeWordEnabled: const Value(false),
            backgroundListeningEnabled: const Value(false),
            autoResumeListening: const Value(false),
            activationFeedbackEnabled: const Value(true),

            greetingEnabled: const Value(true),
            spokenGreetingEnabled: const Value(true),
            useCustomGreeting: const Value(false),

            themeMode: const Value(defaultThemeMode),
            accentColor: const Value(defaultAccentColor),
            compactLayoutEnabled: const Value(false),
            animationsEnabled: const Value(true),

            preferOfflineMode: const Value(true),
            allowInternetFeatures: const Value(true),
            announceConnectivityChanges: const Value(false),

            saveCommandHistory: const Value(true),
            saveVoiceTranscripts: const Value(false),
            hideSensitiveHistory: const Value(true),
            autoClearHistory: const Value(false),
            historyRetentionDays:
            const Value(defaultHistoryRetentionDays),

            confirmCalls: const Value(true),
            confirmMessages: const Value(true),
            confirmSensitiveActions: const Value(true),
            confirmCustomCommands: const Value(true),
            rejectUnknownCommands: const Value(true),

            notificationAnnouncementsEnabled:
            const Value(false),
            readNotificationsAloud: const Value(false),
            hideSensitiveNotifications: const Value(true),

            lastDashboardTab: const Value('home'),
            showAssistantSuggestions: const Value(true),

            updatedAt: Value(DateTime.now()),
          ),
        );

        return _getSettingsForUser(userId);
      });

      if (reset == null) {
        return SettingsRepositoryResult.failure(
          SettingsRepositoryStatus.error,
          'Unable to retrieve reset settings.',
        );
      }

      return SettingsRepositoryResult.success(
        reset,
        message: 'Settings restored to default values.',
      );
    } catch (_) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.error,
        'Unable to reset settings.',
      );
    }
  }

  // ==========================================================
  // DELETE SETTINGS
  // ==========================================================

  /// Deletes only the current user's settings record.
  ///
  /// Normally account deletion should delete this row through
  /// the users foreign-key cascade instead.
  Future<SettingsRepositoryResult<bool>>
  deleteCurrentUserSettings() async {
    final userId = _userId;

    if (userId == null) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      await (_database.delete(
        _database.assistantSettingsTable,
      )..where((table) {
        return table.userId.equals(userId);
      })).go();

      return SettingsRepositoryResult.success(
        true,
        message: 'Settings deleted.',
      );
    } catch (_) {
      return SettingsRepositoryResult.failure(
        SettingsRepositoryStatus.error,
        'Unable to delete settings.',
      );
    }
  }
}
