import '../../../data/database/app_database.dart';
import '../../../data/repositories/settings_repository.dart';

/// Service layer for Kutty assistant settings.
///
/// Responsibilities:
/// - Load and initialize settings for the authenticated local user.
/// - Provide a consistent API for SettingsProvider.
/// - Delegate persistence and validation to SettingsRepository.
/// - Keep UI and database implementation details separate.
///
/// This service does not:
/// - Request Android permissions.
/// - Start or stop microphone services.
/// - Apply Android TTS settings directly.
/// - Change system theme settings.
/// - Schedule notifications or alarms.
class AssistantSettingsService {
  AssistantSettingsService({
    required SettingsRepository repository,
  }) : _repository = repository;

  final SettingsRepository _repository;

  // This service intentionally contains no independent settings cache.
  // SettingsRepository is the single source of truth for local persistence,
  // validation, current-user scoping, and default creation.

  // ===========================================================================
  // DEFAULTS AND SUPPORTED VALUES
  // ===========================================================================

  static const String defaultAssistantName =
      SettingsRepository.defaultAssistantName;

  static const String defaultWakePhrase =
      SettingsRepository.defaultWakePhrase;

  static const String defaultLanguageCode =
      SettingsRepository.defaultLanguageCode;

  static const String defaultVoiceGender =
      SettingsRepository.defaultVoiceGender;

  static const double defaultSpeechSpeed =
      SettingsRepository.defaultSpeechSpeed;

  static const double defaultSpeechVolume =
      SettingsRepository.defaultSpeechVolume;

  static const String defaultThemeMode =
      SettingsRepository.defaultThemeMode;

  static const String defaultAccentColor =
      SettingsRepository.defaultAccentColor;

  static const int defaultHistoryRetentionDays =
      SettingsRepository.defaultHistoryRetentionDays;

  static const List<String> supportedLanguages =
      SettingsRepository.supportedLanguages;

  static const List<String> supportedVoiceGenders =
      SettingsRepository.supportedVoiceGenders;

  static const List<String> supportedThemeModes =
      SettingsRepository.supportedThemeModes;

  static const double minimumSpeechSpeed =
      SettingsRepository.minimumSpeechSpeed;

  static const double maximumSpeechSpeed =
      SettingsRepository.maximumSpeechSpeed;

  static const double minimumSpeechVolume =
      SettingsRepository.minimumSpeechVolume;

  static const double maximumSpeechVolume =
      SettingsRepository.maximumSpeechVolume;

  static const int minimumHistoryRetentionDays =
      SettingsRepository.minimumHistoryRetentionDays;

  static const int maximumHistoryRetentionDays =
      SettingsRepository.maximumHistoryRetentionDays;

  // ===========================================================================
  // INITIALIZATION AND RETRIEVAL
  // ===========================================================================

  /// Initializes settings for the currently authenticated user.
  ///
  /// Existing preferences are preserved.
  Future<SettingsRepositoryResult<AssistantSettings>> initialize() {
    return _repository.initializeSettings();
  }

  /// Loads settings without creating a new settings record.
  Future<AssistantSettings?> getSettings() {
    return _repository.getSettings();
  }

  /// Loads existing settings or creates default settings.
  Future<SettingsRepositoryResult<AssistantSettings>> getOrCreateSettings() {
    return _repository.getOrCreateSettings();
  }

  /// Refreshes settings from the local database.
  Future<AssistantSettings?> refresh() {
    return _repository.getSettings();
  }

  // ===========================================================================
  // ASSISTANT IDENTITY
  // ===========================================================================

  /// Updates the assistant name and wake phrase together.
  Future<SettingsRepositoryResult<AssistantSettings>> updateAssistantIdentity({
    required String assistantName,
    required String wakePhrase,
  }) {
    return _repository.updateAssistantIdentity(
      assistantName: assistantName,
      wakePhrase: wakePhrase,
    );
  }

  /// Updates only the assistant name.
  Future<SettingsRepositoryResult<AssistantSettings>> updateAssistantName(String name) {
    return _repository.updateAssistantName(name);
  }

  /// Updates only the wake phrase.
  Future<SettingsRepositoryResult<AssistantSettings>> updateWakePhrase(String phrase) {
    return _repository.updateWakePhrase(phrase);
  }

  // ===========================================================================
  // LANGUAGE SETTINGS
  // ===========================================================================

  /// Updates the primary assistant language.
  ///
  /// The repository also synchronizes speech recognition and TTS languages.
  Future<SettingsRepositoryResult<AssistantSettings>> updateLanguage(String languageCode) {
    return _repository.updateLanguage(
      languageCode: languageCode,
    );
  }

  /// Updates recognition and TTS languages independently.
  Future<SettingsRepositoryResult<AssistantSettings>> updateSpeechLanguages({
    required String recognitionLanguage,
    required String textToSpeechLanguage,
  }) {
    return _repository.updateSpeechLanguages(
      recognitionLanguage: recognitionLanguage,
      textToSpeechLanguage: textToSpeechLanguage,
    );
  }

  // ===========================================================================
  // VOICE SETTINGS
  // ===========================================================================

  /// Updates voice gender, installed voice identifier, speed and volume.
  Future<SettingsRepositoryResult<AssistantSettings>> updateVoiceSettings({
    required String voiceGender,
    String? voiceId,
    required double speechSpeed,
    required double speechVolume,
  }) {
    return _repository.updateVoiceSettings(
      voiceGender: voiceGender,
      voiceId: voiceId,
      speechSpeed: speechSpeed,
      speechVolume: speechVolume,
    );
  }

  /// Enables or disables spoken assistant responses.
  Future<SettingsRepositoryResult<AssistantSettings>> updateVoiceEnabled(bool enabled) {
    return _repository.updateVoiceEnabled(enabled);
  }

  /// Enables or disables interruptible speech.
  Future<SettingsRepositoryResult<AssistantSettings>> updateSpeechInterruptible(bool enabled) {
    return _repository.updateSpeechInterruptible(enabled);
  }

  // ===========================================================================
  // WAKE WORD AND BACKGROUND LISTENING
  // ===========================================================================

  /// Updates all wake-word and background-listening preferences together.
  Future<SettingsRepositoryResult<AssistantSettings>> updateWakeWordSettings({
    required bool wakeWordEnabled,
    required bool backgroundListeningEnabled,
    required bool autoResumeListening,
    required bool activationFeedbackEnabled,
  }) {
    return _repository.updateWakeWordSettings(
      wakeWordEnabled: wakeWordEnabled,
      backgroundListeningEnabled: backgroundListeningEnabled,
      autoResumeListening: autoResumeListening,
      activationFeedbackEnabled: activationFeedbackEnabled,
    );
  }

  /// Enables or disables wake-word activation.
  ///
  /// Disabling wake-word activation also disables background listening
  /// and automatic resume in the repository.
  Future<SettingsRepositoryResult<AssistantSettings>> setWakeWordEnabled(bool enabled) {
    return _repository.setWakeWordEnabled(enabled);
  }

  /// Enables or disables background listening.
  Future<SettingsRepositoryResult<AssistantSettings>> setBackgroundListeningEnabled(bool enabled) {
    return _repository.setBackgroundListeningEnabled(enabled);
  }

  // ===========================================================================
  // GREETING SETTINGS
  // ===========================================================================

  Future<SettingsRepositoryResult<AssistantSettings>> updateGreetingSettings({
    required bool greetingEnabled,
    required bool spokenGreetingEnabled,
    required bool useCustomGreeting,
    String? customGreeting,
  }) {
    return _repository.updateGreetingSettings(
      greetingEnabled: greetingEnabled,
      spokenGreetingEnabled: spokenGreetingEnabled,
      useCustomGreeting: useCustomGreeting,
      customGreeting: customGreeting,
    );
  }

  // ===========================================================================
  // APPEARANCE SETTINGS
  // ===========================================================================

  /// Updates theme, accent colour, compact layout and animation preferences.
  Future<SettingsRepositoryResult<AssistantSettings>> updateThemeSettings({
    required String themeMode,
    required String accentColor,
    required bool compactLayout,
    required bool animations,
  }) {
    return _repository.updateThemeSettings(
      themeMode: themeMode,
      accentColor: accentColor,
      compactLayout: compactLayout,
      animations: animations,
    );
  }

  /// Updates only the theme mode.
  Future<SettingsRepositoryResult<AssistantSettings>> updateThemeMode(String themeMode) {
    return _repository.updateThemeMode(themeMode);
  }

  /// Updates only the accent colour.
  Future<SettingsRepositoryResult<AssistantSettings>> updateAccentColor(String accentColor) {
    return _repository.updateAccentColor(accentColor);
  }

  // ===========================================================================
  // CONNECTIVITY PREFERENCES
  // ===========================================================================

  Future<SettingsRepositoryResult<AssistantSettings>> updateConnectivitySettings({
    required bool preferOfflineMode,
    required bool allowInternetFeatures,
    required bool announceConnectivityChanges,
  }) {
    return _repository.updateConnectivitySettings(
      preferOfflineMode: preferOfflineMode,
      allowInternetFeatures: allowInternetFeatures,
      announceConnectivityChanges: announceConnectivityChanges,
    );
  }

  // ===========================================================================
  // HISTORY AND PRIVACY SETTINGS
  // ===========================================================================

  Future<SettingsRepositoryResult<AssistantSettings>> updateHistorySettings({
    required bool saveCommandHistory,
    required bool saveVoiceTranscripts,
    required bool hideSensitiveHistory,
    required bool autoClearHistory,
    required int historyRetentionDays,
  }) {
    return _repository.updateHistorySettings(
      saveCommandHistory: saveCommandHistory,
      saveVoiceTranscripts: saveVoiceTranscripts,
      hideSensitiveHistory: hideSensitiveHistory,
      autoClearHistory: autoClearHistory,
      historyRetentionDays: historyRetentionDays,
    );
  }

  Future<SettingsRepositoryResult<AssistantSettings>> setSaveCommandHistory(bool enabled) {
    return _repository.setSaveCommandHistory(enabled);
  }

  Future<SettingsRepositoryResult<AssistantSettings>> setSaveVoiceTranscripts(bool enabled) {
    return _repository.setSaveVoiceTranscripts(enabled);
  }

  // ===========================================================================
  // ACTION CONFIRMATION AND SECURITY
  // ===========================================================================

  Future<SettingsRepositoryResult<AssistantSettings>> updateConfirmationSettings({
    required bool confirmCalls,
    required bool confirmMessages,
    required bool confirmSensitiveActions,
    required bool confirmCustomCommands,
    required bool rejectUnknownCommands,
  }) {
    return _repository.updateConfirmationSettings(
      confirmCalls: confirmCalls,
      confirmMessages: confirmMessages,
      confirmSensitiveActions: confirmSensitiveActions,
      confirmCustomCommands: confirmCustomCommands,
      rejectUnknownCommands: rejectUnknownCommands,
    );
  }

  // ===========================================================================
  // NOTIFICATION PREFERENCES
  // ===========================================================================

  Future<SettingsRepositoryResult<AssistantSettings>> updateNotificationSettings({
    required bool notificationAnnouncementsEnabled,
    required bool readNotificationsAloud,
    required bool hideSensitiveNotifications,
  }) {
    return _repository.updateNotificationSettings(
      notificationAnnouncementsEnabled: notificationAnnouncementsEnabled,
      readNotificationsAloud: readNotificationsAloud,
      hideSensitiveNotifications: hideSensitiveNotifications,
    );
  }

  // ===========================================================================
  // DASHBOARD PREFERENCES
  // ===========================================================================

  Future<SettingsRepositoryResult<AssistantSettings>> updateDashboardSettings({
    required String lastDashboardTab,
    required bool showAssistantSuggestions,
  }) {
    return _repository.updateDashboardSettings(
      lastDashboardTab: lastDashboardTab,
      showAssistantSuggestions: showAssistantSuggestions,
    );
  }

  // ===========================================================================
  // RESET SETTINGS
  // ===========================================================================

  /// Resets assistant preferences to repository defaults.
  ///
  /// Does not delete the local account, notes, routines or command history.
  ///
  /// IMPORTANT:
  /// The caller must stop any active native wake-word/background
  /// listening service after a successful reset.
  Future<SettingsRepositoryResult<AssistantSettings>>
  resetSettings() {
    return _repository.resetSettings();
  }

  // ===========================================================================
  // DELETE SETTINGS
  // ===========================================================================

  /// Deletes only the current user's settings record.
  ///
  /// This is not account deletion. Use the authentication/account
  /// deletion flow for complete local account removal.
  Future<SettingsRepositoryResult<bool>> deleteCurrentUserSettings() {
    return _repository.deleteCurrentUserSettings();
  }
}
