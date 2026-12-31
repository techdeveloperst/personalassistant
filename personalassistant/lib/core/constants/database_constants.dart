
/// Database constants for Personal Assistant – Kutty.
///
/// Architecture:
/// - SQLite local database.
/// - Offline-first data storage.
/// - Multiple local accounts supported.
/// - User-owned records are isolated using user_id.
/// - No Firebase, Supabase or cloud database dependency.
///
/// This file defines database identifiers and defaults only.
/// Actual table creation and database operations belong in Drift
/// table definitions and migrations.

abstract final class DatabaseConstants {
  // DATABASE CONFIGURATION

  static const String databaseName = 'kutty_personal_assistant.db';
  static const int databaseVersion = 1;
  static const String databaseEngine = 'SQLite';

  static const bool enableForeignKeys = true;
  static const bool enableWriteAheadLogging = true;

  static const int busyTimeoutMilliseconds = 5000;
  static const int defaultPageSize = 20;
  static const int maximumPageSize = 100;
  static const int maximumSearchResults = 100;

  // COMMON DATABASE VALUES

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
  static const String deletedAt = 'deleted_at';

  static const String isActive = 'is_active';
  static const String isEnabled = 'is_enabled';
  static const String isDeleted = 'is_deleted';
  static const String sortOrder = 'sort_order';

  static const String status = 'status';
  static const String name = 'name';
  static const String description = 'description';

  static const String timestampFormat = 'unix_epoch_milliseconds';
  static const String idFormat = 'UUID';

  // DATABASE TABLE NAMES

  static const String usersTable = 'local_users';
  static const String userPreferencesTable = 'user_preferences';
  static const String assistantSettingsTable = 'assistant_settings';
  static const String voiceSettingsTable = 'voice_settings';
  static const String appAccessRulesTable = 'app_access_rules';
  static const String installedAppsTable = 'installed_apps';
  static const String customCommandsTable = 'custom_commands';
  static const String routinesTable = 'routines';
  static const String routineActionsTable = 'routine_actions';
  static const String notesTable = 'notes';
  static const String noteCategoriesTable = 'note_categories';
  static const String tasksTable = 'tasks';
  static const String remindersTable = 'reminders';
  static const String alarmsTable = 'alarms';
  static const String commandHistoryTable = 'command_history';
  static const String contactsCacheTable = 'contacts_cache';
  static const String notificationHistoryTable = 'notification_history';
  static const String deviceSettingsTable = 'device_settings';
}

// LOCAL USERS TABLE

abstract final class DatabaseUsers {
  static const String table = 'local_users';

  static const String id = 'id';
  static const String fullName = 'full_name';
  static const String username = 'username';
  static const String email = 'email';

  /// Never store a plaintext password.
  static const String passwordHash = 'password_hash';
  static const String passwordSalt = 'password_salt';
  static const String passwordHashAlgorithm = 'password_hash_algorithm';

  /// Optional recovery PIN must also be securely hashed.
  static const String recoveryPinHash = 'recovery_pin_hash';
  static const String recoveryPinSalt = 'recovery_pin_salt';

  static const String isActive = 'is_active';
  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
  static const String lastLoginAt = 'last_login_at';
}

// USER PREFERENCES TABLE

abstract final class DatabaseUserPreferences {
  static const String table = 'user_preferences';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String themeMode = 'theme_mode';
  static const String accentColor = 'accent_color';

  static const String languageCode = 'language_code';

  static const String notificationsEnabled = 'notifications_enabled';
  static const String vibrationEnabled = 'vibration_enabled';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// ASSISTANT SETTINGS TABLE

abstract final class DatabaseAssistantSettings {
  static const String table = 'assistant_settings';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String assistantName = 'assistant_name';
  static const String wakePhrase = 'wake_phrase';

  static const String wakeWordEnabled = 'wake_word_enabled';
  static const String autoStartEnabled = 'auto_start_enabled';

  static const String greetingEnabled = 'greeting_enabled';
  static const String confirmationEnabled = 'confirmation_enabled';

  static const String offlineModeEnabled = 'offline_mode_enabled';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// VOICE SETTINGS TABLE

abstract final class DatabaseVoiceSettings {
  static const String table = 'voice_settings';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String voiceGender = 'voice_gender';
  static const String languageCode = 'language_code';
  static const String speechRate = 'speech_rate';
  static const String pitch = 'pitch';

  static const String speechEnabled = 'speech_enabled';
  static const String speechRecognitionEnabled =
      'speech_recognition_enabled';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// APP ACCESS RULES TABLE

abstract final class DatabaseAppAccess {
  static const String table = 'app_access_rules';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String packageName = 'package_name';
  static const String appName = 'app_name';
  static const String appIconPath = 'app_icon_path';

  /// Default policy is deny.
  static const String accessAllowed = 'access_allowed';

  static const String canLaunch = 'can_launch';
  static const String canOpenContent = 'can_open_content';
  static const String canReadNotifications = 'can_read_notifications';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// INSTALLED APPS TABLE

abstract final class DatabaseInstalledApps {
  static const String table = 'installed_apps';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String packageName = 'package_name';
  static const String appName = 'app_name';

  static const String versionName = 'version_name';
  static const String versionCode = 'version_code';

  static const String iconPath = 'icon_path';

  static const String isSystemApp = 'is_system_app';
  static const String isInstalled = 'is_installed';

  static const String lastScannedAt = 'last_scanned_at';
  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// CUSTOM COMMANDS TABLE

abstract final class DatabaseCustomCommands {
  static const String table = 'custom_commands';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String commandName = 'command_name';
  static const String triggerPhrase = 'trigger_phrase';

  /// Store the identifier of a supported action.
  /// Never store executable code from a command or model.
  static const String actionId = 'action_id';

  /// Store validated action arguments as JSON.
  static const String actionArguments = 'action_arguments';

  static const String isEnabled = 'is_enabled';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// ROUTINES TABLE

abstract final class DatabaseRoutines {
  static const String table = 'routines';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String routineName = 'routine_name';
  static const String routineDescription = 'routine_description';

  static const String triggerPhrase = 'trigger_phrase';

  static const String isEnabled = 'is_enabled';
  static const String scheduleType = 'schedule_type';
  static const String scheduledAt = 'scheduled_at';

  static const String repeatDays = 'repeat_days';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// ROUTINE ACTIONS TABLE

abstract final class DatabaseRoutineActions {
  static const String table = 'routine_actions';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String routineId = 'routine_id';

  static const String actionId = 'action_id';
  static const String actionArguments = 'action_arguments';

  static const String sortOrder = 'sort_order';
  static const String delayMilliseconds = 'delay_milliseconds';

  static const String requiresConfirmation = 'requires_confirmation';
  static const String isEnabled = 'is_enabled';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// NOTES TABLE

abstract final class DatabaseNotes {
  static const String table = 'notes';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String categoryId = 'category_id';

  static const String title = 'title';
  static const String content = 'content';

  static const String isPinned = 'is_pinned';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
  static const String deletedAt = 'deleted_at';
}

// NOTE CATEGORIES TABLE

abstract final class DatabaseNoteCategories {
  static const String table = 'note_categories';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String categoryName = 'category_name';
  static const String colorValue = 'color_value';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// TASKS TABLE

abstract final class DatabaseTasks {
  static const String table = 'tasks';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String title = 'title';
  static const String description = 'description';

  static const String priority = 'priority';
  static const String status = 'status';

  static const String dueAt = 'due_at';
  static const String completedAt = 'completed_at';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
  static const String deletedAt = 'deleted_at';
}

// REMINDERS TABLE

abstract final class DatabaseReminders {
  static const String table = 'reminders';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String title = 'title';
  static const String description = 'description';

  static const String scheduledAt = 'scheduled_at';

  static const String repeatType = 'repeat_type';
  static const String repeatDays = 'repeat_days';

  static const String notificationId = 'notification_id';

  static const String isEnabled = 'is_enabled';
  static const String isCompleted = 'is_completed';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// ALARMS TABLE

abstract final class DatabaseAlarms {
  static const String table = 'alarms';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String label = 'label';
  static const String scheduledAt = 'scheduled_at';

  static const String repeatType = 'repeat_type';
  static const String repeatDays = 'repeat_days';

  static const String notificationId = 'notification_id';

  static const String isEnabled = 'is_enabled';
  static const String isSnoozed = 'is_snoozed';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// COMMAND HISTORY TABLE

abstract final class DatabaseCommandHistory {
  static const String table = 'command_history';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String inputText = 'input_text';
  static const String recognisedPhrase = 'recognised_phrase';

  static const String actionId = 'action_id';
  static const String actionArguments = 'action_arguments';

  static const String executionStatus = 'execution_status';
  static const String resultMessage = 'result_message';

  static const String executionSource = 'execution_source';
  static const String executedAt = 'executed_at';
}

// CONTACT CACHE TABLE

abstract final class DatabaseContactsCache {
  static const String table = 'contacts_cache';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String contactLookupKey = 'contact_lookup_key';
  static const String displayName = 'display_name';
  static const String phoneNumber = 'phone_number';

  static const String lastSyncedAt = 'last_synced_at';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// NOTIFICATION HISTORY TABLE

abstract final class DatabaseNotificationHistory {
  static const String table = 'notification_history';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String packageName = 'package_name';
  static const String appName = 'app_name';

  static const String notificationTitle = 'notification_title';
  static const String notificationText = 'notification_text';

  static const String receivedAt = 'received_at';

  static const String isRead = 'is_read';
}

// DEVICE SETTINGS TABLE

abstract final class DatabaseDeviceSettings {
  static const String table = 'device_settings';

  static const String id = 'id';
  static const String userId = 'user_id';

  static const String settingKey = 'setting_key';
  static const String settingValue = 'setting_value';

  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';
}

// INDEX NAMES

abstract final class DatabaseIndexes {
  // Users
  static const String usersUsername = 'idx_local_users_username';
  static const String usersEmail = 'idx_local_users_email';

  // User-owned records
  static const String preferencesUserId =
      'idx_user_preferences_user_id';

  static const String assistantSettingsUserId =
      'idx_assistant_settings_user_id';

  static const String voiceSettingsUserId =
      'idx_voice_settings_user_id';

  // App access
  static const String appAccessUserPackage =
      'idx_app_access_user_package';

  static const String installedAppsUserPackage =
      'idx_installed_apps_user_package';

  // Commands
  static const String commandsUserId =
      'idx_custom_commands_user_id';

  static const String commandsTriggerPhrase =
      'idx_custom_commands_trigger_phrase';

  // Routines
  static const String routinesUserId = 'idx_routines_user_id';

  static const String routineActionsRoutineId =
      'idx_routine_actions_routine_id';

  // Notes
  static const String notesUserUpdated = 'idx_notes_user_updated';
  static const String notesCategoryId = 'idx_notes_category_id';

  static const String categoriesUserId =
      'idx_note_categories_user_id';

  // Tasks
  static const String tasksUserStatus = 'idx_tasks_user_status';
  static const String tasksDueAt = 'idx_tasks_due_at';

  // Reminders and alarms
  static const String remindersUserScheduled =
      'idx_reminders_user_scheduled';

  static const String alarmsUserScheduled =
      'idx_alarms_user_scheduled';

  // History
  static const String historyUserExecuted =
      'idx_command_history_user_executed';

  // Notifications
  static const String notificationsUserReceived =
      'idx_notifications_user_received';

  // Contacts
  static const String contactsUserName = 'idx_contacts_user_name';
}

// DEFAULT DATABASE VALUES

abstract final class DatabaseDefaults {
  // Boolean values stored in SQLite INTEGER columns.
  static const int booleanTrue = 1;
  static const int booleanFalse = 0;

  // New accounts and access rules.
  static const int accountActive = 1;
  static const int accountInactive = 0;

  static const int appAccessAllowed = 0;
  static const int appLaunchAllowed = 0;
  static const int appContentAllowed = 0;
  static const int appNotificationAllowed = 0;

  // Assistant defaults.
  static const String assistantName = 'Kutty';
  static const String wakePhrase = 'Hey Kutty';

  static const String languageCode = 'en';
  static const String themeMode = 'light';
  static const String voiceGender = 'male';

  static const double speechRate = 1.0;
  static const double speechPitch = 1.0;

  // Task defaults.
  static const String taskStatusPending = 'pending';
  static const String taskStatusCompleted = 'completed';
  static const String taskPriorityNormal = 'normal';

  // History statuses.
  static const String historySuccess = 'success';
  static const String historyFailed = 'failed';
  static const String historyCancelled = 'cancelled';

  // Reminder defaults.
  static const String repeatNone = 'none';
  static const String repeatDaily = 'daily';
  static const String repeatWeekly = 'weekly';
  static const String repeatMonthly = 'monthly';
  static const String repeatCustom = 'custom';

  // Routine schedule defaults.
  static const String scheduleManual = 'manual';
  static const String scheduleOneTime = 'one_time';
  static const String scheduleDaily = 'daily';
  static const String scheduleWeekly = 'weekly';

  // Command execution sources.
  static const String sourceVoice = 'voice';
  static const String sourceManual = 'manual';
  static const String sourceRoutine = 'routine';
  static const String sourceCustomCommand = 'custom_command';
}

// DATABASE VALIDATION LIMITS

abstract final class DatabaseLimits {
  static const int fullNameMinLength = 2;
  static const int fullNameMaxLength = 100;

  static const int usernameMinLength = 3;
  static const int usernameMaxLength = 30;

  static const int emailMaxLength = 254;

  static const int assistantNameMaxLength = 40;
  static const int wakePhraseMaxLength = 100;

  static const int commandNameMaxLength = 80;
  static const int triggerPhraseMaxLength = 150;

  static const int routineNameMaxLength = 100;
  static const int noteTitleMaxLength = 200;
  static const int taskTitleMaxLength = 200;
  static const int reminderTitleMaxLength = 200;
  static const int alarmLabelMaxLength = 100;

  static const int phoneNumberMaxLength = 30;

  static const int maximumNoteContentLength = 50000;
  static const int maximumDescriptionLength = 10000;

  static const int maximumHistoryRecords = 1000;
  static const int maximumNotificationRecords = 500;
}

// SECURITY DEFAULTS

abstract final class DatabaseSecurity {
  /// Never store plaintext passwords.
  static const bool allowPlaintextPasswords = false;

  /// Never store plaintext recovery PINs.
  static const bool allowPlaintextRecoveryPins = false;

  /// Unknown applications must be denied by default.
  static const bool allowUnknownApps = false;

  /// Unknown commands must be rejected.
  static const bool allowUnknownCommands = false;

  /// Sensitive actions require explicit confirmation.
  static const bool requireSensitiveActionConfirmation = true;

  /// Do not store arbitrary executable code in the database.
  static const bool allowExecutableCommandCode = false;

  /// Do not sync personal data to a cloud database.
  static const bool cloudDatabaseEnabled = false;
}
