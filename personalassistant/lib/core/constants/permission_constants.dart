// lib/core/constants/permission_constants.dart

/// Permission constants for Personal Assistant – Kutty.
///
/// This file contains constants and logical permission mappings only.
/// It does not request, check, or store permissions.
///
/// Actual permission handling belongs in:
/// - PermissionService (Flutter)
/// - BackgroundPermissionManager (Android)
/// - The relevant native Kotlin managers
///
/// Important distinctions:
/// 1. Android runtime permission: requested through Android's permission API.
/// 2. Android special access: enabled by the user in Android Settings.
/// 3. Manifest permission: declared in AndroidManifest.xml.
/// 4. Kutty feature consent: stored locally for the current Kutty user.
/// 5. Approved-app access: stored separately in the app-access system.
///
/// Granting one type of access does not automatically grant the others.

abstract final class PermissionConstants {
  static const String permissionServiceName = 'KuttyPermissionService';

  // Permission status values returned by PermissionService.
  static const String permissionStatusGranted = 'granted';
  static const String permissionStatusDenied = 'denied';
  static const String permissionStatusPermanentlyDenied =
      'permanently_denied';
  static const String permissionStatusRestricted = 'restricted';
  static const String permissionStatusLimited = 'limited';
  static const String permissionStatusNotRequested = 'not_requested';
  static const String permissionStatusUnavailable = 'unavailable';
  static const String permissionStatusRequiresSettings = 'requires_settings';
  static const String permissionStatusChecking = 'checking';
  static const String permissionStatusError = 'error';
}

// -----------------------------------------------------------------------------
// INTERNAL PERMISSION KEYS
// -----------------------------------------------------------------------------
///
/// These are Kutty's internal identifiers.
/// They are NOT Android permission strings.

abstract final class PermissionKeys {
  // Voice and sensors.
  static const String microphone = 'microphone';
  static const String camera = 'camera';

  // Contacts and communication.
  static const String contacts = 'contacts';
  static const String phone = 'phone';
  static const String callPhone = 'call_phone';
  static const String readPhoneState = 'read_phone_state';
  static const String sendSms = 'send_sms';

  // Notifications.
  static const String notifications = 'notifications';
  static const String notificationListener = 'notification_listener';

  // Bluetooth.
  static const String bluetooth = 'bluetooth';
  static const String bluetoothScan = 'bluetooth_scan';
  static const String bluetoothConnect = 'bluetooth_connect';
  static const String bluetoothAdvertise = 'bluetooth_advertise';

  // Alarms and scheduling.
  static const String exactAlarms = 'exact_alarms';
  static const String scheduleExactAlarm = 'schedule_exact_alarm';

  // Device controls.
  static const String doNotDisturb = 'do_not_disturb';
  static const String accessNotificationPolicy = 'access_notification_policy';

  // Foreground services.
  static const String foregroundService = 'foreground_service';
  static const String foregroundMicrophone = 'foreground_microphone';

  // Background behaviour.
  static const String batteryOptimization = 'battery_optimization';

  // App discovery and connectivity.
  static const String appDiscovery = 'app_discovery';
  static const String internet = 'internet';
  static const String networkState = 'network_state';
  static const String nearbyDevices = 'nearby_devices';
}

// -----------------------------------------------------------------------------
// ANDROID MANIFEST PERMISSIONS
// -----------------------------------------------------------------------------
///
/// These values may be declared in AndroidManifest.xml when the corresponding
/// feature is implemented.
///
/// Do not add every permission automatically. Declare only permissions that
/// are justified by the app's actual features and Google Play requirements.
///
/// Some permissions below are normal manifest permissions, some are runtime
/// permissions, and some are special-access permissions. Their presence here
/// does not mean they should all be requested at runtime.

abstract final class AndroidPermissions {
  // Internet and network.
  static const String internet = 'android.permission.INTERNET';
  static const String accessNetworkState =
      'android.permission.ACCESS_NETWORK_STATE';

  // Microphone and foreground services.
  static const String recordAudio = 'android.permission.RECORD_AUDIO';
  static const String foregroundService =
      'android.permission.FOREGROUND_SERVICE';
  static const String foregroundServiceMicrophone =
      'android.permission.FOREGROUND_SERVICE_MICROPHONE';

  // Camera and flashlight.
  static const String camera = 'android.permission.CAMERA';

  // Contacts.
  static const String readContacts = 'android.permission.READ_CONTACTS';
  static const String writeContacts = 'android.permission.WRITE_CONTACTS';

  // Phone.
  static const String callPhone = 'android.permission.CALL_PHONE';
  static const String readPhoneState =
      'android.permission.READ_PHONE_STATE';

  // SMS.
  static const String sendSms = 'android.permission.SEND_SMS';

  // Notifications.
  static const String postNotifications =
      'android.permission.POST_NOTIFICATIONS';

  // Bluetooth legacy permissions (older Android versions).
  static const String bluetooth = 'android.permission.BLUETOOTH';
  static const String bluetoothAdmin = 'android.permission.BLUETOOTH_ADMIN';

  // Bluetooth runtime permissions (Android 12 / API 31 and later).
  static const String bluetoothScan =
      'android.permission.BLUETOOTH_SCAN';
  static const String bluetoothConnect =
      'android.permission.BLUETOOTH_CONNECT';
  static const String bluetoothAdvertise =
      'android.permission.BLUETOOTH_ADVERTISE';

  // Exact alarms.
  static const String scheduleExactAlarm =
      'android.permission.SCHEDULE_EXACT_ALARM';
  static const String useExactAlarm =
      'android.permission.USE_EXACT_ALARM';

  // Package visibility.
  //
  // QUERY_ALL_PACKAGES is restricted by Google Play policy.
  // Prefer targeted <queries> declarations in AndroidManifest.xml.
  static const String queryAllPackages =
      'android.permission.QUERY_ALL_PACKAGES';

  // Battery optimisation.
  static const String requestIgnoreBatteryOptimizations =
      'android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS';
}

// -----------------------------------------------------------------------------
// SPECIAL ANDROID SETTINGS ACCESS
// -----------------------------------------------------------------------------
///
/// These are Android Settings actions, not runtime permissions.
/// The user must enable the corresponding access where Android requires it.
///
/// After returning from Settings, check the actual access state again.

abstract final class SpecialPermissionAccess {
  static const String notificationListener =
      'android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS';

  static const String notificationPolicy =
      'android.settings.NOTIFICATION_POLICY_ACCESS_SETTINGS';

  static const String exactAlarm =
      'android.settings.REQUEST_SCHEDULE_EXACT_ALARM';

  static const String applicationDetails =
      'android.settings.APPLICATION_DETAILS_SETTINGS';

  static const String ignoreBatteryOptimization =
      'android.settings.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS';

  static const String bluetoothSettings =
      'android.settings.BLUETOOTH_SETTINGS';

  static const String applicationSettings =
      'android.settings.APPLICATION_SETTINGS';

  static const String voiceInputSettings =
      'android.settings.VOICE_INPUT_SETTINGS';
}

// -----------------------------------------------------------------------------
// PERMISSION TYPES
// -----------------------------------------------------------------------------

abstract final class PermissionTypes {
  static const String runtime = 'runtime';
  static const String manifest = 'manifest';
  static const String specialAccess = 'special_access';
  static const String featureConsent = 'feature_consent';
  static const String appApproval = 'app_approval';
}

// -----------------------------------------------------------------------------
// PERMISSION GROUPS
// -----------------------------------------------------------------------------

abstract final class PermissionGroups {
  static const String voiceAssistant = 'voice_assistant';
  static const String communication = 'communication';
  static const String notifications = 'notifications';
  static const String connectivity = 'connectivity';
  static const String deviceControls = 'device_controls';
  static const String scheduling = 'scheduling';
  static const String appManagement = 'app_management';
  static const String backgroundServices = 'background_services';
  static const String privacy = 'privacy';
}

// -----------------------------------------------------------------------------
// FEATURE PERMISSION REQUIREMENTS
// -----------------------------------------------------------------------------
///
/// These are logical mappings used by PermissionService and the Permission
/// Centre UI.
///
/// The lists contain PermissionKeys, not Android manifest permission strings.
/// PermissionService must translate the keys into the correct Android checks.
///
/// Android version and device capability checks are still required.

abstract final class PermissionFeatures {
  // VOICE ASSISTANT

  static const String voiceAssistant = 'voice_assistant';

  static const List<String> voiceAssistantPermissions = [
    PermissionKeys.microphone,
  ];

  // Background wake-word listening.
  //
  // This feature also needs a correctly declared foreground service.
  // Android may restrict starting a microphone foreground service while the
  // app is in the background. A permission grant does not bypass that rule.

  static const String wakeWordListening = 'wake_word_listening';

  static const List<String> wakeWordPermissions = [
    PermissionKeys.microphone,
    PermissionKeys.foregroundService,
    PermissionKeys.foregroundMicrophone,
  ];

  // CAMERA AND FLASHLIGHT

  static const String takePhoto = 'take_photo';

  static const List<String> cameraPermissions = [
    PermissionKeys.camera,
  ];

  static const String controlFlashlight = 'control_flashlight';

  static const List<String> flashlightPermissions = [
    PermissionKeys.camera,
  ];

  // CONTACTS

  static const String searchContacts = 'search_contacts';

  static const List<String> contactsPermissions = [
    PermissionKeys.contacts,
  ];

  // CALLS

  static const String openPhoneDialer = 'open_phone_dialer';

  // ACTION_DIAL opens the phone dialer and normally does not require
  // CALL_PHONE permission.
  static const List<String> dialerPermissions = [];

  static const String makePhoneCall = 'make_phone_call';

  // Direct calling requires CALL_PHONE and a separate user confirmation.
  static const List<String> callPermissions = [
    PermissionKeys.callPhone,
  ];

  static const String readCallState = 'read_call_state';

  static const List<String> callStatePermissions = [
    PermissionKeys.readPhoneState,
  ];

  // SMS AND MESSAGING

  static const String openMessageComposer = 'open_message_composer';

  // Opening the SMS composer using an Android intent does not normally
  // require SEND_SMS.
  static const List<String> messageComposerPermissions = [];

  static const String sendDirectSms = 'send_direct_sms';

  // Direct SMS sending requires SEND_SMS and explicit user confirmation.
  // Prefer opening the system message composer when possible.
  static const List<String> directSmsPermissions = [
    PermissionKeys.sendSms,
  ];

  // NOTIFICATIONS

  static const String showNotifications = 'show_notifications';

  static const List<String> notificationPermissions = [
    PermissionKeys.notifications,
  ];

  static const String readNotifications = 'read_notifications';

  // Notification reading requires both:
  // 1. The user's separate Kutty feature consent.
  // 2. Android Notification Listener special access.
  static const List<String> readNotificationPermissions = [
    PermissionKeys.notificationListener,
  ];

  // BLUETOOTH

  static const String scanBluetoothDevices = 'scan_bluetooth_devices';

  static const List<String> bluetoothScanPermissions = [
    PermissionKeys.bluetoothScan,
  ];

  static const String connectBluetoothDevice = 'connect_bluetooth_device';

  static const List<String> bluetoothConnectPermissions = [
    PermissionKeys.bluetoothConnect,
  ];

  static const String advertiseBluetooth = 'advertise_bluetooth';

  static const List<String> bluetoothAdvertisePermissions = [
    PermissionKeys.bluetoothAdvertise,
  ];

  // ALARMS AND REMINDERS

  static const String scheduleReminder = 'schedule_reminder';

  // Notifications are needed to display reminder notifications on Android 13+
  // when notification permission is denied.
  static const List<String> reminderPermissions = [
    PermissionKeys.notifications,
  ];

  static const String scheduleExactAlarm = 'schedule_exact_alarm';

  static const List<String> exactAlarmPermissions = [
    PermissionKeys.exactAlarms,
  ];

  // DO NOT DISTURB

  static const String controlDoNotDisturb = 'control_do_not_disturb';

  static const List<String> doNotDisturbPermissions = [
    PermissionKeys.doNotDisturb,
  ];

  // APP DISCOVERY AND ACCESS

  static const String discoverInstalledApps = 'discover_installed_apps';

  // App discovery is controlled by Android package visibility rules.
  // Do not automatically request QUERY_ALL_PACKAGES.
  static const List<String> installedAppsPermissions = [];

  static const String launchApprovedApps = 'launch_approved_apps';

  // Launching an app does not normally require a runtime permission.
  // Kutty must still check the current user's app approval and launch
  // capability before executing the action.
  static const List<String> launchAppPermissions = [];

  static const String openApprovedAppContent =
      'open_approved_app_content';

  static const List<String> openAppContentPermissions = [];

  static const String useApprovedAppIntents = 'use_approved_app_intents';

  static const List<String> supportedAppIntentPermissions = [];

  // ONLINE AND OFFLINE FEATURES

  static const String onlineFeatures = 'online_features';

  // INTERNET and ACCESS_NETWORK_STATE are manifest permissions.
  // They are not runtime permissions.
  static const List<String> onlineFeaturePermissions = [];

  static const String offlineNotes = 'offline_notes';

  static const List<String> offlineNotesPermissions = [];

  static const String offlineTasks = 'offline_tasks';

  static const List<String> offlineTaskPermissions = [];

  static const String offlineCommands = 'offline_commands';

  static const List<String> offlineCommandPermissions = [];

  // BACKGROUND OPERATION

  static const String backgroundVoiceService = 'background_voice_service';

  static const List<String> backgroundVoicePermissions = [
    PermissionKeys.microphone,
    PermissionKeys.foregroundService,
    PermissionKeys.foregroundMicrophone,
  ];

  static const String batteryOptimizationExemption =
      'battery_optimization_exemption';

  static const List<String> batteryOptimizationPermissions = [
    PermissionKeys.batteryOptimization,
  ];
}

// -----------------------------------------------------------------------------
// PERMISSION DISPLAY NAMES
// -----------------------------------------------------------------------------

abstract final class PermissionDisplayNames {
  static const String microphone = 'Microphone';
  static const String camera = 'Camera';
  static const String contacts = 'Contacts';
  static const String phone = 'Phone';
  static const String notifications = 'Notifications';
  static const String notificationListener = 'Notification Access';
  static const String bluetooth = 'Bluetooth';
  static const String bluetoothScan = 'Bluetooth Scan';
  static const String bluetoothConnect = 'Bluetooth Connect';
  static const String exactAlarms = 'Exact Alarms';
  static const String doNotDisturb = 'Do Not Disturb Access';
  static const String batteryOptimization = 'Battery Optimization';
  static const String backgroundService = 'Background Voice Service';
  static const String internet = 'Internet Access';
  static const String installedApps = 'Installed Apps Access';
  static const String directSms = 'Send SMS';
}

// -----------------------------------------------------------------------------
// PERMISSION EXPLANATIONS
// -----------------------------------------------------------------------------

abstract final class PermissionReasons {
  static const String microphone =
      'Kutty needs microphone access to listen to your voice commands.';

  static const String camera =
      'Camera access is needed when you ask Kutty to take a photo or use the flashlight.';

  static const String contacts =
      'Contacts access allows Kutty to find the contact you request.';

  static const String phone =
      'Phone access is needed for supported direct calling features.';

  static const String directSms =
      'SMS permission is needed only if you choose to let Kutty send an SMS directly.';

  static const String notifications =
      'Notification permission allows Kutty to display reminders and alerts.';

  static const String notificationListener =
      'Notification access allows Kutty to read supported device notifications after you enable this access in Android Settings.';

  static const String bluetooth =
      'Bluetooth access is needed to discover or connect to supported Bluetooth devices.';

  static const String bluetoothScan =
      'Bluetooth scan access allows Kutty to discover nearby Bluetooth devices.';

  static const String bluetoothConnect =
      'Bluetooth connect access allows Kutty to communicate with supported paired devices.';

  static const String exactAlarms =
      'Exact alarm access allows Kutty to schedule alarms at precise times when Android requires this access.';

  static const String doNotDisturb =
      'Do Not Disturb access is needed to change supported notification policy settings.';

  static const String batteryOptimization =
      'Battery optimisation settings may affect background listening reliability. This access is optional and does not guarantee background execution.';

  static const String backgroundService =
      'A microphone foreground service is needed for supported background voice listening. Android may still restrict when it can start.';

  static const String internet =
      'Internet access is needed only for features that require online services. Local notes and other offline features can work without it.';

  static const String installedApps =
      'App visibility allows Kutty to discover installed applications that Android makes visible to it.';

  static const String approvedApps =
      'You must approve an app in Kutty before the assistant can use its supported features.';
}

// -----------------------------------------------------------------------------
// PERMISSION ERROR MESSAGES
// -----------------------------------------------------------------------------

abstract final class PermissionErrors {
  static const String permissionRequired =
      'This feature requires additional permission.';

  static const String permissionDenied =
      'Permission was denied.';

  static const String permissionPermanentlyDenied =
      'Permission was permanently denied. Open Android settings to enable it.';

  static const String permissionRestricted =
      'This permission is restricted on this device.';

  static const String permissionUnavailable =
      'This permission is not available on this device.';

  static const String permissionCheckFailed =
      'Unable to check permission status.';

  static const String permissionRequestFailed =
      'Unable to request permission.';

  static const String settingsOpenFailed =
      'Unable to open Android settings.';

  static const String featurePermissionMissing =
      'The required permission has not been granted.';

  static const String specialAccessRequired =
      'Please enable the required access in Android settings.';

  static const String userMustConfirm =
      'Please confirm this action before continuing.';

  static const String appNotApproved =
      'This app has not been approved for use with Kutty.';

  static const String capabilityNotApproved =
      'You have not enabled this capability for the selected app.';

  static const String appNotInstalled =
      'The selected app is not installed or is not visible to Kutty.';

  static const String featureNotSupported =
      'This feature is not supported on this device.';

  static const String androidRestriction =
      'Android does not allow this action in the current app state.';

  static const String offlineInternetRequired =
      'Please turn on the internet to use this feature.';
}

// -----------------------------------------------------------------------------
// SECURITY POLICIES
// -----------------------------------------------------------------------------

abstract final class PermissionSecurity {
  /// Block protected operations when required Android access is missing.
  static const bool blockActionWithoutPermission = true;

  /// Explain the purpose before requesting sensitive permissions.
  static const bool explainBeforeRequest = true;

  /// Avoid repeatedly requesting permissions after permanent denial.
  static const bool avoidRepeatedDeniedRequests = true;

  /// Unknown permission requests must not be automatically approved.
  static const bool denyUnknownPermissions = true;

  /// Enforce the user's installed-app approval rules.
  static const bool enforceAppAccessRules = true;

  /// Require separate approval for each app capability.
  static const bool enforcePerCapabilityApproval = true;

  /// Sensitive actions require a separate confirmation step.
  static const bool requireSensitiveActionConfirmation = true;

  /// Notification reading requires separate feature consent and Android
  /// notification-listener access.
  static const bool requireNotificationReadingConsent = true;

  /// Never use Accessibility Services as a hidden permission bypass.
  static const bool prohibitStealthAccessibilityAutomation = true;

  /// Android permission grants do not automatically mean that every local
  /// Kutty user has approved the corresponding feature.
  static const bool requirePerUserFeatureConsent = true;

  /// An app-level approval does not automatically approve every capability.
  static const bool denyUnapprovedAppCapabilities = true;

  /// Recheck Android permissions and app approval before protected actions.
  static const bool recheckBeforeExecution = true;
}

// -----------------------------------------------------------------------------
// PERMISSION REQUEST BEHAVIOUR
// -----------------------------------------------------------------------------

abstract final class PermissionRequestRules {
  /// Request permissions only when the associated feature is first used.
  static const bool requestOnFeatureUse = true;

  /// Do not request every permission during onboarding or app startup.
  static const bool requestAllAtStartup = false;

  /// Recheck permissions before executing protected operations.
  static const bool recheckBeforeAction = true;

  /// Allow unrelated features to work when a permission is denied.
  static const bool allowUnrelatedFeatures = true;

  /// Recheck settings-based access after returning from Android Settings.
  static const bool recheckAfterSettingsReturn = true;

  /// Do not treat a manifest declaration as proof of runtime permission.
  static const bool verifyRuntimeGrant = true;

  /// Do not treat app approval as proof of Android permission.
  static const bool verifyAndroidAccessSeparately = true;

  /// Do not treat Android permission as proof of app approval.
  static const bool verifyAppApprovalSeparately = true;
}

// -----------------------------------------------------------------------------
// ANDROID VERSION REFERENCES
// -----------------------------------------------------------------------------

abstract final class PermissionAndroidVersions {
  /// Android 6.0: runtime permission model.
  static const int runtimePermissions = 23;

  /// Android 8.0: notification channels and background execution limits.
  static const int notificationChannels = 26;

  /// Android 10: background activity and storage behaviour changes.
  static const int android10 = 29;

  /// Android 11: package visibility changes.
  static const int android11 = 30;

  /// Android 12: Bluetooth runtime permissions.
  static const int bluetoothRuntimePermissions = 31;

  /// Android 12: exact alarm special-access behaviour.
  static const int exactAlarmSpecialAccess = 31;

  /// Android 13: notification runtime permission.
  static const int notificationRuntimePermission = 33;

  /// Android 14: foreground service types and microphone FGS permission.
  static const int foregroundServiceTypes = 34;
}

// -----------------------------------------------------------------------------
// PERMISSION CENTRE FILTERS
// -----------------------------------------------------------------------------

abstract final class PermissionFilters {
  static const String all = 'all';
  static const String granted = 'granted';
  static const String denied = 'denied';
  static const String required = 'required';
  static const String optional = 'optional';
  static const String specialAccess = 'special_access';
  static const String notAvailable = 'not_available';
  static const String notRequested = 'not_requested';
}

// -----------------------------------------------------------------------------
// LOCAL USER FEATURE CONSENT KEYS
// -----------------------------------------------------------------------------
///
/// These keys represent the current local user's consent to use Kutty features.
///
/// Store consent in the local database, associated with the local user.
/// Do not use these keys as a replacement for Android permission checks.
///
/// App-level consent is also separate from the Approved Apps / App Access
/// Manager. Each installed app and each capability must be approved separately.

abstract final class PermissionConsentKeys {
  static const String microphoneConsent = 'microphone_consent';
  static const String cameraConsent = 'camera_consent';
  static const String contactsConsent = 'contacts_consent';
  static const String callingConsent = 'calling_consent';
  static const String directSmsConsent = 'direct_sms_consent';

  static const String notificationDisplayConsent =
      'notification_display_consent';

  static const String notificationReadingConsent =
      'notification_reading_consent';

  static const String bluetoothConsent = 'bluetooth_consent';

  static const String backgroundListeningConsent =
      'background_listening_consent';

  static const String exactAlarmConsent = 'exact_alarm_consent';
  static const String doNotDisturbConsent = 'do_not_disturb_consent';

  static const String onlineFeaturesConsent = 'online_features_consent';
}


// -----------------------------------------------------------------------------
// PERMISSION CENTRE CATALOG IDS
// -----------------------------------------------------------------------------

/// Stable IDs used by AppPermissionModel records in the local Permission Centre
/// catalog. These are deliberately separate from PermissionKeys:
///
/// - PermissionKeys identify logical requirements used by feature mappings.
/// - PermissionCatalogIds identify persisted Permission Centre records.
///
/// Keep these values synchronized with AppPermissionIds in
/// features/app_access/models/app_permission_model.dart. Do not use Android
/// manifest permission strings as database IDs.
abstract final class PermissionCatalogIds {
  static const String microphone = 'microphone';
  static const String contacts = 'contacts';
  static const String phone = 'phone';
  static const String callPhone = 'call_phone';
  static const String sendSms = 'send_sms';
  static const String notificationListener = 'notification_listener';
  static const String exactAlarm = 'exact_alarm';
  static const String batteryOptimization = 'battery_optimization';
  static const String bluetoothConnect = 'bluetooth_connect';
  static const String bluetoothScan = 'bluetooth_scan';
  static const String camera = 'camera';
  static const String readCalendar = 'read_calendar';
  static const String writeCalendar = 'write_calendar';
  static const String postNotifications = 'post_notifications';
  static const String foregroundServiceMicrophone =
      'foreground_service_microphone';
  static const String doNotDisturbAccess = 'do_not_disturb_access';
}
