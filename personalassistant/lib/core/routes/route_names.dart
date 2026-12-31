/// Centralised Navigator route-name keys for Personal Assistant – Kutty.
///
/// These values are identifiers, not URL-style route paths.
/// Keep route paths in `app_routes.dart`.
///
/// The application currently uses `MaterialApp.onGenerateRoute`.
/// Do not pass these keys where an `AppRoutes` path is expected, or vice versa.
///
/// Example (only when a matching named route is registered):
/// `Navigator.pushNamed(context, RouteNames.dashboard);`
abstract final class RouteNames {
  RouteNames._();

  // ============================================================
  // APPLICATION ROOT
  // ============================================================

  static const String splash = 'splash';
  static const String welcome = 'welcome';

  // ============================================================
  // AUTHENTICATION
  // ============================================================

  static const String registration = 'registration';
  static const String login = 'login';
  static const String recovery = 'recovery';
  static const String recoveryPin = 'recoveryPin';

  // ============================================================
  // MAIN APPLICATION
  // ============================================================

  static const String dashboard = 'dashboard';
  static const String assistant = 'assistant';
  static const String apps = 'apps';
  static const String assistantTab = 'assistantTab';
  static const String history = 'history';
  static const String more = 'more';

  // ============================================================
  // VOICE ASSISTANT
  // ============================================================

  static const String voiceAssistant = 'voiceAssistant';
  static const String voiceSettings = 'voiceSettings';
  static const String wakeWordSettings = 'wakeWordSettings';
  static const String assistantPersonalisation = 'assistantPersonalisation';

  // ============================================================
  // INSTALLED APPS AND ACCESS MANAGEMENT
  // ============================================================

  static const String installedApps = 'installedApps';
  static const String appDetails = 'appDetails';
  static const String approvedApps = 'approvedApps';
  static const String appAccessManager = 'appAccessManager';
  static const String appAccessDetails = 'appAccessDetails';

  // ============================================================
  // CUSTOM COMMANDS
  // ============================================================

  static const String customCommands = 'customCommands';
  static const String createCustomCommand = 'createCustomCommand';
  static const String editCustomCommand = 'editCustomCommand';
  static const String commandDetails = 'commandDetails';

  // ============================================================
  // ROUTINES
  // ============================================================

  static const String routines = 'routines';
  static const String createRoutine = 'createRoutine';
  static const String editRoutine = 'editRoutine';
  static const String routineDetails = 'routineDetails';

  // ============================================================
  // ORGANIZER
  // ============================================================

  static const String organizer = 'organizer';

  // Notes.
  static const String notes = 'notes';
  static const String createNote = 'createNote';
  static const String editNote = 'editNote';
  static const String noteDetails = 'noteDetails';

  // To-do.
  static const String todo = 'todo';
  static const String createTodo = 'createTodo';
  static const String editTodo = 'editTodo';
  static const String todoDetails = 'todoDetails';

  // Tasks.
  static const String tasks = 'tasks';
  static const String createTask = 'createTask';
  static const String editTask = 'editTask';
  static const String taskDetails = 'taskDetails';

  // Reminders.
  static const String reminders = 'reminders';
  static const String createReminder = 'createReminder';
  static const String editReminder = 'editReminder';
  static const String reminderDetails = 'reminderDetails';

  // Alarms.
  static const String alarms = 'alarms';
  static const String createAlarm = 'createAlarm';
  static const String editAlarm = 'editAlarm';
  static const String alarmDetails = 'alarmDetails';

  // Timers.
  static const String timers = 'timers';

  // ============================================================
  // COMMUNICATION
  // ============================================================

  static const String communication = 'communication';

  // Contacts.
  static const String contacts = 'contacts';
  static const String contactDetails = 'contactDetails';

  // Calls.
  static const String calls = 'calls';
  static const String callHistory = 'callHistory';

  // Messaging.
  static const String messaging = 'messaging';
  static const String whatsapp = 'whatsapp';

  // ============================================================
  // DEVICE CONTROLS
  // ============================================================

  static const String deviceControls = 'deviceControls';
  static const String bluetooth = 'bluetooth';
  static const String wifi = 'wifi';
  static const String flashlight = 'flashlight';
  static const String soundControls = 'soundControls';
  static const String doNotDisturb = 'doNotDisturb';
  static const String deviceSettings = 'deviceSettings';

  // ============================================================
  // NOTIFICATIONS
  // ============================================================

  static const String notifications = 'notifications';
  static const String notificationSettings = 'notificationSettings';

  // ============================================================
  // PERMISSIONS
  // ============================================================

  static const String permissionCentre = 'permissionCentre';
  static const String permissionDetails = 'permissionDetails';
  static const String permissionHistory = 'permissionHistory';

  // ============================================================
  // HISTORY
  // ============================================================

  static const String commandHistory = 'commandHistory';
  static const String activityHistory = 'activityHistory';

  // ============================================================
  // SETTINGS
  // ============================================================

  static const String settings = 'settings';
  static const String generalSettings = 'generalSettings';
  static const String appearanceSettings = 'appearanceSettings';
  static const String languageSettings = 'languageSettings';
  static const String speechSettings = 'speechSettings';
  static const String notificationPreferences = 'notificationPreferences';

  // ============================================================
  // PRIVACY AND SECURITY
  // ============================================================

  static const String privacySettings = 'privacySettings';
  static const String securitySettings = 'securitySettings';
  static const String dataManagement = 'dataManagement';
  static const String exportData = 'exportData';
  static const String deleteAccount = 'deleteAccount';

  // ============================================================
  // ACCOUNT
  // ============================================================

  static const String account = 'account';
  static const String editProfile = 'editProfile';
  static const String changePassword = 'changePassword';
  static const String logout = 'logout';

  // ============================================================
  // ABOUT AND SUPPORT
  // ============================================================

  static const String about = 'about';
  static const String help = 'help';
  static const String privacyPolicy = 'privacyPolicy';
  static const String termsAndConditions = 'termsAndConditions';
}
