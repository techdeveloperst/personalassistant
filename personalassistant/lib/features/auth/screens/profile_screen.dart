import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_model.dart';
import '../providers/auth_provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.onLogout,
    this.onAccountDeleted,
  });

  /// Connect these callbacks to your app's navigation flow.
  final VoidCallback? onLogout;
  final VoidCallback? onAccountDeleted;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();

  bool _isEditing = false;
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final user = context.read<AuthProvider>().currentUser;

    if (user != null && !_isInitialized) {
      _loadUserData(user);
      _isInitialized = true;
    }
  }

  void _loadUserData(UserModel user) {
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

  void _cancelEditing(UserModel user) {
    _loadUserData(user);

    setState(() {
      _isEditing = false;
    });
  }

  String? _validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your full name';
    }

    if (value.trim().length < 2) {
      return 'Full name must contain at least 2 characters';
    }

    return null;
  }

  String? _validateUsername(String? value) {
    final username = value?.trim() ?? '';

    if (username.isEmpty) {
      return 'Please enter a username';
    }

    if (username.length < 3 || username.length > 30) {
      return 'Username must be between 3 and 30 characters';
    }

    if (!RegExp(r'^[a-zA-Z0-9._]+$').hasMatch(username)) {
      return 'Use letters, numbers, dots and underscores only';
    }

    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) return null;

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Please enter a valid email address';
    }

    return null;
  }

  Future<void> _saveProfile() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;

    if (user == null) return;

    final result = await auth.updateProfile(
      fullName: _fullNameController.text.trim(),
      username: _usernameController.text.trim(),
      email: _emailController.text.trim().isEmpty
          ? null
          : _emailController.text.trim(),
    );

    if (!mounted) return;

    if (result.status == AuthOperationStatus.success) {
      final updatedUser = auth.currentUser;

      if (updatedUser != null) {
        _loadUserData(updatedUser);
      }

      setState(() {
        _isEditing = false;
      });

      _showMessage('Profile updated successfully.');
    } else {
      _showMessage(
        result.message ?? 'Unable to update your profile.',
        isError: true,
      );
    }
  }

  Future<void> _showChangePasswordDialog() async {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool isSubmitting = false;

    final formKey = GlobalKey<FormState>();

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
                      TextFormField(
                        controller: currentPasswordController,
                        obscureText: obscureCurrent,
                        decoration: _dialogDecoration(
                          'Current password',
                          Icons.lock_outline,
                        ).copyWith(
                          suffixIcon: IconButton(
                            onPressed: () {
                              setDialogState(() {
                                obscureCurrent = !obscureCurrent;
                              });
                            },
                            icon: Icon(
                              obscureCurrent
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Enter your current password';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: newPasswordController,
                        obscureText: obscureNew,
                        decoration: _dialogDecoration(
                          'New password',
                          Icons.lock_reset_outlined,
                        ).copyWith(
                          suffixIcon: IconButton(
                            onPressed: () {
                              setDialogState(() {
                                obscureNew = !obscureNew;
                              });
                            },
                            icon: Icon(
                              obscureNew
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Enter a new password';
                          }

                          if (value.length < 8) {
                            return 'Minimum 8 characters required';
                          }

                          if (!RegExp(r'[A-Za-z]').hasMatch(value) ||
                              !RegExp(r'[0-9]').hasMatch(value)) {
                            return 'Include at least one letter and number';
                          }

                          if (value == currentPasswordController.text) {
                            return 'Choose a different password';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: confirmPasswordController,
                        obscureText: obscureConfirm,
                        decoration: _dialogDecoration(
                          'Confirm new password',
                          Icons.verified_user_outlined,
                        ).copyWith(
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
                          if (value == null || value.isEmpty) {
                            return 'Confirm your new password';
                          }

                          if (value != newPasswordController.text) {
                            return 'Passwords do not match';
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
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                    if (!formKey.currentState!.validate()) return;

                    setDialogState(() {
                      isSubmitting = true;
                    });

                    final result = await this.context
                        .read<AuthProvider>()
                        .changePassword(
                      currentPassword:
                      currentPasswordController.text,
                      newPassword: newPasswordController.text,
                      confirmPassword: confirmPasswordController.text,
                    );

                    if (!mounted || !dialogContext.mounted) return;

                    if (result.status ==
                        AuthOperationStatus.success) {
                      Navigator.pop(dialogContext);
                      _showMessage('Password changed successfully.');
                    } else {
                      setDialogState(() {
                        isSubmitting = false;
                      });

                      _showMessage(
                        result.message ??
                            'Unable to change password.',
                        isError: true,
                      );
                    }
                  },
                  child: isSubmitting
                      ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                      : const Text('Update'),
                ),
              ],
            );
          },
        );
      },
    );

    currentPasswordController.dispose();
    newPasswordController.dispose();
    confirmPasswordController.dispose();
  }

  Future<void> _showRecoveryPinDialog(UserModel user) async {
    final currentPasswordController = TextEditingController();
    final pinController = TextEditingController();

    bool obscurePin = true;
    bool removePin = false;
    bool isSubmitting = false;

    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                user.hasRecoveryPin
                    ? 'Update recovery PIN'
                    : 'Set recovery PIN',
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: currentPasswordController,
                        obscureText: true,
                        decoration: _dialogDecoration(
                          'Current password',
                          Icons.lock_outline,
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Enter your current password';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      if (!removePin)
                        TextFormField(
                          controller: pinController,
                          obscureText: obscurePin,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: _dialogDecoration(
                            'New recovery PIN',
                            Icons.pin_outlined,
                          ).copyWith(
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
                            if (removePin) return null;

                            if (value == null ||
                                !RegExp(r'^[0-9]{4,6}$').hasMatch(value)) {
                              return 'Enter a 4 to 6 digit PIN';
                            }

                            return null;
                          },
                        ),
                      if (user.hasRecoveryPin)
                        CheckboxListTile(
                          value: removePin,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: const Text('Remove recovery PIN'),
                          onChanged: isSubmitting
                              ? null
                              : (value) {
                            setDialogState(() {
                              removePin = value ?? false;
                            });
                          },
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                    if (!formKey.currentState!.validate()) return;

                    setDialogState(() {
                      isSubmitting = true;
                    });

                    final result = await this.context
                        .read<AuthProvider>()
                        .changeRecoveryPin(
                      currentPassword:
                      currentPasswordController.text,
                      newRecoveryPin:
                      removePin ? null : pinController.text,
                    );

                    if (!mounted || !dialogContext.mounted) return;

                    if (result.status ==
                        AuthOperationStatus.success) {
                      Navigator.pop(dialogContext);
                      _showMessage(
                        removePin
                            ? 'Recovery PIN removed.'
                            : 'Recovery PIN updated.',
                      );
                    } else {
                      setDialogState(() {
                        isSubmitting = false;
                      });

                      _showMessage(
                        result.message ??
                            'Unable to update recovery PIN.',
                        isError: true,
                      );
                    }
                  },
                  child: isSubmitting
                      ? const SizedBox(
                    height: 18,
                    width: 18,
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

    currentPasswordController.dispose();
    pinController.dispose();
  }

  Future<void> _logout() async {
    final confirmed = await _confirmAction(
      title: 'Logout',
      message: 'Are you sure you want to logout from this device?',
      confirmLabel: 'Logout',
    );

    if (!confirmed || !mounted) return;

    final result = await context.read<AuthProvider>().logout();

    if (!mounted) return;

    if (result.status == AuthOperationStatus.success) {
      if (widget.onLogout != null) {
        widget.onLogout!();
      } else {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } else {
      _showMessage(
        result.message ?? 'Unable to logout.',
        isError: true,
      );
    }
  }

  Future<void> _deleteAccount() async {
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool obscurePassword = true;
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Delete account?'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'This permanently deletes your local Kutty account '
                          'and associated account data from this device. '
                          'This action cannot be undone.',
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: passwordController,
                      obscureText: obscurePassword,
                      decoration: _dialogDecoration(
                        'Current password',
                        Icons.lock_outline,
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
                          return 'Enter your password to confirm';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                    if (!formKey.currentState!.validate()) return;

                    setDialogState(() {
                      isSubmitting = true;
                    });

                    final result = await this.context
                        .read<AuthProvider>()
                        .deleteAccount(
                      currentPassword: passwordController.text,
                    );

                    if (!mounted || !dialogContext.mounted) return;

                    if (result.status ==
                        AuthOperationStatus.success) {
                      Navigator.pop(dialogContext);

                      if (widget.onAccountDeleted != null) {
                        widget.onAccountDeleted!();
                      } else {
                        Navigator.of(this.context).popUntil(
                              (route) => route.isFirst,
                        );
                      }
                    } else {
                      setDialogState(() {
                        isSubmitting = false;
                      });

                      _showMessage(
                        result.message ??
                            'Unable to delete your account.',
                        isError: true,
                      );
                    }
                  },
                  child: isSubmitting
                      ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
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

  Future<bool> _confirmAction({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    final colors = Theme.of(context).colorScheme;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? colors.error : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  InputDecoration _dialogDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        final user = auth.currentUser;

        if (user == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Profile')),
            body: const Center(
              child: Text('No authenticated user found.'),
            ),
          );
        }

        return Scaffold(
          backgroundColor: colors.surface,
          appBar: AppBar(
            title: const Text('My Profile'),
            centerTitle: true,
            backgroundColor: colors.surface,
            actions: [
              if (!_isEditing)
                IconButton(
                  tooltip: 'Edit profile',
                  onPressed: auth.isBusy
                      ? null
                      : () {
                    setState(() {
                      _isEditing = true;
                    });
                  },
                  icon: const Icon(Icons.edit_outlined),
                ),
              if (_isEditing)
                IconButton(
                  tooltip: 'Cancel editing',
                  onPressed: auth.isBusy
                      ? null
                      : () => _cancelEditing(user),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildProfileHeader(context, user),
                  const SizedBox(height: 28),

                  _sectionTitle(context, 'Personal information'),
                  const SizedBox(height: 12),

                  Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        _profileField(
                          context,
                          label: 'Full name',
                          controller: _fullNameController,
                          icon: Icons.person_outline,
                          enabled: _isEditing && !auth.isBusy,
                          validator: _validateFullName,
                        ),
                        const SizedBox(height: 14),
                        _profileField(
                          context,
                          label: 'Username',
                          controller: _usernameController,
                          icon: Icons.alternate_email,
                          enabled: _isEditing && !auth.isBusy,
                          validator: _validateUsername,
                        ),
                        const SizedBox(height: 14),
                        _profileField(
                          context,
                          label: 'Email address',
                          controller: _emailController,
                          icon: Icons.email_outlined,
                          enabled: _isEditing && !auth.isBusy,
                          keyboardType: TextInputType.emailAddress,
                          validator: _validateEmail,
                          helperText: 'Optional',
                        ),
                      ],
                    ),
                  ),

                  if (_isEditing) ...[
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: auth.isBusy ? null : _saveProfile,
                        child: auth.isBusy
                            ? const SizedBox(
                          height: 21,
                          width: 21,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                            : const Text('Save changes'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: auth.isBusy
                          ? null
                          : () => _cancelEditing(user),
                      child: const Text('Cancel'),
                    ),
                  ],

                  const SizedBox(height: 30),
                  _sectionTitle(context, 'Security'),
                  const SizedBox(height: 12),

                  _actionTile(
                    context,
                    icon: Icons.lock_reset_outlined,
                    title: 'Change password',
                    subtitle: 'Update your account password',
                    onTap: auth.isBusy
                        ? null
                        : _showChangePasswordDialog,
                  ),
                  _actionTile(
                    context,
                    icon: Icons.pin_outlined,
                    title: user.hasRecoveryPin
                        ? 'Manage recovery PIN'
                        : 'Set recovery PIN',
                    subtitle: user.hasRecoveryPin
                        ? 'Your recovery PIN is configured'
                        : 'Add an optional recovery PIN',
                    onTap: auth.isBusy
                        ? null
                        : () => _showRecoveryPinDialog(user),
                    trailing: user.hasRecoveryPin
                        ? Icon(
                      Icons.check_circle,
                      color: colors.primary,
                      size: 20,
                    )
                        : null,
                  ),

                  const SizedBox(height: 30),
                  _sectionTitle(context, 'Account information'),
                  const SizedBox(height: 12),

                  _informationTile(
                    context,
                    icon: Icons.badge_outlined,
                    title: 'Account ID',
                    value: user.userId.toString(),
                  ),
                  _informationTile(
                    context,
                    icon: Icons.calendar_today_outlined,
                    title: 'Created on',
                    value: _formatDate(user.createdAt),
                  ),
                  _informationTile(
                    context,
                    icon: Icons.login_outlined,
                    title: 'Last login',
                    value: user.lastLoginAt == null
                        ? 'Not available'
                        : _formatDate(user.lastLoginAt!),
                  ),

                  const SizedBox(height: 30),
                  _sectionTitle(context, 'Account actions'),
                  const SizedBox(height: 12),

                  _actionTile(
                    context,
                    icon: Icons.logout_outlined,
                    title: 'Logout',
                    subtitle: 'Sign out from this device',
                    onTap: auth.isBusy ? null : _logout,
                  ),
                  _actionTile(
                    context,
                    icon: Icons.delete_forever_outlined,
                    title: 'Delete account',
                    subtitle: 'Permanently delete your local account',
                    isDanger: true,
                    onTap: auth.isBusy ? null : _deleteAccount,
                  ),

                  const SizedBox(height: 24),
                  Text(
                    'Kutty Personal Assistant • Local account',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfileHeader(BuildContext context, UserModel user) {
    final colors = Theme.of(context).colorScheme;

    final initials = user.fullName.trim().isEmpty
        ? 'K'
        : user.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();

    return Column(
      children: [
        Container(
          height: 108,
          width: 108,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                colors.primary,
                colors.tertiary,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            initials,
            style: TextStyle(
              color: colors.onPrimary,
              fontSize: 36,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          user.fullName,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          '@${user.username}',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        if (user.email != null && user.email!.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            user.email!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 13,
            vertical: 7,
          ),
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(30),
          ),
          child: Text(
            'Local account',
            style: TextStyle(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _profileField(
      BuildContext context, {
        required String label,
        required TextEditingController controller,
        required IconData icon,
        required bool enabled,
        required String? Function(String?) validator,
        TextInputType keyboardType = TextInputType.text,
        String? helperText,
      }) {
    final colors = Theme.of(context).colorScheme;

    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: enabled
            ? colors.surfaceContainerHighest.withValues(alpha: 0.35)
            : colors.surfaceContainerHighest.withValues(alpha: 0.18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colors.primary,
            width: 1.6,
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
      ),
    );
  }

  Widget _actionTile(
      BuildContext context, {
        required IconData icon,
        required String title,
        required String subtitle,
        required VoidCallback? onTap,
        bool isDanger = false,
        Widget? trailing,
      }) {
    final colors = Theme.of(context).colorScheme;
    final color = isDanger ? colors.error : colors.primary;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 7,
        ),
        leading: Container(
          height: 42,
          width: 42,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: color),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: isDanger ? colors.error : colors.onSurface,
          ),
        ),
        subtitle: Text(subtitle),
        trailing: trailing ?? const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Widget _informationTile(
      BuildContext context, {
        required IconData icon,
        required String title,
        required String value,
      }) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 14,
      ),
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();

    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();

    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');

    return '$day/$month/$year  $hour:$minute';
  }
}
