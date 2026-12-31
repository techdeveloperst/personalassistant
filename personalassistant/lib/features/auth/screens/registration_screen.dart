

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';

class RegistrationScreen extends StatefulWidget {
  final VoidCallback? onAuthenticated;
  final VoidCallback? onBackToLogin;

  const RegistrationScreen({
    super.key,
    this.onAuthenticated,
    this.onBackToLogin,
  });

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _formKey = GlobalKey<FormState>();

  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _recoveryPinController = TextEditingController();

  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;
  bool _recoveryPinVisible = false;
  bool _acceptPrivacyPolicy = false;
  bool _showRecoveryPin = false;
  bool _isSubmitting = false;

  String? _screenError;

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _recoveryPinController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  String? _validateFullName(String? value) {
    final name = value?.trim() ?? '';

    if (name.isEmpty) {
      return 'Please enter your full name.';
    }

    if (name.length < 2) {
      return 'Full name must contain at least 2 characters.';
    }

    if (name.length > 80) {
      return 'Full name cannot exceed 80 characters.';
    }

    return null;
  }

  String? _validateUsername(String? value) {
    final username = value?.trim().toLowerCase() ?? '';

    if (username.isEmpty) {
      return 'Please choose a username.';
    }

    if (username.length < 3 || username.length > 30) {
      return 'Username must contain 3–30 characters.';
    }

    if (!RegExp(r'^[a-z0-9._]+$').hasMatch(username)) {
      return 'Use only lowercase letters, numbers, dots and underscores.';
    }

    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    // Email is optional in our local-only registration flow.
    if (email.isEmpty) {
      return null;
    }

    if (!RegExp(
      r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
    ).hasMatch(email)) {
      return 'Please enter a valid email address.';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';

    if (password.isEmpty) {
      return 'Please create a password.';
    }

    if (password.length < 8) {
      return 'Password must contain at least 8 characters.';
    }

    if (password.length > 128) {
      return 'Password cannot exceed 128 characters.';
    }

    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password.';
    }

    if (value != _passwordController.text) {
      return 'Passwords do not match.';
    }

    return null;
  }

  String? _validateRecoveryPin(String? value) {
    final pin = value?.trim() ?? '';

    if (!_showRecoveryPin) {
      return null;
    }

    if (pin.isEmpty) {
      return 'Please enter your recovery PIN.';
    }

    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      return 'Recovery PIN must contain 4–6 digits.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // REGISTRATION
  // ---------------------------------------------------------------------------

  Future<void> _register() async {
    FocusScope.of(context).unfocus();

    setState(() {
      _screenError = null;
    });

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (!_acceptPrivacyPolicy) {
      setState(() {
        _screenError =
        'Please accept the privacy and local-storage information to continue.';
      });
      return;
    }

    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      final authProvider = context.read<AuthProvider>();

      final result = await authProvider.register(
        fullName: _fullNameController.text.trim(),
        username: _usernameController.text.trim().toLowerCase(),
        email: _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim().toLowerCase(),
        password: _passwordController.text,
        recoveryPin: _showRecoveryPin
            ? _recoveryPinController.text.trim()
            : null,
      );

      if (!mounted) return;

      if (result.status == AuthOperationStatus.success) {
        _showMessage(
          'Your Kutty account has been created successfully.',
          isError: false,
        );

        widget.onAuthenticated?.call();
        return;
      }

      setState(() {
        _screenError = result.message ??
            _getRegistrationErrorMessage(result.status);
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _screenError =
        'Unable to create your account. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  String _getRegistrationErrorMessage(AuthOperationStatus status) {
    switch (status) {
      case AuthOperationStatus.invalidInput:
        return 'Please check the information you entered.';

      case AuthOperationStatus.usernameAlreadyExists:
        return 'This username is already registered. Choose another username.';

      case AuthOperationStatus.emailAlreadyExists:
        return 'This email is already associated with another local account.';

      case AuthOperationStatus.storageError:
        return 'Unable to save your account on this device.';

      case AuthOperationStatus.permissionDenied:
        return 'The operation was not permitted.';

      case AuthOperationStatus.error:
        return 'Something went wrong while creating your account.';

      case AuthOperationStatus.userNotFound:
      case AuthOperationStatus.invalidCredentials:
      case AuthOperationStatus.accountDisabled:
      case AuthOperationStatus.accountLocked:
        return 'Unable to complete registration. Please try again.';

      case AuthOperationStatus.sessionExpired:
        return 'Your session has expired. Please sign in again.';

      case AuthOperationStatus.success:
        return 'Registration completed successfully.';
    }
  }

  void _showMessage(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  void _goBackToLogin() {
    if (widget.onBackToLogin != null) {
      widget.onBackToLogin!.call();
      return;
    }

    Navigator.of(context).maybePop();
  }

  // ---------------------------------------------------------------------------
  // UI HELPERS
  // ---------------------------------------------------------------------------

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffixIcon,
  }) {
    final colors = Theme.of(context).colorScheme;

    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.35),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: colors.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: colors.primary,
          width: 1.6,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Colors.red,
          width: 1.6,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 18,
      ),
    );
  }

  Widget _buildSectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordStrength() {
    final password = _passwordController.text;

    int score = 0;

    if (password.length >= 8) score++;
    if (RegExp(r'[A-Z]').hasMatch(password)) score++;
    if (RegExp(r'[a-z]').hasMatch(password)) score++;
    if (RegExp(r'[0-9]').hasMatch(password)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;

    final labels = [
      'Enter a password',
      'Weak',
      'Fair',
      'Good',
      'Strong',
      'Very strong',
    ];

    final colors = [
      Colors.grey,
      Colors.red,
      Colors.orange,
      Colors.amber.shade800,
      Colors.lightGreen.shade700,
      Colors.green,
    ];

    if (password.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: score / 5,
                minHeight: 5,
                backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(colors[score]),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            labels[score],
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors[score],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Back button
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        onPressed: _isSubmitting ? null : _goBackToLogin,
                        icon: const Icon(Icons.arrow_back_rounded),
                        tooltip: 'Back to login',
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Kutty branding
                    Center(
                      child: Container(
                        height: 82,
                        width: 82,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              colors.primary,
                              colors.tertiary,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: const Icon(
                          Icons.smart_toy_rounded,
                          color: Colors.white,
                          size: 44,
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    Text(
                      'Create your account',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      'Set up your personal assistant and make Kutty yours.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 32),

                    _buildSectionTitle(
                      'Personal information',
                      'Tell Kutty a little about yourself.',
                    ),

                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _fullNameController,
                      textCapitalization: TextCapitalization.words,
                      keyboardType: TextInputType.name,
                      textInputAction: TextInputAction.next,
                      maxLength: 80,
                      decoration: _inputDecoration(
                        label: 'Full name',
                        hint: 'Enter your full name',
                        icon: Icons.person_outline_rounded,
                      ).copyWith(counterText: ''),
                      validator: _validateFullName,
                    ),

                    const SizedBox(height: 14),

                    TextFormField(
                      controller: _usernameController,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: _inputDecoration(
                        label: 'Username',
                        hint: 'Choose a unique username',
                        icon: Icons.alternate_email_rounded,
                      ),
                      validator: _validateUsername,
                    ),

                    const SizedBox(height: 14),

                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      decoration: _inputDecoration(
                        label: 'Email address (optional)',
                        hint: 'example@email.com',
                        icon: Icons.mail_outline_rounded,
                      ),
                      validator: _validateEmail,
                    ),

                    const SizedBox(height: 30),

                    _buildSectionTitle(
                      'Secure your account',
                      'Create a password to protect your local account.',
                    ),

                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _passwordController,
                      obscureText: !_passwordVisible,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      onChanged: (_) {
                        setState(() {});
                      },
                      decoration: _inputDecoration(
                        label: 'Password',
                        hint: 'At least 8 characters',
                        icon: Icons.lock_outline_rounded,
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() {
                              _passwordVisible = !_passwordVisible;
                            });
                          },
                          icon: Icon(
                            _passwordVisible
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                          ),
                        ),
                      ),
                      validator: _validatePassword,
                    ),

                    _buildPasswordStrength(),

                    const SizedBox(height: 14),

                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: !_confirmPasswordVisible,
                      textInputAction: TextInputAction.next,
                      decoration: _inputDecoration(
                        label: 'Confirm password',
                        hint: 'Enter your password again',
                        icon: Icons.lock_reset_rounded,
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() {
                              _confirmPasswordVisible =
                              !_confirmPasswordVisible;
                            });
                          },
                          icon: Icon(
                            _confirmPasswordVisible
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                          ),
                        ),
                      ),
                      validator: _validateConfirmPassword,
                    ),

                    const SizedBox(height: 24),

                    // Optional recovery PIN
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest
                            .withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: colors.outlineVariant
                              .withValues(alpha: 0.5),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.pin_outlined,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Recovery PIN',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              Switch.adaptive(
                                value: _showRecoveryPin,
                                onChanged: _isSubmitting
                                    ? null
                                    : (value) {
                                  setState(() {
                                    _showRecoveryPin = value;
                                    if (!value) {
                                      _recoveryPinController.clear();
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Optional. Set a 4–6 digit PIN to support '
                                'password recovery on this device.',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                          if (_showRecoveryPin) ...[
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _recoveryPinController,
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              obscureText: !_recoveryPinVisible,
                              textInputAction: TextInputAction.done,
                              decoration: _inputDecoration(
                                label: 'Recovery PIN',
                                hint: 'Enter 4–6 digits',
                                icon: Icons.password_rounded,
                                suffixIcon: IconButton(
                                  onPressed: () {
                                    setState(() {
                                      _recoveryPinVisible =
                                      !_recoveryPinVisible;
                                    });
                                  },
                                  icon: Icon(
                                    _recoveryPinVisible
                                        ? Icons.visibility_off_rounded
                                        : Icons.visibility_rounded,
                                  ),
                                ),
                              ).copyWith(counterText: ''),
                              validator: _validateRecoveryPin,
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Privacy acknowledgement
                    CheckboxListTile(
                      value: _acceptPrivacyPolicy,
                      onChanged: _isSubmitting
                          ? null
                          : (value) {
                        setState(() {
                          _acceptPrivacyPolicy = value ?? false;
                          _screenError = null;
                        });
                      },
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text(
                        'I understand and agree that my account details '
                            'will be stored locally on this device.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      activeColor: colors.primary,
                    ),

                    if (_screenError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              color: colors.onErrorContainer,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _screenError!,
                                style: TextStyle(
                                  color: colors.onErrorContainer,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // Create account button
                    SizedBox(
                      height: 56,
                      child: FilledButton(
                        onPressed: _isSubmitting ? null : _register,
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: colors.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                          height: 23,
                          width: 23,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                            : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Create account',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(width: 10),
                            Icon(Icons.arrow_forward_rounded),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Already have an account?',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 14,
                          ),
                        ),
                        TextButton(
                          onPressed:
                          _isSubmitting ? null : _goBackToLogin,
                          child: const Text(
                            'Sign in',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    Text(
                      'Your account is designed to stay on this device. '
                          'There is no cloud account or online password recovery.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
                        height: 1.5,
                      ),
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

