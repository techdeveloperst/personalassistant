import 'package:flutter/material.dart';

import '../models/reminder_model.dart';

class ReminderCard extends StatelessWidget {
  const ReminderCard({
    super.key,
    required this.reminder,
    this.onTap,
    this.onEdit,
    this.onComplete,
    this.onSnooze,
    this.onCancel,
    this.onReactivate,
    this.onDelete,
    this.isUpdating = false,
  });

  final ReminderModel reminder;

  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onComplete;
  final VoidCallback? onSnooze;
  final VoidCallback? onCancel;
  final VoidCallback? onReactivate;
  final VoidCallback? onDelete;

  final bool isUpdating;

  static const Color _primary = Color(0xFF7254D8);
  static const Color _dark = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);

  // ------------------------------------------------------------
  // STATUS
  // ------------------------------------------------------------

  Color get _statusColor {
    if (reminder.isOverdue) {
      return Colors.redAccent;
    }

    switch (reminder.status) {
      case ReminderStatus.active:
        return const Color(0xFF279B78);
      case ReminderStatus.completed:
        return const Color(0xFF4E83D8);
      case ReminderStatus.snoozed:
        return const Color(0xFFE59A40);
      case ReminderStatus.cancelled:
        return _muted;
      case ReminderStatus.expired:
        return Colors.redAccent;
    }
  }

  String get _statusLabel {
    if (reminder.isOverdue) {
      return 'Overdue';
    }

    return reminder.statusLabel;
  }

  IconData get _statusIcon {
    if (reminder.isOverdue) {
      return Icons.warning_amber_rounded;
    }

    switch (reminder.status) {
      case ReminderStatus.active:
        return Icons.notifications_active_outlined;
      case ReminderStatus.completed:
        return Icons.check_circle_outline_rounded;
      case ReminderStatus.snoozed:
        return Icons.snooze_rounded;
      case ReminderStatus.cancelled:
        return Icons.cancel_outlined;
      case ReminderStatus.expired:
        return Icons.timer_off_outlined;
    }
  }

  // ------------------------------------------------------------
  // CATEGORY
  // ------------------------------------------------------------

  Color get _categoryColor {
    switch (reminder.category) {
      case ReminderCategory.personal:
        return const Color(0xFF7254D8);
      case ReminderCategory.work:
        return const Color(0xFF4E83D8);
      case ReminderCategory.study:
        return const Color(0xFF279B78);
      case ReminderCategory.health:
        return Colors.pink;
      case ReminderCategory.shopping:
        return const Color(0xFFE59A40);
      case ReminderCategory.finance:
        return const Color(0xFF279B78);
      case ReminderCategory.birthday:
        return Colors.deepOrange;
      case ReminderCategory.appointment:
        return const Color(0xFF4E83D8);
      case ReminderCategory.medication:
        return Colors.redAccent;
      case ReminderCategory.other:
        return _muted;
    }
  }

  IconData get _categoryIcon {
    switch (reminder.category) {
      case ReminderCategory.personal:
        return Icons.person_outline_rounded;
      case ReminderCategory.work:
        return Icons.work_outline_rounded;
      case ReminderCategory.study:
        return Icons.school_outlined;
      case ReminderCategory.health:
        return Icons.favorite_border_rounded;
      case ReminderCategory.shopping:
        return Icons.shopping_bag_outlined;
      case ReminderCategory.finance:
        return Icons.account_balance_wallet_outlined;
      case ReminderCategory.birthday:
        return Icons.cake_outlined;
      case ReminderCategory.appointment:
        return Icons.event_outlined;
      case ReminderCategory.medication:
        return Icons.medication_outlined;
      case ReminderCategory.other:
        return Icons.category_outlined;
    }
  }

  // ------------------------------------------------------------
  // PRIORITY
  // ------------------------------------------------------------

  Color get _priorityColor {
    switch (reminder.priority) {
      case ReminderPriority.low:
        return const Color(0xFF4E83D8);
      case ReminderPriority.normal:
        return _muted;
      case ReminderPriority.high:
        return const Color(0xFFE59A40);
      case ReminderPriority.urgent:
        return Colors.redAccent;
    }
  }

  // ------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: isUpdating ? 0.65 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(
            color: reminder.isOverdue
                ? Colors.redAccent.withValues(alpha: 0.30)
                : const Color(0xFFECEAF3),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 9,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(19),
          child: InkWell(
            onTap: isUpdating ? null : onTap,
            borderRadius: BorderRadius.circular(19),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 13),
                  _buildTitle(),
                  if (reminder.hasDescription) ...[
                    const SizedBox(height: 7),
                    _buildDescription(),
                  ],
                  const SizedBox(height: 15),
                  _buildSchedule(),
                  const SizedBox(height: 13),
                  _buildRepeatInformation(),
                  const SizedBox(height: 13),
                  _buildNotificationSettings(),
                  if (reminder.hasLocation) ...[
                    const SizedBox(height: 11),
                    _buildLocation(),
                  ],
                  if (reminder.hasLinkedNote ||
                      reminder.hasLinkedTask) ...[
                    const SizedBox(height: 11),
                    _buildLinkedItems(),
                  ],
                  if (reminder.hasTags) ...[
                    const SizedBox(height: 11),
                    _buildTags(),
                  ],
                  if (reminder.isSnoozed &&
                      reminder.nextOccurrenceAt != null) ...[
                    const SizedBox(height: 12),
                    _buildSnoozeInformation(),
                  ],
                  const SizedBox(height: 13),
                  const Divider(
                    height: 1,
                    color: Color(0xFFEFEFF4),
                  ),
                  const SizedBox(height: 12),
                  _buildActions(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // HEADER
  // ------------------------------------------------------------

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 37,
          height: 37,
          decoration: BoxDecoration(
            color: _categoryColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            _categoryIcon,
            color: _categoryColor,
            size: 19,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                reminder.categoryLabel,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              _buildStatusBadge(),
            ],
          ),
        ),
        _buildPriorityBadge(),
        const SizedBox(width: 5),
        _buildMenu(),
      ],
    );
  }

  Widget _buildStatusBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: _statusColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _statusIcon,
            size: 11,
            color: _statusColor,
          ),
          const SizedBox(width: 4),
          Text(
            _statusLabel,
            style: TextStyle(
              color: _statusColor,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriorityBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: _priorityColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        reminder.priorityLabel,
        style: TextStyle(
          color: _priorityColor,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // TITLE
  // ------------------------------------------------------------

  Widget _buildTitle() {
    return Text(
      reminder.displayTitle,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: _dark,
        fontSize: 16,
        fontWeight: FontWeight.w800,
        height: 1.3,
      ),
    );
  }

  Widget _buildDescription() {
    return Text(
      reminder.displayDescription,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: _muted,
        fontSize: 12,
        height: 1.5,
      ),
    );
  }

  // ------------------------------------------------------------
  // SCHEDULE
  // ------------------------------------------------------------

  Widget _buildSchedule() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F4FC),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.notifications_active_outlined,
              color: _primary,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reminder.formattedDate,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  reminder.formattedTime,
                  style: const TextStyle(
                    color: _dark,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (reminder.isRepeating)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 9,
                vertical: 7,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFECE7FC),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.repeat_rounded,
                    color: _primary,
                    size: 13,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Repeat',
                    style: TextStyle(
                      color: _primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // REPEAT INFORMATION
  // ------------------------------------------------------------

  Widget _buildRepeatInformation() {
    return Row(
      children: [
        const Icon(
          Icons.repeat_rounded,
          color: _primary,
          size: 16,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            reminder.repeatLabel,
            style: const TextStyle(
              color: _dark,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (reminder.repeatType == ReminderRepeatType.custom)
          _buildCustomRepeatDays(),
      ],
    );
  }

  Widget _buildCustomRepeatDays() {
    const days = [
      'M',
      'T',
      'W',
      'T',
      'F',
      'S',
      'S',
    ];

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(7, (index) {
        final selected =
        reminder.repeatDays.contains(index + 1);

        return Container(
          width: 21,
          height: 21,
          margin: const EdgeInsets.only(left: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? _primary
                : const Color(0xFFF0EFF4),
            shape: BoxShape.circle,
          ),
          child: Text(
            days[index],
            style: TextStyle(
              color: selected ? Colors.white : _muted,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      }),
    );
  }

  // ------------------------------------------------------------
  // NOTIFICATION SETTINGS
  // ------------------------------------------------------------

  Widget _buildNotificationSettings() {
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        _settingChip(
          icon: reminder.notificationEnabled
              ? Icons.notifications_active_outlined
              : Icons.notifications_off_outlined,
          label: reminder.notificationEnabled
              ? 'Notification on'
              : 'Notification off',
          enabled: reminder.notificationEnabled,
        ),
        _settingChip(
          icon: reminder.soundEnabled
              ? Icons.volume_up_rounded
              : Icons.volume_off_rounded,
          label: reminder.soundEnabled
              ? (reminder.soundName?.trim().isNotEmpty == true
              ? reminder.soundName!
              : 'Sound on')
              : 'Sound off',
          enabled: reminder.soundEnabled,
        ),
        _settingChip(
          icon: reminder.vibrationEnabled
              ? Icons.vibration_rounded
              : Icons.mobile_off_rounded,
          label: reminder.vibrationEnabled
              ? 'Vibration'
              : 'No vibration',
          enabled: reminder.vibrationEnabled,
        ),
        _settingChip(
          icon: Icons.snooze_rounded,
          label: reminder.snoozeEnabled
              ? '${reminder.snoozeDurationMinutes} min snooze'
              : 'Snooze off',
          enabled: reminder.snoozeEnabled,
        ),
      ],
    );
  }

  Widget _settingChip({
    required IconData icon,
    required String label,
    required bool enabled,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: enabled
            ? const Color(0xFFF5F3FA)
            : const Color(0xFFF0EFF3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: enabled ? _primary : _muted,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: enabled ? _dark : _muted,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // LOCATION
  // ------------------------------------------------------------

  Widget _buildLocation() {
    return _metadataRow(
      icon: Icons.location_on_outlined,
      label: reminder.location!,
      color: const Color(0xFF4E83D8),
    );
  }

  // ------------------------------------------------------------
  // LINKED ITEMS
  // ------------------------------------------------------------

  Widget _buildLinkedItems() {
    return Wrap(
      spacing: 8,
      runSpacing: 7,
      children: [
        if (reminder.hasLinkedNote)
          _linkedChip(
            Icons.sticky_note_2_outlined,
            'Linked note',
          ),
        if (reminder.hasLinkedTask)
          _linkedChip(
            Icons.task_alt_rounded,
            'Linked task',
          ),
      ],
    );
  }

  Widget _linkedChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF3FF),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: const Color(0xFF4E83D8),
            size: 13,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF4E83D8),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metadataRow({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          color: color,
          size: 15,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // TAGS
  // ------------------------------------------------------------

  Widget _buildTags() {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: reminder.tags.take(4).map((tag) {
        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F2FA),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            '#$tag',
            style: const TextStyle(
              color: _primary,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }).toList(),
    );
  }

  // ------------------------------------------------------------
  // SNOOZE INFORMATION
  // ------------------------------------------------------------

  Widget _buildSnoozeInformation() {
    final next = reminder.nextOccurrenceAt!.toLocal();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.snooze_rounded,
            color: Color(0xFFE59A40),
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Snoozed until ${_formatDateTime(next)}',
              style: const TextStyle(
                color: Color(0xFF9B6724),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '${reminder.currentSnoozeCount}/${reminder.maxSnoozeCount}',
            style: const TextStyle(
              color: Color(0xFF9B6724),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // ACTIONS
  // ------------------------------------------------------------

  Widget _buildActions() {
    final actions = <Widget>[];

    if (reminder.isActive && onComplete != null) {
      actions.add(
        Expanded(
          child: OutlinedButton.icon(
            onPressed: isUpdating ? null : onComplete,
            icon: const Icon(
              Icons.check_rounded,
              size: 16,
            ),
            label: const Text('Complete'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF279B78),
              side: const BorderSide(
                color: Color(0xFFBCE5D7),
              ),
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      );
    }

    if (reminder.canSnooze && onSnooze != null) {
      if (actions.isNotEmpty) {
        actions.add(const SizedBox(width: 7));
      }

      actions.add(
        Expanded(
          child: OutlinedButton.icon(
            onPressed: isUpdating ? null : onSnooze,
            icon: const Icon(
              Icons.snooze_rounded,
              size: 16,
            ),
            label: const Text('Snooze'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFE59A40),
              side: const BorderSide(
                color: Color(0xFFFFDDB5),
              ),
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      );
    }

    if (actions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Row(children: actions);
  }

  // ------------------------------------------------------------
  // MENU
  // ------------------------------------------------------------

  Widget _buildMenu() {
    final items = <PopupMenuEntry<String>>[];

    if (onEdit != null &&
        reminder.status != ReminderStatus.completed &&
        reminder.status != ReminderStatus.expired) {
      items.add(
        const PopupMenuItem(
          value: 'edit',
          child: _ReminderMenuLabel(
            icon: Icons.edit_outlined,
            label: 'Edit reminder',
          ),
        ),
      );
    }

    // A snoozed reminder is still pending, so it must remain cancellable.
    if ((reminder.isActive || reminder.isSnoozed) && onCancel != null) {
      items.add(
        const PopupMenuItem(
          value: 'cancel',
          child: _ReminderMenuLabel(
            icon: Icons.cancel_outlined,
            label: 'Cancel reminder',
          ),
        ),
      );
    }

    if ((reminder.isCancelled || reminder.isCompleted ||
        reminder.isExpired) &&
        onReactivate != null) {
      items.add(
        const PopupMenuItem(
          value: 'reactivate',
          child: _ReminderMenuLabel(
            icon: Icons.refresh_rounded,
            label: 'Reactivate',
          ),
        ),
      );
    }

    if (onDelete != null) {
      items.add(
        const PopupMenuItem(
          value: 'delete',
          child: _ReminderMenuLabel(
            icon: Icons.delete_outline_rounded,
            label: 'Delete reminder',
            destructive: true,
          ),
        ),
      );
    }

    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    return PopupMenuButton<String>(
      tooltip: 'Reminder options',
      enabled: !isUpdating,
      icon: const Icon(
        Icons.more_vert_rounded,
        color: _muted,
      ),
      onSelected: (value) {
        switch (value) {
          case 'edit':
            onEdit?.call();
            break;
          case 'cancel':
            onCancel?.call();
            break;
          case 'reactivate':
            onReactivate?.call();
            break;
          case 'delete':
            onDelete?.call();
            break;
        }
      },
      itemBuilder: (context) => items,
    );
  }

  // ------------------------------------------------------------
  // DATE FORMATTING
  // ------------------------------------------------------------

  String _formatDateTime(DateTime date) {
    return '${_formatDate(date)} at ${_formatTime(date)}';
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String _formatTime(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }
}

class _ReminderMenuLabel extends StatelessWidget {
  const _ReminderMenuLabel({
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? Colors.redAccent
        : const Color(0xFF25213A);

    return Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 11),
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
