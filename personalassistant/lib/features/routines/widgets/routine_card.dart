import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/database/app_database.dart';
import '../../../data/repositories/routines_repository.dart';

class RoutineCard extends StatelessWidget {
  const RoutineCard({
    super.key,
    required this.routine,
    this.onTap,
    this.onToggleEnabled,
    this.onTogglePinned,
    this.onToggleFavourite,
    this.onEdit,
    this.onDelete,
    this.isUpdating = false,
    this.showDescription = true,
    this.showActivationOptions = true,
    this.showExecutionStatus = true,
    this.compact = false,
  });

  /// Saved routine row from the Drift database.
  final Routine routine;

  /// Opens the routine details screen.
  final VoidCallback? onTap;

  /// Called with the new enabled state.
  final ValueChanged<bool>? onToggleEnabled;

  /// Called with the new pinned state.
  final ValueChanged<bool>? onTogglePinned;

  /// Called with the new favourite state.
  final ValueChanged<bool>? onToggleFavourite;

  /// Opens the routine edit screen.
  final VoidCallback? onEdit;

  /// Requests deletion from the parent screen.
  final VoidCallback? onDelete;

  /// Displays a progress indicator while an update is being saved.
  final bool isUpdating;

  /// Whether to show the routine description.
  final bool showDescription;

  /// Whether to show manual, voice and scheduled activation labels.
  final bool showActivationOptions;

  /// Whether to show the last execution status.
  final bool showExecutionStatus;

  /// Uses a smaller card layout.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final routineColor = _routineColor(routine.colorHex);

    return Opacity(
      opacity: routine.isEnabled ? 1 : 0.72,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          child: Container(
            padding: EdgeInsets.all(compact ? 12 : 15),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(19),
              border: Border.all(
                color: AppColors.borderLight,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.025),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(routineColor),
                if (showDescription && _hasDescription) ...[
                  const SizedBox(height: 11),
                  _buildDescription(),
                ],
                const SizedBox(height: 12),
                _buildCategoryAndRecurrence(),
                if (showActivationOptions) ...[
                  const SizedBox(height: 11),
                  _buildActivationOptions(),
                ],
                if (routine.isScheduled) ...[
                  const SizedBox(height: 10),
                  _buildScheduleInformation(),
                ],
                if (showExecutionStatus) ...[
                  const SizedBox(height: 12),
                  _buildExecutionInformation(),
                ],
                if (_hasBottomActions) ...[
                  const SizedBox(height: 11),
                  const Divider(
                    height: 1,
                    color: AppColors.divider,
                  ),
                  const SizedBox(height: 7),
                  _buildBottomActions(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Header
  // ---------------------------------------------------------------------------

  Widget _buildHeader(Color routineColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          height: compact ? 43 : 49,
          width: compact ? 43 : 49,
          decoration: BoxDecoration(
            color: routineColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(
            _routineIcon(routine.iconKey, routine.category),
            color: routineColor,
            size: compact ? 22 : 25,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                routine.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: compact ? 13 : 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _formatCategory(routine.category),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 5),
        if (isUpdating)
          const SizedBox(
            height: 21,
            width: 21,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primary,
            ),
          )
        else
          _buildMenu(),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Description
  // ---------------------------------------------------------------------------

  bool get _hasDescription =>
      routine.description != null &&
          routine.description!.trim().isNotEmpty;

  Widget _buildDescription() {
    return Text(
      routine.description!.trim(),
      maxLines: compact ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 11,
        height: 1.5,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Category and recurrence
  // ---------------------------------------------------------------------------

  Widget _buildCategoryAndRecurrence() {
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        _tag(
          label: _formatRecurrence(routine.recurrenceType),
          icon: Icons.repeat_rounded,
          color: AppColors.secondary,
        ),
        _tag(
          label: _formatExecutionMode(routine.executionMode),
          icon: Icons.account_tree_outlined,
          color: AppColors.primary,
        ),
        if (routine.containsSensitiveActions)
          _tag(
            label: 'Sensitive actions',
            icon: Icons.shield_outlined,
            color: AppColors.warning,
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Activation options
  // ---------------------------------------------------------------------------

  Widget _buildActivationOptions() {
    final options = <Widget>[];

    if (routine.allowManualActivation) {
      options.add(
        _tag(
          label: 'Manual',
          icon: Icons.touch_app_outlined,
          color: AppColors.secondary,
        ),
      );
    }

    if (routine.allowVoiceActivation) {
      options.add(
        _tag(
          label: 'Voice',
          icon: Icons.mic_none_rounded,
          color: AppColors.primary,
        ),
      );
    }

    if (routine.allowScheduledActivation) {
      options.add(
        _tag(
          label: 'Scheduled',
          icon: Icons.schedule_rounded,
          color: AppColors.warning,
        ),
      );
    }

    if (options.isEmpty) {
      return const SizedBox.shrink();
    }

    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: options,
    );
  }

  // ---------------------------------------------------------------------------
  // Schedule information
  // ---------------------------------------------------------------------------

  Widget _buildScheduleInformation() {
    final scheduledAt = routine.scheduledAt;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 9,
      ),
      decoration: BoxDecoration(
        color: AppColors.blueBackground,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.calendar_month_outlined,
            color: AppColors.secondary,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              scheduledAt == null
                  ? 'Schedule configured'
                  : 'Next: ${_formatDateTime(scheduledAt)}',
              style: const TextStyle(
                color: AppColors.secondaryDark,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (routine.recurrenceEndsAt != null)
            Text(
              'Until ${_formatDate(routine.recurrenceEndsAt!)}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 9,
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Execution information
  // ---------------------------------------------------------------------------

  Widget _buildExecutionInformation() {
    final statusColor = _statusColor(routine.executionStatus);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 9,
      ),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          Icon(
            _statusIcon(routine.executionStatus),
            color: statusColor,
            size: 15,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              _statusLabel(routine.executionStatus),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: statusColor,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            '${routine.executionCount} runs',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom action row
  // ---------------------------------------------------------------------------

  bool get _hasBottomActions =>
      onToggleEnabled != null ||
          onTogglePinned != null ||
          onToggleFavourite != null;

  Widget _buildBottomActions() {
    return Row(
      children: [
        if (onTogglePinned != null)
          _bottomAction(
            icon: routine.isPinned
                ? Icons.push_pin_rounded
                : Icons.push_pin_outlined,
            label: routine.isPinned ? 'Pinned' : 'Pin',
            selected: routine.isPinned,
            onPressed: () {
              onTogglePinned?.call(!routine.isPinned);
            },
          ),
        if (onToggleFavourite != null) ...[
          const SizedBox(width: 9),
          _bottomAction(
            icon: routine.isFavourite
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            label: routine.isFavourite ? 'Favourite' : 'Favourite',
            selected: routine.isFavourite,
            selectedColor: AppColors.error,
            onPressed: () {
              onToggleFavourite?.call(!routine.isFavourite);
            },
          ),
        ],
        const Spacer(),
        if (onToggleEnabled != null)
          _enabledControl(),
      ],
    );
  }

  Widget _bottomAction({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onPressed,
    Color selectedColor = AppColors.primary,
  }) {
    final color =
    selected ? selectedColor : AppColors.textSecondary;

    return InkWell(
      onTap: isUpdating ? null : onPressed,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 5,
          vertical: 7,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: color,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _enabledControl() {
    return InkWell(
      onTap: isUpdating
          ? null
          : () => onToggleEnabled?.call(!routine.isEnabled),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 11,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: routine.isEnabled
              ? AppColors.successLight
              : AppColors.lavenderBackground,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              routine.isEnabled
                  ? Icons.check_circle_outline_rounded
                  : Icons.play_circle_outline_rounded,
              size: 14,
              color: routine.isEnabled
                  ? AppColors.successDark
                  : AppColors.primary,
            ),
            const SizedBox(width: 5),
            Text(
              routine.isEnabled ? 'Enabled' : 'Enable',
              style: TextStyle(
                color: routine.isEnabled
                    ? AppColors.successDark
                    : AppColors.primary,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // More menu
  // ---------------------------------------------------------------------------

  Widget _buildMenu() {
    final hasMenuActions = onEdit != null ||
        onDelete != null ||
        onTogglePinned != null ||
        onToggleFavourite != null;

    if (!hasMenuActions) {
      return const Icon(
        Icons.chevron_right_rounded,
        color: AppColors.textTertiary,
        size: 22,
      );
    }

    return PopupMenuButton<String>(
      tooltip: 'Routine options',
      icon: const Icon(
        Icons.more_vert_rounded,
        color: AppColors.textSecondary,
        size: 20,
      ),
      enabled: !isUpdating,
      onSelected: (value) {
        switch (value) {
          case 'edit':
            onEdit?.call();
            break;
          case 'pin':
            onTogglePinned?.call(!routine.isPinned);
            break;
          case 'favourite':
            onToggleFavourite?.call(!routine.isFavourite);
            break;
          case 'delete':
            onDelete?.call();
            break;
        }
      },
      itemBuilder: (context) => [
        if (onEdit != null)
          const PopupMenuItem<String>(
            value: 'edit',
            child: _MenuItem(
              icon: Icons.edit_outlined,
              label: 'Edit routine',
            ),
          ),
        if (onTogglePinned != null)
          PopupMenuItem<String>(
            value: 'pin',
            child: _MenuItem(
              icon: routine.isPinned
                  ? Icons.push_pin_outlined
                  : Icons.push_pin_rounded,
              label: routine.isPinned
                  ? 'Remove pin'
                  : 'Pin routine',
            ),
          ),
        if (onToggleFavourite != null)
          PopupMenuItem<String>(
            value: 'favourite',
            child: _MenuItem(
              icon: routine.isFavourite
                  ? Icons.favorite_border_rounded
                  : Icons.favorite_rounded,
              label: routine.isFavourite
                  ? 'Remove favourite'
                  : 'Add favourite',
            ),
          ),
        if (onDelete != null)
          const PopupMenuItem<String>(
            value: 'delete',
            child: _MenuItem(
              icon: Icons.delete_outline_rounded,
              label: 'Delete routine',
              color: AppColors.error,
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Small tag
  // ---------------------------------------------------------------------------

  Widget _tag({
    required String label,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 11,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Status helpers
  // ---------------------------------------------------------------------------

  Color _statusColor(String status) {
    switch (status) {
      case RoutineStatus.running:
        return AppColors.info;
      case RoutineStatus.completed:
        return AppColors.success;
      case RoutineStatus.failed:
        return AppColors.error;
      case RoutineStatus.scheduled:
        return AppColors.warning;
      case RoutineStatus.cancelled:
        return AppColors.textSecondary;
      case RoutineStatus.idle:
      default:
        return AppColors.textTertiary;
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case RoutineStatus.running:
        return Icons.sync_rounded;
      case RoutineStatus.completed:
        return Icons.check_circle_outline_rounded;
      case RoutineStatus.failed:
        return Icons.error_outline_rounded;
      case RoutineStatus.scheduled:
        return Icons.schedule_rounded;
      case RoutineStatus.cancelled:
        return Icons.cancel_outlined;
      case RoutineStatus.idle:
      default:
        return Icons.hourglass_empty_rounded;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case RoutineStatus.running:
        return 'Currently running';
      case RoutineStatus.completed:
        return 'Last execution completed';
      case RoutineStatus.failed:
        return 'Last execution failed';
      case RoutineStatus.scheduled:
        return 'Scheduled';
      case RoutineStatus.cancelled:
        return 'Cancelled';
      case RoutineStatus.idle:
      default:
        return 'Not executed yet';
    }
  }

  // ---------------------------------------------------------------------------
  // Formatting
  // ---------------------------------------------------------------------------

  Color _routineColor(String? hex) {
    if (hex == null || hex.trim().isEmpty) {
      return AppColors.primary;
    }

    var value = hex.trim().replaceFirst('#', '');

    if (value.length == 6) {
      value = 'FF$value';
    }

    final parsed = int.tryParse(value, radix: 16);

    return parsed == null
        ? AppColors.primary
        : Color(parsed);
  }

  IconData _routineIcon(String? iconKey, String category) {
    switch ((iconKey ?? '').toLowerCase()) {
      case 'sunrise':
      case 'morning':
        return Icons.wb_twilight_rounded;
      case 'sun':
      case 'afternoon':
        return Icons.wb_sunny_outlined;
      case 'moon':
      case 'night':
        return Icons.nightlight_round;
      case 'book':
      case 'study':
        return Icons.menu_book_rounded;
      case 'briefcase':
      case 'work':
        return Icons.work_outline_rounded;
      case 'heart':
      case 'health':
        return Icons.favorite_border_rounded;
      case 'shopping':
        return Icons.shopping_bag_outlined;
      case 'coffee':
        return Icons.coffee_rounded;
      case 'home':
        return Icons.home_outlined;
      case 'calendar':
        return Icons.calendar_month_outlined;
      case 'car':
        return Icons.directions_car_outlined;
      case 'music':
        return Icons.music_note_rounded;
      case 'bell':
        return Icons.notifications_none_rounded;
      default:
        switch (category.toLowerCase()) {
          case 'morning':
            return Icons.wb_twilight_rounded;
          case 'work':
            return Icons.work_outline_rounded;
          case 'study':
            return Icons.menu_book_rounded;
          case 'health':
            return Icons.favorite_border_rounded;
          case 'shopping':
            return Icons.shopping_bag_outlined;
          case 'personal':
            return Icons.person_outline_rounded;
          default:
            return Icons.auto_awesome_rounded;
        }
    }
  }

  String _formatCategory(String value) {
    if (value.trim().isEmpty) return 'General';

    return value
        .split(RegExp(r'[_\s]+'))
        .where((part) => part.isNotEmpty)
        .map(
          (part) =>
      '${part[0].toUpperCase()}${part.substring(1)}',
    )
        .join(' ');
  }

  String _formatRecurrence(String value) {
    switch (value) {
      case RoutineRecurrence.once:
        return 'Once';
      case RoutineRecurrence.daily:
        return 'Daily';
      case RoutineRecurrence.weekly:
        return 'Weekly';
      case RoutineRecurrence.monthly:
        return 'Monthly';
      case RoutineRecurrence.yearly:
        return 'Yearly';
      case RoutineRecurrence.custom:
        return 'Custom';
      default:
        return _formatCategory(value);
    }
  }

  String _formatExecutionMode(String value) {
    switch (value) {
      case RoutineExecutionMode.sequential:
        return 'Sequential';
      case RoutineExecutionMode.conditional:
        return 'Conditional';
      default:
        return _formatCategory(value);
    }
  }

  /// Converts routine timestamps into a local DateTime.
  ///
  /// The Drift routine table stores scheduledAt and recurrenceEndsAt
  /// as Unix timestamps in milliseconds. DateTime is also accepted so
  /// this widget remains compatible with callers that already convert them.
  DateTime _toLocalDateTime(Object value) {
    if (value is DateTime) {
      return value.toLocal();
    }

    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(
        value,
        isUtc: true,
      ).toLocal();
    }

    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        value.toInt(),
        isUtc: true,
      ).toLocal();
    }

    if (value is String) {
      final milliseconds = int.tryParse(value);
      if (milliseconds != null) {
        return DateTime.fromMillisecondsSinceEpoch(
          milliseconds,
          isUtc: true,
        ).toLocal();
      }

      final parsed = DateTime.tryParse(value);
      if (parsed != null) {
        return parsed.toLocal();
      }
    }

    throw ArgumentError.value(
      value,
      'value',
      'Expected a DateTime or a Unix timestamp in milliseconds.',
    );
  }

  String _formatDateTime(Object value) {
    final local = _toLocalDateTime(value);

    final date = _formatDate(local);
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '$date, $hour:$minute $period';
  }

  String _formatDate(Object value) {
    final local = _toLocalDateTime(value);

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }
}

// -----------------------------------------------------------------------------
// Popup menu item
// -----------------------------------------------------------------------------

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    this.color = AppColors.textPrimary,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
