import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Presentation-only waveform for the Personal Assistant – Kutty.
///
/// This widget never opens the microphone or reads audio itself. Pass
/// normalized audio values from the voice layer when those values are
/// available. Otherwise, it displays a lightweight state animation.
class VoiceWaveform extends StatefulWidget {
  const VoiceWaveform({
    super.key,
    this.isListening = false,
    this.isSpeaking = false,
    this.isProcessing = false,
    this.isEnabled = true,
    this.audioLevel,
    this.audioLevels,
    this.barCount = 30,
    this.height = 54,
    this.barWidth = 4,
    this.minBarHeight = 5,
    this.maxBarHeight = 42,
    this.barSpacing = 4,
    this.animate = true,
    this.showBackground = false,
    this.showStatus = false,
    this.showCenterMicrophone = false,
    this.statusText,
    this.backgroundColor,
    this.waveColor,
    this.idleColor,
    this.borderRadius = 18,
    this.animationDuration = const Duration(milliseconds: 180),
  })  : assert(barCount > 0),
        assert(height > 0),
        assert(barWidth > 0),
        assert(minBarHeight >= 0),
        assert(maxBarHeight >= minBarHeight),
        assert(barSpacing >= 0),
        assert(borderRadius >= 0),
        assert(animationDuration > Duration.zero),
        assert(audioLevel == null ||
            (audioLevel >= 0 && audioLevel <= 1));

  /// True while speech recognition is active.
  final bool isListening;

  /// True while Kutty is speaking.
  final bool isSpeaking;

  /// True while a command is being processed.
  final bool isProcessing;

  /// Disables active colours and animation without hiding the waveform.
  final bool isEnabled;

  /// Optional normalized microphone amplitude (0.0–1.0).
  final double? audioLevel;

  /// Optional normalized per-bar values (0.0–1.0).
  /// When supplied, these take priority over [audioLevel].
  final List<double>? audioLevels;

  final int barCount;
  final double height;
  final double barWidth;
  final double minBarHeight;
  final double maxBarHeight;
  final double barSpacing;
  final bool animate;
  final bool showBackground;
  final bool showStatus;
  final bool showCenterMicrophone;
  final String? statusText;

  final Color? backgroundColor;
  final Color? waveColor;
  final Color? idleColor;

  final double borderRadius;
  final Duration animationDuration;

  @override
  State<VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<VoiceWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  bool _reduceMotion = false;

  bool get _hasActiveState =>
      widget.isListening || widget.isSpeaking || widget.isProcessing;

  // Keep state priority consistent for colour, status and animation:
  // listening → speaking → processing → idle.
  String get _activeState {
    if (!widget.isEnabled) return 'disabled';
    if (widget.isListening) return 'listening';
    if (widget.isSpeaking) return 'speaking';
    if (widget.isProcessing) return 'processing';
    return 'idle';
  }

  bool get _shouldAnimate =>
      widget.isEnabled &&
          widget.animate &&
          !_reduceMotion &&
          _hasActiveState;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    );
    _updateAnimation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (_reduceMotion != reduceMotion) {
      _reduceMotion = reduceMotion;
      _updateAnimation();
    }
  }

  @override
  void didUpdateWidget(covariant VoiceWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.animationDuration != widget.animationDuration) {
      _animationController.duration = widget.animationDuration;
    }

    if (oldWidget.isListening != widget.isListening ||
        oldWidget.isSpeaking != widget.isSpeaking ||
        oldWidget.isProcessing != widget.isProcessing ||
        oldWidget.isEnabled != widget.isEnabled ||
        oldWidget.animate != widget.animate ||
        oldWidget.animationDuration != widget.animationDuration) {
      _updateAnimation();
    }
  }

  void _updateAnimation() {
    if (!_shouldAnimate) {
      _animationController.stop();
      if (_animationController.value != 0) {
        _animationController.value = 0;
      }
      return;
    }

    if (!_animationController.isAnimating) {
      _animationController.repeat();
    }
  }

  Color get _resolvedWaveColor {
    if (!widget.isEnabled) return AppColors.textDisabled;
    if (widget.waveColor != null) return widget.waveColor!;

    switch (_activeState) {
      case 'listening':
        return AppColors.listening;
      case 'speaking':
        return AppColors.speaking;
      case 'processing':
        return AppColors.processing;
      default:
        return widget.idleColor ?? AppColors.voiceWave;
    }
  }

  Color get _resolvedBackgroundColor =>
      widget.backgroundColor ?? AppColors.voiceWaveBackground;

  String get _resolvedStatusText {
    final customText = widget.statusText?.trim();
    if (customText != null && customText.isNotEmpty) return customText;

    switch (_activeState) {
      case 'disabled':
        return 'Voice unavailable';
      case 'listening':
        return 'Listening...';
      case 'speaking':
        return 'Kutty is speaking...';
      case 'processing':
        return 'Processing...';
      default:
        return 'Ready to listen';
    }
  }

  @override
  Widget build(BuildContext context) {
    final waveform = SizedBox(
      height: widget.height,
      width: double.infinity,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _animationController,
          builder: (context, child) {
            return CustomPaint(
              painter: _VoiceWaveformPainter(
                animationValue: _animationController.value,
                barCount: widget.barCount,
                barWidth: widget.barWidth,
                barSpacing: widget.barSpacing,
                minBarHeight: widget.minBarHeight,
                maxBarHeight: widget.maxBarHeight,
                color: _resolvedWaveColor,
                isListening: widget.isListening,
                isSpeaking: widget.isSpeaking,
                isProcessing: widget.isProcessing,
                isEnabled: widget.isEnabled,
                animate: widget.animate && !_reduceMotion,
                audioLevel: widget.audioLevel,
                audioLevels: widget.audioLevels,
              ),
              child: const SizedBox.expand(),
            );
          },
        ),
      ),
    );

    final content = widget.showBackground
        ? Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: _resolvedBackgroundColor,
        borderRadius: BorderRadius.circular(widget.borderRadius),
      ),
      child: _buildWaveformContent(waveform),
    )
        : _buildWaveformContent(waveform);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        content,
        if (widget.showStatus) ...[
          const SizedBox(height: 9),
          _buildStatus(),
        ],
      ],
    );
  }

  Widget _buildWaveformContent(Widget waveform) {
    if (widget.showCenterMicrophone &&
        !_hasActiveState &&
        widget.isEnabled) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.mic_none_rounded,
            color: AppColors.primary,
            size: 21,
          ),
          const SizedBox(width: 12),
          Expanded(child: waveform),
        ],
      );
    }
    return waveform;
  }

  Widget _buildStatus() {
    final color = _resolvedWaveColor;
    return Semantics(
      liveRegion: true,
      label: _resolvedStatusText,
      child: AnimatedSwitcher(
        duration: _reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 180),
        child: Text(
          _resolvedStatusText,
          key: ValueKey<String>(_resolvedStatusText),
          textAlign: TextAlign.center,
          style: AppTextStyles.labelMedium.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }
}

/// Paints the bars independently of microphone and speech-recognition APIs.
class _VoiceWaveformPainter extends CustomPainter {
  const _VoiceWaveformPainter({
    required this.animationValue,
    required this.barCount,
    required this.barWidth,
    required this.barSpacing,
    required this.minBarHeight,
    required this.maxBarHeight,
    required this.color,
    required this.isListening,
    required this.isSpeaking,
    required this.isProcessing,
    required this.isEnabled,
    required this.animate,
    required this.audioLevel,
    required this.audioLevels,
  });

  final double animationValue;
  final int barCount;
  final double barWidth;
  final double barSpacing;
  final double minBarHeight;
  final double maxBarHeight;
  final Color color;
  final bool isListening;
  final bool isSpeaking;
  final bool isProcessing;
  final bool isEnabled;
  final bool animate;
  final double? audioLevel;
  final List<double>? audioLevels;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || barCount <= 0) return;

    // Reduce spacing as well as bar width when the available width is small.
    final safeSpacing = barCount <= 1
        ? 0.0
        : math.min(barSpacing, size.width / (barCount - 1)).toDouble();
    final availableForBars =
    math.max(0.0, size.width - (safeSpacing * (barCount - 1)));
    final effectiveBarWidth =
    math.min(barWidth, availableForBars / barCount).toDouble();

    if (effectiveBarWidth <= 0) return;

    final actualTotalWidth =
        (barCount * effectiveBarWidth) + ((barCount - 1) * safeSpacing);
    final startX = (size.width - actualTotalWidth) / 2;
    final centerY = size.height / 2;

    final safeMinHeight =
    minBarHeight.clamp(0.0, size.height).toDouble();
    final safeMaxHeight = maxBarHeight
        .clamp(safeMinHeight, size.height)
        .toDouble();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    for (var i = 0; i < barCount; i++) {
      final level = _getBarLevel(i);
      final barHeight =
      (safeMinHeight + level * (safeMaxHeight - safeMinHeight))
          .clamp(0.0, size.height)
          .toDouble();

      final x = startX + i * (effectiveBarWidth + safeSpacing);
      final top = centerY - (barHeight / 2);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, top, effectiveBarWidth, barHeight),
        Radius.circular(effectiveBarWidth / 2),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  double _normalizedValue(double value) {
    if (!value.isFinite) return 0;
    return value.clamp(0.0, 1.0).toDouble();
  }

  double _getBarLevel(int index) {
    if (!isEnabled) return 0.12;

    final levels = audioLevels;
    if (levels != null && levels.isNotEmpty) {
      final sourceIndex = levels.length == 1
          ? 0
          : ((index * levels.length) / barCount)
          .floor()
          .clamp(0, levels.length - 1);
      return _normalizedValue(levels[sourceIndex]);
    }

    if (audioLevel != null && isListening) {
      final level = _normalizedValue(audioLevel!);
      final variation =
          0.65 + (0.35 * math.sin((index / barCount) * math.pi).abs());
      return (level * variation).clamp(0.0, 1.0).toDouble();
    }

    if (!animate ||
        (!isListening && !isSpeaking && !isProcessing)) {
      return 0.12;
    }

    final phase = animationValue * math.pi * 2;
    final normalizedPosition =
    barCount <= 1 ? 0.5 : index / (barCount - 1);

    // Keep the same state priority used by the widget.
    if (isListening) {
      final primary = math.sin((phase * 1.2) + (index * 0.58)).abs();
      final secondary = math.cos((phase * 0.8) + (index * 0.32)).abs();
      return (0.12 + (primary * 0.55) + (secondary * 0.2))
          .clamp(0.0, 1.0)
          .toDouble();
    }

    if (isSpeaking) {
      final primary = math.sin(phase + (index * 0.72)).abs();
      final secondary = math.sin((phase * 0.65) + (index * 0.35)).abs();
      return (0.16 + (primary * 0.48) + (secondary * 0.22))
          .clamp(0.0, 1.0)
          .toDouble();
    }

    if (isProcessing) {
      final movingPosition = (animationValue * 1.5) % 1.0;
      final distance = (normalizedPosition - movingPosition).abs();
      final wave = math.exp(-distance * 9);
      return (0.12 + wave * 0.65).clamp(0.0, 1.0).toDouble();
    }

    return 0.12;
  }

  @override
  bool shouldRepaint(covariant _VoiceWaveformPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue ||
        oldDelegate.barCount != barCount ||
        oldDelegate.barWidth != barWidth ||
        oldDelegate.barSpacing != barSpacing ||
        oldDelegate.minBarHeight != minBarHeight ||
        oldDelegate.maxBarHeight != maxBarHeight ||
        oldDelegate.color != color ||
        oldDelegate.isListening != isListening ||
        oldDelegate.isSpeaking != isSpeaking ||
        oldDelegate.isProcessing != isProcessing ||
        oldDelegate.isEnabled != isEnabled ||
        oldDelegate.animate != animate ||
        oldDelegate.audioLevel != audioLevel ||
        !listEquals(oldDelegate.audioLevels, audioLevels);
  }
}
