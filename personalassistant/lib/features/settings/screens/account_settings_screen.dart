
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/models/user_model.dart';
import '../../auth/providers/auth_provider.dart';

class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({
    super.key,
    this.onLogout,
    this.onAccountDeleted,
  });

  /// Connect these callbacks to your app's navigation flow.
  final VoidCallback? onLogout;
  final VoidCallback? onAccountDeleted;

  @override
  State<AccountSettingsScreen> createState() =>
      _AccountSettingsScreenState();
}

class _AccountSettingsScreenState
    extends State<AccountSettingsScreen> {
  final _profileFormKey = GlobalKey<FormState>();

  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();

  bool _isEditingProfile = false;
  int? _loadedProfileUserId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final user = context.read<AuthProvider>().currentUser;

    if (user == null) {
      if (_loadedProfileUserId != null) {
        _loadedProfileUserId = null;
        _isEditingProfile = false;
        _fullNameController.clear();
        _usernameController.clear();
        _emailController.clear();
      }
      return;
    }

    // Refresh the fields if a different local account becomes active.
    // Do not overwrite text while the user is editing the current profile.
    if (_loadedProfileUserId != user.userId && !_isEditingProfile) {
      _loadProfile(user);
      _loadedProfileUserId = user.userId;
    }
  }

  void _loadProfile(UserModel user) {
    _fullNameController.text = user.fullName;
    _usernameController.text = user.username;
    _emailController.text = user.email ?? '';
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Messages
  // ---------------------------------------------------------------------------

  void _showMessage(
      String message, {
        bool isError = false,
      }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
          isError ? AppColors.error : AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // Profile validation
  // ---------------------------------------------------------------------------

  String? _validateFullName(String? value) {
    final name = value?.trim() ?? '';

    if (name.isEmpty) {
      return 'Please enter your full name.';
    }

    if (name.length < 2 || name.length > 80) {
      return 'Name must contain 2 to 80 characters.';
    }

    return null;
  }

  String? _validateUsername(String? value) {
    final username = value?.trim() ?? '';

    if (username.isEmpty) {
      return 'Please enter a username.';
    }

    if (username.length < 3 || username.length > 30) {
      return 'Username must contain 3 to 30 characters.';
    }

    if (!RegExp(r'^[a-zA-Z0-9._]+$').hasMatch(username)) {
      return 'Use letters, numbers, dots and underscores only.';
    }

    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) return null;

    if (!RegExp(
      r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
    ).hasMatch(email)) {
      return 'Please enter a valid email address.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Edit profile
  // ---------------------------------------------------------------------------

  void _startEditing(UserModel user) {
    _loadProfile(user);

    setState(() {
      _isEditingProfile = true;
    });
  }

  void _cancelEditing(UserModel user) {
    _loadProfile(user);

    setState(() {
      _isEditingProfile = false;
    });
  }

  Future<void> _saveProfile() async {
    FocusScope.of(context).unfocus();

    if (!_profileFormKey.currentState!.validate()) {
      return;
    }

    final auth = context.read<AuthProvider>();

    final result = await auth.updateProfile(
      fullName: _fullNameController.text.trim(),
      username: _usernameController.text.trim(),
      email: _emailController.text.trim().isEmpty
          ? null
          : _emailController.text.trim(),
    );

    if (!mounted) return;

    if (result.isSuccess) {
      final updatedUser = auth.currentUser;

      if (updatedUser != null) {
        _loadProfile(updatedUser);
        _loadedProfileUserId = updatedUser.userId;
      }

      setState(() {
        _isEditingProfile = false;
      });

      _showMessage(
        result.message ?? 'Profile updated successfully.',
      );
    } else {
      _showMessage(
        result.message ?? 'Unable to update profile.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Change password
  // ---------------------------------------------------------------------------

  Future<void> _showChangePasswordDialog() async {
    final formKey = GlobalKey<FormState>();

    final currentController = TextEditingController();
    final newController = TextEditingController();
    final confirmController = TextEditingController();

    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool submitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Change password'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _passwordField(
                        controller: currentController,
                        label: 'Current password',
                        obscure: obscureCurrent,
                        onToggle: () {
                          setDialogState(() {
                            obscureCurrent = !obscureCurrent;
                          });
                        },
                      ),
                      const SizedBox(height: 14),
                      _passwordField(
                        controller: newController,
                        label: 'New password',
                        obscure: obscureNew,
                        onToggle: () {
                          setDialogState(() {
                            obscureNew = !obscureNew;
                          });
                        },
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Enter a new password.';
                          }

                          if (value.length < 8 || value.length > 128) {
                            return 'Password must contain 8 to 128 characters.';
                          }

                          if (value == currentController.text) {
                            return 'Choose a different password.';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _passwordField(
                        controller: confirmController,
                        label: 'Confirm new password',
                        obscure: obscureConfirm,
                        onToggle: () {
                          setDialogState(() {
                            obscureConfirm = !obscureConfirm;
                          });
                        },
                        validator: (value) {
                          if (value != newController.text) {
                            return 'Passwords do not match.';
                          }

                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () async {
                    if (!formKey.currentState!.validate()) {
                      return;
                    }

                    setDialogState(() {
                      submitting = true;
                    });

                    final result = await context
                        .read<AuthProvider>()
                        .changePassword(
                      currentPassword:
                      currentController.text,
                      newPassword: newController.text,
                      confirmPassword:
                      confirmController.text,
                    );

                    if (!mounted || !dialogContext.mounted) {
                      return;
                    }

                    if (result.isSuccess) {
                      Navigator.pop(dialogContext);
                      _showMessage(
                        result.message ??
                            'Password changed successfully.',
                      );
                    } else {
                      setDialogState(() {
                        submitting = false;
                      });

                      _showMessage(
                        result.message ??
                            'Unable to change password.',
                        isError: true,
                      );
                    }
                  },
                  child: submitting
                      ? const SizedBox(
                    height: 17,
                    width: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                      : const Text('Update password'),
                ),
              ],
            );
          },
        );
      },
    );

    currentController.dispose();
    newController.dispose();
    confirmController.dispose();
  }

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      validator: validator ??
              (value) {
            if (value == null || value.isEmpty) {
              return 'Please enter $label.';
            }

            return null;
          },
      decoration: _inputDecoration(
        label,
        Icons.lock_outline_rounded,
      ).copyWith(
        suffixIcon: IconButton(
          onPressed: onToggle,
          icon: Icon(
            obscure
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Recovery PIN
  // ---------------------------------------------------------------------------

  Future<void> _showRecoveryPinDialog({
    required bool hasExistingPin,
  }) async {
    final formKey = GlobalKey<FormState>();

    final passwordController = TextEditingController();
    final pinController = TextEditingController();
    final confirmController = TextEditingController();

    bool removePin = false;
    bool submitting = false;
    bool obscurePassword = true;
    bool obscurePin = true;
    bool obscureConfirm = true;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                hasExistingPin
                    ? 'Manage recovery PIN'
                    : 'Set recovery PIN',
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Enter your current password to verify your identity.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextFormField(
                        controller: passwordController,
                        obscureText: obscurePassword,
                        decoration: _inputDecoration(
                          'Current password',
                          Icons.lock_outline_rounded,
                        ).copyWith(
                          suffixIcon: IconButton(
                            onPressed: () {
                              setDialogState(() {
                                obscurePassword = !obscurePassword;
                              });
                            },
                            icon: Icon(
                              obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Enter your current password.';
                          }

                          return null;
                        },
                      ),
                      if (hasExistingPin) ...[
                        const SizedBox(height: 12),
                        CheckboxListTile(
                          value: removePin,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity:
                          ListTileControlAffinity.leading,
                          title: const Text(
                            'Remove recovery PIN',
                            style: TextStyle(fontSize: 12),
                          ),
                          onChanged: (value) {
                            setDialogState(() {
                              removePin = value ?? false;
                            });
                          },
                        ),
                      ],
                      if (!removePin) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: pinController,
                          keyboardType: TextInputType.number,
                          obscureText: obscurePin,
                          maxLength: 8,
                          decoration: _inputDecoration(
                            'New recovery PIN',
                            Icons.pin_outlined,
                          ).copyWith(
                            counterText: '',
                            suffixIcon: IconButton(
                              onPressed: () {
                                setDialogState(() {
                                  obscurePin = !obscurePin;
                                });
                              },
                              icon: Icon(
                                obscurePin
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if (value == null ||
                                !RegExp(r'^\d{4,8}$').hasMatch(value)) {
                              return 'Enter 4 to 8 digits.';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: confirmController,
                          keyboardType: TextInputType.number,
                          obscureText: obscureConfirm,
                          maxLength: 8,
                          decoration: _inputDecoration(
                            'Confirm recovery PIN',
                            Icons.verified_user_outlined,
                          ).copyWith(
                            counterText: '',
                            suffixIcon: IconButton(
                              onPressed: () {
                                setDialogState(() {
                                  obscureConfirm = !obscureConfirm;
                                });
                              },
                              icon: Icon(
                                obscureConfirm
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if (value != pinController.text) {
                              return 'PINs do not match.';
                            }

                            return null;
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () async {
                    if (!formKey.currentState!.validate()) {
                      return;
                    }

                    setDialogState(() {
                      submitting = true;
                    });

                    final result = await context
                        .read<AuthProvider>()
                        .changeRecoveryPin(
                      currentPassword:
                      passwordController.text,
                      newRecoveryPin: removePin
                          ? null
                          : pinController.text,
                      confirmRecoveryPin: removePin
                          ? null
                          : confirmController.text,
                    );

                    if (!mounted || !dialogContext.mounted) {
                      return;
                    }

                    if (result.isSuccess) {
                      Navigator.pop(dialogContext);
                      _showMessage(
                        removePin
                            ? 'Recovery PIN removed.'
                            : 'Recovery PIN updated.',
                      );
                    } else {
                      setDialogState(() {
                        submitting = false;
                      });

                      _showMessage(
                        result.message ??
                            'Unable to update recovery PIN.',
                        isError: true,
                      );
                    }
                  },
                  child: submitting
                      ? const SizedBox(
                    height: 17,
                    width: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                      : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    passwordController.dispose();
    pinController.dispose();
    confirmController.dispose();
  }

  // ---------------------------------------------------------------------------
  // Logout
  // ---------------------------------------------------------------------------

  Future<void> _confirmLogout() async {
    final confirmed = await _showConfirmation(
      title: 'Log out?',
      message:
      'You will be logged out of Kutty. Your local account and saved data will remain on this device.',
      confirmText: 'Log out',
      destructive: false,
    );

    if (!confirmed || !mounted) return;

    final result = await context.read<AuthProvider>().logout();

    if (!mounted) return;

    if (result.isSuccess) {
      _showMessage('Logged out successfully.');
      widget.onLogout?.call();
    } else {
      _showMessage(
        result.message ?? 'Unable to log out.',
        isError: true,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Delete account
  // ---------------------------------------------------------------------------

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await _showConfirmation(
      title: 'Delete local account?',
      message:
      'This permanently deletes your local Kutty account and its associated local data. This action cannot be undone.',
      confirmText: 'Continue',
      destructive: true,
    );

    if (!confirmed || !mounted) return;

    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    bool submitting = false;
    bool obscurePassword = true;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Confirm account deletion'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Enter your current password to permanently delete your account.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: passwordController,
                      obscureText: obscurePassword,
                      decoration: _inputDecoration(
                        'Current password',
                        Icons.lock_outline_rounded,
                      ).copyWith(
                        suffixIcon: IconButton(
                          onPressed: () {
                            setDialogState(() {
                              obscurePassword = !obscurePassword;
                            });
                          },
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Enter your password.';
                        }

                        return null;
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                  ),
                  onPressed: submitting
                      ? null
                      : () async {
                    if (!formKey.currentState!.validate()) {
                      return;
                    }

                    setDialogState(() {
                      submitting = true;
                    });

                    final result = await context
                        .read<AuthProvider>()
                        .deleteAccount(
                      currentPassword:
                      passwordController.text,
                    );

                    if (!mounted || !dialogContext.mounted) {
                      return;
                    }

                    if (result.isSuccess) {
                      Navigator.pop(dialogContext);
                      _showMessage(
                        result.message ??
                            'Account deleted successfully.',
                      );
                      widget.onAccountDeleted?.call();
                    } else {
                      setDialogState(() {
                        submitting = false;
                      });

                      _showMessage(
                        result.message ??
                            'Unable to delete account.',
                        isError: true,
                      );
                    }
                  },
                  child: submitting
                      ? const SizedBox(
                    height: 17,
                    width: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Text('Delete permanently'),
                ),
              ],
            );
          },
        );
      },
    );

    passwordController.dispose();
  }

  // ---------------------------------------------------------------------------
  // Confirmation dialog
  // ---------------------------------------------------------------------------

  Future<bool> _showConfirmation({
    required String title,
    required String message,
    required String confirmText,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Text(
            message,
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: destructive
                    ? AppColors.error
                    : AppColors.primary,
              ),
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: Text(confirmText),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

  // ---------------------------------------------------------------------------
  // Main UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, child) {
        final user = auth.currentUser;

        if (user == null || !auth.isAuthenticated) {
          return Scaffold(
            backgroundColor: AppColors.scaffoldBackground,
            appBar: AppBar(
              title: const Text('Account settings'),
              backgroundColor: AppColors.scaffoldBackground,
            ),
            body: const Center(
              child: Text('Please log in to view account settings.'),
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          appBar: AppBar(
            backgroundColor: AppColors.scaffoldBackground,
            elevation: 0,
            title: const Text(
              'Account settings',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 19,
              ),
            ),
          ),
          body: AbsorbPointer(
            absorbing: auth.isBusy,
            child: Stack(
              children: [
                ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 35),
                  children: [
                    _buildAccountHeader(user),
                    const SizedBox(height: 20),
                    _buildProfileSection(user),
                    const SizedBox(height: 16),
                    _buildSecuritySection(auth),
                    const SizedBox(height: 16),
                    _buildSessionSection(),
                    const SizedBox(height: 16),
                    _buildDangerSection(),
                    const SizedBox(height: 25),
                    const Center(
                      child: Text(
                        'Personal Assistant · Kutty',
                        style: TextStyle(
                          color: AppColors.textTertiary,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
                if (auth.isBusy)
                  Container(
                    color: Colors.black.withValues(alpha: 0.04),
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(
                      color: AppColors.primary,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Account header
  // ---------------------------------------------------------------------------

  Widget _buildAccountHeader(UserModel user) {
    final initial = user.fullName.trim().isNotEmpty
        ? user.fullName.trim()[0].toUpperCase()
        : 'U';

    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: AppColors.assistantGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Container(
            height: 65,
            width: 65,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.20),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.45),
                width: 1.5,
              ),
            ),
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 27,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '@${user.username}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 9),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.17),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'LOCAL ACCOUNT',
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
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Profile section
  // ---------------------------------------------------------------------------

  Widget _buildProfileSection(UserModel user) {
    return _sectionCard(
      title: 'Personal information',
      subtitle: 'Manage your local account details.',
      icon: Icons.person_outline_rounded,
      trailing: !_isEditingProfile
          ? IconButton(
        tooltip: 'Edit profile',
        onPressed: () => _startEditing(user),
        icon: const Icon(
          Icons.edit_outlined,
          color: AppColors.primary,
        ),
      )
          : null,
      child: Form(
        key: _profileFormKey,
        child: Column(
          children: [
            _profileField(
              controller: _fullNameController,
              label: 'Full name',
              icon: Icons.badge_outlined,
              enabled: _isEditingProfile,
              validator: _validateFullName,
            ),
            const SizedBox(height: 13),
            _profileField(
              controller: _usernameController,
              label: 'Username',
              icon: Icons.alternate_email_rounded,
              enabled: _isEditingProfile,
              validator: _validateUsername,
            ),
            const SizedBox(height: 13),
            _profileField(
              controller: _emailController,
              label: 'Email address (optional)',
              icon: Icons.email_outlined,
              enabled: _isEditingProfile,
              keyboardType: TextInputType.emailAddress,
              validator: _validateEmail,
            ),
            if (_isEditingProfile) ...[
              const SizedBox(height: 17),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _cancelEditing(user),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saveProfile,
                      child: const Text('Save changes'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _profileField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool enabled,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
  }) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: keyboardType,
      validator: validator,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 13,
      ),
      decoration: _inputDecoration(label, icon),
    );
  }

  // ---------------------------------------------------------------------------
  // Security section
  // ---------------------------------------------------------------------------

  Widget _buildSecuritySection(AuthProvider auth) {
    return _sectionCard(
      title: 'Security',
      subtitle: 'Protect your local account.',
      icon: Icons.shield_outlined,
      child: Column(
        children: [
          _actionTile(
            icon: Icons.lock_reset_rounded,
            title: 'Change password',
            subtitle: 'Update your account password.',
            onTap: _showChangePasswordDialog,
          ),
          const Divider(height: 1, color: AppColors.divider),
          _actionTile(
            icon: Icons.pin_outlined,
            title: 'Recovery PIN',
            subtitle: auth.hasRecoveryPin
                ? 'A recovery PIN is configured.'
                : 'No recovery PIN has been configured.',
            trailing: _statusBadge(
              auth.hasRecoveryPin ? 'Set' : 'Not set',
              success: auth.hasRecoveryPin,
            ),
            onTap: () => _showRecoveryPinDialog(
              hasExistingPin: auth.hasRecoveryPin,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Session section
  // ---------------------------------------------------------------------------

  Widget _buildSessionSection() {
    return _sectionCard(
      title: 'Session',
      subtitle: 'Manage your current Kutty session.',
      icon: Icons.devices_outlined,
      child: _actionTile(
        icon: Icons.logout_rounded,
        title: 'Log out',
        subtitle: 'Your local account and data will remain saved.',
        titleColor: AppColors.textPrimary,
        onTap: _confirmLogout,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Danger section
  // ---------------------------------------------------------------------------

  Widget _buildDangerSection() {
    return _sectionCard(
      title: 'Danger zone',
      subtitle: 'Permanent account action.',
      icon: Icons.warning_amber_rounded,
      iconColor: AppColors.error,
      child: _actionTile(
        icon: Icons.delete_forever_outlined,
        title: 'Delete local account',
        subtitle:
        'Permanently delete your account and associated local data.',
        titleColor: AppColors.error,
        onTap: _confirmDeleteAccount,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Reusable section
  // ---------------------------------------------------------------------------

  Widget _sectionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Widget child,
    Widget? trailing,
    Color iconColor = AppColors.primary,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 38,
                width: 38,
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
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Reusable action tile
  // ---------------------------------------------------------------------------

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
    Color titleColor = AppColors.textPrimary,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: Container(
        height: 39,
        width: 39,
        decoration: BoxDecoration(
          color: AppColors.inputBackground,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          icon,
          color: titleColor == AppColors.error
              ? AppColors.error
              : AppColors.primary,
          size: 19,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: titleColor,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          subtitle,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 10,
            height: 1.4,
          ),
        ),
      ),
      trailing: trailing ??
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textTertiary,
          ),
    );
  }

  // ---------------------------------------------------------------------------
  // Small status badge
  // ---------------------------------------------------------------------------

  Widget _statusBadge(
      String label, {
        required bool success,
      }) {
    final color =
    success ? AppColors.success : AppColors.warning;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Input decoration
  // ---------------------------------------------------------------------------

  InputDecoration _inputDecoration(
      String label,
      IconData icon,
      ) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 12,
      ),
      prefixIcon: Icon(
        icon,
        color: AppColors.textSecondary,
        size: 19,
      ),
      filled: true,
      fillColor: AppColors.inputBackground,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 13,
        vertical: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(
          color: AppColors.border,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(
          color: AppColors.border,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 1.4,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(
          color: AppColors.error,
        ),
      ),
    );
  }
}
