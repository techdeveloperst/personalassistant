
import 'package:flutter/foundation.dart';

/// Platform utilities for Personal Assistant - Kutty.
///
/// Responsibilities:
/// - Detect the current runtime platform.
/// - Identify Android and other supported platforms.
/// - Guard Android-only functionality.
/// - Provide platform-specific display information.
/// - Identify debug and release builds.
/// - Keep platform checks consistent across the app.
///
/// IMPORTANT:
/// Platform detection does not confirm that a device supports a particular
/// Android feature. Always check the relevant permission, API availability
/// and native service capability before executing an action.
abstract final class PlatformUtils {
  PlatformUtils._();

  // ---------------------------------------------------------------------------
  // PLATFORM DETECTION
  // ---------------------------------------------------------------------------

  /// Returns true when running in a web browser.
  static bool get isWeb => kIsWeb;

  /// Returns the current Flutter target platform.
  ///
  /// On web, this represents the browser's target platform and does not
  /// mean the application is running as a native app on that platform.
  static TargetPlatform get targetPlatform => defaultTargetPlatform;

  /// Returns true when running as a native Android application.
  static bool get isAndroid => !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  /// Returns true when running as a native iOS application.
  static bool get isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Returns true when running on Windows.
  static bool get isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  /// Returns true when running on macOS.
  static bool get isMacOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  /// Returns true when running on Linux.
  static bool get isLinux =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  /// Returns true when running on a desktop platform.
  static bool get isDesktop => isWindows || isMacOS || isLinux;

  /// Returns true when running on a mobile platform.
  static bool get isMobile => isAndroid || isIOS;

  // ---------------------------------------------------------------------------
  // PLATFORM NAME
  // ---------------------------------------------------------------------------

  /// Returns a readable platform name.
  static String get platformName {
    if (isWeb) return 'Web';

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Android';
      case TargetPlatform.iOS:
        return 'iOS';
      case TargetPlatform.windows:
        return 'Windows';
      case TargetPlatform.macOS:
        return 'macOS';
      case TargetPlatform.linux:
        return 'Linux';
      case TargetPlatform.fuchsia:
        return 'Fuchsia';
    }
  }

  /// Returns a readable device environment description.
  static String get environmentName {
    if (isWeb) return 'Web application';
    if (isAndroid) return 'Android application';
    if (isIOS) return 'iOS application';
    if (isWindows) return 'Windows application';
    if (isMacOS) return 'macOS application';
    if (isLinux) return 'Linux application';

    return 'Unsupported platform';
  }

  // ---------------------------------------------------------------------------
  // BUILD ENVIRONMENT
  // ---------------------------------------------------------------------------

  /// Returns true when running in debug mode.
  static bool get isDebug => kDebugMode;

  /// Returns true when running in profile mode.
  static bool get isProfile => kProfileMode;

  /// Returns true when running in release mode.
  static bool get isRelease => kReleaseMode;

  /// Returns true when assertions are enabled.
  static bool get isAssertionsEnabled => kDebugMode;

  // ---------------------------------------------------------------------------
  // FEATURE PLATFORM SUPPORT
  // ---------------------------------------------------------------------------

  /// Kutty's primary native platform is Android.
  static bool get supportsNativeAndroidFeatures => isAndroid;

  /// Checks whether Android native voice services can be invoked.
  ///
  /// This only checks the platform. Microphone permission, service state,
  /// speech engine availability and Android restrictions must be checked
  /// separately.
  static bool get supportsAndroidVoiceFeatures => isAndroid;

  /// Checks whether Android package discovery can be invoked.
  ///
  /// Package visibility declarations and user-approved app access are
  /// checked separately by the native implementation.
  static bool get supportsInstalledAppDiscovery => isAndroid;

  /// Checks whether Android notification-listener integration can be used.
  ///
  /// The user must still explicitly enable Notification Access in Settings.
  static bool get supportsNotificationListener => isAndroid;

  /// Checks whether Android device-control integration can be invoked.
  ///
  /// Individual actions may be restricted by Android or device manufacturer.
  static bool get supportsDeviceControls => isAndroid;

  /// Checks whether Android alarm scheduling integration can be invoked.
  ///
  /// Exact-alarm access and notification permissions must be checked
  /// separately where applicable.
  static bool get supportsAndroidAlarmScheduling => isAndroid;

  /// Checks whether Android foreground-service integration can be invoked.
  ///
  /// Service permissions, notification permission and background execution
  /// restrictions must be checked separately.
  static bool get supportsForegroundVoiceService => isAndroid;

  // ---------------------------------------------------------------------------
  // PLATFORM GUARDS
  // ---------------------------------------------------------------------------

  /// Throws UnsupportedError when the current runtime is not Android.
  ///
  /// Use before directly calling an Android-only implementation.
  static void requireAndroid([String? featureName]) {
    if (!isAndroid) {
      throw UnsupportedError(
        '${featureName ?? 'This feature'} is available only on Android.',
      );
    }
  }

  /// Throws UnsupportedError when the current runtime is not mobile.
  static void requireMobile([String? featureName]) {
    if (!isMobile) {
      throw UnsupportedError(
        '${featureName ?? 'This feature'} is available only on mobile.',
      );
    }
  }

  /// Throws UnsupportedError when the current runtime is not desktop.
  static void requireDesktop([String? featureName]) {
    if (!isDesktop) {
      throw UnsupportedError(
        '${featureName ?? 'This feature'} is available only on desktop.',
      );
    }
  }

  /// Returns true if an Android-only operation may be attempted.
  ///
  /// This does not mean that the Android OS will grant the operation.
  static bool canAttemptAndroidFeature() => isAndroid;

  // ---------------------------------------------------------------------------
  // PLATFORM-SPECIFIC MESSAGES
  // ---------------------------------------------------------------------------

  /// Returns a user-friendly unsupported-feature message.
  static String unsupportedMessage(String featureName) {
    if (featureName.trim().isEmpty) {
      return 'This feature is not supported on this platform.';
    }

    return '$featureName is not supported on $platformName.';
  }

  /// Returns a message for Android-only features.
  static String androidOnlyMessage(String featureName) {
    return '$featureName is available only in the Android version of Kutty.';
  }

  /// Returns a general platform status.
  static String get platformStatus {
    if (isAndroid) {
      return 'Kutty is running on Android.';
    }

    if (isWeb) {
      return 'Kutty is running in a web environment.';
    }

    return 'Kutty is running on $platformName. Some Android features are unavailable.';
  }

  // ---------------------------------------------------------------------------
  // FEATURE AVAILABILITY SUMMARY
  // ---------------------------------------------------------------------------

  /// Returns a simple platform capability map.
  ///
  /// These are platform-level possibilities, not permission grants.
  static Map<String, bool> get platformCapabilities {
    return {
      'native_android_features': supportsNativeAndroidFeatures,
      'voice_features': supportsAndroidVoiceFeatures,
      'installed_app_discovery': supportsInstalledAppDiscovery,
      'notification_listener': supportsNotificationListener,
      'device_controls': supportsDeviceControls,
      'alarm_scheduling': supportsAndroidAlarmScheduling,
      'foreground_voice_service': supportsForegroundVoiceService,
      'mobile_platform': isMobile,
      'desktop_platform': isDesktop,
      'web_platform': isWeb,
    };
  }

  /// Returns true if the app is running in a supported native environment.
  ///
  /// This project is primarily designed for native Android.
  static bool get isSupportedNativePlatform => isAndroid;

  // ---------------------------------------------------------------------------
  // DIAGNOSTIC INFORMATION
  // ---------------------------------------------------------------------------

  /// Returns non-sensitive platform information for diagnostics.
  ///
  /// Does not include device identifiers, account information or location.
  static Map<String, Object> get diagnosticInfo {
    return {
      'platform': platformName,
      'environment': environmentName,
      'is_web': isWeb,
      'is_android': isAndroid,
      'is_ios': isIOS,
      'is_desktop': isDesktop,
      'is_mobile': isMobile,
      'is_debug': isDebug,
      'is_profile': isProfile,
      'is_release': isRelease,
      'supports_native_android_features': supportsNativeAndroidFeatures,
    };
  }
}
