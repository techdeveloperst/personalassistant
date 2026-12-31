import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Visual status indicator for Kutty's voice assistant.
///
/// This widget is presentation-only. It never requests microphone permission,
/// starts speech recognition, listens for a wake word, or executes a command.
/// All microphone and command operations must remain in
/// [VoiceAssistantProvider].
///
/// Supported states, in priority order:
/// 1. Error
/// 2. Permission required
/// 3. Waiting for command confirmation
/// 4. Listening
/// 5. Processing
/// 6. Speaking
/// 7. Wake-word standby
/// 8. Ready / idle
///
/// Example:
///
/// ```dart
/// ListeningIndicator(
///   isListening: assistant.isListening,
///   isProcessing: assistant.isProcessing,
///   isSpeaking: assistant.isSpeaking,
///   isWakeWordListening: assistant.state.isWakeWordListening,
///   assistantName: assistant.assistantName,
/// )
/// ```
///
/// The optional [onTap] is only a UI callback. Connect it to the provider from
/// the parent screen if tapping the indicator should start/stop voice input.
class ListeningIndicator extends StatefulWidget {
  const ListeningIndicator({
    super.key,
    required this.isListening,
    this.isProcessing = false,
    this.isSpeaking = false,
    this.isWaitingForConfirmation = false,
    this.isWaitingForPermission = false,
    this.isError = false,
    this.isWakeWordListening = false,
    this.assistantName = 'Kutty',
    this.message,
    this.showLabel = true,
    this.showWaveform = true,
    this.compact = false,
    this.size = 112,
    this.onTap,
    this.animate = true,
    this.showSubtitle = true,
    this.waveformBarCount = 7,
  })  : assert(size > 0),
        assert(waveformBarCount >= 3 && waveformBarCount <= 31);

  /// True only while the foreground speech recognizer is actively listening.
  final bool isListening;

  /// True while Kutty is interpreting or processing a recognized command.
  final bool isProcessing;

  /// True while the assistant's text-to-speech output is active.
  final bool isSpeaking;

  /// True when a potentially sensitive command needs explicit confirmation.
  final bool isWaitingForConfirmation;

  /// True when the user must grant a permission before continuing.
  final bool isWaitingForPermission;

  /// True when the provider has reported an error.
  final bool isError;

  /// True when the Android wake-word service is in standby/listening mode.
  ///
  /// This is distinct from foreground speech recognition. Do not set this
  /// merely because the user has opened the press-to-talk screen.
  final bool isWakeWordListening;

  /// Current customizable assistant name, normally "Kutty".
  final String assistantName;

  /// Optional caller-provided status text. When non-empty it replaces the
  /// default title, but not the explanatory subtitle.
  final String? message;

  final bool showLabel;
  final bool showWaveform;
  final bool compact;

  /// Requested core-circle diameter. It is clamped to a safe range.
  final double size;

  /// Optional external action. This widget does not perform voice operations.
  final VoidCallback? onTap;

  /// Turns off all continuous animations when false.
  ///
  /// Also respect the platform's reduced-motion accessibility setting.
  final bool animate;

  /// Whether to display the explanatory subtitle under the title.
  final bool showSubtitle;

  /// Number of animated waveform bars while foreground listening is active.
  final int waveformBarCount;

  @override
  State<ListeningIndicator> createState() => _ListeningIndicatorState();
}

class _ListeningIndicatorState extends State<ListeningIndicator>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _rotationController;
  late final AnimationController _waveController;

  late final Animation<double> _pulseAnimation;
  late final Animation<double> _rotationAnimation;

  bool _reduceMotion = false;

  bool get _hasActiveVisualState =>
      widget.isListening ||
          widget.isProcessing ||
          widget.isSpeaking ||
          widget.isWakeWordListening;

  bool get _shouldAnimate =>
      widget.animate && !_reduceMotion && TickerMode.of(context);

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );

    _pulseAnimation = Tween<double>(
      begin: 0.96,
      end: 1.06,
    ).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );

    _rotationAnimation = Tween<double>(
      begin: 0,
      end: math.pi * 2,
    ).animate(
      CurvedAnimation(
        parent: _rotationController,
        curve: Curves.linear,
      ),
    );

    _updateAnimations();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ??
        MediaQuery.maybeOf(context)?.accessibleNavigation ??
        false;

    if (_reduceMotion != reduceMotion) {
      _reduceMotion = reduceMotion;
      _updateAnimations();
    }
  }

  @override
  void didUpdateWidget(covariant ListeningIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (_hasVisualStateChanged(oldWidget) ||
        oldWidget.animate != widget.animate ||
        oldWidget.showWaveform != widget.showWaveform) {
      _updateAnimations();
    }
  }

  bool _hasVisualStateChanged(ListeningIndicator oldWidget) {
    return oldWidget.isListening != widget.isListening ||
        oldWidget.isProcessing != widget.isProcessing ||
        oldWidget.isSpeaking != widget.isSpeaking ||
        oldWidget.isWaitingForConfirmation !=
            widget.isWaitingForConfirmation ||
        oldWidget.isWaitingForPermission !=
            widget.isWaitingForPermission ||
        oldWidget.isError != widget.isError ||
        oldWidget.isWakeWordListening != widget.isWakeWordListening;
  }

  void _updateAnimations() {
    if (!_shouldAnimate || !_hasActiveVisualState) {
      _stopAnimations();
      return;
    }

    if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }

    // The rotating ring is decorative; keep it moving only for active
    // listening/speaking/processing states, not for permission or error states.
    if (widget.isListening ||
        widget.isProcessing ||
        widget.isSpeaking ||
        widget.isWakeWordListening) {
      if (!_rotationController.isAnimating) {
        _rotationController.repeat();
      }
    } else {
      _rotationController
        ..stop()
        ..value = 0;
    }

    if (widget.showWaveform && widget.isListening) {
      if (!_waveController.isAnimating) {
        _waveController.repeat();
      }
    } else {
      _waveController
        ..stop()
        ..value = 0;
    }
  }

  void _stopAnimations() {
    _pulseController
      ..stop()
      ..value = 0;

    _rotationController
      ..stop()
      ..value = 0;

    _waveController
      ..stop()
      ..value = 0;
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _rotationController.dispose();
    _waveController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // STATUS
  // ---------------------------------------------------------------------------

  _IndicatorStatus get _status {
    if (widget.isError) {
      return const _IndicatorStatus(
        title: 'Something went wrong',
        subtitle: 'Please try again.',
        icon: Icons.error_outline_rounded,
        color: AppColors.error,
      );
    }

    if (widget.isWaitingForPermission) {
      return const _IndicatorStatus(
        title: 'Permission required',
        subtitle: 'Allow the required permission to continue.',
        icon: Icons.security_rounded,
        color: AppColors.warning,
      );
    }

    if (widget.isWaitingForConfirmation) {
      return const _IndicatorStatus(
        title: 'Waiting for confirmation',
        subtitle: 'Review and confirm the requested action.',
        icon: Icons.verified_user_outlined,
        color: AppColors.warning,
      );
    }

    if (widget.isListening) {
      return const _IndicatorStatus(
        title: 'Listening...',
        subtitle: 'Speak now. I am listening.',
        icon: Icons.mic_rounded,
        color: AppColors.listening,
      );
    }

    if (widget.isProcessing) {
      return const _IndicatorStatus(
        title: 'Understanding...',
        subtitle: 'Processing your request.',
        icon: Icons.psychology_alt_rounded,
        color: AppColors.processing,
      );
    }

    if (widget.isSpeaking) {
      return const _IndicatorStatus(
        title: 'Speaking...',
        subtitle: 'Please listen.',
        icon: Icons.volume_up_rounded,
        color: AppColors.speaking,
      );
    }

    if (widget.isWakeWordListening) {
      final name = widget.assistantName.trim().isEmpty
          ? 'Kutty'
          : widget.assistantName.trim();

      return _IndicatorStatus(
        title: 'Waiting for $name',
        subtitle: 'Wake-word standby is active.',
        icon: Icons.hearing_rounded,
        color: AppColors.success,
      );
    }

    return const _IndicatorStatus(
      title: 'Ready to help',
      subtitle: 'Tap the microphone to speak.',
      icon: Icons.smart_toy_rounded,
      color: AppColors.primary,
    );
  }

  String get _displayTitle {
    final customMessage = widget.message?.trim();
    return customMessage == null || customMessage.isEmpty
        ? _status.title
        : customMessage;
  }

  String get _semanticLabel {
    final title = _displayTitle;
    final subtitle = widget.showSubtitle ? _status.subtitle : '';
    return subtitle.isEmpty ? title : '$title. $subtitle';
  }

  // ---------------------------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final tappable = widget.onTap != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: _semanticLabel,
          button: tappable,
          enabled: tappable,
          onTap: widget.onTap,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedBuilder(
              animation: Listenable.merge([
                _pulseAnimation,
                _rotationAnimation,
                _waveController,
              ]),
              builder: (context, child) => _buildAnimatedCircle(status),
            ),
          ),
        ),
        if (widget.showLabel) ...[
          SizedBox(height: widget.compact ? 12 : 19),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Text(
              _displayTitle,
              key: ValueKey<String>(_displayTitle),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: widget.compact
                  ? AppTextStyles.titleSmall.copyWith(
                color: status.color,
                fontWeight: FontWeight.w800,
              )
                  : AppTextStyles.titleMedium.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (widget.showSubtitle) ...[
            const SizedBox(height: 5),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Text(
                status.subtitle,
                key: ValueKey<String>(status.subtitle),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ],
        if (widget.showWaveform && widget.isListening) ...[
          SizedBox(height: widget.compact ? 10 : 17),
          _buildWaveform(status.color),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // ANIMATED CIRCLE
  // ---------------------------------------------------------------------------

  Widget _buildAnimatedCircle(_IndicatorStatus status) {
    final diameter = widget.compact
        ? widget.size.clamp(55.0, 85.0).toDouble()
        : widget.size.clamp(75.0, 180.0).toDouble();

    final active = _hasActiveVisualState;
    final scale = active && _shouldAnimate ? _pulseAnimation.value : 1.0;

    return SizedBox(
      width: diameter + 32,
      height: diameter + 32,
      child: Center(
        child: Transform.scale(
          scale: scale,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (active)
                _buildOuterRing(
                  diameter,
                  status.color,
                ),
              if (active)
                _buildMiddleRing(
                  diameter,
                  status.color,
                ),
              _buildCoreCircle(
                diameter,
                status,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOuterRing(double diameter, Color color) {
    return Container(
      width: diameter + 26,
      height: diameter + 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: color.withValues(alpha: 0.12),
          width: 1.5,
        ),
      ),
    );
  }

  Widget _buildMiddleRing(double diameter, Color color) {
    return Transform.rotate(
      angle: _shouldAnimate ? _rotationAnimation.value : 0,
      child: Container(
        width: diameter + 10,
        height: diameter + 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: color.withValues(alpha: 0.24),
            width: 1.5,
          ),
        ),
      ),
    );
  }

  Widget _buildCoreCircle(
      double diameter,
      _IndicatorStatus status,
      ) {
    final isForegroundListening = widget.isListening;

    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            status.color,
            status.color.withValues(alpha: 0.78),
          ],
        ),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: status.color.withValues(alpha: 0.25),
            blurRadius: isForegroundListening ? 30 : 19,
            spreadRadius: isForegroundListening ? 4 : 1,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Icon(
        status.icon,
        color: Colors.white,
        size: diameter * 0.38,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // WAVEFORM
  // ---------------------------------------------------------------------------

  Widget _buildWaveform(Color color) {
    final count = widget.waveformBarCount;

    return SizedBox(
      height: 34,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: List.generate(count, (index) {
          return AnimatedBuilder(
            animation: _waveController,
            builder: (context, child) {
              final phase = (_waveController.value * math.pi * 2) +
                  (index * 0.65);

              final height = _shouldAnimate
                  ? 7.0 + (math.sin(phase).abs() * 20.0)
                  : 10.0;

              return Container(
                width: 4,
                height: height,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: color.withValues(
                    alpha: 0.55 + (height / 80),
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// INTERNAL STATUS MODEL
// -----------------------------------------------------------------------------

class _IndicatorStatus {
  const _IndicatorStatus({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
}
