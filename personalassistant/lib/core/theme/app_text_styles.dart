
import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Central typography system for Personal Assistant – Kutty.
///
/// All application text styles should be maintained here.
///
/// Design principles:
/// - Clean and modern typography.
/// - Clear visual hierarchy.
/// - Comfortable reading experience.
/// - Consistent font weights and spacing.
/// - Compatibility with Flutter Material 3.
///
/// Font family:
/// Uses the platform's default font for reliable rendering.
/// This avoids requiring an additional font dependency.
abstract final class AppTextStyles {
  AppTextStyles._();

  // ============================================================
  // FONT FAMILY
  // ============================================================

  static const String? fontFamily = null;

  // ============================================================
  // FONT WEIGHTS
  // ============================================================

  static const FontWeight light = FontWeight.w300;
  static const FontWeight regular = FontWeight.w400;
  static const FontWeight medium = FontWeight.w500;
  static const FontWeight semiBold = FontWeight.w600;
  static const FontWeight bold = FontWeight.w700;
  static const FontWeight extraBold = FontWeight.w800;

  // ============================================================
  // FONT SIZES
  // ============================================================

  static const double displayLargeSize = 36;
  static const double displayMediumSize = 32;
  static const double displaySmallSize = 28;

  static const double headlineLargeSize = 26;
  static const double headlineMediumSize = 24;
  static const double headlineSmallSize = 22;

  static const double titleLargeSize = 20;
  static const double titleMediumSize = 16;
  static const double titleSmallSize = 14;

  static const double bodyLargeSize = 16;
  static const double bodyMediumSize = 14;
  static const double bodySmallSize = 12;

  static const double labelLargeSize = 14;
  static const double labelMediumSize = 12;
  static const double labelSmallSize = 11;

  // ============================================================
  // DISPLAY STYLES
  // ============================================================

  static const TextStyle displayLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: displayLargeSize,
    fontWeight: bold,
    color: AppColors.textPrimary,
    height: 1.2,
    letterSpacing: -0.8,
  );

  static const TextStyle displayMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: displayMediumSize,
    fontWeight: bold,
    color: AppColors.textPrimary,
    height: 1.2,
    letterSpacing: -0.6,
  );

  static const TextStyle displaySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: displaySmallSize,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.25,
    letterSpacing: -0.4,
  );

  // ============================================================
  // HEADLINE STYLES
  // ============================================================

  static const TextStyle headlineLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: headlineLargeSize,
    fontWeight: bold,
    color: AppColors.textPrimary,
    height: 1.25,
    letterSpacing: -0.4,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: headlineMediumSize,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.3,
    letterSpacing: -0.3,
  );

  static const TextStyle headlineSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: headlineSmallSize,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.3,
  );

  // ============================================================
  // TITLE STYLES
  // ============================================================

  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: titleLargeSize,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.35,
  );

  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: titleMediumSize,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.4,
  );

  static const TextStyle titleSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: titleSmallSize,
    fontWeight: medium,
    color: AppColors.textPrimary,
    height: 1.4,
  );

  // ============================================================
  // BODY STYLES
  // ============================================================

  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: bodyLargeSize,
    fontWeight: regular,
    color: AppColors.textPrimary,
    height: 1.55,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: bodyMediumSize,
    fontWeight: regular,
    color: AppColors.textSecondary,
    height: 1.5,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: bodySmallSize,
    fontWeight: regular,
    color: AppColors.textSecondary,
    height: 1.45,
  );

  // ============================================================
  // LABEL STYLES
  // ============================================================

  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: labelLargeSize,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.3,
  );

  static const TextStyle labelMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: labelMediumSize,
    fontWeight: medium,
    color: AppColors.textSecondary,
    height: 1.3,
  );

  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: labelSmallSize,
    fontWeight: medium,
    color: AppColors.textTertiary,
    height: 1.3,
  );

  // ============================================================
  // COMMON SCREEN STYLES
  // ============================================================

  static const TextStyle screenTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: bold,
    color: AppColors.textPrimary,
    height: 1.3,
  );

  static const TextStyle screenSubtitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: regular,
    color: AppColors.textSecondary,
    height: 1.5,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.35,
  );

  static const TextStyle sectionSubtitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: regular,
    color: AppColors.textSecondary,
    height: 1.45,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.35,
  );

  static const TextStyle cardSubtitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: regular,
    color: AppColors.textSecondary,
    height: 1.4,
  );

  // ============================================================
  // BUTTON STYLES
  // ============================================================

  static const TextStyle buttonLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: semiBold,
    color: AppColors.textOnPrimary,
    height: 1.3,
    letterSpacing: 0.2,
  );

  static const TextStyle buttonMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: semiBold,
    color: AppColors.textOnPrimary,
    height: 1.3,
  );

  static const TextStyle buttonSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: medium,
    color: AppColors.textOnPrimary,
    height: 1.3,
  );

  static const TextStyle secondaryButton = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: semiBold,
    color: AppColors.primary,
    height: 1.3,
  );

  // ============================================================
  // INPUT FIELD STYLES
  // ============================================================

  static const TextStyle inputText = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: regular,
    color: AppColors.textPrimary,
    height: 1.4,
  );

  static const TextStyle inputLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: medium,
    color: AppColors.textPrimary,
    height: 1.3,
  );

  static const TextStyle inputHint = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: regular,
    color: AppColors.textHint,
    height: 1.4,
  );

  static const TextStyle inputError = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: regular,
    color: AppColors.error,
    height: 1.3,
  );

  // ============================================================
  // NAVIGATION STYLES
  // ============================================================

  static const TextStyle navigationSelected = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: semiBold,
    color: AppColors.navigationSelected,
    height: 1.3,
  );

  static const TextStyle navigationUnselected = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: medium,
    color: AppColors.navigationUnselected,
    height: 1.3,
  );

  // ============================================================
  // ASSISTANT AND VOICE STYLES
  // ============================================================

  static const TextStyle assistantGreeting = TextStyle(
    fontFamily: fontFamily,
    fontSize: 25,
    fontWeight: bold,
    color: AppColors.textPrimary,
    height: 1.3,
    letterSpacing: -0.4,
  );

  static const TextStyle assistantName = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: bold,
    color: AppColors.primary,
    height: 1.25,
  );

  static const TextStyle assistantMessage = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: regular,
    color: AppColors.textPrimary,
    height: 1.55,
  );

  static const TextStyle assistantStatus = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: medium,
    color: AppColors.primary,
    height: 1.4,
  );

  static const TextStyle voiceCommand = TextStyle(
    fontFamily: fontFamily,
    fontSize: 17,
    fontWeight: medium,
    color: AppColors.textPrimary,
    height: 1.5,
  );

  // ============================================================
  // STATUS AND BADGE STYLES
  // ============================================================

  static const TextStyle statusSuccess = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: semiBold,
    color: AppColors.successDark,
    height: 1.3,
  );

  static const TextStyle statusError = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: semiBold,
    color: AppColors.errorDark,
    height: 1.3,
  );

  static const TextStyle statusWarning = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: semiBold,
    color: AppColors.warningDark,
    height: 1.3,
  );

  static const TextStyle statusInfo = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: semiBold,
    color: AppColors.infoDark,
    height: 1.3,
  );

  // ============================================================
  // LIST AND DETAIL STYLES
  // ============================================================

  static const TextStyle listTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.4,
  );

  static const TextStyle listSubtitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: regular,
    color: AppColors.textSecondary,
    height: 1.4,
  );

  static const TextStyle detailTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: bold,
    color: AppColors.textPrimary,
    height: 1.3,
  );

  static const TextStyle detailBody = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: regular,
    color: AppColors.textSecondary,
    height: 1.6,
  );

  // ============================================================
  // EMPTY STATE STYLES
  // ============================================================

  static const TextStyle emptyStateTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.4,
  );

  static const TextStyle emptyStateMessage = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: regular,
    color: AppColors.textSecondary,
    height: 1.55,
  );

  // ============================================================
  // DIALOG AND BOTTOM SHEET STYLES
  // ============================================================

  static const TextStyle dialogTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 19,
    fontWeight: bold,
    color: AppColors.textPrimary,
    height: 1.35,
  );

  static const TextStyle dialogBody = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: regular,
    color: AppColors.textSecondary,
    height: 1.5,
  );

  static const TextStyle bottomSheetTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: semiBold,
    color: AppColors.textPrimary,
    height: 1.4,
  );

  // ============================================================
  // SMALL HELPER STYLES
  // ============================================================

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: regular,
    color: AppColors.textTertiary,
    height: 1.4,
  );

  static const TextStyle overline = TextStyle(
    fontFamily: fontFamily,
    fontSize: 10,
    fontWeight: semiBold,
    color: AppColors.textTertiary,
    height: 1.4,
    letterSpacing: 0.8,
  );

  static const TextStyle link = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: semiBold,
    color: AppColors.primary,
    height: 1.4,
    decoration: TextDecoration.underline,
    decorationColor: AppColors.primary,
  );

  // ============================================================
  // MATERIAL 3 TEXT THEME
  // ============================================================

  static const TextTheme textTheme = TextTheme(
    displayLarge: displayLarge,
    displayMedium: displayMedium,
    displaySmall: displaySmall,
    headlineLarge: headlineLarge,
    headlineMedium: headlineMedium,
    headlineSmall: headlineSmall,
    titleLarge: titleLarge,
    titleMedium: titleMedium,
    titleSmall: titleSmall,
    bodyLarge: bodyLarge,
    bodyMedium: bodyMedium,
    bodySmall: bodySmall,
    labelLarge: labelLarge,
    labelMedium: labelMedium,
    labelSmall: labelSmall,
  );

  // ============================================================
  // DARK MATERIAL 3 TEXT THEME
  // ============================================================

  static const TextTheme darkTextTheme = TextTheme(
    displayLarge: TextStyle(
      fontFamily: fontFamily,
      fontSize: displayLargeSize,
      fontWeight: bold,
      color: AppColors.darkTextPrimary,
      height: 1.2,
      letterSpacing: -0.8,
    ),
    displayMedium: TextStyle(
      fontFamily: fontFamily,
      fontSize: displayMediumSize,
      fontWeight: bold,
      color: AppColors.darkTextPrimary,
      height: 1.2,
      letterSpacing: -0.6,
    ),
    displaySmall: TextStyle(
      fontFamily: fontFamily,
      fontSize: displaySmallSize,
      fontWeight: semiBold,
      color: AppColors.darkTextPrimary,
      height: 1.25,
    ),
    headlineLarge: TextStyle(
      fontFamily: fontFamily,
      fontSize: headlineLargeSize,
      fontWeight: bold,
      color: AppColors.darkTextPrimary,
      height: 1.25,
    ),
    headlineMedium: TextStyle(
      fontFamily: fontFamily,
      fontSize: headlineMediumSize,
      fontWeight: semiBold,
      color: AppColors.darkTextPrimary,
      height: 1.3,
    ),
    headlineSmall: TextStyle(
      fontFamily: fontFamily,
      fontSize: headlineSmallSize,
      fontWeight: semiBold,
      color: AppColors.darkTextPrimary,
      height: 1.3,
    ),
    titleLarge: TextStyle(
      fontFamily: fontFamily,
      fontSize: titleLargeSize,
      fontWeight: semiBold,
      color: AppColors.darkTextPrimary,
      height: 1.35,
    ),
    titleMedium: TextStyle(
      fontFamily: fontFamily,
      fontSize: titleMediumSize,
      fontWeight: semiBold,
      color: AppColors.darkTextPrimary,
      height: 1.4,
    ),
    titleSmall: TextStyle(
      fontFamily: fontFamily,
      fontSize: titleSmallSize,
      fontWeight: medium,
      color: AppColors.darkTextPrimary,
      height: 1.4,
    ),
    bodyLarge: TextStyle(
      fontFamily: fontFamily,
      fontSize: bodyLargeSize,
      fontWeight: regular,
      color: AppColors.darkTextPrimary,
      height: 1.55,
    ),
    bodyMedium: TextStyle(
      fontFamily: fontFamily,
      fontSize: bodyMediumSize,
      fontWeight: regular,
      color: AppColors.darkTextSecondary,
      height: 1.5,
    ),
    bodySmall: TextStyle(
      fontFamily: fontFamily,
      fontSize: bodySmallSize,
      fontWeight: regular,
      color: AppColors.darkTextSecondary,
      height: 1.45,
    ),
    labelLarge: TextStyle(
      fontFamily: fontFamily,
      fontSize: labelLargeSize,
      fontWeight: semiBold,
      color: AppColors.darkTextPrimary,
      height: 1.3,
    ),
    labelMedium: TextStyle(
      fontFamily: fontFamily,
      fontSize: labelMediumSize,
      fontWeight: medium,
      color: AppColors.darkTextSecondary,
      height: 1.3,
    ),
    labelSmall: TextStyle(
      fontFamily: fontFamily,
      fontSize: labelSmallSize,
      fontWeight: medium,
      color: AppColors.darkTextTertiary,
      height: 1.3,
    ),
  );
}
