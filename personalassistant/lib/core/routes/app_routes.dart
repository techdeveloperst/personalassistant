/// Application route definitions for Personal Assistant – Kutty.
///
/// Centralises route names and paths so navigation remains consistent
/// throughout the application.
///
/// These paths are resolved by the application's MaterialApp route setup
/// (onGenerateRoute). Keep named Navigator keys in route_names.dart separate
/// from these URL-style route paths.
abstract final class AppRoutes {
  AppRoutes._();

  // ============================================================
  // APPLICATION ROOT
  // ============================================================

  static const String initial = splash;

  static const String splash = '/';
  static const String welcome = '/welcome';

  // ============================================================
  // AUTHENTICATION
  // ============================================================

  static const String registration = '/auth/register';
  static const String login = '/auth/login';
  static const String recovery = '/auth/recovery';
  static const String recoveryPin = '/auth/recovery-pin';

  // ============================================================
  // MAIN APPLICATION
  // ============================================================

  static const String dashboard = '/home';
  static const String assistant = '/assistant';

  // Main bottom navigation destinations.
  static const String home = dashboard;
  static const String apps = '/apps';
  static const String assistantTab = assistant;
  static const String history = '/history';
  static const String more = '/more';

  // ============================================================
  // VOICE ASSISTANT
  // ============================================================

  static const String voiceAssistant = '/assistant/voice';
  static const String voiceSettings = '/assistant/voice-settings';
  static const String wakeWordSettings = '/assistant/wake-word';

  static const String assistantPersonalisation =
      '/assistant/personalisation';

  // ============================================================
  // INSTALLED APPS
  // ============================================================

  static const String installedApps = '/apps/installed';

  static const String appDetails = '/apps/details';
  static const String appDetailsPattern =
      '$appDetails/:packageName';

  static const String approvedApps = '/apps/approved';
  static const String appAccessManager = '/apps/access-manager';

  static const String appAccessDetails = '/apps/access-details';
  static const String appAccessDetailsPattern =
      '$appAccessDetails/:packageName';

  // ============================================================
  // CUSTOM COMMANDS
  // ============================================================

  static const String customCommands = '/commands';
  static const String createCustomCommand = '/commands/create';

  static const String editCustomCommand = '/commands/edit';
  static const String editCustomCommandPattern =
      '$editCustomCommand/:commandId';

  static const String commandDetails = '/commands/details';
  static const String commandDetailsPattern =
      '$commandDetails/:commandId';

  // ============================================================
  // ROUTINES
  // ============================================================

  static const String routines = '/routines';
  static const String createRoutine = '/routines/create';

  static const String editRoutine = '/routines/edit';
  static const String editRoutinePattern =
      '$editRoutine/:routineId';

  static const String routineDetails = '/routines/details';
  static const String routineDetailsPattern =
      '$routineDetails/:routineId';

  // ============================================================
  // ORGANISER
  // ============================================================

  static const String organizer = '/organizer';

  // Notes.
  static const String notes = '/organizer/notes';
  static const String createNote = '/organizer/notes/create';

  static const String editNote = '/organizer/notes/edit';
  static const String editNotePattern =
      '$editNote/:noteId';

  static const String noteDetails = '/organizer/notes/details';
  static const String noteDetailsPattern =
      '$noteDetails/:noteId';

  // To-do lists.
  static const String todo = '/organizer/todo';
  static const String createTodo = '/organizer/todo/create';

  static const String editTodo = '/organizer/todo/edit';
  static const String editTodoPattern =
      '$editTodo/:todoId';

  static const String todoDetails = '/organizer/todo/details';
  static const String todoDetailsPattern =
      '$todoDetails/:todoId';

  // Tasks.
  static const String tasks = '/organizer/tasks';
  static const String createTask = '/organizer/tasks/create';

  static const String editTask = '/organizer/tasks/edit';
  static const String editTaskPattern =
      '$editTask/:taskId';

  static const String taskDetails = '/organizer/tasks/details';
  static const String taskDetailsPattern =
      '$taskDetails/:taskId';

  // Reminders.
  static const String reminders = '/organizer/reminders';
  static const String createReminder =
      '/organizer/reminders/create';

  static const String editReminder =
      '/organizer/reminders/edit';
  static const String editReminderPattern =
      '$editReminder/:reminderId';

  static const String reminderDetails =
      '/organizer/reminders/details';
  static const String reminderDetailsPattern =
      '$reminderDetails/:reminderId';

  // Alarms.
  static const String alarms = '/organizer/alarms';
  static const String createAlarm = '/organizer/alarms/create';

  static const String editAlarm = '/organizer/alarms/edit';
  static const String editAlarmPattern =
      '$editAlarm/:alarmId';

  static const String alarmDetails = '/organizer/alarms/details';
  static const String alarmDetailsPattern =
      '$alarmDetails/:alarmId';

  // Timers.
  static const String timers = '/organizer/timers';

  // ============================================================
  // COMMUNICATION
  // ============================================================

  static const String communication = '/communication';

  // Contacts.
  static const String contacts = '/communication/contacts';

  static const String contactDetails =
      '/communication/contacts/details';
  static const String contactDetailsPattern =
      '$contactDetails/:contactId';

  // Calls.
  static const String calls = '/communication/calls';
  static const String callHistory =
      '/communication/calls/history';

  // Messaging.
  static const String messaging = '/communication/messages';
  static const String whatsapp = '/communication/whatsapp';

  // ============================================================
  // DEVICE CONTROLS
  // ============================================================

  static const String deviceControls = '/device-controls';

  static const String bluetooth =
      '/device-controls/bluetooth';

  static const String wifi =
      '/device-controls/wifi';

  static const String flashlight =
      '/device-controls/flashlight';

  static const String soundControls =
      '/device-controls/sound';

  static const String doNotDisturb =
      '/device-controls/do-not-disturb';

  static const String deviceSettings =
      '/device-controls/settings';

  // ============================================================
  // NOTIFICATIONS
  // ============================================================

  static const String notifications = '/notifications';

  static const String notificationSettings =
      '/notifications/settings';

  // ============================================================
  // PERMISSIONS
  // ============================================================

  static const String permissionCentre = '/permissions';

  static const String permissionDetails =
      '/permissions/details';
  static const String permissionDetailsPattern =
      '$permissionDetails/:permissionId';

  static const String permissionHistory =
      '/permissions/history';

  // ============================================================
  // HISTORY
  // ============================================================

  static const String commandHistory =
      '/history/commands';

  static const String activityHistory =
      '/history/activity';

  // ============================================================
  // SETTINGS
  // ============================================================

  static const String settings = '/settings';

  static const String generalSettings =
      '/settings/general';

  static const String appearanceSettings =
      '/settings/appearance';

  static const String languageSettings =
      '/settings/language';

  static const String speechSettings =
      '/settings/speech';

  static const String notificationPreferences =
      '/settings/notifications';

  // ============================================================
  // PRIVACY AND SECURITY
  // ============================================================

  static const String privacySettings =
      '/settings/privacy';

  static const String securitySettings =
      '/settings/security';

  static const String dataManagement =
      '/settings/data-management';

  static const String exportData =
      '/settings/export-data';

  static const String deleteAccount =
      '/settings/delete-account';

  // ============================================================
  // ACCOUNT
  // ============================================================

  static const String account = '/account';

  static const String editProfile =
      '/account/edit-profile';

  static const String changePassword =
      '/account/change-password';

  static const String logout =
      '/account/logout';

  // ============================================================
  // ABOUT AND SUPPORT
  // ============================================================

  static const String about = '/about';
  static const String help = '/help';

  static const String privacyPolicy =
      '/about/privacy-policy';

  static const String termsAndConditions =
      '/about/terms';

  // ============================================================
  // DYNAMIC ROUTE HELPERS
  // ============================================================

  /// Generates the details path for an installed app.
  static String appDetailsFor(String packageName) {
    return '$appDetails/${_encode(packageName)}';
  }

  /// Generates the details path for an approved app.
  static String appAccessDetailsFor(String packageName) {
    return '$appAccessDetails/${_encode(packageName)}';
  }

  /// Generates the edit path for a custom command.
  static String editCommandFor(String commandId) {
    return '$editCustomCommand/${_encode(commandId)}';
  }

  /// Generates the details path for a custom command.
  static String commandDetailsFor(String commandId) {
    return '$commandDetails/${_encode(commandId)}';
  }

  /// Generates the edit path for a routine.
  static String editRoutineFor(String routineId) {
    return '$editRoutine/${_encode(routineId)}';
  }

  /// Generates the details path for a routine.
  static String routineDetailsFor(String routineId) {
    return '$routineDetails/${_encode(routineId)}';
  }

  /// Generates the edit path for a note.
  static String editNoteFor(String noteId) {
    return '$editNote/${_encode(noteId)}';
  }

  /// Generates the details path for a note.
  static String noteDetailsFor(String noteId) {
    return '$noteDetails/${_encode(noteId)}';
  }

  /// Generates the edit path for a to-do item.
  static String editTodoFor(String todoId) {
    return '$editTodo/${_encode(todoId)}';
  }

  /// Generates the details path for a to-do item.
  static String todoDetailsFor(String todoId) {
    return '$todoDetails/${_encode(todoId)}';
  }

  /// Generates the edit path for a task.
  static String editTaskFor(String taskId) {
    return '$editTask/${_encode(taskId)}';
  }

  /// Generates the details path for a task.
  static String taskDetailsFor(String taskId) {
    return '$taskDetails/${_encode(taskId)}';
  }

  /// Generates the edit path for a reminder.
  static String editReminderFor(String reminderId) {
    return '$editReminder/${_encode(reminderId)}';
  }

  /// Generates the details path for a reminder.
  static String reminderDetailsFor(String reminderId) {
    return '$reminderDetails/${_encode(reminderId)}';
  }

  /// Generates the edit path for an alarm.
  static String editAlarmFor(String alarmId) {
    return '$editAlarm/${_encode(alarmId)}';
  }

  /// Generates the details path for an alarm.
  static String alarmDetailsFor(String alarmId) {
    return '$alarmDetails/${_encode(alarmId)}';
  }

  /// Generates the details path for a contact.
  static String contactDetailsFor(String contactId) {
    return '$contactDetails/${_encode(contactId)}';
  }

  /// Generates the details path for a permission.
  static String permissionDetailsFor(String permissionId) {
    return '$permissionDetails/${_encode(permissionId)}';
  }

  // ============================================================
  // INTERNAL HELPERS
  // ============================================================

  /// Encodes dynamic route values safely.
  ///
  /// Prevents spaces and special characters from breaking paths.
  static String _encode(String value) {
    final trimmedValue = value.trim();

    if (trimmedValue.isEmpty) {
      throw ArgumentError.value(
        value,
        'value',
        'Route identifier cannot be empty.',
      );
    }

    return Uri.encodeComponent(trimmedValue);
  }
}
