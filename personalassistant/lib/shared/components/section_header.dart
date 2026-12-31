
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';

/// Reusable section heading used throughout Kutty.
///
/// Examples:
/// - Recent Activity
/// - Installed Applications
/// - Your Routines
/// - Quick Actions
/// - Recent Notes
///
/// Supports:
/// - Title
/// - Optional subtitle
/// - Optional leading icon
/// - Optional trailing action
/// - Optional custom trailing widget
/// - Custom spacing and colours
/// - Compact layout
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.actionLabel,
    this.onActionTap,
    this.iconColor,
    this.titleColor,
    this.subtitleColor,
    this.padding = EdgeInsets.zero,
    this.bottomSpacing = 14,
    this.iconSize = 20,
    this.compact = false,
    this.showIconBackground = false,
    this.iconBackgroundColor,
    this.actionColor,
    this.maxTitleLines = 1,
    this.alignment = CrossAxisAlignment.center,
  }) : assert(
  trailing == null || actionLabel == null,
  'Use either trailing or actionLabel, not both.',
  ),
        assert(
        actionLabel == null || onActionTap != null,
        'onActionTap is required when actionLabel is provided.',
        );

  /// Main section title.
  final String title;

  /// Optional description below the title.
  final String? subtitle;

  /// Optional leading icon.
  final IconData? icon;

  /// Custom trailing widget.
  ///
  /// Example: a filter button, dropdown or badge.
  final Widget? trailing;

  /// Text action such as "See all".
  final String? actionLabel;

  /// Callback for the text action.
  final VoidCallback? onActionTap;

  /// Leading icon colour.
  final Color? iconColor;

  /// Title colour.
  final Color? titleColor;

  /// Subtitle colour.
  final Color? subtitleColor;

  /// Trailing action colour.
  final Color? actionColor;

  /// Outer padding.
  final EdgeInsetsGeometry padding;

  /// Space below the heading.
  final double bottomSpacing;

  /// Leading icon size.
  final double iconSize;

  /// Compact heading layout.
  final bool compact;

  /// Whether to show a background behind the icon.
  final bool showIconBackground;

  /// Custom icon background colour.
  final Color? iconBackgroundColor;

  /// Maximum number of title lines.
  final int maxTitleLines;

  /// Vertical alignment of the heading.
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final effectiveTitleColor =
        titleColor ?? AppColors.textPrimary;

    final effectiveSubtitleColor =
        subtitleColor ?? AppColors.textSecondary;

    final effectiveIconColor =
        iconColor ?? AppColors.primary;

    final effectiveActionColor =
        actionColor ?? AppColors.primary;

    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: alignment == CrossAxisAlignment.center
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              if (icon != null) ...[
                _buildLeadingIcon(
                  color: effectiveIconColor,
                ),
                SizedBox(width: compact ? 8 : 10),
              ],

              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: maxTitleLines,
                      overflow: TextOverflow.ellipsis,
                      style: (compact
                          ? AppTextStyles.titleMedium
                          : AppTextStyles.titleLarge)
                          .copyWith(
                        color: effectiveTitleColor,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),

                    if (subtitle != null &&
                        subtitle!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: effectiveSubtitleColor,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (trailing != null) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: trailing!,
                  ),
                ),
              ] else if (actionLabel != null) ...[
                const SizedBox(width: 10),
                _buildAction(
                  context,
                  color: effectiveActionColor,
                ),
              ],
            ],
          ),

          if (bottomSpacing > 0)
            SizedBox(height: bottomSpacing),
        ],
      ),
    );
  }

  Widget _buildLeadingIcon({
    required Color color,
  }) {
    final iconWidget = Icon(
      icon,
      size: iconSize,
      color: color,
    );

    if (!showIconBackground) {
      return iconWidget;
    }

    return Container(
      width: compact ? 34 : 40,
      height: compact ? 34 : 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: iconBackgroundColor ??
            color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: iconWidget,
    );
  }

  Widget _buildAction(
      BuildContext context, {
        required Color color,
      }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onActionTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 4,
            vertical: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actionLabel!,
                style: AppTextStyles.labelMedium.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 3),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 12,
                color: color,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
