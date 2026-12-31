
import 'package:flutter/material.dart';

import '../providers/auth_provider.dart';

typedef PasswordRecoveryCallback = Future<AuthOperationResult<void>> Function({
required String username,
required String recoveryPin,
required String newPassword,
});

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({
    super.key,
    required this.onRecoverPassword,
    this.onRecoverySuccess,
    this.onBackToLogin,
  });

  /// Must verify the local recovery PIN and update the password securely.
  final PasswordRecoveryCallback onRecoverPassword;

  final VoidCallback? onRecoverySuccess;
  final VoidCallback? onBackToLogin;

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final _formKey = GlobalKey<FormState>();

  final _usernameController = TextEditingController();
  final _recoveryPinController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePin = true;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _recoveryPinController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _validateUsername(String? value) {
    final username = value?.trim() ?? '';

    if (username.isEmpty) {
      return 'Enter your registered username';
    }

    if (username.length < 3 || username.length > 30) {
      return 'Username must be between 3 and 30 characters';
    }

    if (!RegExp(r'^[a-zA-Z0-9._]+$').hasMatch(username)) {
      return 'Enter a valid username';
    }

    return null;
  }

  String? _validateRecoveryPin(String? value) {
    final pin = value?.trim() ?? '';

    if (pin.isEmpty) {
      return 'Enter your recovery PIN';
    }

    if (!RegExp(r'^[0-9]{4,6}$').hasMatch(pin)) {
      return 'Recovery PIN must contain 4 to 6 digits';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Enter your new password';
    }

    if (value.length < 8) {
      return 'Password must contain at least 8 characters';
    }

    if (!RegExp(r'[A-Za-z]').hasMatch(value) ||
        !RegExp(r'[0-9]').hasMatch(value)) {
      return 'Include at least one letter and one number';
    }

    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Confirm your new password';
    }

    if (value != _newPasswordController.text) {
      return 'Passwords do not match';
    }

    return null;
  }

  InputDecoration _decoration(
      BuildContext context, {
        required String hint,
        required IconData icon,
        Widget? suffixIcon,
      }) {
    final colors = Theme.of(context).colorScheme;

    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor:
      colors.surfaceContainerHighest.withValues(alpha: 0.35),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 18,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(
          color: colors.primary,
          width: 1.7,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: colors.error),
      ),
    );
  }

  Future<void> _recoverPassword() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      final result = await widget.onRecoverPassword(
        username: _usernameController.text.trim(),
        recoveryPin: _recoveryPinController.text.trim(),
        newPassword: _newPasswordController.text,
      );

      if (!mounted) return;

      if (result.status == AuthOperationStatus.success) {
        _clearSensitiveFields();

        _showMessage(
          'Password reset successfully. Please sign in with your new password.',
        );

        if (widget.onRecoverySuccess != null) {
          widget.onRecoverySuccess!();
        } else {
          Navigator.of(context).pop();
        }
      } else {
        _showMessage(
          result.message ?? 'Unable to recover your account.',
          isError: true,
        );
      }
    } catch (_) {
      if (!mounted) return;

      _showMessage(
        'Something went wrong. Please try again.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  void _clearSensitiveFields() {
    _recoveryPinController.clear();
    _newPasswordController.clear();
    _confirmPasswordController.clear();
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

  void _backToLogin() {
    if (widget.onBackToLogin != null) {
      widget.onBackToLogin!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Widget _buildPasswordField({
    required BuildContext context,
    required String label,
    required String hint,
    required TextEditingController controller,
    required bool obscureText,
    required VoidCallback onToggleVisibility,
    required String? Function(String?) validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          obscureText: obscureText,
          enabled: !_isSubmitting,
          validator: validator,
          textInputAction: TextInputAction.next,
          decoration: _decoration(
            context,
            hint: hint,
            icon: Icons.lock_outline,
            suffixIcon: IconButton(
              onPressed: _isSubmitting ? null : onToggleVisibility,
              icon: Icon(
                obscureText
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('Account Recovery'),
        centerTitle: true,
        backgroundColor: colors.surface,
        leading: IconButton(
          onPressed: _isSubmitting ? null : _backToLogin,
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        height: 100,
                        width: 100,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              colors.primary,
                              colors.tertiary,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Icon(
                          Icons.lock_reset_rounded,
                          size: 54,
                          color: colors.onPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 25),

                    Text(
                      'Forgot your password?',
                      textAlign: TextAlign.center,
                      style:
                      Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),

                    Text(
                      'Verify your local account using your recovery PIN '
                          'and create a new password.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 32),

                    Text(
                      'Username',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _usernameController,
                      enabled: !_isSubmitting,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [
                        AutofillHints.username,
                      ],
                      validator: _validateUsername,
                      decoration: _decoration(
                        context,
                        hint: 'Enter your registered username',
                        icon: Icons.person_outline,
                      ),
                    ),
                    const SizedBox(height: 20),

                    Text(
                      'Recovery PIN',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _recoveryPinController,
                      enabled: !_isSubmitting,
                      obscureText: _obscurePin,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      textInputAction: TextInputAction.next,
                      validator: _validateRecoveryPin,
                      decoration: _decoration(
                        context,
                        hint: 'Enter your 4 to 6 digit PIN',
                        icon: Icons.pin_outlined,
                        suffixIcon: IconButton(
                          onPressed: _isSubmitting
                              ? null
                              : () {
                            setState(() {
                              _obscurePin = !_obscurePin;
                            });
                          },
                          icon: Icon(
                            _obscurePin
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    _buildPasswordField(
                      context: context,
                      label: 'New password',
                      hint: 'Create a new password',
                      controller: _newPasswordController,
                      obscureText: _obscurePassword,
                      onToggleVisibility: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                      validator: _validatePassword,
                    ),
                    const SizedBox(height: 20),

                    _buildPasswordField(
                      context: context,
                      label: 'Confirm new password',
                      hint: 'Re-enter your new password',
                      controller: _confirmPasswordController,
                      obscureText: _obscureConfirmPassword,
                      onToggleVisibility: () {
                        setState(() {
                          _obscureConfirmPassword =
                          !_obscureConfirmPassword;
                        });
                      },
                      validator: _validateConfirmPassword,
                    ),

                    const SizedBox(height: 24),

                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(
                          alpha: 0.35,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Recovery is performed locally on this device. '
                                  'Your recovery PIN must have been configured '
                                  'when creating or updating your account.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 26),

                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed:
                        _isSubmitting ? null : _recoverPassword,
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: colors.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _isSubmitting
                            ? SizedBox(
                          height: 23,
                          width: 23,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: colors.onPrimary,
                          ),
                        )
                            : const Text(
                          'Reset Password',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    TextButton.icon(
                      onPressed: _isSubmitting ? null : _backToLogin,
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Back to Login'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
