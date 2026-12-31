
import 'package:flutter/material.dart';

import '../models/alarm_model.dart';

class AlarmCard extends StatelessWidget {
  const AlarmCard({
    super.key,
    required this.alarm,
    this.onTap,
    this.onToggle,
    this.onEdit,
    this.onDelete,
    this.onSnooze,
    this.isUpdating = false,
  });

  final AlarmModel alarm;

  /// Opens the alarm details screen.
  final VoidCallback? onTap;

  /// Called with true when enabling, false when disabling.
  final ValueChanged<bool>? onToggle;

  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onSnooze;

  /// Disable actions while the provider is updating this alarm.
  final bool isUpdating;

  static const Color _primary = Color(0xFF7254D8);
  static const Color _dark = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);

  // ------------------------------------------------------------
  // STATUS
  // ------------------------------------------------------------

  String get _statusLabel {
    switch (alarm.status) {
      case AlarmStatus.active:
        return 'Active';
      case AlarmStatus.disabled:
        return 'Disabled';
      case AlarmStatus.ringing:
        return 'Ringing';
      case AlarmStatus.snoozed:
        return 'Snoozed';
      case AlarmStatus.completed:
        return 'Completed';
      case AlarmStatus.cancelled:
        return 'Cancelled';
    }
  }

  Color get _statusColor {
    switch (alarm.status) {
      case AlarmStatus.active:
        return const Color(0xFF279B78);
      case AlarmStatus.disabled:
        return _muted;
      case AlarmStatus.ringing:
        return Colors.redAccent;
      case AlarmStatus.snoozed:
        return const Color(0xFFE59A40);
      case AlarmStatus.completed:
        return const Color(0xFF4E83D8);
      case AlarmStatus.cancelled:
        return Colors.redAccent;
    }
  }

  bool get _canToggle =>
      alarm.status == AlarmStatus.active ||
          alarm.status == AlarmStatus.disabled;

  bool get _isSwitchEnabled =>
      alarm.status == AlarmStatus.active;

  bool get _canShowSnooze =>
      alarm.canSnooze && onSnooze != null;

  // ------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: isUpdating ? 0.65 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(
            color: alarm.isRinging
                ? Colors.redAccent.withValues(alpha: 0.35)
                : const Color(0xFFECEAF3),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 10,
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
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 15),
                  _buildTime(),
                  const SizedBox(height: 5),
                  Text(
                    alarm.formattedDate,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (alarm.hasDescription) ...[
                    const SizedBox(height: 10),
                    Text(
                      alarm.displayDescription,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _buildRepeatInformation(),
                  const SizedBox(height: 14),
                  const Divider(
                    height: 1,
                    color: Color(0xFFEFEFF4),
                  ),
                  const SizedBox(height: 12),
                  _buildSettings(),
                  if (alarm.isSnoozed &&
                      alarm.nextOccurrenceAt != null) ...[
                    const SizedBox(height: 12),
                    _buildSnoozeInformation(),
                  ],
                  if (alarm.isRinging) ...[
                    const SizedBox(height: 12),
                    _buildRingingInformation(),
                  ],
                  if (onEdit != null ||
                      onDelete != null ||
                      _canShowSnooze)
                    ...[
                      const SizedBox(height: 12),
                      _buildActions(),
                    ],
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
          width: 39,
          height: 39,
          decoration: BoxDecoration(
            color: _statusColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            _statusIcon,
            color: _statusColor,
            size: 21,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                alarm.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _dark,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              _buildStatusBadge(),
            ],
          ),
        ),
        if (_canToggle && onToggle != null)
          Switch.adaptive(
            value: _isSwitchEnabled,
            activeTrackColor: _primary,
            onChanged: isUpdating
                ? null
                : onToggle,
          )
        else
          Icon(
            Icons.more_time_rounded,
            color: _muted.withValues(alpha: 0.7),
            size: 22,
          ),
      ],
    );
  }

  IconData get _statusIcon {
    switch (alarm.status) {
      case AlarmStatus.active:
        return Icons.alarm_rounded;
      case AlarmStatus.disabled:
        return Icons.alarm_off_rounded;
      case AlarmStatus.ringing:
        return Icons.notifications_active_rounded;
      case AlarmStatus.snoozed:
        return Icons.snooze_rounded;
      case AlarmStatus.completed:
        return Icons.check_circle_outline_rounded;
      case AlarmStatus.cancelled:
        return Icons.cancel_outlined;
    }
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
      child: Text(
        _statusLabel,
        style: TextStyle(
          color: _statusColor,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // TIME
  // ------------------------------------------------------------

  Widget _buildTime() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          alarm.formattedTime,
          style: const TextStyle(
            color: _dark,
            fontSize: 34,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
        ),
        const Spacer(),
        if (alarm.isRepeating)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 7,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFF0ECFF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.repeat_rounded,
                  color: _primary,
                  size: 14,
                ),
                SizedBox(width: 5),
                Text(
                  'Repeating',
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
    );
  }

  // ------------------------------------------------------------
  // REPEAT INFORMATION
  // ------------------------------------------------------------

  Widget _buildRepeatInformation() {
    return Row(
      children: [
        const Icon(
          Icons.calendar_month_outlined,
          color: _primary,
          size: 16,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            alarm.repeatLabel,
            style: const TextStyle(
              color: _dark,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (alarm.repeatType == AlarmRepeatType.custom)
          _buildCustomDayIndicators(),
      ],
    );
  }

  Widget _buildCustomDayIndicators() {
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
        final selected = alarm.repeatDays.contains(index + 1);

        return Container(
          width: 22,
          height: 22,
          margin: const EdgeInsets.only(left: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? _primary
                : const Color(0xFFF1F0F5),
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
  // SETTINGS
  // ------------------------------------------------------------

  Widget _buildSettings() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _settingChip(
          icon: alarm.soundEnabled
              ? Icons.volume_up_rounded
              : Icons.volume_off_rounded,
          label: alarm.soundEnabled
              ? (alarm.soundName?.trim().isNotEmpty == true
              ? alarm.soundName!
              : 'Sound on')
              : 'Sound off',
          enabled: alarm.soundEnabled,
        ),
        _settingChip(
          icon: alarm.vibrationEnabled
              ? Icons.vibration_rounded
              : Icons.mobile_off_rounded,
          label: alarm.vibrationEnabled
              ? 'Vibration'
              : 'No vibration',
          enabled: alarm.vibrationEnabled,
        ),
        _settingChip(
          icon: Icons.snooze_rounded,
          label: alarm.snoozeEnabled
              ? '${alarm.snoozeDurationMinutes} min snooze'
              : 'Snooze off',
          enabled: alarm.snoozeEnabled,
        ),
        if (alarm.gradualVolume)
          _settingChip(
            icon: Icons.trending_up_rounded,
            label: 'Gradual volume',
            enabled: true,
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
        horizontal: 9,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: enabled
            ? const Color(0xFFF5F3FA)
            : const Color(0xFFF0EFF3),
        borderRadius: BorderRadius.circular(9),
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
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // SNOOZE INFORMATION
  // ------------------------------------------------------------

  Widget _buildSnoozeInformation() {
    final next = alarm.nextOccurrenceAt!.toLocal();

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
              'Snoozed until ${_formatTime(next)}',
              style: const TextStyle(
                color: Color(0xFF9B6724),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '${alarm.currentSnoozeCount}/${alarm.maxSnoozeCount}',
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
  // RINGING INFORMATION
  // ------------------------------------------------------------

  Widget _buildRingingInformation() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEEEE),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.notifications_active_rounded,
            color: Colors.redAccent,
            size: 17,
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Alarm is ringing',
              style: TextStyle(
                color: Colors.redAccent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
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
    return Row(
      children: [
        if (_canShowSnooze)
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
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ),
        if (_canShowSnooze && onEdit != null)
          const SizedBox(width: 8),
        if (onEdit != null)
          Expanded(
            child: OutlinedButton.icon(
              onPressed: isUpdating ? null : onEdit,
              icon: const Icon(
                Icons.edit_outlined,
                size: 16,
              ),
              label: const Text('Edit'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _primary,
                side: const BorderSide(
                  color: Color(0xFFD9D0F7),
                ),
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ),
        if (onDelete != null) ...[
          const SizedBox(width: 5),
          IconButton(
            tooltip: 'Delete alarm',
            onPressed: isUpdating ? null : onDelete,
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
            ),
          ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------
  // FORMATTING
  // ------------------------------------------------------------

  String _formatTime(DateTime date) {
    final hour = date.hour % 12 == 0
        ? 12
        : date.hour % 12;

    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }
}
