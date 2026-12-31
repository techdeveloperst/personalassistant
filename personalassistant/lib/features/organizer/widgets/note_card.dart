
import 'package:flutter/material.dart';

import '../models/note_model.dart';

class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    this.onTap,
    this.onEdit,
    this.onTogglePin,
    this.onToggleFavorite,
    this.onArchive,
    this.onRestore,
    this.onDelete,
    this.onPermanentDelete,
    this.onReminderTap,
    this.isUpdating = false,
  });

  final NoteModel note;

  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onTogglePin;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onArchive;
  final VoidCallback? onRestore;
  final VoidCallback? onDelete;
  final VoidCallback? onPermanentDelete;
  final VoidCallback? onReminderTap;

  final bool isUpdating;

  static const Color _primary = Color(0xFF7254D8);
  static const Color _dark = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);

  // ------------------------------------------------------------
  // STATUS
  // ------------------------------------------------------------

  Color get _statusColor {
    switch (note.status) {
      case NoteStatus.active:
        return const Color(0xFF279B78);
      case NoteStatus.archived:
        return const Color(0xFFE59A40);
      case NoteStatus.deleted:
        return Colors.redAccent;
    }
  }

  // ------------------------------------------------------------
  // PRIORITY
  // ------------------------------------------------------------

  Color get _priorityColor {
    switch (note.priority) {
      case NotePriority.low:
        return const Color(0xFF4E83D8);
      case NotePriority.normal:
        return _muted;
      case NotePriority.high:
        return const Color(0xFFE59A40);
      case NotePriority.urgent:
        return Colors.redAccent;
    }
  }

  // ------------------------------------------------------------
  // NOTE TYPE
  // ------------------------------------------------------------

  IconData get _typeIcon {
    switch (note.type) {
      case NoteType.text:
        return Icons.description_outlined;
      case NoteType.checklist:
        return Icons.checklist_rounded;
      case NoteType.voice:
        return Icons.mic_none_rounded;
    }
  }

  Color get _typeColor {
    switch (note.type) {
      case NoteType.text:
        return const Color(0xFF7254D8);
      case NoteType.checklist:
        return const Color(0xFF279B78);
      case NoteType.voice:
        return const Color(0xFF4E83D8);
    }
  }

  Color get _typeBackground {
    return _typeColor.withValues(alpha: 0.10);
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
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: note.isDeleted
                ? Colors.redAccent.withValues(alpha: 0.25)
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
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: isUpdating ? null : onTap,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 12),
                  _buildTitle(),
                  const SizedBox(height: 7),
                  _buildPreview(),
                  if (note.isChecklist) ...[
                    const SizedBox(height: 13),
                    _buildChecklistProgress(),
                  ],
                  if (note.hasTags) ...[
                    const SizedBox(height: 12),
                    _buildTags(),
                  ],
                  const SizedBox(height: 13),
                  _buildFooter(),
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
          width: 35,
          height: 35,
          decoration: BoxDecoration(
            color: _typeBackground,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            _typeIcon,
            color: _typeColor,
            size: 19,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                note.displayCategory,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                note.typeLabel,
                style: TextStyle(
                  color: _typeColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        if (note.isPinned)
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Icon(
              Icons.push_pin_rounded,
              size: 17,
              color: _primary,
            ),
          ),
        if (note.isFavorite)
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Icon(
              Icons.favorite_rounded,
              size: 17,
              color: Colors.pink,
            ),
          ),
        _buildMenu(),
      ],
    );
  }

  // ------------------------------------------------------------
  // TITLE
  // ------------------------------------------------------------

  Widget _buildTitle() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            note.displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _dark,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              height: 1.3,
            ),
          ),
        ),
        const SizedBox(width: 8),
        _buildPriorityBadge(),
      ],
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
        note.priorityLabel,
        style: TextStyle(
          color: _priorityColor,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // CONTENT PREVIEW
  // ------------------------------------------------------------

  Widget _buildPreview() {
    if (note.isVoiceNote) {
      return _buildVoicePreview();
    }

    return Text(
      note.previewContent,
      maxLines: note.isChecklist ? 2 : 3,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: _muted,
        fontSize: 12,
        height: 1.5,
      ),
    );
  }

  Widget _buildVoicePreview() {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFEDF3FF),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.graphic_eq_rounded,
            color: Color(0xFF4E83D8),
            size: 20,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              note.hasAudio
                  ? 'Voice recording available'
                  : 'Voice recording not available',
              style: const TextStyle(
                color: Color(0xFF4E83D8),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (note.audioDurationSeconds != null)
            Text(
              _formatDuration(note.audioDurationSeconds!),
              style: const TextStyle(
                color: Color(0xFF4E83D8),
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // CHECKLIST PROGRESS
  // ------------------------------------------------------------

  Widget _buildChecklistProgress() {
    final total = note.checklistTotalCount;
    final completed = note.checklistCompletedCount;
    final progress = note.checklistProgress;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.checklist_rounded,
              size: 16,
              color: Color(0xFF279B78),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '$completed of $total completed',
                style: const TextStyle(
                  color: _dark,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${(progress * 100).round()}%',
              style: const TextStyle(
                color: Color(0xFF279B78),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: const Color(0xFFE8F3EE),
            valueColor: const AlwaysStoppedAnimation<Color>(
              Color(0xFF279B78),
            ),
          ),
        ),
        if (note.checklistItems.isNotEmpty) ...[
          const SizedBox(height: 9),
          ...note.checklistItems.take(3).map(
                (item) => _buildChecklistItem(item),
          ),
          if (note.checklistItems.length > 3)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '+${note.checklistItems.length - 3} more items',
                style: const TextStyle(
                  color: _muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildChecklistItem(NoteChecklistItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          Icon(
            item.isCompleted
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 15,
            color: item.isCompleted
                ? const Color(0xFF279B78)
                : _muted,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: item.isCompleted ? _muted : _dark,
                fontSize: 11,
                decoration: item.isCompleted
                    ? TextDecoration.lineThrough
                    : TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // TAGS
  // ------------------------------------------------------------

  Widget _buildTags() {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: note.tags.take(4).map((tag) {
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
  // FOOTER
  // ------------------------------------------------------------

  Widget _buildFooter() {
    return Row(
      children: [
        Icon(
          _statusIcon,
          size: 14,
          color: _statusColor,
        ),
        const SizedBox(width: 5),
        Text(
          note.statusLabel,
          style: TextStyle(
            color: _statusColor,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 12),
        const Icon(
          Icons.access_time_rounded,
          size: 14,
          color: _muted,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            _formatDate(note.updatedAt),
            style: const TextStyle(
              color: _muted,
              fontSize: 10,
            ),
          ),
        ),
        if (note.hasReminder)
          InkWell(
            onTap: isUpdating ? null : onReminderTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    size: 15,
                    color: _primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _formatDate(note.reminderAt!),
                    style: const TextStyle(
                      color: _primary,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  IconData get _statusIcon {
    switch (note.status) {
      case NoteStatus.active:
        return Icons.circle;
      case NoteStatus.archived:
        return Icons.archive_outlined;
      case NoteStatus.deleted:
        return Icons.delete_outline_rounded;
    }
  }

  // ------------------------------------------------------------
  // MENU
  // ------------------------------------------------------------

  Widget _buildMenu() {
    final items = <PopupMenuEntry<String>>[];

    if (!note.isDeleted) {
      if (onEdit != null) {
        items.add(
          const PopupMenuItem(
            value: 'edit',
            child: _NoteMenuLabel(
              icon: Icons.edit_outlined,
              label: 'Edit note',
            ),
          ),
        );
      }

      if (onTogglePin != null) {
        items.add(
          PopupMenuItem(
            value: 'pin',
            child: _NoteMenuLabel(
              icon: note.isPinned
                  ? Icons.push_pin_outlined
                  : Icons.push_pin_rounded,
              label: note.isPinned ? 'Unpin' : 'Pin',
            ),
          ),
        );
      }

      if (onToggleFavorite != null) {
        items.add(
          PopupMenuItem(
            value: 'favorite',
            child: _NoteMenuLabel(
              icon: note.isFavorite
                  ? Icons.favorite_border_rounded
                  : Icons.favorite_rounded,
              label: note.isFavorite
                  ? 'Remove favorite'
                  : 'Add to favorites',
            ),
          ),
        );
      }
    }

    if (note.isActive) {
      if (onArchive != null) {
        items.add(
          const PopupMenuItem(
            value: 'archive',
            child: _NoteMenuLabel(
              icon: Icons.archive_outlined,
              label: 'Archive',
            ),
          ),
        );
      }

      if (onDelete != null) {
        items.add(
          const PopupMenuItem(
            value: 'trash',
            child: _NoteMenuLabel(
              icon: Icons.delete_outline_rounded,
              label: 'Move to trash',
              destructive: true,
            ),
          ),
        );
      }
    }

    if (note.isArchived) {
      if (onRestore != null) {
        items.add(
          const PopupMenuItem(
            value: 'restore',
            child: _NoteMenuLabel(
              icon: Icons.unarchive_outlined,
              label: 'Restore',
            ),
          ),
        );
      }

      if (onDelete != null) {
        items.add(
          const PopupMenuItem(
            value: 'trash',
            child: _NoteMenuLabel(
              icon: Icons.delete_outline_rounded,
              label: 'Move to trash',
              destructive: true,
            ),
          ),
        );
      }
    }

    if (note.isDeleted) {
      if (onRestore != null) {
        items.add(
          const PopupMenuItem(
            value: 'restore',
            child: _NoteMenuLabel(
              icon: Icons.restore_rounded,
              label: 'Restore note',
            ),
          ),
        );
      }

      if (onPermanentDelete != null) {
        items.add(
          const PopupMenuItem(
            value: 'permanent',
            child: _NoteMenuLabel(
              icon: Icons.delete_forever_outlined,
              label: 'Delete permanently',
              destructive: true,
            ),
          ),
        );
      }
    }

    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    return PopupMenuButton<String>(
      tooltip: 'Note options',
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
          case 'pin':
            onTogglePin?.call();
            break;
          case 'favorite':
            onToggleFavorite?.call();
            break;
          case 'archive':
            onArchive?.call();
            break;
          case 'restore':
            onRestore?.call();
            break;
          case 'trash':
            onDelete?.call();
            break;
          case 'permanent':
            onPermanentDelete?.call();
            break;
        }
      },
      itemBuilder: (context) => items,
    );
  }

  // ------------------------------------------------------------
  // FORMATTING
  // ------------------------------------------------------------

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);
    final dateOnly = DateTime(
      local.year,
      local.month,
      local.day,
    );

    if (dateOnly == today) {
      return 'Today, ${_formatTime(local)}';
    }

    if (dateOnly == today.subtract(const Duration(days: 1))) {
      return 'Yesterday, ${_formatTime(local)}';
    }

    return '${local.day}/${local.month}/${local.year}';
  }

  String _formatTime(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;

    return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
  }
}

class _NoteMenuLabel extends StatelessWidget {
  const _NoteMenuLabel({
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
