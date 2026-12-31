
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import 'app_button.dart';

/// Visual variants for the Kutty empty state.
enum EmptyStateVariant {
  standard,
  compact,
  illustration,
  search,
}

/// Reusable empty state widget for the Kutty application.
///
/// Designed for:
/// - Installed apps
/// - Approved apps
/// - Notes
/// - To-do items
/// - Reminders
/// - Alarms
/// - Timers
/// - Routines
/// - Custom commands
/// - Command history
/// - Search results
///
/// This widget only handles presentation.
/// Data loading, navigation and business logic belong to the parent screen.
class EmptyStateWidget extends StatelessWidget {
  const EmptyStateWidget({
    super.key,
    required this.title,
    this.description,
    this.icon = Icons.inbox_outlined,
    this.variant = EmptyStateVariant.standard,
    this.primaryActionLabel,
    this.onPrimaryAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.customIllustration,
    this.iconColor,
    this.iconBackgroundColor,
    this.titleColor,
    this.descriptionColor,
    this.padding,
    this.iconSize,
    this.showIconBackground = true,
    this.showIcon = true,
    this.isFullWidth = true,
    this.maxContentWidth = 360,
    this.primaryActionIcon,
    this.secondaryActionIcon,
    this.primaryButtonVariant = AppButtonVariant.primary,
    this.secondaryButtonVariant = AppButtonVariant.outlined,
    this.alignment = MainAxisAlignment.center,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.spacing,
    this.semanticLabel,
  }) : assert(
  primaryActionLabel == null || onPrimaryAction != null,
  'onPrimaryAction is required when primaryActionLabel is provided.',
  ),
        assert(
        secondaryActionLabel == null || onSecondaryAction != null,
        'onSecondaryAction is required when secondaryActionLabel is provided.',
        );

  /// Main heading.
  final String title;

  /// Supporting explanation.
  final String? description;

  /// Default icon.
  final IconData icon;

  /// Layout variant.
  final EmptyStateVariant variant;

  /// Optional primary action.
  final String? primaryActionLabel;

  final VoidCallback? onPrimaryAction;

  /// Optional secondary action.
  final String? secondaryActionLabel;

  final VoidCallback? onSecondaryAction;

  /// Optional custom illustration replacing the icon.
  final Widget? customIllustration;

  /// Icon foreground color.
  final Color? iconColor;

  /// Icon background color.
  final Color? iconBackgroundColor;

  /// Heading color.
  final Color? titleColor;

  /// Description color.
  final Color? descriptionColor;

  /// Outer padding.
  final EdgeInsetsGeometry? padding;

  /// Icon size.
  final double? iconSize;

  /// Whether to show the icon background.
  final bool showIconBackground;

  /// Whether to show the icon or illustration.
  final bool showIcon;

  /// Whether the widget should occupy available width.
  final bool isFullWidth;

  /// Maximum width of the content.
  final double maxContentWidth;

  final IconData? primaryActionIcon;

  final IconData? secondaryActionIcon;

  final AppButtonVariant primaryButtonVariant;

  final AppButtonVariant secondaryButtonVariant;

  final MainAxisAlignment alignment;

  final CrossAxisAlignment crossAxisAlignment;

  /// Optional custom spacing between sections.
  final double? spacing;

  /// Accessibility label.
  final String? semanticLabel;

  bool get _isCompact =>
      variant == EmptyStateVariant.compact;

  double get _resolvedIconSize {
    if (iconSize != null) return iconSize!;

    switch (variant) {
      case EmptyStateVariant.standard:
        return 42;

      case EmptyStateVariant.compact:
        return 30;

      case EmptyStateVariant.illustration:
        return 48;

      case EmptyStateVariant.search:
        return 38;
    }
  }

  double get _resolvedIconContainerSize {
    switch (variant) {
      case EmptyStateVariant.standard:
        return 92;

      case EmptyStateVariant.compact:
        return 62;

      case EmptyStateVariant.illustration:
        return 104;

      case EmptyStateVariant.search:
        return 82;
    }
  }

  EdgeInsetsGeometry get _resolvedPadding {
    if (padding != null) return padding!;

    switch (variant) {
      case EmptyStateVariant.standard:
        return const EdgeInsets.symmetric(
          horizontal: 22,
          vertical: 34,
        );

      case EmptyStateVariant.compact:
        return const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 18,
        );

      case EmptyStateVariant.illustration:
        return const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 38,
        );

      case EmptyStateVariant.search:
        return const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 28,
        );
    }
  }

  double get _spacing {
    if (spacing != null) return spacing!;

    return _isCompact ? 10 : 16;
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel ?? title,
      child: SizedBox(
        width: isFullWidth ? double.infinity : null,
        child: Padding(
          padding: _resolvedPadding,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxContentWidth,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: alignment,
                crossAxisAlignment: crossAxisAlignment,
                children: [
                  if (showIcon || customIllustration != null)
                    _buildVisual(),

                  if (showIcon || customIllustration != null)
                    SizedBox(height: _spacing),

                  _buildTitle(),

                  if (description != null &&
                      description!.trim().isNotEmpty) ...[
                    SizedBox(
                      height: _isCompact ? 5 : 8,
                    ),
                    _buildDescription(),
                  ],

                  if (_hasActions) ...[
                    SizedBox(
                      height: _isCompact ? 14 : 22,
                    ),
                    _buildActions(context),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVisual() {
    if (customIllustration != null) {
      return SizedBox(
        width: _resolvedIconContainerSize,
        height: _resolvedIconContainerSize,
        child: Center(
          child: customIllustration!,
        ),
      );
    }

    final foreground =
        iconColor ?? AppColors.primary;

    return Container(
      width: _resolvedIconContainerSize,
      height: _resolvedIconContainerSize,
      decoration: BoxDecoration(
        color: showIconBackground
            ? iconBackgroundColor ??
            AppColors.primaryLight.withValues(alpha: 0.55)
            : Colors.transparent,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(
          icon,
          size: _resolvedIconSize,
          color: foreground,
        ),
      ),
    );
  }

  Widget _buildTitle() {
    return Text(
      title,
      textAlign: TextAlign.center,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: (_isCompact
          ? AppTextStyles.titleSmall
          : AppTextStyles.titleMedium)
          .copyWith(
        color: titleColor ?? AppColors.textPrimary,
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
    );
  }

  Widget _buildDescription() {
    return Text(
      description!,
      textAlign: TextAlign.center,
      style: AppTextStyles.bodySmall.copyWith(
        color: descriptionColor ??
            AppColors.textSecondary,
        height: 1.55,
      ),
    );
  }

  bool get _hasActions =>
      primaryActionLabel != null ||
          secondaryActionLabel != null;

  Widget _buildActions(BuildContext context) {
    final hasPrimary = primaryActionLabel != null;
    final hasSecondary = secondaryActionLabel != null;

    if (hasPrimary && hasSecondary) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildPrimaryButton(),
          const SizedBox(height: 10),
          _buildSecondaryButton(),
        ],
      );
    }

    if (hasPrimary) {
      return _buildPrimaryButton();
    }

    return _buildSecondaryButton();
  }

  Widget _buildPrimaryButton() {
    return AppButton(
      label: primaryActionLabel!,
      onPressed: onPrimaryAction,
      leadingIcon: primaryActionIcon,
      variant: primaryButtonVariant,
      size: AppButtonSize.medium,
      isFullWidth: true,
    );
  }

  Widget _buildSecondaryButton() {
    return AppButton(
      label: secondaryActionLabel!,
      onPressed: onSecondaryAction,
      leadingIcon: secondaryActionIcon,
      variant: secondaryButtonVariant,
      size: AppButtonSize.medium,
      isFullWidth: true,
    );
  }
}

/// Compact empty state for cards and small dashboard sections.
class CompactEmptyState extends StatelessWidget {
  const CompactEmptyState({
    super.key,
    required this.title,
    this.description,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  }) : assert(
  actionLabel == null || onAction != null,
  'onAction is required when actionLabel is provided.',
  );

  final String title;
  final String? description;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return EmptyStateWidget(
      title: title,
      description: description,
      icon: icon,
      variant: EmptyStateVariant.compact,
      showIconBackground: true,
      iconColor: AppColors.primary,
      primaryActionLabel: actionLabel,
      onPrimaryAction: onAction,
      maxContentWidth: 280,
    );
  }
}

/// Empty state specifically for search results.
class SearchEmptyState extends StatelessWidget {
  const SearchEmptyState({
    super.key,
    this.searchQuery,
    this.title = 'No results found',
    this.description,
    this.onClearSearch,
  });

  final String? searchQuery;
  final String title;
  final String? description;
  final VoidCallback? onClearSearch;

  @override
  Widget build(BuildContext context) {
    final query = searchQuery?.trim();

    final message = description ??
        (query == null || query.isEmpty
            ? 'Try searching with a different keyword.'
            : 'We could not find anything matching "$query". '
            'Try another search.');

    return EmptyStateWidget(
      title: title,
      description: message,
      icon: Icons.search_off_rounded,
      variant: EmptyStateVariant.search,
      iconColor: AppColors.textSecondary,
      iconBackgroundColor:
      AppColors.inputBackground,
      primaryActionLabel:
      onClearSearch == null ? null : 'Clear search',
      onPrimaryAction: onClearSearch,
      primaryActionIcon: Icons.close_rounded,
      maxContentWidth: 320,
    );
  }
}
