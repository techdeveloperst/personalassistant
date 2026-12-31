
import 'package:flutter/material.dart';

import '../models/app_command_model.dart';

class AppCommandTile extends StatelessWidget {
  final AppCommandModel command;

  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onToggleStatus;
  final VoidCallback? onApprove;
  final bool isUpdating;

  const AppCommandTile({
    super.key,
    required this.command,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.onToggleStatus,
    this.onApprove,
    this.isUpdating = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Opacity(
      opacity: isUpdating ? 0.65 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFFECEAF3),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 10,
              offset: const Offset(0, 3),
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
                  _buildHeader(theme),
                  const SizedBox(height: 13),
                  _buildPhraseSection(),
                  const SizedBox(height: 12),
                  _buildActionInformation(),
                  const SizedBox(height: 13),
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  _buildFooter(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildActionIcon(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                command.commandName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF29263D),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                command.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF858195),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        _buildStatusBadge(),
        _buildMenu(),
      ],
    );
  }

  Widget _buildActionIcon() {
    return Container(
      width: 45,
      height: 45,
      decoration: BoxDecoration(
        color: const Color(0xFFEDE9FC),
        borderRadius: BorderRadius.circular(13),
      ),
      child: const Icon(
        Icons.record_voice_over_rounded,
        color: Color(0xFF6750A4),
        size: 23,
      ),
    );
  }

  Widget _buildPhraseSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F6FB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.mic_none_rounded,
                color: Color(0xFF7666C5),
                size: 16,
              ),
              SizedBox(width: 6),
              Text(
                'VOICE COMMAND',
                style: TextStyle(
                  color: Color(0xFF77738D),
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            '"${command.primaryPhrase}"',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: Color(0xFF37334D),
              fontSize: 14,
            ),
          ),
          if (command.alternativePhrases.isNotEmpty) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: command.alternativePhrases
                  .map(
                    (phrase) => _phraseChip(phrase),
              )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _phraseChip(String phrase) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color(0xFFE6E2F1),
        ),
      ),
      child: Text(
        phrase,
        style: const TextStyle(
          fontSize: 11,
          color: Color(0xFF77738D),
        ),
      ),
    );
  }

  Widget _buildActionInformation() {
    return Row(
      children: [
        const Icon(
          Icons.bolt_rounded,
          color: Color(0xFF9278D9),
          size: 17,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            _actionTypeLabel(command.actionType),
            style: const TextStyle(
              color: Color(0xFF77758A),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        if (command.executionCount > 0)
          Text(
            '${command.executionCount} uses',
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF89869A),
            ),
          ),
      ],
    );
  }

  String _actionTypeLabel(AppCommandActionType type) {
    switch (type) {
      case AppCommandActionType.launchApp:
        return 'Launch application';
      case AppCommandActionType.openFeature:
        return 'Open application feature';
      case AppCommandActionType.openUrl:
        return 'Open URL';
      case AppCommandActionType.customIntent:
        return 'Custom application action';
      case AppCommandActionType.unsupported:
        return 'Unsupported action';
    }

    // Defensive fallback if a new action type is added in the future.
    return 'Unknown action';
  }

  Widget _buildStatusBadge() {
    final status = command.status;

    late final String label;
    late final Color background;
    late final Color foreground;

    switch (status) {
      case AppCommandStatus.active:
        label = 'Active';
        background = const Color(0xFFE4F5EC);
        foreground = const Color(0xFF25865C);
        break;
      case AppCommandStatus.pendingApproval:
        label = 'Pending';
        background = const Color(0xFFFFF3DF);
        foreground = const Color(0xFFB7791F);
        break;
      case AppCommandStatus.revoked:
        label = 'Revoked';
        background = const Color(0xFFFFEEEE);
        foreground = const Color(0xFFC35F5F);
        break;
      case AppCommandStatus.disabled:
        label = 'Disabled';
        background = const Color(0xFFF0EFF4);
        foreground = const Color(0xFF77758A);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildMenu() {
    return PopupMenuButton<String>(
      tooltip: 'Command options',
      padding: EdgeInsets.zero,
      icon: const Icon(
        Icons.more_vert_rounded,
        color: Color(0xFF89869A),
      ),
      onSelected: (value) {
        switch (value) {
          case 'edit':
            onEdit?.call();
            break;
          case 'toggle':
            onToggleStatus?.call();
            break;
          case 'approve':
            onApprove?.call();
            break;
          case 'delete':
            onDelete?.call();
            break;
        }
      },
      itemBuilder: (context) {
        return [
          if (onEdit != null)
            const PopupMenuItem(
              value: 'edit',
              child: _MenuLabel(
                icon: Icons.edit_outlined,
                label: 'Edit command',
              ),
            ),
          if (onApprove != null &&
              command.status == AppCommandStatus.pendingApproval)
            const PopupMenuItem(
              value: 'approve',
              child: _MenuLabel(
                icon: Icons.check_circle_outline,
                label: 'Approve command',
              ),
            ),
          if (onToggleStatus != null)
            PopupMenuItem(
              value: 'toggle',
              child: _MenuLabel(
                icon: Icons.toggle_on_outlined,
                label: command.status == AppCommandStatus.active
                    ? 'Disable command'
                    : 'Enable command',
              ),
            ),
          if (onDelete != null)
            const PopupMenuItem(
              value: 'delete',
              child: _MenuLabel(
                icon: Icons.delete_outline_rounded,
                label: 'Delete command',
                destructive: true,
              ),
            ),
        ];
      },
    );
  }

  Widget _buildFooter() {
    return Row(
      children: [
        Expanded(
          child: Text(
            command.description?.trim().isNotEmpty == true
                ? command.description!
                : 'Custom voice command',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF89869A),
              fontSize: 11,
            ),
          ),
        ),
        if (isUpdating)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          const Icon(
            Icons.arrow_forward_ios_rounded,
            size: 13,
            color: Color(0xFFAAA6B9),
          ),
      ],
    );
  }
}

class _MenuLabel extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool destructive;

  const _MenuLabel({
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? const Color(0xFFC35F5F)
        : const Color(0xFF555168);

    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(color: color),
        ),
      ],
    );
  }
}
