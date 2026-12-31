
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routes/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _navigate(BuildContext context, String route) {
    Navigator.of(context).pushNamed(route);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, child) {
        return Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          appBar: AppBar(
            backgroundColor: AppColors.scaffoldBackground,
            elevation: 0,
            title: const Text(
              'Settings',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 35),
            children: [
              _buildHeader(),
              const SizedBox(height: 17),

              _buildAccountCard(context, auth),
              const SizedBox(height: 20),

              // ASSISTANT
              _buildSectionTitle('ASSISTANT'),
              const SizedBox(height: 10),

              _buildSettingsGroup(
                children: [
                  _SettingsTile(
                    icon: Icons.smart_toy_outlined,
                    title: 'Assistant personalization',
                    subtitle:
                    'Change Kutty’s name, wake phrase and greeting.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.assistantPersonalisation,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.language_rounded,
                    title: 'Language settings',
                    subtitle:
                    'Choose your language and speech preferences.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.languageSettings,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.record_voice_over_outlined,
                    title: 'Voice settings',
                    subtitle:
                    'Configure voice type, speed and volume.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.voiceSettings,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.hearing_rounded,
                    title: 'Wake-word settings',
                    subtitle:
                    'Manage wake-word and background listening.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.wakeWordSettings,
                    ),
                    showDivider: false,
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // APP PREFERENCES
              _buildSectionTitle('APP PREFERENCES'),
              const SizedBox(height: 10),

              _buildSettingsGroup(
                children: [
                  _SettingsTile(
                    icon: Icons.palette_outlined,
                    title: 'Appearance',
                    subtitle: 'Manage theme and accent colour.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.appearanceSettings,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.notifications_none_rounded,
                    title: 'Notification preferences',
                    subtitle: 'Configure assistant notifications.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.notificationPreferences,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.tune_rounded,
                    title: 'General settings',
                    subtitle: 'Manage general application preferences.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.generalSettings,
                    ),
                    showDivider: false,
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // PRIVACY AND SECURITY
              _buildSectionTitle('PRIVACY & SECURITY'),
              const SizedBox(height: 10),

              _buildSettingsGroup(
                children: [
                  _SettingsTile(
                    icon: Icons.apps_rounded,
                    title: 'Approved Apps',
                    subtitle:
                    'Choose which installed apps Kutty can access.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.appAccessManager,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.privacy_tip_outlined,
                    title: 'Privacy & data',
                    subtitle:
                    'Control local history and data retention.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.privacySettings,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.security_rounded,
                    title: 'Security settings',
                    subtitle:
                    'Review security and account protection.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.securitySettings,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'Permission Centre',
                    subtitle:
                    'Review Android permissions and special access.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.permissionCentre,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.storage_outlined,
                    title: 'Data management',
                    subtitle:
                    'Manage your locally stored information.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.dataManagement,
                    ),
                    showDivider: false,
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // ACCOUNT
              _buildSectionTitle('ACCOUNT'),
              const SizedBox(height: 10),

              _buildSettingsGroup(
                children: [
                  _SettingsTile(
                    icon: Icons.person_outline_rounded,
                    title: 'Account settings',
                    subtitle:
                    'Edit your profile, password and recovery PIN.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.account,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.logout_rounded,
                    title: 'Log out',
                    subtitle:
                    'Log out without deleting your local account.',
                    iconColor: AppColors.error,
                    showDivider: false,
                    onTap: () => _confirmLogout(context),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // ABOUT AND SUPPORT
              _buildSectionTitle('ABOUT & SUPPORT'),
              const SizedBox(height: 10),

              _buildSettingsGroup(
                children: [
                  _SettingsTile(
                    icon: Icons.info_outline_rounded,
                    title: 'About Kutty',
                    subtitle:
                    'Application information and version details.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.about,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.help_outline_rounded,
                    title: 'Help & support',
                    subtitle:
                    'Get help using Personal Assistant.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.help,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.policy_outlined,
                    title: 'Privacy policy',
                    subtitle:
                    'Read the application privacy policy.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.privacyPolicy,
                    ),
                  ),
                  _SettingsTile(
                    icon: Icons.description_outlined,
                    title: 'Terms and conditions',
                    subtitle: 'Review the application terms.',
                    onTap: () => _navigate(
                      context,
                      RouteNames.termsAndConditions,
                    ),
                    showDivider: false,
                  ),
                ],
              ),

              const SizedBox(height: 25),
              _buildFooter(),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // HEADER
  // ---------------------------------------------------------------------------

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: AppColors.assistantGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Make Kutty yours',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Manage your assistant, preferences, privacy and account in one place.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.17),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'PERSONAL ASSISTANT',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            height: 65,
            width: 65,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.17),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.settings_rounded,
              color: Colors.white,
              size: 34,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ACCOUNT CARD
  // ---------------------------------------------------------------------------

  Widget _buildAccountCard(
      BuildContext context,
      AuthProvider auth,
      ) {
    final name = auth.currentFullName?.trim() ?? '';
    final fullName = name.isNotEmpty
        ? name
        : 'Personal Assistant User';

    final usernameValue = auth.currentUsername?.trim() ?? '';
    final username = usernameValue.isNotEmpty
        ? '@$usernameValue'
        : 'Local account';

    return InkWell(
      onTap: () => _navigate(context, RouteNames.account),
      borderRadius: BorderRadius.circular(19),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(
            color: AppColors.borderLight,
          ),
        ),
        child: Row(
          children: [
            Container(
              height: 52,
              width: 52,
              decoration: BoxDecoration(
                gradient: AppColors.assistantGradient,
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Icon(
                Icons.person_rounded,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    username,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        color: AppColors.success,
                        size: 13,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Local account',
                        style: TextStyle(
                          color: AppColors.success,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textTertiary,
              size: 23,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION TITLE
  // ---------------------------------------------------------------------------

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 3),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SETTINGS GROUP
  // ---------------------------------------------------------------------------

  Widget _buildSettingsGroup({
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.borderLight,
        ),
      ),
      child: Column(
        children: children,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // LOGOUT CONFIRMATION
  // ---------------------------------------------------------------------------

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(19),
          ),
          title: const Text(
            'Log out?',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: const Text(
            'You will be logged out of this device. Your local account and saved data will remain available when you log in again.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Log out'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    final auth = context.read<AuthProvider>();

    try {
      final result = await auth.logout();

      if (!context.mounted) return;

      if (result.isSuccess) {
        Navigator.of(context).pushNamedAndRemoveUntil(
          RouteNames.login,
              (route) => false,
        );
      } else {
        _showLogoutError(
          context,
          (result.message?.trim().isNotEmpty ?? false)
              ? result.message!.trim()
              : 'Unable to log out.',
        );
      }
    } catch (_) {
      if (!context.mounted) return;

      _showLogoutError(
        context,
        'Something went wrong while logging out. Please try again.',
      );
    }
  }

  void _showLogoutError(
      BuildContext context,
      String message,
      ) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // FOOTER
  // ---------------------------------------------------------------------------

  Widget _buildFooter() {
    return Column(
      children: [
        const Icon(
          Icons.smart_toy_outlined,
          color: AppColors.primary,
          size: 27,
        ),
        const SizedBox(height: 7),
        const Text(
          'Personal Assistant',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Your assistant. Your device. Your control.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textTertiary,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Version information is available in About Kutty.',
          style: TextStyle(
            color: AppColors.textTertiary,
            fontSize: 9,
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// SETTINGS TILE
// ============================================================================

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.iconColor = AppColors.primary,
    this.showDivider = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color iconColor;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 13,
            ),
            child: Row(
              children: [
                Container(
                  height: 39,
                  width: 39,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: iconColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 10,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textTertiary,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          const Padding(
            padding: EdgeInsets.only(left: 64),
            child: Divider(
              height: 1,
              thickness: 0.7,
              color: AppColors.divider,
            ),
          ),
      ],
    );
  }
}
