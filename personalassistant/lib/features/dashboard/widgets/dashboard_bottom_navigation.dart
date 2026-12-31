
import 'package:flutter/material.dart';

enum DashboardNavigationItem {
  home,
  apps,
  assistant,
  history,
  more,
}

class DashboardBottomNavigation extends StatelessWidget {
  /// Currently selected navigation destination.
  final DashboardNavigationItem currentItem;

  /// Called when the user selects a destination.
  final ValueChanged<DashboardNavigationItem> onDestinationSelected;

  /// Whether the navigation bar is visible.
  final bool visible;

  /// Optional background color.
  final Color? backgroundColor;

  /// Optional selected indicator color.
  final Color? selectedColor;

  /// Optional unselected icon and label color.
  final Color? unselectedColor;

  /// Whether to display text labels.
  final bool showLabels;

  /// Whether to display the navigation bar shadow.
  final bool showShadow;

  /// Bottom padding for devices with system navigation areas.
  final bool respectSafeArea;

  const DashboardBottomNavigation({
    super.key,
    required this.currentItem,
    required this.onDestinationSelected,
    this.visible = true,
    this.backgroundColor,
    this.selectedColor,
    this.unselectedColor,
    this.showLabels = true,
    this.showShadow = true,
    this.respectSafeArea = true,
  });

  static const Color _primaryPurple = Color(0xFF8065D8);
  static const Color _secondaryBlue = Color(0xFF6489E8);

  static const List<_NavigationDestinationData> _destinations = [
    _NavigationDestinationData(
      item: DashboardNavigationItem.home,
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    _NavigationDestinationData(
      item: DashboardNavigationItem.apps,
      label: 'Apps',
      icon: Icons.grid_view_rounded,
      selectedIcon: Icons.grid_view_rounded,
    ),
    _NavigationDestinationData(
      item: DashboardNavigationItem.assistant,
      label: 'Assistant',
      icon: Icons.graphic_eq_rounded,
      selectedIcon: Icons.graphic_eq_rounded,
      isCenter: true,
    ),
    _NavigationDestinationData(
      item: DashboardNavigationItem.history,
      label: 'History',
      icon: Icons.history_rounded,
      selectedIcon: Icons.history_rounded,
    ),
    _NavigationDestinationData(
      item: DashboardNavigationItem.more,
      label: 'More',
      icon: Icons.widgets_outlined,
      selectedIcon: Icons.widgets_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    if (!visible) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final background = backgroundColor ?? colors.surface;
    final activeColor = selectedColor ?? _primaryPurple;
    final inactiveColor =
        unselectedColor ?? colors.onSurfaceVariant;

    final navigationBar = Container(
      decoration: BoxDecoration(
        color: background,
        boxShadow: showShadow
            ? [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.055),
            blurRadius: 18,
            offset: const Offset(0, -5),
          ),
        ]
            : null,
        border: Border(
          top: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.45),
            width: 0.6,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 8,
        ),
        child: Row(
          children: _destinations.map((destination) {
            final isSelected = destination.item == currentItem;

            return Expanded(
              child: _NavigationItem(
                data: destination,
                isSelected: isSelected,
                activeColor: activeColor,
                secondaryColor: _secondaryBlue,
                inactiveColor: inactiveColor,
                showLabel: showLabels,
                onTap: () {
                  if (!isSelected) {
                    onDestinationSelected(destination.item);
                  }
                },
              ),
            );
          }).toList(),
        ),
      ),
    );

    if (!respectSafeArea) {
      return navigationBar;
    }

    return SafeArea(
      top: false,
      child: navigationBar,
    );
  }
}

// =============================================================================
// NAVIGATION DESTINATION DATA
// =============================================================================

class _NavigationDestinationData {
  final DashboardNavigationItem item;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool isCenter;

  const _NavigationDestinationData({
    required this.item,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.isCenter = false,
  });
}

// =============================================================================
// INDIVIDUAL NAVIGATION ITEM
// =============================================================================

class _NavigationItem extends StatelessWidget {
  final _NavigationDestinationData data;
  final bool isSelected;
  final Color activeColor;
  final Color secondaryColor;
  final Color inactiveColor;
  final bool showLabel;
  final VoidCallback onTap;

  const _NavigationItem({
    required this.data,
    required this.isSelected,
    required this.activeColor,
    required this.secondaryColor,
    required this.inactiveColor,
    required this.showLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final icon = data.isCenter
        ? _buildAssistantIcon()
        : _buildNormalIcon();

    return Semantics(
      button: true,
      selected: isSelected,
      label: data.label,
      child: Tooltip(
        message: data.label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: 4,
                vertical: showLabel ? 5 : 9,
              ),
              decoration: BoxDecoration(
                color: isSelected
                    ? activeColor.withValues(alpha: 0.09)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  if (showLabel) ...[
                    const SizedBox(height: 4),
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSelected
                            ? activeColor
                            : inactiveColor,
                      ),
                      child: Text(
                        data.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNormalIcon() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      width: 43,
      height: 30,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        isSelected ? data.selectedIcon : data.icon,
        size: isSelected ? 23 : 22,
        color: isSelected ? activeColor : inactiveColor,
      ),
    );
  }

  Widget _buildAssistantIcon() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      width: 43,
      height: 34,
      decoration: BoxDecoration(
        gradient: isSelected
            ? const LinearGradient(
          colors: [
            Color(0xFF8065D8),
            Color(0xFF6489E8),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        )
            : null,
        color: isSelected
            ? null
            : activeColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(13),
        boxShadow: isSelected
            ? [
          BoxShadow(
            color: activeColor.withValues(alpha: 0.24),
            blurRadius: 9,
            offset: const Offset(0, 3),
          ),
        ]
            : null,
      ),
      child: Icon(
        data.selectedIcon,
        size: 22,
        color: isSelected ? Colors.white : activeColor,
      ),
    );
  }
}
