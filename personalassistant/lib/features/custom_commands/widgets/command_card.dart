
import 'package:flutter/material.dart';

import '../models/custom_command_model.dart';

class CommandCard extends StatelessWidget {
  final CustomCommandModel command;

  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final ValueChanged<bool>? onEnabledChanged;

  const CommandCard({
    super.key,
    required this.command,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.onEnabledChanged,
  });

  static const Color _purple = Color(0xFF7655D9);
  static const Color _lightPurple = Color(0xFFF1EDFF);
  static const Color _textPrimary = Color(0xFF252238);
  static const Color _textSecondary = Color(0xFF77748A);
  static const Color _border = Color(0xFFECEAF2);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.025),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context),
              const SizedBox(height: 14),
              _buildPhraseSection(),
              if ((command.description ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  command.description!.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _buildActionSection(),
              const SizedBox(height: 14),
              _buildFooter(context),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // HEADER
  // ---------------------------------------------------------------------------

  Widget _buildHeader(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildCategoryIcon(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                command.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  _buildStatusIndicator(),
                  const SizedBox(width: 6),
                  Text(
                    command.isEnabled ? 'Enabled' : 'Disabled',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: command.isEnabled
                          ? const Color(0xFF249B70)
                          : _textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    '•',
                    style: TextStyle(color: _textSecondary),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _categoryLabel(command.category),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: _textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _buildRiskBadge(),
        if (onEdit != null || onDelete != null) ...[
          const SizedBox(width: 4),
          _buildMenu(context),
        ],
      ],
    );
  }

  Widget _buildCategoryIcon() {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: _lightPurple,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        _categoryIcon(command.category),
        color: _purple,
        size: 21,
      ),
    );
  }

  Widget _buildStatusIndicator() {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: command.isEnabled
            ? const Color(0xFF28B47D)
            : const Color(0xFFAAA7B5),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // VOICE PHRASE
  // ---------------------------------------------------------------------------

  Widget _buildPhraseSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F7FC),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.mic_none_rounded,
            size: 18,
            color: _purple,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'VOICE PHRASE',
                  style: TextStyle(
                    fontSize: 9,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w800,
                    color: _textSecondary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '"${command.phrase}"',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                    height: 1.35,
                  ),
                ),
                if (command.alternativePhrases.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(
                    '+ ${command.alternativePhrases.length} alternative '
                        '${command.alternativePhrases.length == 1 ? 'phrase' : 'phrases'}',
                    style: const TextStyle(
                      fontSize: 10,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ACTION
  // ---------------------------------------------------------------------------

  Widget _buildActionSection() {
    return Row(
      children: [
        const Icon(
          Icons.bolt_rounded,
          size: 17,
          color: _purple,
        ),
        const SizedBox(width: 7),
        const Text(
          'Action',
          style: TextStyle(
            fontSize: 11,
            color: _textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _formatActionId(command.actionId),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: _textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // FOOTER
  // ---------------------------------------------------------------------------

  Widget _buildFooter(BuildContext context) {
    return Column(
      children: [
        const Divider(height: 1, color: _border),
        const SizedBox(height: 12),
        Row(
          children: [
            _buildInputType(
              icon: Icons.mic_rounded,
              label: 'Voice',
              enabled: command.voiceEnabled,
            ),
            const SizedBox(width: 12),
            _buildInputType(
              icon: Icons.keyboard_rounded,
              label: 'Text',
              enabled: command.textEnabled,
            ),
            if (command.requiresConfirmation) ...[
              const SizedBox(width: 12),
              const Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 14,
                      color: Color(0xFFD28A28),
                    ),
                    SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Confirmation',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFD28A28),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else
              const Spacer(),
            if (onEnabledChanged != null)
              Transform.scale(
                scale: 0.8,
                child: Switch.adaptive(
                  value: command.isEnabled,
                  activeTrackColor: _purple,
                  onChanged: onEnabledChanged,
                ),
              ),
          ],
        ),
        if (command.requiredPermissions.isNotEmpty) ...[
          const SizedBox(height: 10),
          _buildPermissions(),
        ],
        if (command.usageCount > 0) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.trending_up_rounded,
                size: 13,
                color: _textSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                'Used ${command.usageCount} '
                    '${command.usageCount == 1 ? 'time' : 'times'}',
                style: const TextStyle(
                  fontSize: 10,
                  color: _textSecondary,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildInputType({
    required IconData icon,
    required String label,
    required bool enabled,
  }) {
    final color = enabled ? _purple : const Color(0xFFB7B4C0);

    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissions() {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: command.requiredPermissions.map((permission) {
        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F1F8),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            _formatPermission(permission.toString()),
            style: const TextStyle(
              fontSize: 9,
              color: _textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }).toList(),
    );
  }

  // ---------------------------------------------------------------------------
  // RISK BADGE
  // ---------------------------------------------------------------------------

  Widget _buildRiskBadge() {
    final color = _riskColor(command.risk);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        _riskLabel(command.risk),
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // MENU
  // ---------------------------------------------------------------------------

  Widget _buildMenu(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Command options',
      icon: const Icon(
        Icons.more_vert_rounded,
        color: _textSecondary,
        size: 21,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
      ),
      onSelected: (value) {
        if (value == 'edit') {
          onEdit?.call();
        } else if (value == 'delete') {
          _confirmDelete(context);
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
                  color: _purple,
                ),
                SizedBox(width: 10),
                Text('Edit command'),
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
                  color: Color(0xFFD9534F),
                ),
                SizedBox(width: 10),
                Text(
                  'Delete command',
                  style: TextStyle(
                    color: Color(0xFFD9534F),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text('Delete command?'),
          content: Text(
            'Are you sure you want to delete "${command.name}"? '
                'This command will no longer be available to Kutty.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD9534F),
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete == true) {
      onDelete?.call();
    }
  }

  // ---------------------------------------------------------------------------
  // DISPLAY HELPERS
  // ---------------------------------------------------------------------------

  String _categoryLabel(CustomCommandCategory category) {
    switch (category) {
      case CustomCommandCategory.apps:
        return 'Applications';
      case CustomCommandCategory.communication:
        return 'Communication';
      case CustomCommandCategory.organizer:
        return 'Organizer';
      case CustomCommandCategory.deviceControls:
        return 'Device Controls';
      case CustomCommandCategory.routines:
        return 'Routines';
      case CustomCommandCategory.navigation:
        return 'Navigation';
      case CustomCommandCategory.general:
        return 'General';
    }
  }

  IconData _categoryIcon(CustomCommandCategory category) {
    switch (category) {
      case CustomCommandCategory.apps:
        return Icons.apps_rounded;
      case CustomCommandCategory.communication:
        return Icons.forum_outlined;
      case CustomCommandCategory.organizer:
        return Icons.calendar_month_rounded;
      case CustomCommandCategory.deviceControls:
        return Icons.settings_remote_rounded;
      case CustomCommandCategory.routines:
        return Icons.auto_awesome_rounded;
      case CustomCommandCategory.navigation:
        return Icons.navigation_rounded;
      case CustomCommandCategory.general:
        return Icons.tune_rounded;
    }
  }

  Color _riskColor(CustomCommandRisk risk) {
    switch (risk) {
      case CustomCommandRisk.low:
        return const Color(0xFF249B70);
      case CustomCommandRisk.medium:
        return const Color(0xFFD28A28);
      case CustomCommandRisk.high:
        return const Color(0xFFE07836);
      case CustomCommandRisk.critical:
        return const Color(0xFFD9534F);
    }
  }

  String _riskLabel(CustomCommandRisk risk) {
    switch (risk) {
      case CustomCommandRisk.low:
        return 'LOW';
      case CustomCommandRisk.medium:
        return 'MEDIUM';
      case CustomCommandRisk.high:
        return 'HIGH';
      case CustomCommandRisk.critical:
        return 'CRITICAL';
    }
  }

  String _formatActionId(String actionId) {
    final parts = actionId
        .split('.')
        .where((part) => part.isNotEmpty)
        .toList();

    if (parts.isEmpty) return actionId;

    return parts
        .map(
          (part) => part
          .replaceAll('_', ' ')
          .split(' ')
          .map(
            (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
          .join(' '),
    )
        .join('  ›  ');
  }

  String _formatPermission(String permission) {
    final value = permission.split('.').last;

    return value
        .replaceAll('_', ' ')
        .replaceAllMapped(
      RegExp(r'([a-z])([A-Z])'),
          (match) => '${match.group(1)} ${match.group(2)}',
    )
        .toUpperCase();
  }
}
