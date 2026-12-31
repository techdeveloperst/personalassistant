import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import 'voice_waveform.dart';

/// Reusable microphone control for Personal Assistant – Kutty.
///
/// This widget is presentation-only. It never opens the microphone, requests
/// Android permissions, recognizes speech, or executes commands. The owning
/// screen must connect [onPressed] and [onStop] to VoiceAssistantProvider:
///
/// ```dart
/// MicrophoneButton(
///   isListening: assistant.isListening,
///   isProcessing: assistant.isProcessing,
///   onPressed: () => assistant.startListening(),
///   onStop: assistant.stopListening,
/// )
/// ```
///
/// Keeping audio and permission handling in the provider ensures the same
/// local speech-recognition pipeline is used by the press-to-talk screen,
/// conversation screen and any future voice entry point.
class MicrophoneButton extends StatefulWidget {
  const MicrophoneButton({
    super.key,
    required this.onPressed,
    this.onStop,
    this.isListening = false,
    this.isProcessing = false,
    this.isSpeaking = false,
    this.isEnabled = true,
    this.isAvailable = true,
    this.showLabel = true,
    this.showStatus = false,
    this.showWaveform = false,
    this.animate = true,
    this.size = 76,
    this.iconSize = 32,
    this.label = 'Tap to speak',
    this.listeningLabel = 'Listening...',
    this.processingLabel = 'Processing...',
    this.speakingLabel = 'Kutty is speaking...',
    this.disabledLabel = 'Voice input unavailable',
    this.tooltip,
    this.backgroundColor,
    this.foregroundColor,
    this.disabledColor,
    this.borderRadius,
    this.waveformHeight = 36,
  })  : assert(size > 0),
        assert(iconSize > 0),
        assert(waveformHeight > 0);

  /// Starts a new voice-input session.
  ///
  /// The parent should call VoiceAssistantProvider.startListening().
  final VoidCallback onPressed;

  /// Stops the current voice-input session.
  ///
  /// The parent should call VoiceAssistantProvider.stopListening().
  final VoidCallback? onStop;

  final bool isListening;
  final bool isProcessing;
  final bool isSpeaking;

  /// General UI enable switch, for example while the screen is initializing.
  final bool isEnabled;

  /// Set false when voice input is not supported on this device/platform.
  final bool isAvailable;

  final bool showLabel;
  final bool showStatus;
  final bool showWaveform;
  final bool animate;

  final double size;
  final double iconSize;
  final double waveformHeight;

  final String label;
  final String listeningLabel;
  final String processingLabel;
  final String speakingLabel;
  final String disabledLabel;
  final String? tooltip;

  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? disabledColor;
  final double? borderRadius;

  @override
  State<MicrophoneButton> createState() => _MicrophoneButtonState();
}

class _MicrophoneButtonState extends State<MicrophoneButton>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _processingController;
  late final Animation<double> _pulseAnimation;
  late final Animation<double> _processingAnimation;

  bool _isPressed = false;

  bool get _isBusy => widget.isProcessing || widget.isSpeaking;

  bool get _canInteract =>
      widget.isEnabled && widget.isAvailable && !_isBusy;

  bool get _isActive => widget.isListening;

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );

    _processingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    );

    _pulseAnimation = Tween<double>(
      begin: 1,
      end: 1.22,
    ).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );

    _processingAnimation = CurvedAnimation(
      parent: _processingController,
      curve: Curves.linear,
    );

    _updateAnimations();
  }

  @override
  void didUpdateWidget(covariant MicrophoneButton oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.isListening != widget.isListening ||
        oldWidget.isProcessing != widget.isProcessing ||
        oldWidget.isSpeaking != widget.isSpeaking ||
        oldWidget.isEnabled != widget.isEnabled ||
        oldWidget.isAvailable != widget.isAvailable ||
        oldWidget.animate != widget.animate) {
      _updateAnimations();
    }
  }

  void _updateAnimations() {
    if (!widget.animate || !widget.isEnabled || !widget.isAvailable) {
      _pulseController
        ..stop()
        ..reset();
      _processingController
        ..stop()
        ..reset();
      return;
    }

    if (widget.isListening) {
      _processingController
        ..stop()
        ..reset();

      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
      return;
    }

    _pulseController
      ..stop()
      ..reset();

    if (widget.isProcessing) {
      if (!_processingController.isAnimating) {
        _processingController.repeat();
      }
      return;
    }

    _processingController
      ..stop()
      ..reset();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _canInteract;
    final background = _resolveBackgroundColor();
    final foreground = _resolveForegroundColor();
    final semanticLabel = _resolveSemanticLabel();

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      hint: widget.isListening
          ? 'Double tap to stop listening'
          : 'Double tap to start voice input',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildButton(
            background: background,
            foreground: foreground,
            enabled: enabled,
          ),
          if (widget.showLabel) ...[
            const SizedBox(height: 10),
            _buildLabel(),
          ],
          if (widget.showStatus) ...[
            const SizedBox(height: 7),
            _buildStatus(),
          ],
          if (widget.showWaveform) ...[
            const SizedBox(height: 12),
            VoiceWaveform(
              isListening: widget.isListening,
              isSpeaking: widget.isSpeaking,
              isProcessing: widget.isProcessing,
              isEnabled: widget.isEnabled && widget.isAvailable,
              height: widget.waveformHeight,
              barCount: 23,
              barWidth: 3.5,
              barSpacing: 3,
              maxBarHeight: widget.waveformHeight * 0.88,
              animate: widget.animate,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildButton({
    required Color background,
    required Color foreground,
    required bool enabled,
  }) {
    final radius = widget.borderRadius ?? widget.size / 2;

    return Tooltip(
      message: widget.tooltip ?? _resolveSemanticLabel(),
      child: SizedBox(
        width: widget.size * 1.25,
        height: widget.size * 1.25,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_isActive && widget.animate && enabled)
              _buildPulseRing(),
            if (_isActive && widget.animate && enabled)
              _buildOuterRing(),
            AnimatedScale(
              scale: _isPressed ? 0.94 : 1,
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOut,
              child: Material(
                color: background,
                borderRadius: BorderRadius.circular(radius),
                elevation: enabled ? (_isActive ? 5 : 3) : 0,
                shadowColor: AppColors.primary.withValues(alpha: 0.22),
                child: InkWell(
                  onTap: enabled ? _handleTap : null,
                  onHighlightChanged: (pressed) {
                    if (!mounted || _isPressed == pressed) return;
                    setState(() => _isPressed = pressed);
                  },
                  borderRadius: BorderRadius.circular(radius),
                  child: Ink(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: background,
                      gradient: enabled && _isActive
                          ? AppColors.assistantGradient
                          : null,
                      borderRadius: BorderRadius.circular(radius),
                      border: Border.all(
                        color: enabled
                            ? (_isActive
                            ? AppColors.primary.withValues(alpha: 0.2)
                            : AppColors.border)
                            : AppColors.border,
                      ),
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
      ),
    );
  }

  Widget _buildPulseRing() {
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _pulseAnimation.value,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.listening.withValues(alpha: 0.25),
                width: 2,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOuterRing() {
    return Container(
      width: widget.size * 1.18,
      height: widget.size * 1.18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.listening.withValues(alpha: 0.10),
          width: 1,
        ),
      ),
    );
  }

  Widget _buildIcon(Color foreground) {
    if (widget.isProcessing) {
      return RotationTransition(
        turns: _processingAnimation,
        child: Icon(
          Icons.sync_rounded,
          size: widget.iconSize,
          color: foreground,
        ),
      );
    }

    if (widget.isSpeaking) {
      return Icon(
        Icons.volume_up_rounded,
        size: widget.iconSize,
        color: foreground,
      );
    }

    if (widget.isListening) {
      return Icon(
        Icons.stop_rounded,
        size: widget.iconSize,
        color: foreground,
      );
    }

    if (!widget.isAvailable || !widget.isEnabled) {
      return Icon(
        Icons.mic_off_rounded,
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
    final text = _resolveLabel();
    final color = _resolveStatusColor();

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: Text(
        text,
        key: ValueKey<String>(text),
        textAlign: TextAlign.center,
        style: AppTextStyles.labelMedium.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildStatus() {
    if (!widget.showStatus) return const SizedBox.shrink();

    final text = _resolveLabel();
    final color = _resolveStatusColor();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.isListening || widget.isProcessing)
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
        if (widget.isListening || widget.isProcessing)
          const SizedBox(width: 7),
        Text(
          text,
          style: AppTextStyles.labelSmall.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  String _resolveLabel() {
    if (!widget.isAvailable || !widget.isEnabled) {
      return widget.disabledLabel;
    }
    if (widget.isProcessing) return widget.processingLabel;
    if (widget.isSpeaking) return widget.speakingLabel;
    if (widget.isListening) return widget.listeningLabel;
    return widget.label;
  }

  String _resolveSemanticLabel() {
    if (!widget.isAvailable) return widget.disabledLabel;
    if (!widget.isEnabled) return 'Microphone temporarily disabled';
    if (widget.isProcessing) return widget.processingLabel;
    if (widget.isSpeaking) return widget.speakingLabel;
    if (widget.isListening) return 'Stop listening';
    return 'Start voice input';
  }

  Color _resolveStatusColor() {
    if (!widget.isAvailable || !widget.isEnabled) {
      return AppColors.textDisabled;
    }
    if (widget.isProcessing) return AppColors.processing;
    if (widget.isSpeaking) return AppColors.speaking;
    if (widget.isListening) return AppColors.listening;
    return AppColors.textSecondary;
  }

  Color _resolveBackgroundColor() {
    if (!widget.isAvailable || !widget.isEnabled) {
      return widget.disabledColor ?? AppColors.surfaceVariant;
    }
    if (widget.isListening) return AppColors.primary;
    if (widget.isProcessing) return AppColors.blueBackground;
    if (widget.isSpeaking) return AppColors.lavenderBackground;
    return widget.backgroundColor ?? AppColors.microphoneBackground;
  }

  Color _resolveForegroundColor() {
    if (!widget.isAvailable || !widget.isEnabled) {
      return AppColors.textDisabled;
    }
    if (widget.isListening) return Colors.white;
    if (widget.isProcessing) return AppColors.processing;
    if (widget.isSpeaking) return AppColors.speaking;
    return widget.foregroundColor ?? AppColors.primary;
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
    _processingController.dispose();
    super.dispose();
  }
}

