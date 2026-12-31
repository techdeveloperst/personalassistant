import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/database/app_database.dart';
import '../../../data/repositories/routines_repository.dart';

class RoutineActionTile extends StatelessWidget {
  const RoutineActionTile({
    super.key,
    required this.action,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.onToggleEnabled,
    this.onMoveUp,
    this.onMoveDown,
    this.isFirst = false,
    this.isLast = false,
    this.isUpdating = false,
    this.showReorderControls = false,
    this.showExecutionStatus = true,
    this.compact = false,
  });

  /// Actual Drift RoutineAction row from the local database.
  final RoutineAction action;

  /// Opens action details.
  final VoidCallback? onTap;

  /// Opens the edit action screen/dialog.
  final VoidCallback? onEdit;

  /// Deletes/removes this action from its routine.
  final VoidCallback? onDelete;

  /// Called with the new enabled state.
  final ValueChanged<bool>? onToggleEnabled;

  /// Moves the action one position up.
  final VoidCallback? onMoveUp;

  /// Moves the action one position down.
  final VoidCallback? onMoveDown;

  /// Whether this is the first action in the list.
  final bool isFirst;

  /// Whether this is the last action in the list.
  final bool isLast;

  /// Shows progress while an action update is being saved.
  final bool isUpdating;

  /// Shows reorder controls.
  final bool showReorderControls;

  /// Shows the latest execution status.
  final bool showExecutionStatus;

  /// Uses a more compact layout.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = action.isEnabled;
    final actionColor = _categoryColor(action.category);

    return Opacity(
      opacity: enabled ? 1 : 0.68,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Container(
            padding: EdgeInsets.all(compact ? 11 : 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: AppColors.borderLight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildMainRow(actionColor),
                if (!compact) ...[
                  if (_hasDescription) ...[
                    const SizedBox(height: 9),
                    _buildDescription(),
                  ],
                  const SizedBox(height: 11),
                  _buildInformationChips(),
                ],
                if (showExecutionStatus) ...[
                  const SizedBox(height: 11),
                  _buildExecutionStatus(),
                ],
                if (_hasSecondaryActions) ...[
                  const SizedBox(height: 10),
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
  // Main row
  // ---------------------------------------------------------------------------

  Widget _buildMainRow(Color actionColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildOrderNumber(actionColor),
        const SizedBox(width: 10),
        Container(
          width: compact ? 39 : 45,
          height: compact ? 39 : 45,
          decoration: BoxDecoration(
            color: actionColor.withValues(alpha: 0.11),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(
            _actionIcon(action.iconKey, action.category, action.actionId),
            color: actionColor,
            size: compact ? 19 : 22,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                action.actionName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: compact ? 12 : 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _formatCategory(action.category),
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
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primary,
            ),
          )
        else if (onToggleEnabled != null)
          Transform.scale(
            scale: 0.85,
            child: Switch.adaptive(
              value: action.isEnabled,
              activeTrackColor: AppColors.primary,
              onChanged: onToggleEnabled,
            ),
          )
        else
          _enabledBadge(),
        if (onEdit != null || onDelete != null)
          _buildMoreMenu(),
      ],
    );
  }

  Widget _buildOrderNumber(Color color) {
    return Container(
      width: 23,
      height: 23,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.lavenderBackground,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '${action.actionOrder + 1}',
        style: const TextStyle(
          color: AppColors.primary,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _enabledBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: action.isEnabled
            ? AppColors.successLight
            : AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        action.isEnabled ? 'ON' : 'OFF',
        style: TextStyle(
          color: action.isEnabled
              ? AppColors.successDark
              : AppColors.textSecondary,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Description
  // ---------------------------------------------------------------------------

  bool get _hasDescription =>
      action.description != null &&
          action.description!.trim().isNotEmpty;

  Widget _buildDescription() {
    return Padding(
      padding: const EdgeInsets.only(left: 34),
      child: Text(
        action.description!.trim(),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 11,
          height: 1.45,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Action information
  // ---------------------------------------------------------------------------

  Widget _buildInformationChips() {
    final chips = <Widget>[];

    if (action.isOptional) {
      chips.add(
        _infoChip(
          icon: Icons.low_priority_rounded,
          label: 'Optional',
          color: AppColors.info,
        ),
      );
    }

    if (action.requiresConfirmation) {
      chips.add(
        _infoChip(
          icon: Icons.verified_user_outlined,
          label: 'Confirmation',
          color: AppColors.warning,
        ),
      );
    }

    if (action.requiresUnlockedDevice) {
      chips.add(
        _infoChip(
          icon: Icons.lock_open_rounded,
          label: 'Unlock required',
          color: AppColors.secondary,
        ),
      );
    }

    if (!action.isCancellable) {
      chips.add(
        _infoChip(
          icon: Icons.lock_clock_outlined,
          label: 'Non-cancellable',
          color: AppColors.textSecondary,
        ),
      );
    }

    if (action.delayBeforeMs > 0) {
      chips.add(
        _infoChip(
          icon: Icons.hourglass_bottom_rounded,
          label: _formatDuration(action.delayBeforeMs),
          color: AppColors.info,
        ),
      );
    }

    if (action.timeoutMilliseconds > 0) {
      chips.add(
        _infoChip(
          icon: Icons.timer_outlined,
          label: 'Timeout ${_formatDuration(action.timeoutMilliseconds)}',
          color: AppColors.textSecondary,
        ),
      );
    }

    if (chips.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(left: 34),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: chips,
      ),
    );
  }

  Widget _infoChip({
    required IconData icon,
    required String label,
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
  // Execution status
  // ---------------------------------------------------------------------------

  Widget _buildExecutionStatus() {
    final status = action.lastExecutionStatus;
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            _statusIcon(status),
            size: 14,
            color: color,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              _statusLabel(status),
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (action.lastExecutedAt != null)
            Text(
              _formatDate(action.lastExecutedAt!),
              style: const TextStyle(
                color: AppColors.textTertiary,
                fontSize: 9,
              ),
            ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case RoutineActionStatus.running:
        return AppColors.info;
      case RoutineActionStatus.completed:
        return AppColors.success;
      case RoutineActionStatus.failed:
        return AppColors.error;
      case RoutineActionStatus.skipped:
        return AppColors.warning;
      case RoutineActionStatus.cancelled:
        return AppColors.textSecondary;
      case RoutineActionStatus.pending:
      default:
        return AppColors.textTertiary;
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case RoutineActionStatus.running:
        return Icons.sync_rounded;
      case RoutineActionStatus.completed:
        return Icons.check_circle_rounded;
      case RoutineActionStatus.failed:
        return Icons.error_outline_rounded;
      case RoutineActionStatus.skipped:
        return Icons.skip_next_rounded;
      case RoutineActionStatus.cancelled:
        return Icons.cancel_outlined;
      case RoutineActionStatus.pending:
      default:
        return Icons.hourglass_empty_rounded;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case RoutineActionStatus.running:
        return 'Currently running';
      case RoutineActionStatus.completed:
        return 'Last execution completed';
      case RoutineActionStatus.failed:
        return 'Last execution failed';
      case RoutineActionStatus.skipped:
        return 'Skipped in last execution';
      case RoutineActionStatus.cancelled:
        return 'Cancelled in last execution';
      case RoutineActionStatus.pending:
      default:
        return 'Not executed yet';
    }
  }

  // ---------------------------------------------------------------------------
  // Bottom actions
  // ---------------------------------------------------------------------------

  bool get _hasSecondaryActions =>
      showReorderControls ||
          onEdit != null ||
          onDelete != null;

  Widget _buildBottomActions() {
    return Row(
      children: [
        if (showReorderControls) ...[
          _smallIconButton(
            icon: Icons.keyboard_arrow_up_rounded,
            tooltip: 'Move up',
            enabled: !isFirst && onMoveUp != null,
            onPressed: onMoveUp,
          ),
          const SizedBox(width: 3),
          _smallIconButton(
            icon: Icons.keyboard_arrow_down_rounded,
            tooltip: 'Move down',
            enabled: !isLast && onMoveDown != null,
            onPressed: onMoveDown,
          ),
        ],
        const Spacer(),
        if (onEdit != null)
          TextButton.icon(
            onPressed: isUpdating ? null : onEdit,
            icon: const Icon(
              Icons.edit_outlined,
              size: 14,
            ),
            label: const Text('Edit'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              textStyle: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (onDelete != null)
          _smallIconButton(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Remove action',
            enabled: !isUpdating,
            color: AppColors.error,
            onPressed: onDelete,
          ),
      ],
    );
  }

  Widget _smallIconButton({
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback? onPressed,
    Color color = AppColors.textSecondary,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: enabled ? onPressed : null,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(
        minWidth: 34,
        minHeight: 34,
      ),
      padding: EdgeInsets.zero,
      icon: Icon(
        icon,
        size: 19,
        color: enabled ? color : AppColors.textDisabled,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // More menu
  // ---------------------------------------------------------------------------

  Widget _buildMoreMenu() {
    return PopupMenuButton<String>(
      tooltip: 'Action options',
      icon: const Icon(
        Icons.more_vert_rounded,
        color: AppColors.textSecondary,
        size: 20,
      ),
      enabled: !isUpdating,
      onSelected: (value) {
        if (value == 'edit') {
          onEdit?.call();
        } else if (value == 'delete') {
          onDelete?.call();
        }
      },
      itemBuilder: (context) => [
        if (onEdit != null)
          const PopupMenuItem<String>(
            value: 'edit',
            child: Row(
              children: [
                Icon(
                  Icons.edit_outlined,
                  size: 18,
                ),
                SizedBox(width: 10),
                Text('Edit action'),
              ],
            ),
          ),
        if (onDelete != null)
          const PopupMenuItem<String>(
            value: 'delete',
            child: Row(
              children: [
                Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: AppColors.error,
                ),
                SizedBox(width: 10),
                Text(
                  'Remove action',
                  style: TextStyle(color: AppColors.error),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Formatting
  // ---------------------------------------------------------------------------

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

  String _formatDuration(int milliseconds) {
    if (milliseconds < 1000) {
      return '${milliseconds}ms';
    }

    final seconds = milliseconds / 1000;

    if (seconds == seconds.roundToDouble()) {
      return '${seconds.toInt()}s';
    }

    return '${seconds.toStringAsFixed(1)}s';
  }

  String _formatDate(int timestamp) {
    // Drift stores lastExecutedAt as Unix time in milliseconds.
    final local = DateTime.fromMillisecondsSinceEpoch(
      timestamp,
      isUtc: true,
    ).toLocal();

    final now = DateTime.now();
    final difference = now.difference(local);

    if (difference.inSeconds < 60 && !difference.isNegative) {
      return 'Just now';
    }

    if (difference.inMinutes < 60 && !difference.isNegative) {
      return '${difference.inMinutes}m ago';
    }

    if (difference.inHours < 24 && !difference.isNegative) {
      return '${difference.inHours}h ago';
    }

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  Color _categoryColor(String category) {
    switch (category.toLowerCase()) {
      case 'apps':
      case 'app':
        return AppColors.secondary;
      case 'device':
        return AppColors.info;
      case 'communication':
        return AppColors.success;
      case 'organizer':
        return AppColors.warning;
      case 'assistant':
        return AppColors.primary;
      case 'timer':
        return AppColors.secondary;
      case 'routines':
        return AppColors.accent;
      default:
        return AppColors.primary;
    }
  }

  IconData _actionIcon(
      String? iconKey,
      String category,
      String actionId,
      ) {
    final key = (iconKey ?? '').toLowerCase();
    final id = actionId.toLowerCase();

    switch (key) {
      case 'play':
        return Icons.play_arrow_rounded;
      case 'volume':
      case 'volume-2':
        return Icons.volume_up_rounded;
      case 'alarm-clock':
      case 'alarm':
        return Icons.alarm_rounded;
      case 'clock':
        return Icons.schedule_rounded;
      case 'mic':
      case 'microphone':
        return Icons.mic_rounded;
      case 'message':
      case 'messages':
        return Icons.message_outlined;
      case 'phone':
      case 'call':
        return Icons.call_outlined;
      case 'bluetooth':
        return Icons.bluetooth_rounded;
      case 'wifi':
        return Icons.wifi_rounded;
      case 'moon':
      case 'dnd':
        return Icons.do_not_disturb_on_rounded;
      case 'sun':
        return Icons.wb_sunny_rounded;
      case 'book':
        return Icons.menu_book_rounded;
      case 'home':
        return Icons.home_outlined;
      case 'calendar':
        return Icons.calendar_month_outlined;
    }

    if (id.contains('launch') || id.contains('open_app')) {
      return Icons.open_in_new_rounded;
    }

    if (id.contains('call')) {
      return Icons.call_outlined;
    }

    if (id.contains('message') || id.contains('whatsapp')) {
      return Icons.message_outlined;
    }

    if (id.contains('alarm')) {
      return Icons.alarm_rounded;
    }

    if (id.contains('timer')) {
      return Icons.timer_outlined;
    }

    if (id.contains('volume')) {
      return Icons.volume_up_rounded;
    }

    if (id.contains('dnd')) {
      return Icons.do_not_disturb_on_rounded;
    }

    switch (category.toLowerCase()) {
      case 'apps':
      case 'app':
        return Icons.apps_rounded;
      case 'device':
        return Icons.settings_remote_rounded;
      case 'communication':
        return Icons.forum_outlined;
      case 'organizer':
        return Icons.event_note_rounded;
      case 'assistant':
        return Icons.smart_toy_outlined;
      case 'timer':
        return Icons.timer_outlined;
      case 'routines':
        return Icons.auto_awesome_rounded;
      default:
        return Icons.bolt_rounded;
    }
  }
}
