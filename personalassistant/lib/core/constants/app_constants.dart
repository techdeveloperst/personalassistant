
import 'package:flutter/material.dart';

/// ===============================================================
/// KUTTY - PERSONAL ASSISTANT
/// Central application constants
///
/// Purpose:
/// - Application identity
/// - Default assistant configuration
/// - Theme and design constants
/// - Navigation route names
/// - Local database identifiers
/// - Local preference keys
/// - Voice assistant configuration
/// - App access management
/// - Permission identifiers
/// - Feature limits
///
/// IMPORTANT:
/// This file contains constants only.
/// It does not request Android permissions, access databases,
/// start services, or execute device operations.
/// ===============================================================

abstract final class AppConstants {
  // =============================================================
  // 1. APPLICATION INFORMATION
  // =============================================================

  static const String appName = 'Personal Assistant';
  static const String assistantName = 'Kutty';
  static const String appDisplayName = 'Personal Assistant - Kutty';

  static const String appVersion = '1.0.0';
  static const int databaseVersion = 1;

  static const String packageName = 'com.example.personalassistant';

  static const String appDescription =
      'Your personalised offline-first personal assistant.';

  static const String defaultGreeting = 'Hello! How can I help you?';

  // =============================================================
  // 2. ASSISTANT DEFAULT SETTINGS
  // =============================================================

  static const String defaultAssistantName = 'Kutty';
  static const String defaultWakePhrase = 'Hey Kutty';

  static const String defaultVoiceGender = 'male';
  static const String defaultLanguage = 'en';

  static const double defaultSpeechSpeed = 1.0;
  static const double defaultSpeechPitch = 1.0;

  static const bool defaultBackgroundListening = true;
  static const bool defaultVoiceResponse = true;
  static const bool defaultHapticFeedback = true;
  static const bool defaultSoundEffects = true;

  static const String defaultGreetingMorning = 'Good morning';
  static const String defaultGreetingAfternoon = 'Good afternoon';
  static const String defaultGreetingEvening = 'Good evening';
  static const String defaultGreetingNight = 'Good night';

  // Greeting time boundaries (24-hour format).
  static const int morningStartHour = 5;
  static const int afternoonStartHour = 12;
  static const int eveningStartHour = 17;
  static const int nightStartHour = 21;

  // =============================================================
  // 3. SUPPORTED LANGUAGES
  // =============================================================

  static const String languageEnglish = 'en';
  static const String languageTamil = 'ta';
  static const String languageHindi = 'hi';
  static const String languageMalayalam = 'ml';
  static const String languageTelugu = 'te';

  static const Map<String, String> supportedLanguages = {
    languageEnglish: 'English',
    languageTamil: 'Tamil',
    languageHindi: 'Hindi',
    languageMalayalam: 'Malayalam',
    languageTelugu: 'Telugu',
  };

  // Actual offline availability depends on installed Android
  // speech recognition and text-to-speech language packs.

  // =============================================================
  // 4. VOICE SETTINGS
  // =============================================================

  static const String voiceMale = 'male';
  static const String voiceFemale = 'female';

  static const double minimumSpeechSpeed = 0.5;
  static const double maximumSpeechSpeed = 2.0;

  static const double minimumSpeechPitch = 0.5;
  static const double maximumSpeechPitch = 2.0;

  // =============================================================
  // 5. APPLICATION THEME
  // =============================================================

  static const Color primaryColor = Color(0xFF7657E8);
  static const Color primaryDarkColor = Color(0xFF5A3DC4);
  static const Color primaryLightColor = Color(0xFFEDE8FF);

  static const Color secondaryColor = Color(0xFF4779E8);
  static const Color secondaryLightColor = Color(0xFFEAF1FF);

  static const Color backgroundColor = Color(0xFFF8F9FD);
  static const Color surfaceColor = Color(0xFFFFFFFF);
  static const Color cardColor = Color(0xFFFFFFFF);

  static const Color textPrimaryColor = Color(0xFF20233A);
  static const Color textSecondaryColor = Color(0xFF777C91);
  static const Color hintColor = Color(0xFFA6A9B8);

  static const Color borderColor = Color(0xFFE9EAF2);
  static const Color dividerColor = Color(0xFFEDEEF4);

  static const Color successColor = Color(0xFF20A56B);
  static const Color warningColor = Color(0xFFF1A33C);
  static const Color errorColor = Color(0xFFE05252);
  static const Color infoColor = Color(0xFF4388E8);

  static const Color disabledColor = Color(0xFFB9BBC7);

  static const Color gradientStartColor = Color(0xFF7657E8);
  static const Color gradientEndColor = Color(0xFF4779E8);

  // =============================================================
  // 6. UI DIMENSIONS
  // =============================================================

  static const double spacing4 = 4;
  static const double spacing8 = 8;
  static const double spacing12 = 12;
  static const double spacing16 = 16;
  static const double spacing20 = 20;
  static const double spacing24 = 24;
  static const double spacing32 = 32;

  static const double screenPadding = 20;

  static const double cardRadius = 18;
  static const double buttonRadius = 14;
  static const double inputRadius = 14;
  static const double dialogRadius = 20;

  static const double iconSizeSmall = 18;
  static const double iconSizeMedium = 24;
  static const double iconSizeLarge = 30;

  static const double buttonHeight = 54;
  static const double inputHeight = 54;

  // =============================================================
  // 7. NAVIGATION ROUTES
  // =============================================================

  static const String routeWelcome = '/welcome';
  static const String routeLogin = '/login';
  static const String routeRegister = '/register';

  static const String routeHome = '/home';
  static const String routeDashboard = '/dashboard';
  static const String routeVoiceAssistant = '/assistant';

  static const String routeInstalledApps = '/installed-apps';
  static const String routeAppAccess = '/app-access';
  static const String routeAppAccessDetails = '/app-access/details';
  static const String routeApprovedApps = '/approved-apps';

  static const String routeCommandStudio = '/commands';
  static const String routeCreateCommand = '/commands/create';
  static const String routeEditCommand = '/commands/edit';

  static const String routeRoutines = '/routines';
  static const String routeCreateRoutine = '/routines/create';
  static const String routeEditRoutine = '/routines/edit';

  static const String routeNotes = '/notes';
  static const String routeCreateNote = '/notes/create';
  static const String routeEditNote = '/notes/edit';

  static const String routeReminders = '/reminders';
  static const String routeAlarms = '/alarms';
  static const String routeTimers = '/timers';

  static const String routeContacts = '/contacts';
  static const String routeCalls = '/calls';
  static const String routeCommunication = '/communication';

  static const String routeDeviceControls = '/device-controls';
  static const String routeBluetooth = '/bluetooth';
  static const String routeNotifications = '/notifications';

  static const String routePersonalisation = '/personalisation';
  static const String routeVoiceSettings = '/settings/voice';
  static const String routeLanguageSettings = '/settings/language';

  static const String routePermissionCentre = '/permissions';
  static const String routeHistory = '/history';
  static const String routeCommandHistory = '/history/commands';
  static const String routePrivacy = '/privacy';

  static const String routeSettings = '/settings';
  static const String routeAccountSettings = '/settings/account';

  // =============================================================
  // 8. BOTTOM NAVIGATION
  // =============================================================

  static const int navigationHomeIndex = 0;
  static const int navigationAppsIndex = 1;
  static const int navigationAssistantIndex = 2;
  static const int navigationHistoryIndex = 3;
  static const int navigationMoreIndex = 4;

  static const int bottomNavigationItemCount = 5;

  // =============================================================
  // 9. LOCAL DATABASE
  // =============================================================

  static const String databaseName = 'kutty_assistant.db';

  static const String tableUsers = 'users';
  static const String tableAssistantSettings = 'assistant_settings';

  static const String tableInstalledApps = 'installed_apps';
  static const String tableInstalledAppCommands =
      'installed_app_commands';

  static const String tableAppAccess = 'app_access';
  static const String tableAppCapabilities = 'app_capabilities';

  static const String tableCustomCommands = 'custom_commands';
  static const String tableCommandActions = 'command_actions';

  static const String tableCustomRoutines = 'custom_routines';
  static const String tableRoutineActions = 'routine_actions';

  static const String tableNotes = 'notes';
  static const String tableReminders = 'reminders';
  static const String tableAlarms = 'alarms';

  static const String tableConversationHistory =
      'conversation_history';

  static const String tableCommandHistory = 'command_history';

  // Common database columns.
  static const String columnId = 'id';
  static const String columnUserId = 'user_id';
  static const String columnCreatedAt = 'created_at';
  static const String columnUpdatedAt = 'updated_at';
  static const String columnIsActive = 'is_active';

  // =============================================================
  // 10. LOCAL STORAGE KEYS
  // =============================================================

  static const String keyIsFirstLaunch = 'is_first_launch';
  static const String keyIsLoggedIn = 'is_logged_in';
  static const String keyCurrentUserId = 'current_user_id';

  static const String keyAssistantName = 'assistant_name';
  static const String keyWakePhrase = 'wake_phrase';

  static const String keyVoiceGender = 'voice_gender';
  static const String keyLanguage = 'assistant_language';
  static const String keySpeechSpeed = 'speech_speed';
  static const String keySpeechPitch = 'speech_pitch';

  static const String keyBackgroundListening =
      'background_listening';

  static const String keyVoiceResponse = 'voice_response';
  static const String keyHapticFeedback = 'haptic_feedback';

  static const String keyThemeMode = 'theme_mode';
  static const String keyAccentColor = 'accent_color';

  static const String keyNotificationAccess =
      'notification_access_enabled';

  static const String keyPrivacyHistory =
      'privacy_history_enabled';

  // These are identifiers, not permission grants or proof of
  // authentication. Secure credentials must use secure storage.

  // =============================================================
  // 11. VOICE ASSISTANT STATES
  // =============================================================

  static const String voiceStateIdle = 'idle';
  static const String voiceStateListening = 'listening';
  static const String voiceStateProcessing = 'processing';
  static const String voiceStateSpeaking = 'speaking';
  static const String voiceStateError = 'error';

  static const String defaultListeningMessage =
      'Listening...';

  static const String defaultProcessingMessage =
      'Let me think...';

  static const String defaultSpeakingMessage =
      'Speaking...';

  static const String defaultOfflineMessage =
      'You are currently offline.';

  static const String internetRequiredMessage =
      'Please turn on the internet so I can complete this request.';

  static const String defaultUnknownCommandMessage =
      "Sorry, I couldn't understand that command.";

  // =============================================================
  // 12. CONNECTIVITY
  // =============================================================

  static const String connectionOnline = 'online';
  static const String connectionOffline = 'offline';
  static const String connectionNoInternet = 'no_internet';
  static const String connectionServiceUnavailable =
      'service_unavailable';

  // Connectivity status must be determined by the connectivity
  // service using actual internet reachability checks.

  // =============================================================
  // 13. INSTALLED APPLICATIONS
  // =============================================================

  static const String appAccessApproved = 'approved';
  static const String appAccessBlocked = 'blocked';
  static const String appAccessNotConfigured = 'not_configured';

  static const String appCapabilityLaunch = 'launch_app';
  static const String appCapabilityOpenContent = 'open_content';
  static const String appCapabilityOpenChat = 'open_chat';
  static const String appCapabilitySupportedIntent =
      'supported_intent';
  static const String appCapabilityReadNotifications =
      'read_notifications';

  static const bool defaultAppAccessApproved = false;

  // The user must approve an application before the assistant
  // uses it. Android runtime/special permissions remain separate.

  // =============================================================
  // 14. CUSTOM COMMANDS
  // =============================================================

  static const String commandTypeApp = 'app';
  static const String commandTypeDevice = 'device';
  static const String commandTypeReminder = 'reminder';
  static const String commandTypeRoutine = 'routine';
  static const String commandTypeNote = 'note';
  static const String commandTypeCommunication =
      'communication';

  static const String actionOpenApp = 'open_app';
  static const String actionCreateNote = 'create_note';
  static const String actionCreateReminder = 'create_reminder';
  static const String actionSetAlarm = 'set_alarm';
  static const String actionStartTimer = 'start_timer';
  static const String actionCallContact = 'call_contact';
  static const String actionPrepareMessage = 'prepare_message';
  static const String actionEnableBluetooth = 'enable_bluetooth';
  static const String actionOpenSettings = 'open_settings';
  static const String actionRunRoutine = 'run_routine';

  static const int maximumTriggerPhrasesPerCommand = 20;
  static const int maximumCommandNameLength = 60;

  // =============================================================
  // 15. ROUTINES
  // =============================================================

  static const String routineStatusEnabled = 'enabled';
  static const String routineStatusDisabled = 'disabled';

  static const String routineTriggerVoice = 'voice';
  static const String routineTriggerSchedule = 'schedule';
  static const String routineTriggerManual = 'manual';

  static const int maximumActionsPerRoutine = 30;
  static const int maximumRoutineNameLength = 60;

  static const int minimumRoutineDelaySeconds = 0;
  static const int maximumRoutineDelaySeconds = 3600;

  // =============================================================
  // 16. NOTES AND REMINDERS
  // =============================================================

  static const String noteCategoryGeneral = 'general';
  static const String noteCategoryPersonal = 'personal';
  static const String noteCategoryStudy = 'study';
  static const String noteCategoryWork = 'work';

  static const String reminderStatusPending = 'pending';
  static const String reminderStatusCompleted = 'completed';
  static const String reminderStatusCancelled = 'cancelled';

  static const int maximumNoteTitleLength = 120;
  static const int maximumReminderTitleLength = 120;

  // =============================================================
  // 17. ALARMS AND TIMERS
  // =============================================================

  static const String alarmStatusEnabled = 'enabled';
  static const String alarmStatusDisabled = 'disabled';

  static const int defaultTimerSeconds = 60;
  static const int minimumTimerSeconds = 1;

  // =============================================================
  // 18. PERMISSION IDENTIFIERS
  // =============================================================

  static const String permissionMicrophone = 'microphone';
  static const String permissionContacts = 'contacts';
  static const String permissionPhone = 'phone';
  static const String permissionNotifications = 'notifications';
  static const String permissionNotificationListener =
      'notification_listener';
  static const String permissionBluetooth = 'bluetooth';
  static const String permissionDoNotDisturb = 'do_not_disturb';
  static const String permissionExactAlarm = 'exact_alarm';

  static const String permissionBackgroundMicrophone =
      'background_microphone';

  static const String permissionStatusGranted = 'granted';
  static const String permissionStatusDenied = 'denied';
  static const String permissionStatusRestricted = 'restricted';
  static const String permissionStatusNotRequired = 'not_required';

  // Permission status must always be queried from Android.
  // This file only defines application-level identifiers.

  // =============================================================
  // 19. NATIVE ANDROID COMMUNICATION
  // =============================================================

  static const String nativeMethodChannel =
      'com.personalassistant.kutty/native';

  static const String nativeEventChannel =
      'com.personalassistant.kutty/events';

  static const String methodGetInstalledApps = 'getInstalledApps';
  static const String methodLaunchApp = 'launchApp';

  static const String methodStartListening = 'startListening';
  static const String methodStopListening = 'stopListening';

  static const String methodCheckMicrophonePermission =
      'checkMicrophonePermission';

  static const String methodRequestMicrophonePermission =
      'requestMicrophonePermission';

  static const String methodGetBluetoothStatus =
      'getBluetoothStatus';

  static const String methodOpenBluetoothSettings =
      'openBluetoothSettings';

  static const String methodGetNotificationAccess =
      'getNotificationAccess';

  static const String methodOpenNotificationSettings =
      'openNotificationSettings';

  static const String methodGetDevicePermissions =
      'getDevicePermissions';

  static const String eventWakeWordDetected =
      'wakeWordDetected';

  static const String eventSpeechRecognized =
      'speechRecognized';

  static const String eventVoiceError = 'voiceError';

  // IMPORTANT:
  // Native Kotlin implementation must use the exact same
  // MethodChannel and EventChannel identifiers.

  // =============================================================
  // 20. BACKGROUND SERVICE
  // =============================================================

  static const String foregroundServiceChannelId =
      'kutty_assistant_service';

  static const String foregroundServiceChannelName =
      'Kutty Assistant';

  static const String foregroundServiceNotificationTitle =
      'Kutty is active';

  static const String foregroundServiceNotificationMessage =
      'Voice assistant is running. Tap to manage listening.';

  // =============================================================
  // 21. HISTORY AND PRIVACY
  // =============================================================

  static const int maximumHistoryItems = 1000;

  static const String historyStatusSuccess = 'success';
  static const String historyStatusFailed = 'failed';
  static const String historyStatusCancelled = 'cancelled';

  static const String privacyModeLocalOnly = 'local_only';

  static const bool cloudDatabaseEnabled = false;
  static const bool externalAiApiEnabled = false;

  // =============================================================
  // 22. FORM VALIDATION
  // =============================================================

  static const int minimumUsernameLength = 3;
  static const int maximumUsernameLength = 30;

  static const int minimumPasswordLength = 8;
  static const int maximumPasswordLength = 128;

  static const int minimumRecoveryPinLength = 4;
  static const int maximumRecoveryPinLength = 8;

  static const int maximumAssistantNameLength = 30;
  static const int maximumWakePhraseLength = 60;

  static const String requiredFieldMessage =
      'This field is required.';

  static const String invalidEmailMessage =
      'Please enter a valid email address.';

  static const String passwordMismatchMessage =
      'Passwords do not match.';

  static const String weakPasswordMessage =
      'Password must contain at least 8 characters.';

  // =============================================================
  // 23. ERROR AND RESPONSE MESSAGES
  // =============================================================

  static const String genericErrorMessage =
      'Something went wrong. Please try again.';

  static const String databaseErrorMessage =
      'Unable to access local data.';

  static const String permissionDeniedMessage =
      'Required permission has not been granted.';

  static const String appBlockedMessage =
      'This application is blocked in App Access Manager.';

  static const String confirmationRequiredMessage =
      'Please confirm before continuing.';

  static const String operationCancelledMessage =
      'Operation cancelled.';

  static const String operationCompletedMessage =
      'Done!';

  // =============================================================
  // 24. ANIMATION AND TIMING
  // =============================================================

  static const Duration animationFast =
  Duration(milliseconds: 150);

  static const Duration animationNormal =
  Duration(milliseconds: 300);

  static const Duration animationSlow =
  Duration(milliseconds: 500);

  static const Duration defaultSnackbarDuration =
  Duration(seconds: 3);

  static const Duration defaultVoiceTimeout =
  Duration(seconds: 10);

  // =============================================================
  // 25. FEATURE IDENTIFIERS
  // =============================================================

  static const String featureVoiceAssistant = 'voice_assistant';
  static const String featureInstalledApps = 'installed_apps';
  static const String featureAppAccess = 'app_access';
  static const String featureCommandStudio = 'command_studio';
  static const String featureRoutines = 'routines';
  static const String featureNotes = 'notes';
  static const String featureReminders = 'reminders';
  static const String featureAlarms = 'alarms';
  static const String featureContacts = 'contacts';
  static const String featureCalls = 'calls';
  static const String featureBluetooth = 'bluetooth';
  static const String featureDeviceControls = 'device_controls';
  static const String featureNotifications = 'notifications';
  static const String featurePersonalisation = 'personalisation';
  static const String featurePermissions = 'permissions';
  static const String featureHistory = 'history';
  static const String featurePrivacy = 'privacy';

  // =============================================================
  // 26. SECURITY DEFAULTS
  // =============================================================

  static const bool requireConfirmationForCalls = true;
  static const bool requireConfirmationForMessages = true;
  static const bool requireConfirmationForSensitiveActions = true;

  static const bool allowUnknownAppsByDefault = false;
  static const bool allowUnknownCommandsByDefault = false;

  static const bool storePasswordsInPlainText = false;

// User credentials must be handled by the authentication
// and secure-storage services, never by these constants.
}
