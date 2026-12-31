

import 'package:drift/drift.dart';

import 'users_table.dart';

/// Stores personalised assistant settings for each local Kutty user.
///
/// Design principles:
/// - One settings record per local user.
/// - Offline-first configuration.
/// - Personalisation is isolated between local accounts.
/// - Wake-word activation is separate from command execution.
/// - Background listening is disabled by default.
/// - Sensitive actions require confirmation by default.
/// - Android permissions are checked separately.
///
/// This table stores preferences only. It does not grant Android
/// permissions or guarantee that a requested feature is available.
@DataClassName('AssistantSettings')
class AssistantSettingsTable extends Table {
  // ---------------------------------------------------------------------------
  // PRIMARY KEY
  // ---------------------------------------------------------------------------

  /// Unique local settings record ID.
  ///
  /// Generate this ID in the repository/service layer.
  TextColumn get id => text()();

  // ---------------------------------------------------------------------------
  // LOCAL USER RELATIONSHIP
  // ---------------------------------------------------------------------------

  /// Owner of these settings.
  ///
  /// References the local users table.
  /// Deleting a user also deletes their assistant settings.
  IntColumn get userId => integer()
      .named('user_id')
      .references(
    UsersTable,
    #id,
    onDelete: KeyAction.cascade,
  )();

  // ---------------------------------------------------------------------------
  // ASSISTANT IDENTITY
  // ---------------------------------------------------------------------------

  /// Personalised assistant name.
  ///
  /// Default: Kutty
  TextColumn get assistantName => text()
      .named('assistant_name')
      .withDefault(const Constant('Kutty'))();

  /// Personalised wake phrase.
  ///
  /// Default: Hey Kutty
  ///
  /// A custom phrase requires a compatible local wake-word detector.
  TextColumn get wakePhrase => text()
      .named('wake_phrase')
      .withDefault(const Constant('Hey Kutty'))();

  /// Optional personalised greeting.
  TextColumn get customGreeting => text()
      .named('custom_greeting')
      .nullable()();

  // ---------------------------------------------------------------------------
  // LANGUAGE SETTINGS
  // ---------------------------------------------------------------------------

  /// Language used by the assistant interface.
  ///
  /// Suggested codes: en, ta, hi, ml, te.
  TextColumn get languageCode => text()
      .named('language_code')
      .withDefault(const Constant('en'))();

  /// Language used for speech recognition.
  ///
  /// May differ from the interface language.
  TextColumn get speechRecognitionLanguage => text()
      .named('speech_recognition_language')
      .withDefault(const Constant('en-IN'))();

  /// Language used for text-to-speech.
  TextColumn get textToSpeechLanguage => text()
      .named('text_to_speech_language')
      .withDefault(const Constant('en-IN'))();

  // ---------------------------------------------------------------------------
  // VOICE SETTINGS
  // ---------------------------------------------------------------------------

  /// Preferred voice gender.
  ///
  /// Values: male, female.
  ///
  /// Actual availability depends on the installed Android TTS engine.
  TextColumn get voiceGender => text()
      .named('voice_gender')
      .withDefault(const Constant('male'))();

  /// Optional voice identifier from the installed TTS engine.
  TextColumn get voiceId => text()
      .named('voice_id')
      .nullable()();

  /// Speech speed.
  ///
  /// 1.0 = normal speed.
  RealColumn get speechSpeed => real()
      .named('speech_speed')
      .withDefault(const Constant(1.0))();

  /// Speech volume preference, from 0.0 to 1.0.
  RealColumn get speechVolume => real()
      .named('speech_volume')
      .withDefault(const Constant(1.0))();

  /// Whether Kutty speaks responses aloud.
  BoolColumn get voiceEnabled => boolean()
      .named('voice_enabled')
      .withDefault(const Constant(true))();

  /// Whether speech can be interrupted by the user.
  BoolColumn get interruptibleSpeechEnabled => boolean()
      .named('interruptible_speech_enabled')
      .withDefault(const Constant(true))();

  // ---------------------------------------------------------------------------
  // WAKE WORD AND MICROPHONE SETTINGS
  // ---------------------------------------------------------------------------

  /// Whether wake-word activation is enabled.
  ///
  /// Disabled by default.
  /// A local wake-word model and microphone permission are still required.
  BoolColumn get wakeWordEnabled => boolean()
      .named('wake_word_enabled')
      .withDefault(const Constant(false))();

  /// Whether background listening is enabled.
  ///
  /// Disabled by default for privacy.
  /// Android foreground-service and microphone restrictions still apply.
  BoolColumn get backgroundListeningEnabled => boolean()
      .named('background_listening_enabled')
      .withDefault(const Constant(false))();

  /// Whether listening should resume after the app restarts.
  ///
  /// This must never bypass Android permission or service restrictions.
  BoolColumn get autoResumeListening => boolean()
      .named('auto_resume_listening')
      .withDefault(const Constant(false))();

  /// Whether Kutty provides activation feedback.
  BoolColumn get activationFeedbackEnabled => boolean()
      .named('activation_feedback_enabled')
      .withDefault(const Constant(true))();

  // ---------------------------------------------------------------------------
  // GREETING SETTINGS
  // ---------------------------------------------------------------------------

  /// Whether greetings are enabled.
  BoolColumn get greetingEnabled => boolean()
      .named('greeting_enabled')
      .withDefault(const Constant(true))();

  /// Whether greetings should be spoken aloud.
  BoolColumn get spokenGreetingEnabled => boolean()
      .named('spoken_greeting_enabled')
      .withDefault(const Constant(true))();

  /// Whether to use the personalised greeting.
  BoolColumn get useCustomGreeting => boolean()
      .named('use_custom_greeting')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // THEME AND APPEARANCE
  // ---------------------------------------------------------------------------

  /// Appearance mode: light, dark, system.
  ///
  /// Default: light.
  TextColumn get themeMode => text()
      .named('theme_mode')
      .withDefault(const Constant('light'))();

  /// Hexadecimal accent colour.
  ///
  /// Default Kutty brand colour: #7657E8.
  TextColumn get accentColor => text()
      .named('accent_color')
      .withDefault(const Constant('#7657E8'))();

  /// Whether compact dashboard layout is enabled.
  BoolColumn get compactLayoutEnabled => boolean()
      .named('compact_layout_enabled')
      .withDefault(const Constant(false))();

  /// Whether animations are enabled.
  BoolColumn get animationsEnabled => boolean()
      .named('animations_enabled')
      .withDefault(const Constant(true))();

  // ---------------------------------------------------------------------------
  // CONNECTIVITY AND OFFLINE SETTINGS
  // ---------------------------------------------------------------------------

  /// Whether Kutty should prefer offline functionality.
  ///
  /// This does not turn off the device's internet connection.
  BoolColumn get preferOfflineMode => boolean()
      .named('prefer_offline_mode')
      .withDefault(const Constant(true))();

  /// Whether internet-dependent features may use the network.
  ///
  /// This is a preference, not a connectivity indicator.
  BoolColumn get allowInternetFeatures => boolean()
      .named('allow_internet_features')
      .withDefault(const Constant(true))();

  /// Whether Kutty announces connectivity changes.
  BoolColumn get announceConnectivityChanges => boolean()
      .named('announce_connectivity_changes')
      .withDefault(const Constant(false))();

  // ---------------------------------------------------------------------------
  // PRIVACY SETTINGS
  // ---------------------------------------------------------------------------

  /// Whether command history is stored locally.
  BoolColumn get saveCommandHistory => boolean()
      .named('save_command_history')
      .withDefault(const Constant(true))();

  /// Whether voice transcripts are stored in history.
  BoolColumn get saveVoiceTranscripts => boolean()
      .named('save_voice_transcripts')
      .withDefault(const Constant(false))();

  /// Whether sensitive command content is hidden in history.
  BoolColumn get hideSensitiveHistory => boolean()
      .named('hide_sensitive_history')
      .withDefault(const Constant(true))();

  /// Whether old history is automatically cleared.
  BoolColumn get autoClearHistory => boolean()
      .named('auto_clear_history')
      .withDefault(const Constant(false))();

  /// History retention period in days.
  IntColumn get historyRetentionDays => integer()
      .named('history_retention_days')
      .withDefault(const Constant(30))();

  // ---------------------------------------------------------------------------
  // ACTION CONFIRMATION AND SECURITY
  // ---------------------------------------------------------------------------

  /// Confirm before placing phone calls.
  BoolColumn get confirmCalls => boolean()
      .named('confirm_calls')
      .withDefault(const Constant(true))();

  /// Confirm before sending messages.
  BoolColumn get confirmMessages => boolean()
      .named('confirm_messages')
      .withDefault(const Constant(true))();

  /// Confirm before sensitive device operations.
  BoolColumn get confirmSensitiveActions => boolean()
      .named('confirm_sensitive_actions')
      .withDefault(const Constant(true))();

  /// Confirm before executing custom commands.
  BoolColumn get confirmCustomCommands => boolean()
      .named('confirm_custom_commands')
      .withDefault(const Constant(true))();

  /// Reject commands that Kutty cannot safely identify.
  BoolColumn get rejectUnknownCommands => boolean()
      .named('reject_unknown_commands')
      .withDefault(const Constant(true))();

  // ---------------------------------------------------------------------------
  // NOTIFICATION PREFERENCES
  // ---------------------------------------------------------------------------

  /// Whether notification announcements are enabled.
  ///
  /// Notification Listener special access is separately required.
  BoolColumn get notificationAnnouncementsEnabled => boolean()
      .named('notification_announcements_enabled')
      .withDefault(const Constant(false))();

  /// Whether notifications may be read aloud.
  ///
  /// This preference does not grant notification access.
  BoolColumn get readNotificationsAloud => boolean()
      .named('read_notifications_aloud')
      .withDefault(const Constant(false))();

  /// Whether sensitive notification content is hidden.
  BoolColumn get hideSensitiveNotifications => boolean()
      .named('hide_sensitive_notifications')
      .withDefault(const Constant(true))();

  // ---------------------------------------------------------------------------
  // DASHBOARD PREFERENCES
  // ---------------------------------------------------------------------------

  /// Last selected dashboard tab.
  TextColumn get lastDashboardTab => text()
      .named('last_dashboard_tab')
      .withDefault(const Constant('home'))();

  /// Whether assistant suggestions appear on the dashboard.
  BoolColumn get showAssistantSuggestions => boolean()
      .named('show_assistant_suggestions')
      .withDefault(const Constant(true))();

  // ---------------------------------------------------------------------------
  // TIMESTAMPS
  // ---------------------------------------------------------------------------

  /// Settings creation timestamp.
  ///
  /// Stored as UTC DateTime by Drift.
  DateTimeColumn get createdAt => dateTime()
      .named('created_at')();

  /// Last settings update timestamp.
  ///
  /// Stored as UTC DateTime by Drift.
  DateTimeColumn get updatedAt => dateTime()
      .named('updated_at')();

  // ---------------------------------------------------------------------------
  // TABLE CONFIGURATION
  // ---------------------------------------------------------------------------

  @override
  String get tableName => 'assistant_settings';

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// Each local user can have only one settings record.
  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId},
  ];

  /// The unique constraint on userId already creates an index.
  /// Add only indexes that support other frequent lookups.
  @override
  List<Index> get indexes => [
    Index(
      'idx_assistant_settings_status_lookup',
      'CREATE INDEX idx_assistant_settings_status_lookup '
          'ON assistant_settings (wake_word_enabled, background_listening_enabled)',
    ),
  ];
}

