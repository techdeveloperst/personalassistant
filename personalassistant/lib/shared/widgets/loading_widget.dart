
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';

/// Loading presentation variants used throughout Kutty.
enum AppLoadingVariant {
  circular,
  linear,
  skeleton,
  dots,
  fullScreen,
}

/// Loading indicator sizes.
enum AppLoadingSize {
  small,
  medium,
  large,
}

/// Reusable loading widget for the Kutty application.
///
/// Supports:
/// - Circular progress indicators
/// - Linear progress indicators
/// - Skeleton placeholders
/// - Animated dot indicators
/// - Full-screen loading
/// - Optional loading messages
/// - Optional progress percentage
/// - Custom colors and dimensions
///
/// This widget is presentation-only.
/// Async operations and their state belong to the parent/controller.
class LoadingWidget extends StatelessWidget {
  const LoadingWidget({
    super.key,
    this.message,
    this.subtitle,
    this.variant = AppLoadingVariant.circular,
    this.size = AppLoadingSize.medium,
    this.color,
    this.backgroundColor,
    this.progress,
    this.showPercentage = false,
    this.showMessage = true,
    this.isFullWidth = false,
    this.isFullHeight = false,
    this.padding,
    this.strokeWidth,
    this.indicatorSize,
    this.linearHeight,
    this.borderRadius,
    this.skeletonWidth,
    this.skeletonHeight,
    this.skeletonCount = 3,
    this.skeletonSpacing = 12,
    this.centerContent = true,
    this.overlay = false,
    this.overlayOpacity = 0.45,
    this.child,
    this.semanticLabel,
  })  : assert(
  progress == null ||
      (progress >= 0 && progress <= 1),
  'Progress must be between 0 and 1.',
  ),
        assert(skeletonCount >= 1),
        assert(skeletonSpacing >= 0),
        assert(overlayOpacity >= 0 && overlayOpacity <= 1);

  /// Main loading message.
  final String? message;

  /// Additional explanation.
  final String? subtitle;

  /// Loading presentation.
  final AppLoadingVariant variant;

  /// Indicator size.
  final AppLoadingSize size;

  /// Indicator foreground color.
  final Color? color;

  /// Background color.
  final Color? backgroundColor;

  /// Progress from 0.0 to 1.0.
  ///
  /// Null means indeterminate progress.
  final double? progress;

  /// Displays percentage when progress is supplied.
  final bool showPercentage;

  /// Whether to display the loading message.
  final bool showMessage;

  /// Occupies available width.
  final bool isFullWidth;

  /// Occupies available height.
  final bool isFullHeight;

  /// Outer padding.
  final EdgeInsetsGeometry? padding;

  /// Circular indicator stroke width.
  final double? strokeWidth;

  /// Circular indicator dimensions.
  final double? indicatorSize;

  /// Linear indicator height.
  final double? linearHeight;

  /// Skeleton border radius.
  final double? borderRadius;

  /// Skeleton placeholder width.
  final double? skeletonWidth;

  /// Skeleton placeholder height.
  final double? skeletonHeight;

  /// Number of skeleton rows.
  final int skeletonCount;

  /// Vertical spacing between skeleton rows.
  final double skeletonSpacing;

  /// Whether content should be centered.
  final bool centerContent;

  /// Whether to draw a translucent background.
  ///
  /// Useful when placed over an existing screen.
  final bool overlay;

  /// Overlay opacity.
  final double overlayOpacity;

  /// Optional custom content for skeleton variant.
  final Widget? child;

  /// Accessibility description.
  final String? semanticLabel;

  Color get _resolvedColor => color ?? AppColors.primary;

  double get _resolvedIndicatorSize {
    if (indicatorSize != null) return indicatorSize!;

    switch (size) {
      case AppLoadingSize.small:
        return 20;

      case AppLoadingSize.medium:
        return 34;

      case AppLoadingSize.large:
        return 48;
    }
  }

  double get _resolvedStrokeWidth {
    if (strokeWidth != null) return strokeWidth!;

    switch (size) {
      case AppLoadingSize.small:
        return 2;

      case AppLoadingSize.medium:
        return 3;

      case AppLoadingSize.large:
        return 3.5;
    }
  }

  EdgeInsetsGeometry get _resolvedPadding {
    if (padding != null) return padding!;

    switch (size) {
      case AppLoadingSize.small:
        return const EdgeInsets.all(6);

      case AppLoadingSize.medium:
        return const EdgeInsets.all(16);

      case AppLoadingSize.large:
        return const EdgeInsets.all(24);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _buildContent(context);

    final sizedContent = SizedBox(
      width: isFullWidth ? double.infinity : null,
      height: isFullHeight ? double.infinity : null,
      child: Padding(
        padding: _resolvedPadding,
        child: centerContent
            ? Center(child: content)
            : content,
      ),
    );

    if (!overlay) {
      return Semantics(
        liveRegion: true,
        label: semanticLabel ?? message ?? 'Loading',
        child: sizedContent,
      );
    }

    return Stack(
      children: [
        if (child != null) child!,
        Positioned.fill(
          child: ColoredBox(
            color: backgroundColor ??
                Colors.black.withValues(
                  alpha: overlayOpacity,
                ),
            child: Semantics(
              liveRegion: true,
              label: semanticLabel ?? message ?? 'Loading',
              child: sizedContent,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    switch (variant) {
      case AppLoadingVariant.circular:
        return _buildCircular();

      case AppLoadingVariant.linear:
        return _buildLinear();

      case AppLoadingVariant.skeleton:
        return _buildSkeleton();

      case AppLoadingVariant.dots:
        return _buildDots();

      case AppLoadingVariant.fullScreen:
        return _buildFullScreen();
    }
  }

  Widget _buildCircular() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: _resolvedIndicatorSize,
          height: _resolvedIndicatorSize,
          child: CircularProgressIndicator(
            value: progress,
            strokeWidth: _resolvedStrokeWidth,
            color: _resolvedColor,
            backgroundColor:
            backgroundColor ?? AppColors.border,
          ),
        ),
        if (showPercentage && progress != null) ...[
          const SizedBox(height: 8),
          _buildPercentage(),
        ],
        if (showMessage && message != null) ...[
          const SizedBox(height: 14),
          _buildMessage(),
        ],
        if (showMessage && subtitle != null) ...[
          const SizedBox(height: 5),
          _buildSubtitle(),
        ],
      ],
    );
  }

  Widget _buildLinear() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showMessage && message != null) ...[
          _buildMessage(),
          const SizedBox(height: 10),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(
            borderRadius ?? 8,
          ),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: linearHeight ?? 5,
            color: _resolvedColor,
            backgroundColor:
            backgroundColor ?? AppColors.border,
          ),
        ),
        if (showPercentage && progress != null) ...[
          const SizedBox(height: 7),
          Align(
            alignment: Alignment.centerRight,
            child: _buildPercentage(),
          ),
        ],
        if (showMessage && subtitle != null) ...[
          const SizedBox(height: 8),
          _buildSubtitle(),
        ],
      ],
    );
  }

  Widget _buildSkeleton() {
    if (child != null) {
      return child!;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        skeletonCount,
            (index) => Padding(
          padding: EdgeInsets.only(
            bottom: index == skeletonCount - 1
                ? 0
                : skeletonSpacing,
          ),
          child: _buildSkeletonRow(index),
        ),
      ),
    );
  }

  Widget _buildSkeletonRow(int index) {
    final height = skeletonHeight ?? 64;

    return Row(
      children: [
        _buildSkeletonBlock(
          width: height,
          height: height,
          radius: height / 2,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSkeletonBlock(
                width: skeletonWidth,
                height: 12,
              ),
              const SizedBox(height: 9),
              FractionallySizedBox(
                widthFactor: index.isEven ? 0.68 : 0.48,
                alignment: Alignment.centerLeft,
                child: _buildSkeletonBlock(
                  height: 10,
                ),
              ),
              if (index.isEven) ...[
                const SizedBox(height: 7),
                FractionallySizedBox(
                  widthFactor: 0.35,
                  alignment: Alignment.centerLeft,
                  child: _buildSkeletonBlock(
                    height: 9,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSkeletonBlock({
    double? width,
    required double height,
    double? radius,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.border.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(
          radius ?? borderRadius ?? 7,
        ),
      ),
    );
  }

  Widget _buildDots() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const KuttyLoadingDots(),
        if (showMessage && message != null) ...[
          const SizedBox(height: 14),
          _buildMessage(),
        ],
        if (showMessage && subtitle != null) ...[
          const SizedBox(height: 5),
          _buildSubtitle(),
        ],
      ],
    );
  }

  Widget _buildFullScreen() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: backgroundColor ?? AppColors.surface,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: _resolvedIndicatorSize,
            height: _resolvedIndicatorSize,
            child: CircularProgressIndicator(
              strokeWidth: _resolvedStrokeWidth,
              value: progress,
              color: _resolvedColor,
              backgroundColor: AppColors.border,
            ),
          ),
          if (showPercentage && progress != null) ...[
            const SizedBox(height: 10),
            _buildPercentage(),
          ],
          if (showMessage && message != null) ...[
            const SizedBox(height: 18),
            _buildMessage(),
          ],
          if (showMessage && subtitle != null) ...[
            const SizedBox(height: 6),
            _buildSubtitle(),
          ],
        ],
      ),
    );
  }

  Widget _buildMessage() {
    return Text(
      message!,
      textAlign: TextAlign.center,
      style: AppTextStyles.bodyMedium.copyWith(
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildSubtitle() {
    return Text(
      subtitle!,
      textAlign: TextAlign.center,
      style: AppTextStyles.bodySmall.copyWith(
        color: AppColors.textSecondary,
        height: 1.4,
      ),
    );
  }

  Widget _buildPercentage() {
    return Text(
      '${(progress! * 100).round()}%',
      style: AppTextStyles.labelSmall.copyWith(
        color: _resolvedColor,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// Animated three-dot loading indicator.
///
/// Uses an animation controller and disposes it correctly.
class KuttyLoadingDots extends StatefulWidget {
  const KuttyLoadingDots({
    super.key,
    this.color,
    this.dotSize = 9,
    this.spacing = 7,
    this.duration = const Duration(milliseconds: 900),
  });

  final Color? color;
  final double dotSize;
  final double spacing;
  final Duration duration;

  @override
  State<KuttyLoadingDots> createState() =>
      _KuttyLoadingDotsState();
}

class _KuttyLoadingDotsState extends State<KuttyLoadingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant KuttyLoadingDots oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
      _controller
        ..stop()
        ..repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resolvedColor = widget.color ?? AppColors.primary;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final phase =
                (_controller.value - index * 0.18) % 1.0;

            final normalized = phase < 0.5
                ? phase * 2
                : (1 - phase) * 2;

            final scale = 0.65 + normalized * 0.35;

            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.spacing / 2,
              ),
              child: Transform.scale(
                scale: scale,
                child: Container(
                  width: widget.dotSize,
                  height: widget.dotSize,
                  decoration: BoxDecoration(
                    color: resolvedColor.withValues(
                      alpha: 0.45 + normalized * 0.55,
                    ),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Convenient full-screen loading screen.
class FullScreenLoading extends StatelessWidget {
  const FullScreenLoading({
    super.key,
    this.message = 'Please wait...',
    this.subtitle,
    this.backgroundColor,
    this.color,
  });

  final String message;
  final String? subtitle;
  final Color? backgroundColor;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor ?? AppColors.surface,
      body: SafeArea(
        child: LoadingWidget(
          variant: AppLoadingVariant.fullScreen,
          message: message,
          subtitle: subtitle,
          color: color,
          size: AppLoadingSize.large,
          isFullWidth: true,
          isFullHeight: true,
        ),
      ),
    );
  }
}

/// Loading indicator designed for use inside buttons or small controls.
class InlineLoadingIndicator extends StatelessWidget {
  const InlineLoadingIndicator({
    super.key,
    this.color,
    this.size = 16,
    this.strokeWidth = 2,
  });

  final Color? color;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: strokeWidth,
        color: color ?? AppColors.primary,
      ),
    );
  }
}
