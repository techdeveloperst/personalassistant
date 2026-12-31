
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Reusable microphone button for Personal Assistant – Kutty.
///
/// Handles:
/// - Idle microphone state.
/// - Listening state.
/// - Processing state.
/// - Disabled state.
/// - Start and stop callbacks.
/// - Optional listening animation.
///
/// Speech recognition and microphone permissions must be handled
/// by VoiceAssistantProvider / NativeBridgeService.
class VoiceInputButton extends StatefulWidget {
  const VoiceInputButton({
    super.key,
    required this.onPressed,
    this.onStop,
    this.isListening = false,
    this.isProcessing = false,
    this.isEnabled = true,
    this.showLabel = false,
    this.showStatus = false,
    this.animate = true,
    this.size = 64,
    this.iconSize = 29,
    this.label = 'Tap to speak',
    this.listeningLabel = 'Listening...',
    this.processingLabel = 'Processing...',
    this.tooltip,
    this.backgroundColor,
    this.foregroundColor,
    this.disabledColor,
    this.borderRadius,
    this.onAnimationComplete,
  });

  /// Called when the user starts voice input.
  final VoidCallback onPressed;

  /// Called when the user stops an active listening session.
  final VoidCallback? onStop;

  final bool isListening;
  final bool isProcessing;
  final bool isEnabled;

  final bool showLabel;
  final bool showStatus;
  final bool animate;

  final double size;
  final double iconSize;

  final String label;
  final String listeningLabel;
  final String processingLabel;

  final String? tooltip;

  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? disabledColor;

  final double? borderRadius;

  final VoidCallback? onAnimationComplete;

  @override
  State<VoiceInputButton> createState() =>
      _VoiceInputButtonState();
}

class _VoiceInputButtonState extends State<VoiceInputButton>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _rotationController;

  late final Animation<double> _pulseAnimation;
  late final Animation<double> _rotationAnimation;

  bool _isPressed = false;

  bool get _isBusy => widget.isProcessing;

  bool get _canInteract =>
      widget.isEnabled && !_isBusy;

  bool get _isActive => widget.isListening;

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );

    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _pulseAnimation = Tween<double>(
      begin: 1.0,
      end: 1.22,
    ).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );

    _rotationAnimation = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(
      CurvedAnimation(
        parent: _rotationController,
        curve: Curves.linear,
      ),
    );

    _updateAnimations();
  }

  @override
  void didUpdateWidget(covariant VoiceInputButton oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.isListening != widget.isListening ||
        oldWidget.isProcessing != widget.isProcessing ||
        oldWidget.animate != widget.animate) {
      _updateAnimations();
    }
  }

  void _updateAnimations() {
    if (!widget.animate || !widget.isEnabled) {
      _pulseController.stop();
      _pulseController.reset();

      _rotationController.stop();
      _rotationController.reset();
      return;
    }

    if (widget.isListening) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }

      _rotationController.stop();
      _rotationController.reset();
      return;
    }

    if (widget.isProcessing) {
      _pulseController.stop();
      _pulseController.reset();

      if (!_rotationController.isAnimating) {
        _rotationController.repeat();
      }
      return;
    }

    _pulseController.stop();
    _pulseController.reset();

    _rotationController.stop();
    _rotationController.reset();
  }

  @override
  Widget build(BuildContext context) {
    final background = _resolveBackgroundColor();
    final foreground = _resolveForegroundColor();

    return Semantics(
      button: true,
      enabled: _canInteract,
      label: _isBusy
          ? widget.processingLabel
          : _isActive
          ? 'Stop voice input'
          : 'Start voice input',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildButton(
            background: background,
            foreground: foreground,
          ),
          if (widget.showLabel) ...[
            const SizedBox(height: 9),
            _buildLabel(),
          ],
          if (widget.showStatus) ...[
            const SizedBox(height: 6),
            _buildStatus(),
          ],
        ],
      ),
    );
  }

  Widget _buildButton({
    required Color background,
    required Color foreground,
  }) {
    final radius = widget.borderRadius ?? 22;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (_isActive && widget.animate)
            _buildPulseRing(),

          AnimatedScale(
            scale: _isPressed ? 0.94 : 1.0,
            duration: const Duration(milliseconds: 100),
            child: Material(
              color: background,
              borderRadius: BorderRadius.circular(radius),
              elevation: _isActive ? 5 : 2,
              shadowColor: AppColors.shadow,
              child: InkWell(
                onTap: _canInteract ? _handleTap : null,
                onHighlightChanged: (pressed) {
                  if (!mounted) return;

                  setState(() {
                    _isPressed = pressed;
                  });
                },
                borderRadius: BorderRadius.circular(radius),
                child: Ink(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    gradient: _isActive
                        ? AppColors.assistantGradient
                        : null,
                  ),
                  child: Center(
                    child: _buildIcon(foreground),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPulseRing() {
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        final scale = _pulseAnimation.value;

        return Transform.scale(
          scale: scale,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.listening.withValues(
                  alpha: 0.25,
                ),
                width: 2,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildIcon(Color foreground) {
    if (widget.isProcessing) {
      return RotationTransition(
        turns: _rotationAnimation,
        child: Icon(
          Icons.sync_rounded,
          size: widget.iconSize,
          color: foreground,
        ),
      );
    }

    if (widget.isListening) {
      return Icon(
        Icons.stop_rounded,
        size: widget.iconSize,
        color: foreground,
      );
    }

    return Icon(
      Icons.mic_rounded,
      size: widget.iconSize,
      color: foreground,
    );
  }

  Widget _buildLabel() {
    final text = widget.isProcessing
        ? widget.processingLabel
        : widget.isListening
        ? widget.listeningLabel
        : widget.label;

    final color = widget.isProcessing
        ? AppColors.processing
        : widget.isListening
        ? AppColors.listening
        : AppColors.textSecondary;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: Text(
        text,
        key: ValueKey<String>(text),
        textAlign: TextAlign.center,
        style: AppTextStyles.labelMedium.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildStatus() {
    if (!widget.isListening && !widget.isProcessing) {
      return const SizedBox.shrink();
    }

    final text = widget.isProcessing
        ? widget.processingLabel
        : widget.listeningLabel;

    final color = widget.isProcessing
        ? AppColors.processing
        : AppColors.listening;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: AppTextStyles.labelSmall.copyWith(
            color: color,
          ),
        ),
      ],
    );
  }

  Color _resolveBackgroundColor() {
    if (!widget.isEnabled) {
      return widget.disabledColor ??
          AppColors.surfaceVariant;
    }

    if (widget.isListening) {
      return AppColors.primary;
    }

    if (widget.isProcessing) {
      return AppColors.blueBackground;
    }

    return widget.backgroundColor ??
        AppColors.microphoneBackground;
  }

  Color _resolveForegroundColor() {
    if (!widget.isEnabled) {
      return AppColors.textDisabled;
    }

    if (widget.isListening) {
      return Colors.white;
    }

    if (widget.isProcessing) {
      return AppColors.processing;
    }

    return widget.foregroundColor ??
        AppColors.primary;
  }

  void _handleTap() {
    if (!_canInteract) return;

    if (widget.isListening) {
      widget.onStop?.call();
    } else {
      widget.onPressed();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _rotationController.dispose();

    super.dispose();
  }
}
