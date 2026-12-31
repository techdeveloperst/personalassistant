

import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/installed_app_model.dart';

class InstalledAppCard extends StatelessWidget {
  final InstalledAppModel app;

  final VoidCallback? onTap;
  final VoidCallback? onAllow;
  final VoidCallback? onRevoke;
  final VoidCallback? onRestrict;
  final VoidCallback? onManageCommands;

  final bool isUpdating;

  const InstalledAppCard({
    super.key,
    required this.app,
    this.onTap,
    this.onAllow,
    this.onRevoke,
    this.onRestrict,
    this.onManageCommands,
    this.isUpdating = false,
  });

  static const Color primaryColor = Color(0xFF7563D9);
  static const Color textColor = Color(0xFF29263D);
  static const Color secondaryTextColor = Color(0xFF89869A);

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
                children: [
                  _buildAppInformation(),
                  const SizedBox(height: 14),
                  _buildAppMetadata(),
                  const SizedBox(height: 14),
                  const Divider(
                    height: 1,
                    color: Color(0xFFEDEBF3),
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

  Widget _buildAppInformation() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildAppIcon(),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                app.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                app.packageName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: secondaryTextColor,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  _buildAccessBadge(),
                  if (app.isSystemApp)
                    _buildBadge(
                      'System app',
                      const Color(0xFFEDEBFA),
                      const Color(0xFF6750A4),
                    ),
                  if (!app.isEnabled)
                    _buildBadge(
                      'Disabled',
                      const Color(0xFFFFF0E8),
                      const Color(0xFFB85B2C),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        _buildOptionsMenu(),
      ],
    );
  }

  Widget _buildAppIcon() {
    final encoded = app.iconBase64;

    if (encoded != null && encoded.trim().isNotEmpty) {
      try {
        final bytes = base64Decode(encoded);

        return ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Image.memory(
            bytes,
            width: 54,
            height: 54,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _fallbackIcon(),
          ),
        );
      } catch (_) {
        return _fallbackIcon();
      }
    }

    return _fallbackIcon();
  }

  Widget _fallbackIcon() {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: const Color(0xFFEDE9FC),
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Icon(
        Icons.android_rounded,
        size: 30,
        color: primaryColor,
      ),
    );
  }

  Widget _buildAccessBadge() {
    if (app.accessStatus == InstalledAppAccessStatus.restricted) {
      return _buildBadge(
        'Restricted',
        const Color(0xFFFFF0E8),
        const Color(0xFFB85B2C),
      );
    }

    if (app.isAllowed) {
      return _buildBadge(
        'Kutty allowed',
        const Color(0xFFE4F5EC),
        const Color(0xFF25865C),
      );
    }

    return _buildBadge(
      'Not allowed',
      const Color(0xFFF1F0F5),
      const Color(0xFF77758A),
    );
  }

  Widget _buildBadge(
      String label,
      Color background,
      Color foreground,
      ) {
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
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }

  Widget _buildAppMetadata() {
    return Row(
      children: [
        const Icon(
          Icons.info_outline_rounded,
          size: 15,
          color: secondaryTextColor,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            app.versionName?.trim().isNotEmpty == true
                ? 'Version ${app.versionName!.trim()}'
                : 'Version information unavailable',
            style: const TextStyle(
              fontSize: 11,
              color: secondaryTextColor,
            ),
          ),
        ),
        if (app.isLaunchable)
          const Row(
            children: [
              Icon(
                Icons.open_in_new_rounded,
                size: 13,
                color: Color(0xFF25865C),
              ),
              SizedBox(width: 4),
              Text(
                'Launchable',
                style: TextStyle(
                  fontSize: 10,
                  color: Color(0xFF25865C),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildActions() {
    return Row(
      children: [
        Expanded(
          child: _buildPrimaryAction(),
        ),
        if (app.isAllowed && onManageCommands != null) ...[
          const SizedBox(width: 9),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: isUpdating ? null : onManageCommands,
              icon: const Icon(
                Icons.tune_rounded,
                size: 16,
              ),
              label: const Text(
                'Commands',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryColor,
                side: const BorderSide(
                  color: Color(0xFFD9D1F5),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPrimaryAction() {
    if (app.accessStatus == InstalledAppAccessStatus.restricted) {
      return OutlinedButton.icon(
        onPressed: isUpdating ? null : onAllow,
        icon: const Icon(
          Icons.lock_open_rounded,
          size: 16,
        ),
        label: const Text('Allow again'),
        style: _outlinedButtonStyle(),
      );
    }

    if (app.isAllowed) {
      return OutlinedButton.icon(
        onPressed: isUpdating ? null : onRevoke,
        icon: const Icon(
          Icons.block_rounded,
          size: 16,
        ),
        label: const Text('Revoke access'),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFC35F5F),
          side: const BorderSide(
            color: Color(0xFFE9CACA),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 11,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
      );
    }

    return FilledButton.icon(
      onPressed: isUpdating ? null : onAllow,
      icon: const Icon(
        Icons.check_rounded,
        size: 16,
      ),
      label: const Text('Allow access'),
      style: FilledButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 11,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
        ),
      ),
    );
  }

  ButtonStyle _outlinedButtonStyle() {
    return OutlinedButton.styleFrom(
      foregroundColor: primaryColor,
      side: const BorderSide(
        color: Color(0xFFD9D1F5),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 11,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
      ),
    );
  }

  Widget _buildOptionsMenu() {
    return PopupMenuButton<String>(
      tooltip: 'App options',
      enabled: !isUpdating,
      icon: const Icon(
        Icons.more_vert_rounded,
        color: secondaryTextColor,
      ),
      onSelected: (value) {
        switch (value) {
          case 'allow':
            onAllow?.call();
            break;
          case 'revoke':
            onRevoke?.call();
            break;
          case 'restrict':
            onRestrict?.call();
            break;
          case 'commands':
            onManageCommands?.call();
            break;
        }
      },
      itemBuilder: (context) => [
        if (onManageCommands != null && app.isAllowed)
          const PopupMenuItem(
            value: 'commands',
            child: _MenuItem(
              icon: Icons.tune_rounded,
              label: 'Manage commands',
            ),
          ),
        if (!app.isAllowed && onAllow != null)
          const PopupMenuItem(
            value: 'allow',
            child: _MenuItem(
              icon: Icons.check_circle_outline_rounded,
              label: 'Allow access',
            ),
          ),
        if (app.isAllowed && onRevoke != null)
          const PopupMenuItem(
            value: 'revoke',
            child: _MenuItem(
              icon: Icons.block_rounded,
              label: 'Revoke access',
              destructive: true,
            ),
          ),
        if (onRestrict != null)
          const PopupMenuItem(
            value: 'restrict',
            child: _MenuItem(
              icon: Icons.lock_outline_rounded,
              label: 'Restrict app',
              destructive: true,
            ),
          ),
      ],
    );
  }
}

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool destructive;

  const _MenuItem({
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
        Icon(
          icon,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(color: color),
        ),
      ],
    );
  }
}

