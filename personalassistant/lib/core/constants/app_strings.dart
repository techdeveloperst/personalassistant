
/// Centralised UI strings for Personal Assistant – Kutty.
///
/// Keep all user-facing text in this file so that:
/// - UI text remains consistent across screens.
/// - Text can be updated from one place.
/// - Future Tamil, Hindi, Malayalam and Telugu localisation is easier.
///
/// This file contains only display strings.
/// App configuration, routes, database names and technical identifiers
/// belong in app_constants.dart.

abstract final class AppStrings {
  // ---------------------------------------------------------------------------
  // APP IDENTITY
  // ---------------------------------------------------------------------------

  static const String appName = 'Personal Assistant';
  static const String assistantName = 'Kutty';
  static const String defaultWakePhrase = 'Hey Kutty';
  static const String appTagline = 'Your personal assistant, always by your side.';
  static const String appDescription =
      'A smart, secure and offline-first personal assistant.';

  // ---------------------------------------------------------------------------
  // COMMON ACTIONS
  // ---------------------------------------------------------------------------

  static const String continueText = 'Continue';
  static const String getStarted = 'Get Started';
  static const String next = 'Next';
  static const String back = 'Back';
  static const String cancel = 'Cancel';
  static const String save = 'Save';
  static const String saveChanges = 'Save Changes';
  static const String update = 'Update';
  static const String edit = 'Edit';
  static const String delete = 'Delete';
  static const String remove = 'Remove';
  static const String confirm = 'Confirm';
  static const String done = 'Done';
  static const String close = 'Close';
  static const String retry = 'Retry';
  static const String refresh = 'Refresh';
  static const String search = 'Search';
  static const String clear = 'Clear';
  static const String clearAll = 'Clear All';
  static const String viewAll = 'View All';
  static const String seeMore = 'See More';
  static const String seeLess = 'See Less';
  static const String enable = 'Enable';
  static const String disable = 'Disable';
  static const String allow = 'Allow';
  static const String deny = 'Deny';
  static const String open = 'Open';
  static const String settings = 'Settings';
  static const String submit = 'Submit';
  static const String apply = 'Apply';
  static const String reset = 'Reset';
  static const String yes = 'Yes';
  static const String no = 'No';
  static const String ok = 'OK';
  static const String loading = 'Loading...';
  static const String processing = 'Processing...';
  static const String comingSoon = 'Coming Soon';
  static const String notAvailable = 'Not Available';
  static const String unknown = 'Unknown';
  static const String optional = 'Optional';
  static const String required = 'Required';

  // ---------------------------------------------------------------------------
  // WELCOME / ONBOARDING
  // ---------------------------------------------------------------------------

  static const String welcomeTitle = 'Welcome to Kutty';
  static const String welcomeSubtitle =
      'Meet your personal assistant that helps you manage everyday tasks.';
  static const String onboardingTitle = 'Your day, made easier';
  static const String onboardingSubtitle =
      'Use your voice to manage reminders, notes, apps and more.';
  static const String onboardingOfflineTitle = 'Works offline too';
  static const String onboardingOfflineSubtitle =
      'Use supported assistant features even without an internet connection.';
  static const String onboardingPrivacyTitle = 'Your data stays with you';
  static const String onboardingPrivacySubtitle =
      'Your account and personal information are stored locally on your device.';
  static const String setupAssistant = 'Set Up Your Assistant';
  static const String personaliseAssistant = 'Personalise Kutty';

  // ---------------------------------------------------------------------------
  // AUTHENTICATION
  // ---------------------------------------------------------------------------

  static const String createAccount = 'Create Account';
  static const String createYourAccount = 'Create Your Account';
  static const String login = 'Login';
  static const String logout = 'Logout';
  static const String signIn = 'Sign In';
  static const String signOut = 'Sign Out';
  static const String register = 'Register';
  static const String alreadyHaveAccount = 'Already have an account?';
  static const String dontHaveAccount = "Don't have an account?";
  static const String loginHere = 'Login here';
  static const String registerHere = 'Register here';

  static const String fullName = 'Full Name';
  static const String username = 'Username';
  static const String email = 'Email Address';
  static const String password = 'Password';
  static const String confirmPassword = 'Confirm Password';
  static const String recoveryPin = 'Recovery PIN';
  static const String enterFullName = 'Enter your full name';
  static const String enterUsername = 'Enter your username';
  static const String enterEmail = 'Enter your email address';
  static const String enterPassword = 'Enter your password';
  static const String enterConfirmPassword = 'Re-enter your password';
  static const String enterRecoveryPin = 'Enter your recovery PIN';
  static const String forgotPassword = 'Forgot Password?';
  static const String passwordRequirements = 'Password Requirements';
  static const String accountCreated = 'Account created successfully.';
  static const String loginSuccessful = 'Login successful.';
  static const String logoutSuccessful = 'Logged out successfully.';
  static const String invalidCredentials = 'Invalid username or password.';
  static const String usernameAlreadyExists = 'Username already exists.';
  static const String passwordMismatch = 'Passwords do not match.';
  static const String passwordTooShort =
      'Password must contain at least 8 characters.';
  static const String accountNotFound = 'Account not found.';
  static const String authenticationRequired = 'Please login to continue.';

  static const String localAccountInfo =
      'Your account is stored on this device. No cloud account is required.';
  static const String localRecoveryInfo =
      'Your recovery information is stored securely on this device.';

  // ---------------------------------------------------------------------------
  // DASHBOARD
  // ---------------------------------------------------------------------------

  static const String home = 'Home';
  static const String dashboard = 'Dashboard';
  static const String goodMorning = 'Good Morning';
  static const String goodAfternoon = 'Good Afternoon';
  static const String goodEvening = 'Good Evening';
  static const String goodNight = 'Good Night';
  static const String welcomeBack = 'Welcome Back';
  static const String whatCanIHelp = 'What can I help you with?';
  static const String askKutty = 'Ask Kutty';
  static const String tapToSpeak = 'Tap to Speak';
  static const String quickActions = 'Quick Actions';
  static const String recentActivities = 'Recent Activities';
  static const String recentCommands = 'Recent Commands';
  static const String todaysOverview = "Today's Overview";
  static const String noRecentActivities = 'No recent activities yet.';
  static const String noRecentCommands = 'No recent commands yet.';
  static const String assistantStatus = 'Assistant Status';
  static const String assistantReady = 'Kutty is ready';
  static const String assistantNotReady = 'Kutty is not ready';
  static const String startListening = 'Start Listening';
  static const String stopListening = 'Stop Listening';
  static const String pauseListening = 'Pause Listening';
  static const String resumeListening = 'Resume Listening';

  // ---------------------------------------------------------------------------
  // BOTTOM NAVIGATION
  // ---------------------------------------------------------------------------

  static const String navHome = 'Home';
  static const String navApps = 'Apps';
  static const String navAssistant = 'Assistant';
  static const String navHistory = 'History';
  static const String navMore = 'More';

  // ---------------------------------------------------------------------------
  // VOICE ASSISTANT
  // ---------------------------------------------------------------------------

  static const String voiceAssistant = 'Voice Assistant';
  static const String voiceSettings = 'Voice Settings';
  static const String listening = 'Listening...';
  static const String processingVoice = 'Understanding your request...';
  static const String speaking = 'Speaking...';
  static const String waitingForCommand = 'Waiting for your command...';
  static const String sayWakePhrase = 'Say your wake phrase to activate Kutty.';
  static const String wakePhrase = 'Wake Phrase';
  static const String changeWakePhrase = 'Change Wake Phrase';
  static const String enterWakePhrase = 'Enter your preferred wake phrase';
  static const String microphoneAccess = 'Microphone Access';
  static const String microphoneRequired =
      'Microphone permission is required for voice commands.';
  static const String microphoneDenied =
      'Microphone permission has been denied.';
  static const String speechNotRecognised =
      "Sorry, I couldn't understand that. Please try again.";
  static const String noSpeechDetected = 'No speech detected.';
  static const String voiceRecognitionUnavailable =
      'Voice recognition is currently unavailable.';
  static const String offlineSpeechUnavailable =
      'Offline speech recognition is not available on this device.';
  static const String voiceServiceStopped = 'Voice assistant stopped.';
  static const String voiceServiceStarted = 'Voice assistant started.';
  static const String commandCancelled = 'Command cancelled.';
  static const String confirmVoiceAction = 'Do you want to continue?';

  // ---------------------------------------------------------------------------
  // PERSONALISATION
  // ---------------------------------------------------------------------------

  static const String personalisation = 'Personalisation';
  static const String assistantPersonalisation = 'Assistant Personalisation';
  static const String assistantDisplayName = 'Assistant Name';
  static const String enterAssistantName = 'Enter assistant name';
  static const String language = 'Language';
  static const String selectLanguage = 'Select Language';
  static const String voice = 'Voice';
  static const String selectVoice = 'Select Voice';
  static const String maleVoice = 'Male Voice';
  static const String femaleVoice = 'Female Voice';
  static const String speechSpeed = 'Speech Speed';
  static const String slow = 'Slow';
  static const String normal = 'Normal';
  static const String fast = 'Fast';
  static const String accentColour = 'Accent Colour';
  static const String chooseTheme = 'Choose Theme';
  static const String lightTheme = 'Light Theme';
  static const String darkTheme = 'Dark Theme';
  static const String systemTheme = 'System Default';
  static const String greeting = 'Greeting';
  static const String previewVoice = 'Preview Voice';
  static const String personalisationSaved =
      'Personalisation settings saved.';

  // ---------------------------------------------------------------------------
  // SUPPORTED LANGUAGES
  // ---------------------------------------------------------------------------

  static const String english = 'English';
  static const String tamil = 'Tamil';
  static const String hindi = 'Hindi';
  static const String malayalam = 'Malayalam';
  static const String telugu = 'Telugu';

  // ---------------------------------------------------------------------------
  // INSTALLED APPS
  // ---------------------------------------------------------------------------

  static const String installedApps = 'Installed Apps';
  static const String allApps = 'All Apps';
  static const String appNameLabel = 'App Name';
  static const String searchApps = 'Search apps';
  static const String noAppsFound = 'No apps found.';
  static const String appOpened = 'Opening application.';
  static const String unableToOpenApp = 'Unable to open this application.';
  static const String appNotInstalled = 'This application is not installed.';
  static const String appBlocked = 'Access to this application is blocked.';
  static const String appAccessDenied =
      'Kutty does not have permission to access this application.';
  static const String refreshInstalledApps = 'Refresh Installed Apps';

  // ---------------------------------------------------------------------------
  // APP ACCESS MANAGER
  // ---------------------------------------------------------------------------

  static const String appAccess = 'App Access';
  static const String appAccessManager = 'App Access Manager';
  static const String approvedApps = 'Approved Apps';
  static const String blockedApps = 'Blocked Apps';
  static const String manageAppAccess = 'Manage App Access';
  static const String allowAppAccess = 'Allow Assistant Access';
  static const String blockAppAccess = 'Block Assistant Access';
  static const String revokeAccess = 'Revoke Access';
  static const String appAccessDescription =
      'Choose which installed applications Kutty can access.';
  static const String defaultDenyInfo =
      'Applications are blocked by default until you allow access.';
  static const String noApprovedApps = 'No approved applications.';
  static const String noBlockedApps = 'No blocked applications.';
  static const String appAccessUpdated = 'App access updated.';
  static const String appAccessRevoked = 'Application access revoked.';
  static const String launchAppCapability = 'Launch Application';
  static const String openContentCapability = 'Open Supported Content';
  static const String notificationCapability = 'Read Notifications';
  static const String supportedActions = 'Supported Actions';
  static const String osPermissionRequired =
      'The required Android permission must also be granted.';

  // ---------------------------------------------------------------------------
  // CUSTOM COMMANDS
  // ---------------------------------------------------------------------------

  static const String customCommands = 'Custom Commands';
  static const String commandStudio = 'Command Studio';
  static const String createCommand = 'Create Command';
  static const String editCommand = 'Edit Command';
  static const String commandName = 'Command Name';
  static const String commandPhrase = 'Trigger Phrase';
  static const String enterCommandName = 'Enter command name';
  static const String enterCommandPhrase = 'Enter trigger phrase';
  static const String selectAction = 'Select Action';
  static const String action = 'Action';
  static const String commandEnabled = 'Command Enabled';
  static const String commandDisabled = 'Command Disabled';
  static const String noCustomCommands = 'No custom commands created.';
  static const String commandSaved = 'Command saved successfully.';
  static const String commandDeleted = 'Command deleted successfully.';
  static const String commandAlreadyExists =
      'A command with this phrase already exists.';
  static const String unsupportedCommand =
      'This command is not supported.';
  static const String unknownCommand =
      "Sorry, I don't know how to perform that action.";

  // ---------------------------------------------------------------------------
  // ROUTINES
  // ---------------------------------------------------------------------------

  static const String routines = 'Routines';
  static const String createRoutine = 'Create Routine';
  static const String editRoutine = 'Edit Routine';
  static const String routineName = 'Routine Name';
  static const String enterRoutineName = 'Enter routine name';
  static const String routineDescription = 'Routine Description';
  static const String routineActions = 'Routine Actions';
  static const String addAction = 'Add Action';
  static const String removeAction = 'Remove Action';
  static const String reorderActions = 'Reorder Actions';
  static const String routineSchedule = 'Routine Schedule';
  static const String runRoutine = 'Run Routine';
  static const String routineEnabled = 'Routine Enabled';
  static const String routineDisabled = 'Routine Disabled';
  static const String noRoutines = 'No routines created yet.';
  static const String routineSaved = 'Routine saved successfully.';
  static const String routineDeleted = 'Routine deleted successfully.';
  static const String routineCompleted = 'Routine completed.';
  static const String routineFailed = 'Routine could not be completed.';
  static const String morningRoutine = 'Morning Routine';
  static const String nightRoutine = 'Night Routine';
  static const String studyRoutine = 'Study Routine';

  // ---------------------------------------------------------------------------
  // NOTES
  // ---------------------------------------------------------------------------

  static const String notes = 'Notes';
  static const String myNotes = 'My Notes';
  static const String createNote = 'Create Note';
  static const String editNote = 'Edit Note';
  static const String noteTitle = 'Note Title';
  static const String noteContent = 'Note Content';
  static const String enterNoteTitle = 'Enter note title';
  static const String enterNoteContent = 'Write your note here';
  static const String searchNotes = 'Search notes';
  static const String noteCategory = 'Category';
  static const String addCategory = 'Add Category';
  static const String noNotes = 'No notes available.';
  static const String noteSaved = 'Note saved successfully.';
  static const String noteUpdated = 'Note updated successfully.';
  static const String noteDeleted = 'Note deleted successfully.';
  static const String readNote = 'Read Note Aloud';
  static const String pinNote = 'Pin Note';
  static const String unpinNote = 'Unpin Note';
  static const String deleteNoteConfirmation =
      'Are you sure you want to delete this note?';

  // ---------------------------------------------------------------------------
  // TO-DO
  // ---------------------------------------------------------------------------

  static const String todo = 'To-Do';
  static const String tasks = 'Tasks';
  static const String createTask = 'Create Task';
  static const String editTask = 'Edit Task';
  static const String taskTitle = 'Task Title';
  static const String taskDescription = 'Task Description';
  static const String enterTaskTitle = 'Enter task title';
  static const String enterTaskDescription = 'Enter task description';
  static const String pending = 'Pending';
  static const String completed = 'Completed';
  static const String markCompleted = 'Mark as Completed';
  static const String markPending = 'Mark as Pending';
  static const String noTasks = 'No tasks available.';
  static const String taskSaved = 'Task saved successfully.';
  static const String taskUpdated = 'Task updated successfully.';
  static const String taskDeleted = 'Task deleted successfully.';

  // ---------------------------------------------------------------------------
  // REMINDERS
  // ---------------------------------------------------------------------------

  static const String reminders = 'Reminders';
  static const String createReminder = 'Create Reminder';
  static const String editReminder = 'Edit Reminder';
  static const String reminderTitle = 'Reminder Title';
  static const String reminderDescription = 'Reminder Description';
  static const String reminderDate = 'Reminder Date';
  static const String reminderTime = 'Reminder Time';
  static const String repeatReminder = 'Repeat Reminder';
  static const String reminderEnabled = 'Reminder Enabled';
  static const String reminderDisabled = 'Reminder Disabled';
  static const String noReminders = 'No reminders available.';
  static const String reminderSaved = 'Reminder saved successfully.';
  static const String reminderUpdated = 'Reminder updated successfully.';
  static const String reminderDeleted = 'Reminder deleted successfully.';
  static const String reminderPermissionRequired =
      'Notification permission is required for reminders.';

  // ---------------------------------------------------------------------------
  // ALARMS
  // ---------------------------------------------------------------------------

  static const String alarms = 'Alarms';
  static const String createAlarm = 'Create Alarm';
  static const String editAlarm = 'Edit Alarm';
  static const String alarmTime = 'Alarm Time';
  static const String alarmLabel = 'Alarm Label';
  static const String enterAlarmLabel = 'Enter alarm label';
  static const String repeatAlarm = 'Repeat';
  static const String snooze = 'Snooze';
  static const String dismiss = 'Dismiss';
  static const String noAlarms = 'No alarms set.';
  static const String alarmSaved = 'Alarm saved successfully.';
  static const String alarmDeleted = 'Alarm deleted successfully.';
  static const String exactAlarmPermissionRequired =
      'Allow exact alarms in Android settings to schedule precise alarms.';

  // ---------------------------------------------------------------------------
  // TIMER
  // ---------------------------------------------------------------------------

  static const String timer = 'Timer';
  static const String startTimer = 'Start Timer';
  static const String pauseTimer = 'Pause Timer';
  static const String resumeTimer = 'Resume Timer';
  static const String resetTimer = 'Reset Timer';
  static const String timerCompleted = 'Timer completed.';
  static const String enterDuration = 'Enter duration';

  // ---------------------------------------------------------------------------
  // COMMUNICATION / CONTACTS
  // ---------------------------------------------------------------------------

  static const String communication = 'Communication';
  static const String contacts = 'Contacts';
  static const String searchContacts = 'Search contacts';
  static const String contactName = 'Contact Name';
  static const String phoneNumber = 'Phone Number';
  static const String noContacts = 'No contacts available.';
  static const String contactsPermissionRequired =
      'Contacts permission is required to find contacts.';
  static const String call = 'Call';
  static const String makeCall = 'Make Call';
  static const String callConfirmation = 'Do you want to call this contact?';
  static const String callPermissionRequired =
      'Phone permission is required for direct calling.';
  static const String openingDialer = 'Opening phone dialer.';
  static const String callActionRequiresConfirmation =
      'Please confirm before making this call.';

  // ---------------------------------------------------------------------------
  // WHATSAPP / MESSAGING
  // ---------------------------------------------------------------------------

  static const String messaging = 'Messaging';
  static const String whatsapp = 'WhatsApp';
  static const String sendMessage = 'Send Message';
  static const String message = 'Message';
  static const String enterMessage = 'Enter your message';
  static const String selectContact = 'Select Contact';
  static const String messagePreview = 'Message Preview';
  static const String confirmSendMessage = 'Confirm Message';
  static const String messageConfirmation =
      'Review the message before sending it.';
  static const String openingWhatsapp = 'Opening WhatsApp.';
  static const String whatsappNotInstalled = 'WhatsApp is not installed.';
  static const String messageNotSentAutomatically =
      'The message must be reviewed and sent using the supported WhatsApp interface.';

  // ---------------------------------------------------------------------------
  // DEVICE CONTROLS
  // ---------------------------------------------------------------------------

  static const String deviceControls = 'Device Controls';
  static const String bluetooth = 'Bluetooth';
  static const String wifi = 'Wi-Fi';
  static const String flashlight = 'Flashlight';
  static const String camera = 'Camera';
  static const String silentMode = 'Silent Mode';
  static const String doNotDisturb = 'Do Not Disturb';
  static const String battery = 'Battery';
  static const String deviceSettings = 'Device Settings';
  static const String bluetoothSettings = 'Bluetooth Settings';
  static const String openBluetoothSettings = 'Open Bluetooth Settings';
  static const String bluetoothEnabled = 'Bluetooth is enabled.';
  static const String bluetoothDisabled = 'Bluetooth is disabled.';
  static const String bluetoothPermissionRequired =
      'Bluetooth permission is required for this operation.';
  static const String directControlUnavailable =
      'Android does not allow this direct control on this device.';
  static const String openSystemSettings =
      'Open Android settings to continue.';
  static const String deviceActionConfirmation =
      'Please confirm this device action.';

  // ---------------------------------------------------------------------------
  // BLUETOOTH DEVICES
  // ---------------------------------------------------------------------------

  static const String pairedDevices = 'Paired Devices';
  static const String availableDevices = 'Available Devices';
  static const String connectedDevices = 'Connected Devices';
  static const String connectDevice = 'Connect Device';
  static const String disconnectDevice = 'Disconnect Device';
  static const String noPairedDevices = 'No paired devices found.';
  static const String noConnectedDevices = 'No connected devices.';
  static const String bluetoothUnavailable =
      'Bluetooth is unavailable on this device.';
  static const String bluetoothConnectionInfo =
      'Device connection depends on Android Bluetooth permissions and supported device profiles.';

  // ---------------------------------------------------------------------------
  // NOTIFICATIONS
  // ---------------------------------------------------------------------------

  static const String notifications = 'Notifications';
  static const String recentNotifications = 'Recent Notifications';
  static const String notificationAccess = 'Notification Access';
  static const String enableNotificationAccess =
      'Enable Notification Access';
  static const String noNotifications = 'No notifications available.';
  static const String notificationPermissionRequired =
      'Notification access must be enabled in Android settings.';
  static const String notificationAccessDescription =
      'Allow Kutty to read supported notifications from selected applications.';
  static const String notificationAccessDisabled =
      'Notification access is disabled.';

  // ---------------------------------------------------------------------------
  // HISTORY
  // ---------------------------------------------------------------------------

  static const String history = 'History';
  static const String commandHistory = 'Command History';
  static const String activityHistory = 'Activity History';
  static const String searchHistory = 'Search history';
  static const String filterHistory = 'Filter History';
  static const String allHistory = 'All';
  static const String successful = 'Successful';
  static const String failed = 'Failed';
  static const String noHistory = 'No history available.';
  static const String clearHistory = 'Clear History';
  static const String clearHistoryConfirmation =
      'Are you sure you want to clear all command history?';
  static const String historyCleared = 'History cleared successfully.';

  // ---------------------------------------------------------------------------
  // PERMISSIONS
  // ---------------------------------------------------------------------------

  static const String permissions = 'Permissions';
  static const String permissionCentre = 'Permission Centre';
  static const String managePermissions = 'Manage Permissions';
  static const String permissionStatus = 'Permission Status';
  static const String granted = 'Granted';
  static const String denied = 'Denied';
  static const String permanentlyDenied = 'Permanently Denied';
  static const String notRequested = 'Not Requested';
  static const String openPermissionSettings = 'Open Permission Settings';
  static const String permissionRequired = 'Permission Required';
  static const String permissionExplanation =
      'This permission is needed for the selected feature to work.';
  static const String permissionGranted = 'Permission granted.';
  static const String permissionDenied = 'Permission denied.';
  static const String permissionUnavailable =
      'This permission is unavailable on this device.';

  static const String microphonePermission = 'Microphone';
  static const String contactsPermission = 'Contacts';
  static const String phonePermission = 'Phone';
  static const String notificationPermission = 'Notifications';
  static const String bluetoothPermission = 'Bluetooth';
  static const String cameraPermission = 'Camera';
  static const String exactAlarmPermission = 'Exact Alarms';
  static const String dndPermission = 'Do Not Disturb Access';

  // ---------------------------------------------------------------------------
  // CONNECTIVITY
  // ---------------------------------------------------------------------------

  static const String connectivity = 'Connectivity';
  static const String online = 'Online';
  static const String offline = 'Offline';
  static const String noInternet = 'No Internet Connection';
  static const String internetAvailable = 'Internet connection available.';
  static const String internetUnavailable =
      'Internet connection is unavailable.';
  static const String connectedWithoutInternet =
      'Connected to a network, but internet access is unavailable.';
  static const String offlineFeatureInfo =
      'This feature is available offline.';
  static const String internetRequired =
      'An internet connection is required for this feature.';
  static const String serviceUnavailable =
      'The online service is currently unavailable.';
  static const String tryAgainLater = 'Please try again later.';

  // ---------------------------------------------------------------------------
  // PRIVACY AND SECURITY
  // ---------------------------------------------------------------------------

  static const String privacy = 'Privacy';
  static const String privacyAndSecurity = 'Privacy & Security';
  static const String security = 'Security';
  static const String localStorage = 'Local Storage';
  static const String localDataInfo =
      'Your personal data is stored locally on this device.';
  static const String dataProtection = 'Data Protection';
  static const String accountSecurity = 'Account Security';
  static const String changePassword = 'Change Password';
  static const String currentPassword = 'Current Password';
  static const String newPassword = 'New Password';
  static const String confirmNewPassword = 'Confirm New Password';
  static const String clearAppData = 'Clear App Data';
  static const String deleteAccount = 'Delete Account';
  static const String deleteAccountConfirmation =
      'Deleting your account permanently removes its locally stored data from this device. This action cannot be undone.';
  static const String deleteAccountWarning =
      'Please authenticate and confirm before deleting your account.';
  static const String accountDeleted = 'Account deleted successfully.';
  static const String dataExport = 'Export Data';
  static const String dataImport = 'Import Data';
  static const String backupInfo =
      'Keep an encrypted backup if you want to transfer your data to another device.';
  static const String sensitiveActionConfirmation =
      'This action requires your confirmation.';

  // ---------------------------------------------------------------------------
  // ACCOUNT / MORE
  // ---------------------------------------------------------------------------

  static const String more = 'More';
  static const String profile = 'Profile';
  static const String account = 'Account';
  static const String accountSettings = 'Account Settings';
  static const String about = 'About';
  static const String helpAndSupport = 'Help & Support';
  static const String appVersion = 'App Version';
  static const String developer = 'Developer';
  static const String rateApp = 'Rate App';
  static const String logoutConfirmation =
      'Are you sure you want to logout?';
  static const String logoutInfo =
      'Logging out will not delete your local account or its data.';

  // ---------------------------------------------------------------------------
  // EMPTY STATES
  // ---------------------------------------------------------------------------

  static const String nothingHere = 'Nothing here yet.';
  static const String noDataAvailable = 'No data available.';
  static const String noResultsFound = 'No results found.';
  static const String startByAdding = 'Start by adding your first item.';
  static const String tryDifferentSearch = 'Try a different search term.';

  // ---------------------------------------------------------------------------
  // VALIDATION MESSAGES
  // ---------------------------------------------------------------------------

  static const String fieldRequired = 'This field is required.';
  static const String invalidName = 'Please enter a valid name.';
  static const String invalidUsername = 'Please enter a valid username.';
  static const String invalidEmail = 'Please enter a valid email address.';
  static const String invalidPhoneNumber =
      'Please enter a valid phone number.';
  static const String invalidPassword = 'Please enter a valid password.';
  static const String invalidPin = 'Please enter a valid PIN.';
  static const String invalidDate = 'Please select a valid date.';
  static const String invalidTime = 'Please select a valid time.';
  static const String invalidDuration = 'Please enter a valid duration.';
  static const String titleRequired = 'Please enter a title.';
  static const String contentRequired = 'Please enter the content.';
  static const String selectAnOption = 'Please select an option.';
  static const String checkInput = 'Please check the entered information.';

  // ---------------------------------------------------------------------------
  // GENERAL ERROR MESSAGES
  // ---------------------------------------------------------------------------

  static const String somethingWentWrong = 'Something went wrong.';
  static const String unexpectedError = 'An unexpected error occurred.';
  static const String operationFailed = 'Operation failed.';
  static const String unableToSave = 'Unable to save changes.';
  static const String unableToDelete = 'Unable to delete this item.';
  static const String unableToLoad = 'Unable to load data.';
  static const String databaseError =
      'A local database error occurred.';
  static const String storageError =
      'A local storage error occurred.';
  static const String serviceError =
      'The required service is unavailable.';
  static const String featureNotSupported =
      'This feature is not supported on this device.';

  // ---------------------------------------------------------------------------
  // CONFIRMATION DIALOGS
  // ---------------------------------------------------------------------------

  static const String areYouSure = 'Are you sure?';
  static const String deleteConfirmation =
      'Are you sure you want to delete this item?';
  static const String discardChanges =
      'Do you want to discard your changes?';
  static const String unsavedChanges =
      'You have unsaved changes.';
  static const String actionCannotBeUndone =
      'This action cannot be undone.';
  static const String confirmSensitiveAction =
      'Please confirm this sensitive action before continuing.';

  // ---------------------------------------------------------------------------
  // SUCCESS MESSAGES
  // ---------------------------------------------------------------------------

  static const String savedSuccessfully = 'Saved successfully.';
  static const String updatedSuccessfully = 'Updated successfully.';
  static const String deletedSuccessfully = 'Deleted successfully.';
  static const String enabledSuccessfully = 'Enabled successfully.';
  static const String disabledSuccessfully = 'Disabled successfully.';
  static const String settingsSaved = 'Settings saved successfully.';
  static const String changesSaved = 'Your changes have been saved.';
}
