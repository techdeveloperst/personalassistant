import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';

/// Available button styles throughout Kutty.
enum AppButtonVariant {
  primary,
  secondary,
  outlined,
  text,
  danger,
  dangerOutlined,
}

/// Available button sizes.
enum AppButtonSize {
  small,
  medium,
  large,
}

/// Reusable button component for the Kutty application.
///
/// Features:
/// - Primary gradient button
/// - Secondary button
/// - Outlined button
/// - Text-only button
/// - Destructive action button
/// - Loading state
/// - Disabled state
/// - Optional leading and trailing icons
/// - Full-width or content-width layout
/// - Custom colors and border radius
///
/// Usage:
///
/// AppButton(
///   label: 'Continue',
///   onPressed: () {},
/// )
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.medium,
    this.leadingIcon,
    this.trailingIcon,
    this.isLoading = false,
    this.isEnabled = true,
    this.isFullWidth = true,
    this.showLoadingLabel = false,
    this.loadingLabel,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.gradient,
    this.borderRadius,
    this.width,
    this.height,
    this.padding,
    this.labelStyle,
    this.iconSize,
    this.elevation,
    this.tooltip,
    this.semanticLabel,
  });

  /// Button text.
  final String label;

  /// Button callback.
  ///
  /// Null disables the button.
  final VoidCallback? onPressed;

  /// Visual style.
  final AppButtonVariant variant;

  /// Button size.
  final AppButtonSize size;

  /// Optional icon before the label.
  final IconData? leadingIcon;

  /// Optional icon after the label.
  final IconData? trailingIcon;

  /// Shows a loading indicator instead of the leading icon.
  final bool isLoading;

  /// Allows the parent to explicitly disable the button.
  final bool isEnabled;

  /// Makes the button occupy the available width.
  final bool isFullWidth;

  /// Whether to show the loading label.
  final bool showLoadingLabel;

  /// Optional loading text.
  final String? loadingLabel;

  /// Custom background color.
  final Color? backgroundColor;

  /// Custom text and icon color.
  final Color? foregroundColor;

  /// Custom border color.
  final Color? borderColor;

  /// Custom gradient for the primary variant.
  final Gradient? gradient;

  /// Custom corner radius.
  final double? borderRadius;

  /// Optional fixed width.
  final double? width;

  /// Optional fixed height.
  final double? height;

  /// Custom internal padding.
  final EdgeInsetsGeometry? padding;

  /// Custom text style.
  final TextStyle? labelStyle;

  /// Custom icon size.
  final double? iconSize;

  /// Custom elevation.
  final double? elevation;

  /// Optional tooltip.
  final String? tooltip;

  /// Accessibility label.
  final String? semanticLabel;

  bool get _isInteractive =>
      isEnabled && !isLoading && onPressed != null;

  double get _buttonHeight {
    if (height != null) return height!;

    switch (size) {
      case AppButtonSize.small:
        return 40;

      case AppButtonSize.medium:
        return 48;

      case AppButtonSize.large:
        return 54;
    }
  }

  double get _buttonRadius =>
      borderRadius ?? 14;

  double get _resolvedIconSize {
    if (iconSize != null) return iconSize!;

    switch (size) {
      case AppButtonSize.small:
        return 16;

      case AppButtonSize.medium:
        return 18;

      case AppButtonSize.large:
        return 20;
    }
  }

  EdgeInsetsGeometry get _buttonPadding {
    if (padding != null) return padding!;

    switch (size) {
      case AppButtonSize.small:
        return const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 9,
        );

      case AppButtonSize.medium:
        return const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 12,
        );

      case AppButtonSize.large:
        return const EdgeInsets.symmetric(
          horizontal: 22,
          vertical: 15,
        );
    }
  }

  TextStyle get _defaultLabelStyle {
    switch (size) {
      case AppButtonSize.small:
        return AppTextStyles.labelMedium;

      case AppButtonSize.medium:
        return AppTextStyles.labelLarge;

      case AppButtonSize.large:
        return AppTextStyles.titleSmall;
    }
  }

  @override
  Widget build(BuildContext context) {
    final button = _buildButton(context);

    return Semantics(
      button: true,
      enabled: _isInteractive,
      label: semanticLabel ?? label,
      child: tooltip == null
          ? button
          : Tooltip(
        message: tooltip!,
        child: button,
      ),
    );
  }

  Widget _buildButton(BuildContext context) {
    switch (variant) {
      case AppButtonVariant.primary:
        return _buildPrimaryButton();

      case AppButtonVariant.secondary:
        return _buildSecondaryButton();

      case AppButtonVariant.outlined:
        return _buildOutlinedButton();

      case AppButtonVariant.text:
        return _buildTextButton();

      case AppButtonVariant.danger:
        return _buildDangerButton();

      case AppButtonVariant.dangerOutlined:
        return _buildDangerOutlinedButton();
    }
  }

  Widget _buildPrimaryButton() {
    final foreground = foregroundColor ?? Colors.white;

    return _wrapSize(
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: _isInteractive
              ? gradient ?? AppColors.primaryGradient
              : null,
          color: _isInteractive
              ? null
              : AppColors.border,
          borderRadius: BorderRadius.circular(
            _buttonRadius,
          ),
          boxShadow: _isInteractive
              ? [
            BoxShadow(
              color: (backgroundColor ?? AppColors.primary)
                  .withValues(alpha: 0.20),
              blurRadius: elevation ?? 10,
              offset: const Offset(0, 4),
            ),
          ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _isInteractive ? onPressed : null,
            borderRadius: BorderRadius.circular(
              _buttonRadius,
            ),
            child: SizedBox(
              height: _buttonHeight,
              child: Padding(
                padding: _buttonPadding,
                child: _buildButtonContent(
                  foregroundColor: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryButton() {
    return _wrapSize(
      Material(
        color: backgroundColor ??
            AppColors.primaryLight.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(
          _buttonRadius,
        ),
        child: InkWell(
          onTap: _isInteractive ? onPressed : null,
          borderRadius: BorderRadius.circular(
            _buttonRadius,
          ),
          child: SizedBox(
            height: _buttonHeight,
            child: Padding(
              padding: _buttonPadding,
              child: _buildButtonContent(
                foregroundColor: foregroundColor ??
                    AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOutlinedButton() {
    return _wrapSize(
      OutlinedButton(
        onPressed: _isInteractive ? onPressed : null,
        style: OutlinedButton.styleFrom(
          foregroundColor: foregroundColor ??
              AppColors.primary,
          backgroundColor: backgroundColor ??
              Colors.transparent,
          side: BorderSide(
            color: borderColor ?? AppColors.primary,
            width: 1.2,
          ),
          minimumSize: Size(
            0,
            _buttonHeight,
          ),
          padding: _buttonPadding,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              _buttonRadius,
            ),
          ),
        ),
        child: _buildButtonContent(
          foregroundColor: foregroundColor ??
              AppColors.primary,
        ),
      ),
    );
  }

  Widget _buildTextButton() {
    return _wrapSize(
      TextButton(
        onPressed: _isInteractive ? onPressed : null,
        style: TextButton.styleFrom(
          foregroundColor: foregroundColor ??
              AppColors.primary,
          minimumSize: Size(
            0,
            _buttonHeight,
          ),
          padding: _buttonPadding,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              _buttonRadius,
            ),
          ),
        ),
        child: _buildButtonContent(
          foregroundColor: foregroundColor ??
              AppColors.primary,
        ),
      ),
    );
  }

  Widget _buildDangerButton() {
    return _wrapSize(
      FilledButton(
        onPressed: _isInteractive ? onPressed : null,
        style: FilledButton.styleFrom(
          backgroundColor: backgroundColor ??
              AppColors.error,
          foregroundColor: foregroundColor ??
              Colors.white,
          disabledBackgroundColor: AppColors.border,
          minimumSize: Size(
            0,
            _buttonHeight,
          ),
          padding: _buttonPadding,
          elevation: elevation ?? 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              _buttonRadius,
            ),
          ),
        ),
        child: _buildButtonContent(
          foregroundColor: foregroundColor ??
              Colors.white,
        ),
      ),
    );
  }

  Widget _buildDangerOutlinedButton() {
    return _wrapSize(
      OutlinedButton(
        onPressed: _isInteractive ? onPressed : null,
        style: OutlinedButton.styleFrom(
          foregroundColor: foregroundColor ??
              AppColors.error,
          backgroundColor: backgroundColor ??
              Colors.transparent,
          side: BorderSide(
            color: borderColor ?? AppColors.error,
            width: 1.2,
          ),
          minimumSize: Size(
            0,
            _buttonHeight,
          ),
          padding: _buttonPadding,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              _buttonRadius,
            ),
          ),
        ),
        child: _buildButtonContent(
          foregroundColor: foregroundColor ??
              AppColors.error,
        ),
      ),
    );
  }

  Widget _buildButtonContent({
    required Color foregroundColor,
  }) {
    final text = isLoading && showLoadingLabel
        ? loadingLabel ?? 'Please wait...'
        : label;

    return Row(
      mainAxisSize: isFullWidth
          ? MainAxisSize.max
          : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading)
          SizedBox(
            width: _resolvedIconSize,
            height: _resolvedIconSize,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(
                foregroundColor,
              ),
            ),
          )
        else if (leadingIcon != null)
          Icon(
            leadingIcon,
            size: _resolvedIconSize,
            color: foregroundColor,
          ),

        if (isLoading || leadingIcon != null)
          const SizedBox(width: 9),

        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: (labelStyle ?? _defaultLabelStyle).copyWith(
              color: foregroundColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),

        if (trailingIcon != null && !isLoading) ...[
          const SizedBox(width: 9),
          Icon(
            trailingIcon,
            size: _resolvedIconSize,
            color: foregroundColor,
          ),
        ],
      ],
    );
  }

  Widget _wrapSize(Widget child) {
    Widget result = child;

    if (width != null) {
      result = SizedBox(
        width: width,
        child: result,
      );
    } else if (isFullWidth) {
      result = SizedBox(
        width: double.infinity,
        child: result,
      );
    }

    return result;
  }
}
