import 'package:drift/drift.dart';

import '../../../data/database/app_database.dart';

/// Feature-layer model for Kutty assistant preferences.
///
/// This model mirrors AssistantSettingsTable.
///
/// Important:
/// - These are user preferences, not Android permission grants.
/// - Enabling wake-word listening does not guarantee that the
///   microphone or background service is available.
/// - Settings are local and isolated by userId.
class AssistantSettingsModel {
  const AssistantSettingsModel({
    required this.id,
    required this.userId,
    this.assistantName = defaultAssistantName,
    this.wakePhrase = defaultWakePhrase,
    this.customGreeting,
    this.languageCode = defaultLanguageCode,
    this.speechRecognitionLanguage = defaultSpeechRecognitionLanguage,
    this.textToSpeechLanguage = defaultTextToSpeechLanguage,
    this.voiceGender = defaultVoiceGender,
    this.voiceId,
    this.speechSpeed = 1.0,
    this.speechVolume = 1.0,
    this.voiceEnabled = true,
    this.interruptibleSpeechEnabled = true,
    this.wakeWordEnabled = false,
    this.backgroundListeningEnabled = false,
    this.autoResumeListening = false,
    this.activationFeedbackEnabled = true,
    this.greetingEnabled = true,
    this.spokenGreetingEnabled = true,
    this.useCustomGreeting = false,
    this.themeMode = defaultThemeMode,
    this.accentColor = defaultAccentColor,
    this.compactLayoutEnabled = false,
    this.animationsEnabled = true,
    this.preferOfflineMode = true,
    this.allowInternetFeatures = true,
    this.announceConnectivityChanges = false,
    this.saveCommandHistory = true,
    this.saveVoiceTranscripts = false,
    this.hideSensitiveHistory = true,
    this.autoClearHistory = false,
    this.historyRetentionDays = defaultHistoryRetentionDays,
    this.confirmCalls = true,
    this.confirmMessages = true,
    this.confirmSensitiveActions = true,
    this.confirmCustomCommands = true,
    this.rejectUnknownCommands = true,
    this.notificationAnnouncementsEnabled = false,
    this.readNotificationsAloud = false,
    this.hideSensitiveNotifications = true,
    this.lastDashboardTab = 'home',
    this.showAssistantSuggestions = true,
    required this.createdAt,
    required this.updatedAt,
  });

  // ---------------------------------------------------------------------------
  // Defaults and supported values
  // ---------------------------------------------------------------------------

  static const String defaultAssistantName = 'Kutty';
  static const String defaultWakePhrase = 'Hey Kutty';

  /// Default language used by the application interface.
  ///
  /// This is intentionally a language code (for example, `en`), not
  /// an Android speech-recognition locale.
  static const String defaultLanguageCode = 'en';

  /// Default Android speech locales. Keep these separate from app language.
  static const String defaultSpeechRecognitionLanguage = 'en-IN';
  static const String defaultTextToSpeechLanguage = 'en-IN';

  static const String defaultVoiceGender = 'male';

  static const String defaultThemeMode = 'light';
  static const String defaultAccentColor = '#7657E8';

  static const int defaultHistoryRetentionDays = 30;

  /// Languages supported by the application interface.
  static const List<String> supportedLanguages = [
    'en',
    'ta',
    'hi',
    'ml',
    'te',
  ];

  /// Locale tags supported by the speech-recognition and TTS configuration.
  ///
  /// Locale tags include a region because Android speech services may
  /// distinguish (for example) `en-IN` from the generic `en` language code.
  static const List<String> supportedSpeechLocales = [
    'en-IN',
    'ta-IN',
    'hi-IN',
    'ml-IN',
    'te-IN',
  ];

  /// Older database rows may still contain generic language codes such as
  /// `en`. Accept them temporarily for backward compatibility; the database
  /// migration should convert the default `en` speech values to `en-IN`.
  static const List<String> legacySpeechLanguageCodes = supportedLanguages;

  /// Checks a speech locale without changing the value stored in the model.
  ///
  /// Matching is case-insensitive, so `en-in` and `EN-IN` are accepted while
  /// the canonical value saved by the settings UI should remain `en-IN`.
  static bool isSupportedSpeechLocale(String value) {
    final normalized = value.trim().toLowerCase();

    return supportedSpeechLocales.any(
          (locale) => locale.toLowerCase() == normalized,
    ) ||
        legacySpeechLanguageCodes.any(
              (language) => language.toLowerCase() == normalized,
        );
  }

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

  // ---------------------------------------------------------------------------
  // Assistant identity
  // ---------------------------------------------------------------------------

  final String id;
  final int userId;

  final String assistantName;
  final String wakePhrase;
  final String? customGreeting;

  // ---------------------------------------------------------------------------
  // Language
  // ---------------------------------------------------------------------------

  final String languageCode;
  final String speechRecognitionLanguage;
  final String textToSpeechLanguage;

  // ---------------------------------------------------------------------------
  // Voice
  // ---------------------------------------------------------------------------

  final String voiceGender;
  final String? voiceId;

  final double speechSpeed;
  final double speechVolume;

  final bool voiceEnabled;
  final bool interruptibleSpeechEnabled;

  // ---------------------------------------------------------------------------
  // Wake word and microphone preferences
  // ---------------------------------------------------------------------------

  final bool wakeWordEnabled;
  final bool backgroundListeningEnabled;
  final bool autoResumeListening;
  final bool activationFeedbackEnabled;

  // ---------------------------------------------------------------------------
  // Greeting
  // ---------------------------------------------------------------------------

  final bool greetingEnabled;
  final bool spokenGreetingEnabled;
  final bool useCustomGreeting;

  // ---------------------------------------------------------------------------
  // Appearance
  // ---------------------------------------------------------------------------

  final String themeMode;
  final String accentColor;

  final bool compactLayoutEnabled;
  final bool animationsEnabled;

  // ---------------------------------------------------------------------------
  // Connectivity
  // ---------------------------------------------------------------------------

  final bool preferOfflineMode;
  final bool allowInternetFeatures;
  final bool announceConnectivityChanges;

  // ---------------------------------------------------------------------------
  // Privacy and history
  // ---------------------------------------------------------------------------

  final bool saveCommandHistory;
  final bool saveVoiceTranscripts;
  final bool hideSensitiveHistory;
  final bool autoClearHistory;
  final int historyRetentionDays;

  // ---------------------------------------------------------------------------
  // Action confirmation and security
  // ---------------------------------------------------------------------------

  final bool confirmCalls;
  final bool confirmMessages;
  final bool confirmSensitiveActions;
  final bool confirmCustomCommands;
  final bool rejectUnknownCommands;

  // ---------------------------------------------------------------------------
  // Notifications
  // ---------------------------------------------------------------------------

  final bool notificationAnnouncementsEnabled;
  final bool readNotificationsAloud;
  final bool hideSensitiveNotifications;

  // ---------------------------------------------------------------------------
  // Dashboard
  // ---------------------------------------------------------------------------

  final String lastDashboardTab;
  final bool showAssistantSuggestions;

  // ---------------------------------------------------------------------------
  // Timestamps
  // ---------------------------------------------------------------------------

  final DateTime createdAt;
  final DateTime updatedAt;

  // ---------------------------------------------------------------------------
  // Database conversion
  // ---------------------------------------------------------------------------

  /// Creates a feature model from the actual Drift database row.
  factory AssistantSettingsModel.fromDatabase(
      AssistantSettings settings,
      ) {
    return AssistantSettingsModel(
      id: settings.id,
      userId: settings.userId,
      assistantName: settings.assistantName,
      wakePhrase: settings.wakePhrase,
      customGreeting: settings.customGreeting,
      languageCode: settings.languageCode,
      speechRecognitionLanguage:
      settings.speechRecognitionLanguage,
      textToSpeechLanguage: settings.textToSpeechLanguage,
      voiceGender: settings.voiceGender,
      voiceId: settings.voiceId,
      speechSpeed: settings.speechSpeed,
      speechVolume: settings.speechVolume,
      voiceEnabled: settings.voiceEnabled,
      interruptibleSpeechEnabled:
      settings.interruptibleSpeechEnabled,
      wakeWordEnabled: settings.wakeWordEnabled,
      backgroundListeningEnabled:
      settings.backgroundListeningEnabled,
      autoResumeListening: settings.autoResumeListening,
      activationFeedbackEnabled:
      settings.activationFeedbackEnabled,
      greetingEnabled: settings.greetingEnabled,
      spokenGreetingEnabled: settings.spokenGreetingEnabled,
      useCustomGreeting: settings.useCustomGreeting,
      themeMode: settings.themeMode,
      accentColor: settings.accentColor,
      compactLayoutEnabled: settings.compactLayoutEnabled,
      animationsEnabled: settings.animationsEnabled,
      preferOfflineMode: settings.preferOfflineMode,
      allowInternetFeatures: settings.allowInternetFeatures,
      announceConnectivityChanges:
      settings.announceConnectivityChanges,
      saveCommandHistory: settings.saveCommandHistory,
      saveVoiceTranscripts: settings.saveVoiceTranscripts,
      hideSensitiveHistory: settings.hideSensitiveHistory,
      autoClearHistory: settings.autoClearHistory,
      historyRetentionDays: settings.historyRetentionDays,
      confirmCalls: settings.confirmCalls,
      confirmMessages: settings.confirmMessages,
      confirmSensitiveActions:
      settings.confirmSensitiveActions,
      confirmCustomCommands: settings.confirmCustomCommands,
      rejectUnknownCommands: settings.rejectUnknownCommands,
      notificationAnnouncementsEnabled:
      settings.notificationAnnouncementsEnabled,
      readNotificationsAloud: settings.readNotificationsAloud,
      hideSensitiveNotifications:
      settings.hideSensitiveNotifications,
      lastDashboardTab: settings.lastDashboardTab,
      showAssistantSuggestions:
      settings.showAssistantSuggestions,
      createdAt: settings.createdAt,
      updatedAt: settings.updatedAt,
    );
  }

  /// Converts this model to a Drift companion.
  ///
  /// All values are explicitly included so this companion can be used
  /// for a complete settings insert or update.
  AssistantSettingsTableCompanion toCompanion() {
    return AssistantSettingsTableCompanion(
      id: Value(id),
      userId: Value(userId),
      assistantName: Value(assistantName),
      wakePhrase: Value(wakePhrase),
      customGreeting: Value(customGreeting),
      languageCode: Value(languageCode),
      speechRecognitionLanguage:
      Value(speechRecognitionLanguage),
      textToSpeechLanguage: Value(textToSpeechLanguage),
      voiceGender: Value(voiceGender),
      voiceId: Value(voiceId),
      speechSpeed: Value(speechSpeed),
      speechVolume: Value(speechVolume),
      voiceEnabled: Value(voiceEnabled),
      interruptibleSpeechEnabled:
      Value(interruptibleSpeechEnabled),
      wakeWordEnabled: Value(wakeWordEnabled),
      backgroundListeningEnabled:
      Value(backgroundListeningEnabled),
      autoResumeListening: Value(autoResumeListening),
      activationFeedbackEnabled:
      Value(activationFeedbackEnabled),
      greetingEnabled: Value(greetingEnabled),
      spokenGreetingEnabled: Value(spokenGreetingEnabled),
      useCustomGreeting: Value(useCustomGreeting),
      themeMode: Value(themeMode),
      accentColor: Value(accentColor),
      compactLayoutEnabled: Value(compactLayoutEnabled),
      animationsEnabled: Value(animationsEnabled),
      preferOfflineMode: Value(preferOfflineMode),
      allowInternetFeatures: Value(allowInternetFeatures),
      announceConnectivityChanges:
      Value(announceConnectivityChanges),
      saveCommandHistory: Value(saveCommandHistory),
      saveVoiceTranscripts: Value(saveVoiceTranscripts),
      hideSensitiveHistory: Value(hideSensitiveHistory),
      autoClearHistory: Value(autoClearHistory),
      historyRetentionDays: Value(historyRetentionDays),
      confirmCalls: Value(confirmCalls),
      confirmMessages: Value(confirmMessages),
      confirmSensitiveActions: Value(confirmSensitiveActions),
      confirmCustomCommands: Value(confirmCustomCommands),
      rejectUnknownCommands: Value(rejectUnknownCommands),
      notificationAnnouncementsEnabled:
      Value(notificationAnnouncementsEnabled),
      readNotificationsAloud: Value(readNotificationsAloud),
      hideSensitiveNotifications:
      Value(hideSensitiveNotifications),
      lastDashboardTab: Value(lastDashboardTab),
      showAssistantSuggestions:
      Value(showAssistantSuggestions),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  // ---------------------------------------------------------------------------
  // Convenience getters
  // ---------------------------------------------------------------------------

  bool get hasCustomGreeting =>
      customGreeting != null &&
          customGreeting!.trim().isNotEmpty;

  String get effectiveGreeting {
    if (greetingEnabled && useCustomGreeting && hasCustomGreeting) {
      return customGreeting!.trim();
    }

    return 'Hello! How can I help you today?';
  }

  /// Whether the wake-word service is allowed to run in the background.
  ///
  /// This is controlled by the two explicit user preferences. It does not
  /// imply that Android permissions or microphone availability are granted.
  bool get canUseBackgroundListening =>
      wakeWordEnabled && backgroundListeningEnabled;

  /// Whether wake-word listening should resume after a voice turn.
  ///
  /// Background Listening is the controlling preference for the wake-word
  /// service. Do not gate wake-word resumption on [autoResumeListening];
  /// that separate preference is retained for other automatic-resume flows.
  bool get shouldResumeWakeWordAfterVoiceTurn =>
      canUseBackgroundListening;

  /// Whether the separate automatic-resume preference is enabled.
  ///
  /// Kept distinct from wake-word service resumption for compatibility with
  /// existing settings and flows.
  bool get canAutoResumeListening =>
      canUseBackgroundListening && autoResumeListening;

  bool get isSupportedLanguage =>
      supportedLanguages.contains(languageCode);

  bool get isSupportedRecognitionLanguage =>
      isSupportedSpeechLocale(speechRecognitionLanguage);

  bool get isSupportedTextToSpeechLanguage =>
      isSupportedSpeechLocale(textToSpeechLanguage);

  bool get isValidVoiceGender =>
      supportedVoiceGenders.contains(voiceGender);

  bool get isValidThemeMode =>
      supportedThemeModes.contains(themeMode);

  bool get hasValidSpeechSpeed =>
      speechSpeed >= minimumSpeechSpeed &&
          speechSpeed <= maximumSpeechSpeed;

  bool get hasValidSpeechVolume =>
      speechVolume >= minimumSpeechVolume &&
          speechVolume <= maximumSpeechVolume;

  bool get hasValidHistoryRetention =>
      historyRetentionDays >= minimumHistoryRetentionDays &&
          historyRetentionDays <= maximumHistoryRetentionDays;

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  List<String> validate() {
    final errors = <String>[];

    if (id.trim().isEmpty) {
      errors.add('Settings ID cannot be empty.');
    }

    if (userId <= 0) {
      errors.add('User ID must be a positive local database ID.');
    }

    if (assistantName.trim().isEmpty ||
        assistantName.trim().length > 40) {
      errors.add(
        'Assistant name must contain between 1 and 40 characters.',
      );
    }

    if (wakePhrase.trim().isEmpty ||
        wakePhrase.trim().length > 100 ||
        wakePhrase.trim().split(RegExp(r'\s+')).length < 2) {
      errors.add(
        'Wake phrase must contain at least two words and no more than 100 characters.',
      );
    }

    if (!isSupportedLanguage) {
      errors.add('Unsupported assistant language.');
    }

    if (!isSupportedRecognitionLanguage) {
      errors.add('Unsupported speech recognition language.');
    }

    if (!isSupportedTextToSpeechLanguage) {
      errors.add('Unsupported text-to-speech language.');
    }

    if (!isValidVoiceGender) {
      errors.add('Voice gender must be male or female.');
    }

    if (!hasValidSpeechSpeed) {
      errors.add('Speech speed must be between 0.5 and 2.0.');
    }

    if (!hasValidSpeechVolume) {
      errors.add('Speech volume must be between 0.0 and 1.0.');
    }

    if (!isValidThemeMode) {
      errors.add('Theme mode must be light, dark or system.');
    }

    if (!_isValidHexColor(accentColor)) {
      errors.add('Accent colour must be a valid hexadecimal colour.');
    }

    if (!hasValidHistoryRetention) {
      errors.add(
        'History retention must be between 1 and 3650 days.',
      );
    }

    if (backgroundListeningEnabled && !wakeWordEnabled) {
      errors.add(
        'Wake-word activation must be enabled before background listening.',
      );
    }

    if (autoResumeListening && !backgroundListeningEnabled) {
      errors.add(
        'Background listening must be enabled before automatic resume.',
      );
    }

    if (useCustomGreeting && !hasCustomGreeting) {
      errors.add(
        'Enter a custom greeting before enabling it.',
      );
    }

    return errors;
  }

  bool get isValid => validate().isEmpty;

  static bool _isValidHexColor(String value) {
    final normalized = value.trim();

    return RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$')
        .hasMatch(normalized);
  }

  // ---------------------------------------------------------------------------
  // Copy with
  // ---------------------------------------------------------------------------

  AssistantSettingsModel copyWith({
    String? assistantName,
    String? wakePhrase,
    String? customGreeting,
    bool clearCustomGreeting = false,
    String? languageCode,
    String? speechRecognitionLanguage,
    String? textToSpeechLanguage,
    String? voiceGender,
    String? voiceId,
    bool clearVoiceId = false,
    double? speechSpeed,
    double? speechVolume,
    bool? voiceEnabled,
    bool? interruptibleSpeechEnabled,
    bool? wakeWordEnabled,
    bool? backgroundListeningEnabled,
    bool? autoResumeListening,
    bool? activationFeedbackEnabled,
    bool? greetingEnabled,
    bool? spokenGreetingEnabled,
    bool? useCustomGreeting,
    String? themeMode,
    String? accentColor,
    bool? compactLayoutEnabled,
    bool? animationsEnabled,
    bool? preferOfflineMode,
    bool? allowInternetFeatures,
    bool? announceConnectivityChanges,
    bool? saveCommandHistory,
    bool? saveVoiceTranscripts,
    bool? hideSensitiveHistory,
    bool? autoClearHistory,
    int? historyRetentionDays,
    bool? confirmCalls,
    bool? confirmMessages,
    bool? confirmSensitiveActions,
    bool? confirmCustomCommands,
    bool? rejectUnknownCommands,
    bool? notificationAnnouncementsEnabled,
    bool? readNotificationsAloud,
    bool? hideSensitiveNotifications,
    String? lastDashboardTab,
    bool? showAssistantSuggestions,
    DateTime? updatedAt,
  }) {
    return AssistantSettingsModel(
      id: id,
      userId: userId,
      assistantName: assistantName ?? this.assistantName,
      wakePhrase: wakePhrase ?? this.wakePhrase,
      customGreeting: clearCustomGreeting
          ? null
          : customGreeting ?? this.customGreeting,
      languageCode: languageCode ?? this.languageCode,
      speechRecognitionLanguage:
      speechRecognitionLanguage ?? this.speechRecognitionLanguage,
      textToSpeechLanguage:
      textToSpeechLanguage ?? this.textToSpeechLanguage,
      voiceGender: voiceGender ?? this.voiceGender,
      voiceId: clearVoiceId ? null : voiceId ?? this.voiceId,
      speechSpeed: speechSpeed ?? this.speechSpeed,
      speechVolume: speechVolume ?? this.speechVolume,
      voiceEnabled: voiceEnabled ?? this.voiceEnabled,
      interruptibleSpeechEnabled:
      interruptibleSpeechEnabled ?? this.interruptibleSpeechEnabled,
      wakeWordEnabled: wakeWordEnabled ?? this.wakeWordEnabled,
      backgroundListeningEnabled:
      backgroundListeningEnabled ?? this.backgroundListeningEnabled,
      autoResumeListening:
      autoResumeListening ?? this.autoResumeListening,
      activationFeedbackEnabled:
      activationFeedbackEnabled ?? this.activationFeedbackEnabled,
      greetingEnabled: greetingEnabled ?? this.greetingEnabled,
      spokenGreetingEnabled:
      spokenGreetingEnabled ?? this.spokenGreetingEnabled,
      useCustomGreeting: useCustomGreeting ?? this.useCustomGreeting,
      themeMode: themeMode ?? this.themeMode,
      accentColor: accentColor ?? this.accentColor,
      compactLayoutEnabled:
      compactLayoutEnabled ?? this.compactLayoutEnabled,
      animationsEnabled: animationsEnabled ?? this.animationsEnabled,
      preferOfflineMode: preferOfflineMode ?? this.preferOfflineMode,
      allowInternetFeatures:
      allowInternetFeatures ?? this.allowInternetFeatures,
      announceConnectivityChanges:
      announceConnectivityChanges ?? this.announceConnectivityChanges,
      saveCommandHistory: saveCommandHistory ?? this.saveCommandHistory,
      saveVoiceTranscripts:
      saveVoiceTranscripts ?? this.saveVoiceTranscripts,
      hideSensitiveHistory:
      hideSensitiveHistory ?? this.hideSensitiveHistory,
      autoClearHistory: autoClearHistory ?? this.autoClearHistory,
      historyRetentionDays:
      historyRetentionDays ?? this.historyRetentionDays,
      confirmCalls: confirmCalls ?? this.confirmCalls,
      confirmMessages: confirmMessages ?? this.confirmMessages,
      confirmSensitiveActions:
      confirmSensitiveActions ?? this.confirmSensitiveActions,
      confirmCustomCommands:
      confirmCustomCommands ?? this.confirmCustomCommands,
      rejectUnknownCommands:
      rejectUnknownCommands ?? this.rejectUnknownCommands,
      notificationAnnouncementsEnabled:
      notificationAnnouncementsEnabled ??
          this.notificationAnnouncementsEnabled,
      readNotificationsAloud:
      readNotificationsAloud ?? this.readNotificationsAloud,
      hideSensitiveNotifications:
      hideSensitiveNotifications ?? this.hideSensitiveNotifications,
      lastDashboardTab: lastDashboardTab ?? this.lastDashboardTab,
      showAssistantSuggestions:
      showAssistantSuggestions ?? this.showAssistantSuggestions,
      // Creation time is immutable during a normal settings update.
      createdAt: this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }
}
