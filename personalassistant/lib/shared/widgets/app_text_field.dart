import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';

/// Supported text-field variants throughout Kutty.
enum AppTextFieldVariant {
  outlined,
  filled,
}

/// Supported text-field sizes.
enum AppTextFieldSize {
  small,
  medium,
  large,
}

/// Reusable text input component for the Kutty application.
///
/// Features:
/// - Outlined and filled designs
/// - Label and hint text
/// - Leading and trailing icons
/// - Password visibility toggle
/// - Validation and error messages
/// - Helper text
/// - Character counter
/// - Multiline input
/// - Read-only and disabled states
/// - Search input styling
/// - Custom keyboard and text input actions
/// - Focus and border styling
///
/// This widget does not own or manage the supplied controller.
/// The parent screen is responsible for controller disposal.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.label,
    this.hintText,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffixIcon,
    this.onSuffixIconTap,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.variant = AppTextFieldVariant.outlined,
    this.size = AppTextFieldSize.medium,
    this.obscureText = false,
    this.enablePasswordToggle = false,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.isRequired = false,
    this.showCharacterCounter = false,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.borderRadius,
    this.contentPadding,
    this.fillColor,
    this.focusedBorderColor,
    this.prefixIconColor,
    this.suffixIconColor,
    this.labelStyle,
    this.hintStyle,
    this.textStyle,
    this.helperStyle,
    this.errorStyle,
    this.prefix,
    this.suffix,
    this.inputFormatters,
    this.autofillHints,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.expands = false,
    this.onTap,
    this.onEditingComplete,
    this.onTapOutside,
    this.scrollPadding = const EdgeInsets.all(20),
    this.textAlign = TextAlign.start,
    this.textDirection,
    this.cursorColor,
    this.cursorHeight,
    this.cursorWidth = 2,
    this.showCursor,
    this.autovalidateMode,
    this.restorationId,
    this.semanticLabel,
  }) : assert(
  !(controller != null && initialValue != null),
  'Use either controller or initialValue, not both.',
  ),
        assert(
        maxLines == null || maxLines >= 1,
        'maxLines must be at least 1.',
        ),
        assert(
        minLines == null || minLines >= 1,
        'minLines must be at least 1.',
        ),
        assert(
        !expands || maxLines == null,
        'When expands is true, maxLines must be null.',
        ),
        assert(
        !expands || minLines == null,
        'When expands is true, minLines must be null.',
        );

  /// External text controller.
  final TextEditingController? controller;

  /// Initial value when no controller is supplied.
  final String? initialValue;

  /// Optional focus node.
  final FocusNode? focusNode;

  /// Field label.
  final String? label;

  /// Input hint.
  final String? hintText;

  /// Helper message.
  final String? helperText;

  /// External validation error.
  final String? errorText;

  /// Leading icon.
  final IconData? prefixIcon;

  /// Trailing icon.
  final IconData? suffixIcon;

  /// Called when the suffix icon is tapped.
  final VoidCallback? onSuffixIconTap;

  /// Text change callback.
  final ValueChanged<String>? onChanged;

  /// Submit callback.
  final ValueChanged<String>? onSubmitted;

  /// Form validator.
  final FormFieldValidator<String>? validator;

  /// Keyboard type.
  final TextInputType? keyboardType;

  /// Keyboard action.
  final TextInputAction? textInputAction;

  /// Input capitalization.
  final TextCapitalization textCapitalization;

  /// Field appearance.
  final AppTextFieldVariant variant;

  /// Field size.
  final AppTextFieldSize size;

  /// Whether text should be obscured.
  final bool obscureText;

  /// Adds a password visibility toggle.
  final bool enablePasswordToggle;

  final bool autofocus;

  final bool enabled;

  final bool readOnly;

  /// Displays a required indicator next to the label.
  final bool isRequired;

  /// Displays the character count.
  final bool showCharacterCounter;

  /// Maximum allowed characters.
  final int? maxLength;

  /// Maximum visible lines.
  final int? maxLines;

  /// Minimum visible lines.
  final int? minLines;

  final double? borderRadius;

  final EdgeInsetsGeometry? contentPadding;

  final Color? fillColor;

  final Color? focusedBorderColor;

  final Color? prefixIconColor;

  final Color? suffixIconColor;

  final TextStyle? labelStyle;

  final TextStyle? hintStyle;

  final TextStyle? textStyle;

  final TextStyle? helperStyle;

  final TextStyle? errorStyle;

  final Widget? prefix;

  final Widget? suffix;

  final List<TextInputFormatter>? inputFormatters;

  final Iterable<String>? autofillHints;

  final bool autocorrect;

  final bool enableSuggestions;

  final bool expands;

  final GestureTapCallback? onTap;

  final VoidCallback? onEditingComplete;

  final TapRegionCallback? onTapOutside;

  final EdgeInsets scrollPadding;

  final TextAlign textAlign;

  final TextDirection? textDirection;

  final Color? cursorColor;

  final double? cursorHeight;

  final double cursorWidth;

  final bool? showCursor;

  final AutovalidateMode? autovalidateMode;

  final String? restorationId;

  final String? semanticLabel;

  double get _radius => borderRadius ?? 13;

  EdgeInsetsGeometry get _resolvedContentPadding {
    if (contentPadding != null) {
      return contentPadding!;
    }

    switch (size) {
      case AppTextFieldSize.small:
        return const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        );

      case AppTextFieldSize.medium:
        return const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        );

      case AppTextFieldSize.large:
        return const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        );
    }
  }

  TextStyle get _resolvedTextStyle =>
      textStyle ??
          AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textPrimary,
          );

  TextStyle get _resolvedHintStyle =>
      hintStyle ??
          AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textSecondary.withValues(
              alpha: 0.75,
            ),
          );

  @override
  Widget build(BuildContext context) {
    final field = _buildTextFormField(context);

    return Semantics(
      textField: true,
      label: semanticLabel ?? label ?? hintText,
      child: field,
    );
  }

  Widget _buildTextFormField(BuildContext context) {
    return TextFormField(
      controller: controller,
      initialValue: initialValue,
      focusNode: focusNode,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      obscureText: obscureText,
      autofocus: autofocus,
      enabled: enabled,
      readOnly: readOnly,
      maxLength: maxLength,
      maxLines: maxLines,
      minLines: minLines,
      expands: expands,
      inputFormatters: inputFormatters,
      autofillHints: autofillHints,
      autocorrect: autocorrect,
      enableSuggestions: enableSuggestions,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      validator: validator,
      onTap: onTap,
      onEditingComplete: onEditingComplete,
      onTapOutside: onTapOutside,
      scrollPadding: scrollPadding,
      textAlign: textAlign,
      textDirection: textDirection,
      cursorColor: cursorColor ?? AppColors.primary,
      cursorHeight: cursorHeight,
      cursorWidth: cursorWidth,
      showCursor: showCursor,
      autovalidateMode: autovalidateMode,
      restorationId: restorationId,
      style: _resolvedTextStyle,
      decoration: _buildDecoration(context),
    );
  }

  InputDecoration _buildDecoration(BuildContext context) {
    final isFilled = variant == AppTextFieldVariant.filled;

    final borderColor = enabled
        ? AppColors.border
        : AppColors.border.withValues(alpha: 0.5);

    final radius = BorderRadius.circular(_radius);

    return InputDecoration(
      label: label == null
          ? null
          : _buildLabel(),

      hintText: hintText,
      hintStyle: _resolvedHintStyle,

      helperText: helperText,
      helperStyle: helperStyle ??
          AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),

      errorText: errorText,
      errorStyle: errorStyle ??
          AppTextStyles.bodySmall.copyWith(
            color: AppColors.error,
          ),

      prefixIcon: prefixIcon == null
          ? null
          : Icon(
        prefixIcon,
        size: _iconSize,
        color: prefixIconColor ??
            AppColors.textSecondary,
      ),

      suffixIcon: _buildSuffixIcon(),

      prefix: prefix,
      suffix: suffix,

      filled: true,
      fillColor: isFilled
          ? fillColor ??
          AppColors.inputBackground
          : fillColor ?? AppColors.surface,

      contentPadding: _resolvedContentPadding,

      counterText: showCharacterCounter ? null : '',

      border: _buildBorder(borderColor, radius),

      enabledBorder: _buildBorder(
        borderColor,
        radius,
      ),

      focusedBorder: _buildBorder(
        focusedBorderColor ?? AppColors.primary,
        radius,
        width: 1.6,
      ),

      errorBorder: _buildBorder(
        AppColors.error,
        radius,
      ),

      focusedErrorBorder: _buildBorder(
        AppColors.error,
        radius,
        width: 1.6,
      ),

      disabledBorder: _buildBorder(
        AppColors.border.withValues(alpha: 0.5),
        radius,
      ),

      isDense: size == AppTextFieldSize.small,
      alignLabelWithHint: maxLines != 1,
    );
  }

  Widget _buildLabel() {
    return RichText(
      text: TextSpan(
        text: label!,
        style: labelStyle ??
            AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
        children: [
          if (isRequired)
            TextSpan(
              text: ' *',
              style: TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }

  Widget? _buildSuffixIcon() {
    if (enablePasswordToggle) {
      return null;
    }

    if (suffixIcon == null) {
      return null;
    }

    final icon = Icon(
      suffixIcon,
      size: _iconSize,
      color: suffixIconColor ??
          AppColors.textSecondary,
    );

    if (onSuffixIconTap == null) {
      return icon;
    }

    return IconButton(
      onPressed: enabled ? onSuffixIconTap : null,
      tooltip: 'Field action',
      icon: icon,
    );
  }

  OutlineInputBorder _buildBorder(
      Color color,
      BorderRadius radius, {
        double width = 1,
      }) {
    return OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(
        color: color,
        width: width,
      ),
    );
  }

  double get _iconSize {
    switch (size) {
      case AppTextFieldSize.small:
        return 18;

      case AppTextFieldSize.medium:
        return 20;

      case AppTextFieldSize.large:
        return 22;
    }
  }
}

/// Password input with a built-in visibility toggle.
///
/// The password visibility state is managed internally.
class AppPasswordField extends StatefulWidget {
  const AppPasswordField({
    super.key,
    required this.controller,
    this.label = 'Password',
    this.hintText = 'Enter your password',
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.autofocus = false,
    this.isRequired = true,
    this.autofillHints = const [
      AutofillHints.password,
    ],
    this.textInputAction = TextInputAction.done,
    this.errorText,
    this.helperText,
    this.focusNode,
    this.showStrengthHint = false,
  });

  final TextEditingController controller;

  final String label;

  final String hintText;

  final FormFieldValidator<String>? validator;

  final ValueChanged<String>? onChanged;

  final ValueChanged<String>? onSubmitted;

  final bool enabled;

  final bool autofocus;

  final bool isRequired;

  final Iterable<String>? autofillHints;

  final TextInputAction textInputAction;

  final String? errorText;

  final String? helperText;

  final FocusNode? focusNode;

  final bool showStrengthHint;

  @override
  State<AppPasswordField> createState() =>
      _AppPasswordFieldState();
}

class _AppPasswordFieldState extends State<AppPasswordField> {
  bool _obscureText = true;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          label: widget.label,
          hintText: widget.hintText,
          prefixIcon: Icons.lock_outline_rounded,
          suffixIcon: _obscureText
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
          onSuffixIconTap: () {
            setState(() {
              _obscureText = !_obscureText;
            });
          },
          obscureText: _obscureText,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          isRequired: widget.isRequired,
          validator: widget.validator,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          autofillHints: widget.autofillHints,
          textInputAction: widget.textInputAction,
          keyboardType: TextInputType.visiblePassword,
          errorText: widget.errorText,
          helperText: widget.helperText,
        ),

        if (widget.showStrengthHint) ...[
          const SizedBox(height: 7),
          _buildPasswordStrengthHint(),
        ],
      ],
    );
  }

  Widget _buildPasswordStrengthHint() {
    final password = widget.controller.text;

    final hasLength = password.length >= 8;
    final hasUppercase = RegExp(r'[A-Z]').hasMatch(password);
    final hasLowercase = RegExp(r'[a-z]').hasMatch(password);
    final hasDigit = RegExp(r'[0-9]').hasMatch(password);
    final hasSpecial = RegExp(
      r'[^A-Za-z0-9\s]',
    ).hasMatch(password);

    final score = [
      hasLength,
      hasUppercase,
      hasLowercase,
      hasDigit,
      hasSpecial,
    ].where((value) => value).length;

    final String strength;
    final Color color;

    if (password.isEmpty) {
      strength = 'Use at least 8 characters.';
      color = AppColors.textSecondary;
    } else if (score <= 2) {
      strength = 'Weak password';
      color = AppColors.error;
    } else if (score <= 4) {
      strength = 'Moderate password';
      color = AppColors.warning;
    } else {
      strength = 'Strong password';
      color = AppColors.success;
    }

    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: score / 5,
              minHeight: 4,
              backgroundColor: AppColors.border,
              valueColor: AlwaysStoppedAnimation<Color>(
                color,
              ),
            ),
          ),
        ),
        const SizedBox(width: 9),
        Text(
          strength,
          style: AppTextStyles.labelSmall.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Search-specific text field.
///
/// Uses the same shared styling as the other Kutty fields.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    this.controller,
    this.hintText = 'Search...',
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.autofocus = false,
    this.enabled = true,
    this.focusNode,
  });

  final TextEditingController? controller;

  final String hintText;

  final ValueChanged<String>? onChanged;

  final ValueChanged<String>? onSubmitted;

  final VoidCallback? onClear;

  final bool autofocus;

  final bool enabled;

  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      controller: controller,
      focusNode: focusNode,
      hintText: hintText,
      prefixIcon: Icons.search_rounded,
      suffixIcon: controller != null &&
          controller!.text.isNotEmpty
          ? Icons.close_rounded
          : null,
      onSuffixIconTap: onClear,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      autofocus: autofocus,
      enabled: enabled,
      size: AppTextFieldSize.medium,
      variant: AppTextFieldVariant.filled,
      borderRadius: 14,
      fillColor: AppColors.inputBackground,
      textInputAction: TextInputAction.search,
      keyboardType: TextInputType.text,
    );
  }
}
