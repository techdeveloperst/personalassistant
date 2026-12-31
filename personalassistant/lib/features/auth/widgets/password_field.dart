
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Reusable password input field for the Kutty authentication screens.
///
/// Supports:
/// - Password visibility toggle
/// - Custom labels and hints
/// - Validation
/// - Password confirmation
/// - Autofill support
/// - Input focus management
/// - Custom keyboard actions
/// - Password strength-independent validation
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Password',
    this.hintText = 'Enter your password',
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.nextFocusNode,
    this.textInputAction = TextInputAction.next,
    this.autofillHints = const [AutofillHints.password],
    this.enabled = true,
    this.readOnly = false,
    this.required = true,
    this.showVisibilityToggle = true,
    this.autofocus = false,
    this.minLength = 8,
    this.maxLength = 128,
    this.prefixIcon = Icons.lock_outline_rounded,
    this.helperText,
    this.errorText,
    this.confirmationController,
    this.confirmationErrorText = 'Passwords do not match.',
    this.isNewPassword = false,
    this.inputFormatters,
    this.contentPadding,
  });

  final TextEditingController controller;

  final String label;
  final String hintText;

  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  final FocusNode? focusNode;
  final FocusNode? nextFocusNode;

  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;

  final bool enabled;
  final bool readOnly;
  final bool required;
  final bool showVisibilityToggle;
  final bool autofocus;

  final int minLength;
  final int maxLength;

  final IconData prefixIcon;

  final String? helperText;
  final String? errorText;

  /// If supplied, validates that this password matches another field.
  ///
  /// For example, use this on the Confirm Password field.
  final TextEditingController? confirmationController;
  final String confirmationErrorText;

  /// Set true for registration and password-reset forms.
  final bool isNewPassword;

  final List<TextInputFormatter>? inputFormatters;
  final EdgeInsetsGeometry? contentPadding;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscureText = true;

  void _toggleVisibility() {
    setState(() {
      _obscureText = !_obscureText;
    });
  }

  String? _defaultValidator(String? value) {
    final password = value ?? '';

    if (widget.required && password.trim().isEmpty) {
      return '${widget.label} is required.';
    }

    if (password.isEmpty) {
      return null;
    }

    if (widget.isNewPassword && password.length < widget.minLength) {
      return 'Password must contain at least ${widget.minLength} characters.';
    }

    if (password.length > widget.maxLength) {
      return 'Password cannot exceed ${widget.maxLength} characters.';
    }

    if (widget.confirmationController != null &&
        password != widget.confirmationController!.text) {
      return widget.confirmationErrorText;
    }

    return null;
  }

  String? _validate(String? value) {
    if (widget.validator != null) {
      return widget.validator!(value);
    }

    return _defaultValidator(value);
  }

  void _handleSubmitted(String value) {
    if (widget.nextFocusNode != null) {
      FocusScope.of(context).requestFocus(widget.nextFocusNode);
      return;
    }

    widget.onSubmitted?.call(value);

    if (widget.textInputAction == TextInputAction.next) {
      FocusScope.of(context).nextFocus();
    } else if (widget.textInputAction == TextInputAction.done) {
      FocusScope.of(context).unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return TextFormField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus,
      obscureText: _obscureText,
      keyboardType: TextInputType.visiblePassword,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      autocorrect: false,
      enableSuggestions: false,
      maxLength: widget.maxLength,
      inputFormatters: widget.inputFormatters,
      onChanged: widget.onChanged,
      onFieldSubmitted: _handleSubmitted,
      validator: _validate,
      style: theme.textTheme.bodyLarge?.copyWith(
        color: colors.onSurface,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        labelText: widget.required ? '${widget.label} *' : widget.label,
        hintText: widget.hintText,
        helperText: widget.helperText,
        errorText: widget.errorText,
        prefixIcon: Icon(
          widget.prefixIcon,
          color: colors.onSurfaceVariant,
        ),
        suffixIcon: widget.showVisibilityToggle
            ? IconButton(
          tooltip: _obscureText ? 'Show password' : 'Hide password',
          onPressed: _toggleVisibility,
          icon: Icon(
            _obscureText
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            color: colors.onSurfaceVariant,
          ),
        )
            : null,
        counterText: '',
        filled: true,
        fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        contentPadding: widget.contentPadding ??
            const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 17,
            ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colors.outlineVariant,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colors.outlineVariant,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colors.primary,
            width: 1.7,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colors.error,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colors.error,
            width: 1.7,
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }
}
