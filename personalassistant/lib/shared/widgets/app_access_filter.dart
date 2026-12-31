
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Filters available in the Approved Apps & Access Manager.
enum AppAccessFilterType {
  all,
  allowed,
  blocked,
  partiallyAllowed,
  systemApps,
  userApps,
}

/// Extension for filter labels and icons.
extension AppAccessFilterTypeExtension on AppAccessFilterType {
  String get label {
    switch (this) {
      case AppAccessFilterType.all:
        return 'All apps';

      case AppAccessFilterType.allowed:
        return 'Allowed';

      case AppAccessFilterType.blocked:
        return 'Blocked';

      case AppAccessFilterType.partiallyAllowed:
        return 'Partial access';

      case AppAccessFilterType.systemApps:
        return 'System apps';

      case AppAccessFilterType.userApps:
        return 'User apps';
    }
  }

  IconData get icon {
    switch (this) {
      case AppAccessFilterType.all:
        return Icons.apps_rounded;

      case AppAccessFilterType.allowed:
        return Icons.check_circle_outline_rounded;

      case AppAccessFilterType.blocked:
        return Icons.block_rounded;

      case AppAccessFilterType.partiallyAllowed:
        return Icons.tune_rounded;

      case AppAccessFilterType.systemApps:
        return Icons.settings_suggest_outlined;

      case AppAccessFilterType.userApps:
        return Icons.smartphone_rounded;
    }
  }
}

/// Filter option with the number of matching applications.
@immutable
class AppAccessFilterOption {
  const AppAccessFilterOption({
    required this.type,
    required this.count,
  });

  final AppAccessFilterType type;

  final int count;
}

/// Filter bar for the installed application access screen.
///
/// This widget does not modify application access permissions.
/// It only notifies the parent screen when the selected filter changes.
///
/// The parent screen must filter the actual application list using
/// the current user's AppAccessTable records and installed app data.
class AppAccessFilter extends StatelessWidget {
  const AppAccessFilter({
    super.key,
    required this.selectedFilter,
    required this.onFilterChanged,
    required this.options,
    this.showCounts = true,
    this.showIcons = true,
    this.scrollable = true,
    this.compact = false,
    this.showSectionTitle = false,
    this.sectionTitle = 'Filter applications',
    this.padding,
    this.chipSpacing = 8,
    this.runSpacing = 8,
  });

  /// Currently selected filter.
  final AppAccessFilterType selectedFilter;

  /// Called when a different filter is selected.
  final ValueChanged<AppAccessFilterType> onFilterChanged;

  /// Filter counts calculated by the parent screen.
  ///
  /// Counts should be based on the complete installed-app list,
  /// not just the currently filtered list.
  final List<AppAccessFilterOption> options;

  final bool showCounts;

  final bool showIcons;

  /// When true, filters are displayed in a horizontally scrollable row.
  /// When false, filters wrap into multiple rows.
  final bool scrollable;

  final bool compact;

  final bool showSectionTitle;

  final String sectionTitle;

  final EdgeInsetsGeometry? padding;

  final double chipSpacing;

  final double runSpacing;

  int _countFor(AppAccessFilterType type) {
    for (final option in options) {
      if (option.type == type) {
        return option.count < 0 ? 0 : option.count;
      }
    }

    return 0;
  }

  bool _isSelected(AppAccessFilterType type) {
    return selectedFilter == type;
  }

  @override
  Widget build(BuildContext context) {
    final filterWidgets = AppAccessFilterType.values.map(
          (type) => _buildFilterChip(type),
    ).toList();

    return Padding(
      padding: padding ?? EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showSectionTitle) ...[
            Text(
              sectionTitle,
              style: AppTextStyles.titleSmall.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
          ],

          if (scrollable)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (int index = 0;
                  index < filterWidgets.length;
                  index++) ...[
                    if (index > 0)
                      SizedBox(width: chipSpacing),
                    filterWidgets[index],
                  ],
                ],
              ),
            )
          else
            Wrap(
              spacing: chipSpacing,
              runSpacing: runSpacing,
              children: filterWidgets,
            ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(AppAccessFilterType type) {
    final selected = _isSelected(type);
    final count = _countFor(type);

    final foregroundColor = selected
        ? Colors.white
        : AppColors.textSecondary;

    final backgroundColor = selected
        ? AppColors.primary
        : AppColors.surface;

    final borderColor = selected
        ? AppColors.primary
        : AppColors.border;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: selected
            ? null
            : () => onFilterChanged(type),
        borderRadius: BorderRadius.circular(30),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeInOut,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 11 : 14,
            vertical: compact ? 8 : 10,
          ),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: borderColor,
              width: selected ? 1.2 : 1,
            ),
            boxShadow: selected
                ? [
              BoxShadow(
                color: AppColors.primary.withValues(
                  alpha: 0.16,
                ),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showIcons) ...[
                Icon(
                  type.icon,
                  size: compact ? 15 : 17,
                  color: foregroundColor,
                ),
                const SizedBox(width: 6),
              ],

              Text(
                type.label,
                style: (compact
                    ? AppTextStyles.labelMedium
                    : AppTextStyles.labelLarge)
                    .copyWith(
                  color: foregroundColor,
                  fontWeight: selected
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),

              if (showCounts) ...[
                const SizedBox(width: 7),
                _buildCountBadge(
                  count: count,
                  selected: selected,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCountBadge({
    required int count,
    required bool selected,
  }) {
    return Container(
      constraints: const BoxConstraints(
        minWidth: 20,
        minHeight: 20,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: 5,
        vertical: 2,
      ),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected
            ? Colors.white.withValues(alpha: 0.20)
            : AppColors.primaryLight.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        count.toString(),
        style: AppTextStyles.labelSmall.copyWith(
          color: selected
              ? Colors.white
              : AppColors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
