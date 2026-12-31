
import 'package:flutter/material.dart';

/// Central colour palette for Personal Assistant – Kutty.
///
/// Design direction:
/// - Clean white interface.
/// - Elegant purple and blue brand colours.
/// - Soft lavender surfaces.
/// - Accessible text and status colours.
/// - Consistent styling across all features.
///
/// All application colours should be defined here instead of
/// hardcoding colours inside individual screens.
abstract final class AppColors {
  AppColors._();

  // ============================================================
  // BRAND COLORS
  // ============================================================

  static const Color primary = Color(0xFF7657E8);
  static const Color primaryLight = Color(0xFF967FF0);
  static const Color primaryDark = Color(0xFF5636C5);

  static const Color secondary = Color(0xFF4D83E8);
  static const Color secondaryLight = Color(0xFF78A5F2);
  static const Color secondaryDark = Color(0xFF315FC1);

  static const Color accent = Color(0xFF9B78F5);
  static const Color accentLight = Color(0xFFC4B2FA);

  // ============================================================
  // GRADIENT COLORS
  // ============================================================

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      primary,
      secondary,
    ],
  );

  static const LinearGradient assistantGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF7657E8),
      Color(0xFF8A6BEF),
      Color(0xFF4D83E8),
    ],
  );

  static const LinearGradient softGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFF3EFFF),
      Color(0xFFEDF3FF),
    ],
  );

  // ============================================================
  // BACKGROUND COLORS
  // ============================================================

  static const Color background = Color(0xFFF8F9FD);
  static const Color scaffoldBackground = Color(0xFFF8F9FD);

  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceLight = Color(0xFFFCFBFF);
  static const Color surfaceVariant = Color(0xFFF3F0FF);

  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color inputBackground = Color(0xFFF7F6FC);

  static const Color lavenderBackground = Color(0xFFF2EEFF);
  static const Color blueBackground = Color(0xFFEEF4FF);

  // ============================================================
  // TEXT COLORS
  // ============================================================

  static const Color textPrimary = Color(0xFF25213A);
  static const Color textSecondary = Color(0xFF77738A);
  static const Color textTertiary = Color(0xFFA5A1B3);

  static const Color textDisabled = Color(0xFFC5C2CF);
  static const Color textHint = Color(0xFFA09BAD);

  static const Color textOnPrimary = Color(0xFFFFFFFF);
  static const Color textOnSecondary = Color(0xFFFFFFFF);
  static const Color textOnDark = Color(0xFFFFFFFF);

  // ============================================================
  // BORDER AND DIVIDER COLORS
  // ============================================================

  static const Color border = Color(0xFFE9E6F1);
  static const Color borderLight = Color(0xFFF0EEF5);
  static const Color borderDark = Color(0xFFD8D3E5);

  static const Color divider = Color(0xFFEEEAF5);

  static const Color focusedBorder = primary;
  static const Color errorBorder = Color(0xFFE05260);

  // ============================================================
  // STATUS COLORS
  // ============================================================

  // Success.
  static const Color success = Color(0xFF20A875);
  static const Color successLight = Color(0xFFE5F7EF);
  static const Color successDark = Color(0xFF137A52);

  // Error.
  static const Color error = Color(0xFFE05260);
  static const Color errorLight = Color(0xFFFFECEE);
  static const Color errorDark = Color(0xFFBD3040);

  // Warning.
  static const Color warning = Color(0xFFE8A23A);
  static const Color warningLight = Color(0xFFFFF5E5);
  static const Color warningDark = Color(0xFFAD701B);

  // Information.
  static const Color info = Color(0xFF4285D4);
  static const Color infoLight = Color(0xFFEAF3FF);
  static const Color infoDark = Color(0xFF285FA3);

  // ============================================================
  // NETWORK STATUS COLORS
  // ============================================================

  static const Color online = Color(0xFF20A875);
  static const Color offline = Color(0xFFE05260);
  static const Color noInternet = Color(0xFFE8A23A);
  static const Color networkUnknown = Color(0xFF9B97A8);

  // ============================================================
  // ASSISTANT AND VOICE COLORS
  // ============================================================

  static const Color assistantPrimary = Color(0xFF7657E8);
  static const Color assistantSecondary = Color(0xFF4D83E8);

  static const Color listening = Color(0xFF7657E8);
  static const Color processing = Color(0xFF4285D4);
  static const Color speaking = Color(0xFF20A875);
  static const Color idle = Color(0xFF9B97A8);

  static const Color voiceWave = Color(0xFF967FF0);
  static const Color voiceWaveBackground = Color(0xFFF1EDFF);

  static const Color microphoneBackground = Color(0xFFEFEAFF);

  // ============================================================
  // APP ACCESS STATUS COLORS
  // ============================================================

  static const Color accessAllowed = Color(0xFF20A875);
  static const Color accessBlocked = Color(0xFFE05260);
  static const Color accessPending = Color(0xFFE8A23A);
  static const Color accessRestricted = Color(0xFF77738A);

  static const Color allowedBackground = Color(0xFFE5F7EF);
  static const Color blockedBackground = Color(0xFFFFECEE);
  static const Color pendingBackground = Color(0xFFFFF5E5);

  // ============================================================
  // PERMISSION STATUS COLORS
  // ============================================================

  static const Color permissionGranted = Color(0xFF20A875);
  static const Color permissionDenied = Color(0xFFE05260);
  static const Color permissionRequired = Color(0xFFE8A23A);
  static const Color permissionRestricted = Color(0xFF77738A);

  // ============================================================
  // ROUTINE AND TASK COLORS
  // ============================================================

  static const Color routineMorning = Color(0xFFFFB74D);
  static const Color routineAfternoon = Color(0xFF4D83E8);
  static const Color routineEvening = Color(0xFF967FF0);
  static const Color routineNight = Color(0xFF4D527F);

  static const Color taskCompleted = Color(0xFF20A875);
  static const Color taskPending = Color(0xFFE8A23A);
  static const Color taskOverdue = Color(0xFFE05260);

  // ============================================================
  // ORGANIZER COLORS
  // ============================================================

  static const Color notesColor = Color(0xFF967FF0);
  static const Color todoColor = Color(0xFF4D83E8);
  static const Color reminderColor = Color(0xFFE8A23A);
  static const Color alarmColor = Color(0xFFE05260);
  static const Color timerColor = Color(0xFF20A875);

  // ============================================================
  // COMMUNICATION COLORS
  // ============================================================

  static const Color callColor = Color(0xFF20A875);
  static const Color messageColor = Color(0xFF4D83E8);
  static const Color whatsappColor = Color(0xFF25D366);
  static const Color contactColor = Color(0xFF967FF0);

  // ============================================================
  // DEVICE CONTROL COLORS
  // ============================================================

  static const Color bluetoothColor = Color(0xFF4285D4);
  static const Color wifiColor = Color(0xFF7657E8);
  static const Color flashlightColor = Color(0xFFE8A23A);
  static const Color soundColor = Color(0xFF20A875);
  static const Color doNotDisturbColor = Color(0xFF77738A);

  // ============================================================
  // HISTORY COLORS
  // ============================================================

  static const Color historySuccess = Color(0xFF20A875);
  static const Color historyFailed = Color(0xFFE05260);
  static const Color historyWarning = Color(0xFFE8A23A);
  static const Color historyInfo = Color(0xFF4285D4);

  // ============================================================
  // NAVIGATION BAR COLORS
  // ============================================================

  static const Color navigationBackground = Color(0xFFFFFFFF);
  static const Color navigationSelected = primary;
  static const Color navigationUnselected = Color(0xFF9692A6);
  static const Color navigationIndicator = Color(0xFFF0EBFF);

  // ============================================================
  // OVERLAY AND SHADOW COLORS
  // ============================================================

  static const Color overlay = Color(0x66000000);
  static const Color lightOverlay = Color(0x1A000000);

  static const Color shadow = Color(0x140F0B24);
  static const Color cardShadow = Color(0x0D25213A);

  // ============================================================
  // DARK THEME COLORS
  // ============================================================

  /// Reserved dark palette for future theme support.
  /// The application initially uses the light theme.
  static const Color darkBackground = Color(0xFF141321);
  static const Color darkSurface = Color(0xFF201E30);
  static const Color darkSurfaceVariant = Color(0xFF2B2840);

  static const Color darkTextPrimary = Color(0xFFF5F3FC);
  static const Color darkTextSecondary = Color(0xFFB7B2C9);
  static const Color darkTextTertiary = Color(0xFF88839A);

  static const Color darkBorder = Color(0xFF39354D);
  static const Color darkDivider = Color(0xFF343047);

  // ============================================================
  // COMMON MATERIAL COLOR SCHEMES
  // ============================================================

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: primary,
    onPrimary: textOnPrimary,
    primaryContainer: lavenderBackground,
    onPrimaryContainer: primaryDark,
    secondary: secondary,
    onSecondary: textOnSecondary,
    secondaryContainer: blueBackground,
    onSecondaryContainer: secondaryDark,
    tertiary: accent,
    onTertiary: textOnPrimary,
    tertiaryContainer: accentLight,
    onTertiaryContainer: primaryDark,
    error: error,
    onError: textOnPrimary,
    errorContainer: errorLight,
    onErrorContainer: errorDark,
    surface: surface,
    onSurface: textPrimary,
    onSurfaceVariant: textSecondary,
    outline: border,
    outlineVariant: borderLight,
    shadow: shadow,
    scrim: overlay,
    inverseSurface: darkSurface,
    onInverseSurface: darkTextPrimary,
    inversePrimary: primaryLight,
    surfaceTint: primary,
  );

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: primaryLight,
    onPrimary: darkBackground,
    primaryContainer: primaryDark,
    onPrimaryContainer: textOnPrimary,
    secondary: secondaryLight,
    onSecondary: darkBackground,
    secondaryContainer: secondaryDark,
    onSecondaryContainer: textOnPrimary,
    tertiary: accentLight,
    onTertiary: darkBackground,
    tertiaryContainer: primaryDark,
    onTertiaryContainer: textOnPrimary,
    error: Color(0xFFFF707A),
    onError: darkBackground,
    errorContainer: Color(0xFF702D38),
    onErrorContainer: Color(0xFFFFDADD),
    surface: darkSurface,
    onSurface: darkTextPrimary,
    onSurfaceVariant: darkTextSecondary,
    outline: darkBorder,
    outlineVariant: darkDivider,
    shadow: const Color(0x66000000),
    scrim: overlay,
    inverseSurface: surface,
    onInverseSurface: textPrimary,
    inversePrimary: primaryDark,
    surfaceTint: primaryLight,
  );
}
