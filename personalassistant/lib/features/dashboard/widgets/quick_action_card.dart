
import 'package:flutter/material.dart';

import '../providers/dashboard_provider.dart';

class QuickActionCard extends StatelessWidget {
  /// Dashboard quick-action data.
  final DashboardQuickAction action;

  /// Called when the user taps an enabled action.
  final VoidCallback? onTap;

  /// Optional custom icon.
  final IconData? icon;

  /// Optional custom icon color.
  final Color? iconColor;

  /// Optional card background color.
  final Color? backgroundColor;

  /// Optional badge text, for example NEW or PRO.
  final String? badge;

  /// Whether to use a compact card layout.
  final bool compact;

  /// Whether to show the action subtitle.
  final bool showSubtitle;

  /// Whether to show the trailing arrow.
  final bool showArrow;

  /// Whether to expand to available width.
  final bool expand;

  const QuickActionCard({
    super.key,
    required this.action,
    this.onTap,
    this.icon,
    this.iconColor,
    this.backgroundColor,
    this.badge,
    this.compact = false,
    this.showSubtitle = true,
    this.showArrow = false,
    this.expand = true,
  });

  static const Color _purple = Color(0xFF8065D8);
  static const Color _blue = Color(0xFF6489E8);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final enabled = action.isEnabled && onTap != null;

    final resolvedIcon = icon ?? _getIcon(action.iconName);
    final resolvedIconColor = iconColor ?? _getIconColor(action.iconName);

    final cardBackground = backgroundColor ??
        (enabled
            ? colors.surface
            : colors.surfaceContainerLow);

    final content = AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : 0.55,
      child: Container(
        width: expand ? double.infinity : null,
        padding: EdgeInsets.all(compact ? 12 : 15),
        decoration: BoxDecoration(
          color: cardBackground,
          borderRadius: BorderRadius.circular(
            compact ? 17 : 21,
          ),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.45),
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.035),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: compact
            ? _buildCompactContent(
          context,
          resolvedIcon,
          resolvedIconColor,
          enabled,
        )
            : _buildExpandedContent(
          context,
          resolvedIcon,
          resolvedIconColor,
          enabled,
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: '${action.title}. ${action.subtitle}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(
            compact ? 17 : 21,
          ),
          splashColor: _purple.withValues(alpha: 0.08),
          highlightColor: _purple.withValues(alpha: 0.035),
          child: content,
        ),
      ),
    );
  }

  // ===========================================================================
  // EXPANDED CARD
  // ===========================================================================

  Widget _buildExpandedContent(
      BuildContext context,
      IconData resolvedIcon,
      Color resolvedIconColor,
      bool enabled,
      ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildIconContainer(
              resolvedIcon,
              resolvedIconColor,
              size: 47,
            ),
            const Spacer(),
            if (badge != null && badge!.trim().isNotEmpty)
              _buildBadge(context),
            if (showArrow) ...[
              const SizedBox(width: 5),
              Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
            ],
          ],
        ),
        const SizedBox(height: 15),
        Text(
          action.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: colors.onSurface,
          ),
        ),
        if (showSubtitle &&
            action.subtitle.trim().isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            action.subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
        if (!enabled) ...[
          const SizedBox(height: 8),
          _buildDisabledLabel(context),
        ],
      ],
    );
  }

  // ===========================================================================
  // COMPACT CARD
  // ===========================================================================

  Widget _buildCompactContent(
      BuildContext context,
      IconData resolvedIcon,
      Color resolvedIconColor,
      bool enabled,
      ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      children: [
        _buildIconContainer(
          resolvedIcon,
          resolvedIconColor,
          size: 43,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                action.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: colors.onSurface,
                ),
              ),
              if (showSubtitle &&
                  action.subtitle.trim().isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  action.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (badge != null && badge!.trim().isNotEmpty)
          _buildBadge(context),
        if (showArrow) ...[
          const SizedBox(width: 8),
          Icon(
            Icons.arrow_forward_ios_rounded,
            size: 14,
            color: colors.onSurfaceVariant,
          ),
        ],
      ],
    );
  }

  // ===========================================================================
  // ICON CONTAINER
  // ===========================================================================

  Widget _buildIconContainer(
      IconData icon,
      Color color, {
        required double size,
      }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.17),
            color.withValues(alpha: 0.07),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Icon(
        icon,
        color: color,
        size: size * 0.48,
      ),
    );
  }

  // ===========================================================================
  // BADGE
  // ===========================================================================

  Widget _buildBadge(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: _purple.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        badge!,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: _purple,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  // ===========================================================================
  // DISABLED LABEL
  // ===========================================================================

  Widget _buildDisabledLabel(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.lock_outline_rounded,
          size: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Text(
          'Unavailable',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // ICON MAPPING
  // ===========================================================================

  IconData _getIcon(String iconName) {
    switch (iconName.toLowerCase().trim()) {
      case 'mic':
      case 'microphone':
      case 'assistant':
      case 'voice':
        return Icons.graphic_eq_rounded;

      case 'apps':
      case 'grid':
      case 'applications':
        return Icons.grid_view_rounded;

      case 'alarm':
      case 'alarms':
        return Icons.alarm_rounded;

      case 'reminder':
      case 'reminders':
        return Icons.notifications_active_outlined;

      case 'timer':
        return Icons.timer_outlined;

      case 'stopwatch':
        return Icons.av_timer_rounded;

      case 'note':
      case 'notes':
        return Icons.sticky_note_2_outlined;

      case 'task':
      case 'tasks':
      case 'todo':
        return Icons.check_circle_outline_rounded;

      case 'call':
      case 'phone':
        return Icons.call_outlined;

      case 'message':
      case 'messages':
      case 'whatsapp':
        return Icons.chat_bubble_outline_rounded;

      case 'contacts':
      case 'contact':
        return Icons.contacts_outlined;

      case 'bluetooth':
        return Icons.bluetooth_rounded;

      case 'wifi':
        return Icons.wifi_rounded;

      case 'settings':
        return Icons.settings_outlined;

      case 'routine':
      case 'routines':
        return Icons.auto_awesome_motion_rounded;

      case 'history':
        return Icons.history_rounded;

      case 'profile':
      case 'account':
        return Icons.person_outline_rounded;

      case 'permission':
      case 'permissions':
        return Icons.security_outlined;

      case 'camera':
        return Icons.camera_alt_outlined;

      case 'location':
        return Icons.location_on_outlined;

      case 'calendar':
        return Icons.calendar_month_outlined;

      case 'music':
        return Icons.music_note_rounded;

      case 'weather':
        return Icons.cloud_outlined;

      case 'browser':
      case 'web':
        return Icons.language_rounded;

      default:
        return Icons.bolt_rounded;
    }
  }

  // ===========================================================================
  // ICON COLOR MAPPING
  // ===========================================================================

  Color _getIconColor(String iconName) {
    switch (iconName.toLowerCase().trim()) {
      case 'mic':
      case 'microphone':
      case 'assistant':
      case 'voice':
        return _purple;

      case 'apps':
      case 'grid':
      case 'applications':
        return const Color(0xFF6489E8);

      case 'alarm':
      case 'alarms':
      case 'timer':
      case 'stopwatch':
        return const Color(0xFFE3A044);

      case 'reminder':
      case 'reminders':
      case 'message':
      case 'messages':
      case 'whatsapp':
        return const Color(0xFF32A879);

      case 'note':
      case 'notes':
      case 'task':
      case 'tasks':
      case 'todo':
        return const Color(0xFF5D91B8);

      case 'call':
      case 'phone':
      case 'contacts':
      case 'contact':
        return const Color(0xFF3B9B91);

      case 'bluetooth':
      case 'wifi':
        return const Color(0xFF6489E8);

      case 'settings':
      case 'permission':
      case 'permissions':
        return const Color(0xFF8065D8);

      case 'routine':
      case 'routines':
        return const Color(0xFFB17BCB);

      case 'history':
        return const Color(0xFF8B91A8);

      case 'profile':
      case 'account':
        return const Color(0xFF5D91B8);

      case 'camera':
      case 'location':
        return const Color(0xFF32A879);

      case 'calendar':
        return const Color(0xFFE18A67);

      case 'music':
        return const Color(0xFFB17BCB);

      case 'weather':
        return const Color(0xFF6489E8);

      default:
        return _blue;
    }
  }
}
