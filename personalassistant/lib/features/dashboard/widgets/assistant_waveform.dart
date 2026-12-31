
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/dashboard_provider.dart';

class AssistantWaveform extends StatefulWidget {
  /// Number of waveform bars.
  final int barCount;

  /// Overall waveform height.
  final double height;

  /// Maximum height of an individual bar.
  final double maxBarHeight;

  /// Minimum height of an individual bar.
  final double minBarHeight;

  /// Active waveform color.
  final Color? activeColor;

  /// Inactive waveform color.
  final Color? inactiveColor;

  /// Background color of the waveform container.
  final Color? backgroundColor;

  /// Whether to display the current assistant status.
  final bool showStatus;

  /// Whether to display a compact waveform.
  final bool compact;

  /// Whether to display a circular microphone icon.
  final bool showMicrophoneIcon;

  /// Whether the waveform container should expand to available width.
  final bool expand;

  /// Optional callback when the waveform is tapped.
  final VoidCallback? onTap;

  const AssistantWaveform({
    super.key,
    this.barCount = 35,
    this.height = 70,
    this.maxBarHeight = 48,
    this.minBarHeight = 4,
    this.activeColor,
    this.inactiveColor,
    this.backgroundColor,
    this.showStatus = true,
    this.compact = false,
    this.showMicrophoneIcon = false,
    this.expand = true,
    this.onTap,
  })  : assert(barCount >= 5),
        assert(height > 0),
        assert(maxBarHeight > 0),
        assert(minBarHeight >= 0),
        assert(maxBarHeight >= minBarHeight);

  @override
  State<AssistantWaveform> createState() => _AssistantWaveformState();
}

class _AssistantWaveformState extends State<AssistantWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DashboardProvider>(
      builder: (context, provider, child) {
        final status = provider.assistantStatus;
        final presentation = _getWaveformPresentation(status);

        final activeColor = widget.activeColor ?? presentation.color;

        final inactiveColor = widget.inactiveColor ??
            Theme.of(context).colorScheme.outlineVariant;

        final backgroundColor = widget.backgroundColor ??
            Theme.of(context).colorScheme.surfaceContainerLow;

        final waveformHeight =
        widget.compact ? 42.0 : widget.height;

        final maxBarHeight = widget.compact
            ? 30.0
            : widget.maxBarHeight;

        final barCount = widget.compact
            ? math.min(widget.barCount, 23)
            : widget.barCount;

        final content = Container(
          width: widget.expand ? double.infinity : null,
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? 12 : 18,
            vertical: widget.compact ? 10 : 16,
          ),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(
              widget.compact ? 15 : 20,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.showStatus)
                _buildStatusHeader(
                  context,
                  presentation,
                  status,
                ),
              if (widget.showStatus)
                SizedBox(height: widget.compact ? 7 : 13),
              Row(
                children: [
                  if (widget.showMicrophoneIcon) ...[
                    _buildMicrophoneIcon(
                      presentation,
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: SizedBox(
                      height: waveformHeight,
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, child) {
                          return CustomPaint(
                            painter: _WaveformPainter(
                              progress: _controller.value,
                              barCount: barCount,
                              maxBarHeight: maxBarHeight,
                              minBarHeight: widget.minBarHeight,
                              color: activeColor,
                              inactiveColor: inactiveColor,
                              intensity: presentation.intensity,
                              isActive: presentation.isActive,
                              isProcessing: presentation.isProcessing,
                            ),
                            child: const SizedBox.expand(),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
              if (presentation.isActive && !widget.compact) ...[
                const SizedBox(height: 8),
                Text(
                  presentation.hint,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        );

        if (widget.onTap == null) {
          return content;
        }

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(
              widget.compact ? 15 : 20,
            ),
            child: content,
          ),
        );
      },
    );
  }

  // ===========================================================================
  // STATUS HEADER
  // ===========================================================================

  Widget _buildStatusHeader(
      BuildContext context,
      _WaveformPresentation presentation,
      DashboardAssistantStatus status,
      ) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: presentation.color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            presentation.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          _statusBadgeText(status),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // MICROPHONE ICON
  // ===========================================================================

  Widget _buildMicrophoneIcon(
      _WaveformPresentation presentation,
      ) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: presentation.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(
        presentation.icon,
        color: presentation.color,
        size: 21,
      ),
    );
  }

  // ===========================================================================
  // STATUS PRESENTATION
  // ===========================================================================

  _WaveformPresentation _getWaveformPresentation(
      DashboardAssistantStatus status,
      ) {
    switch (status) {
      case DashboardAssistantStatus.ready:
        return const _WaveformPresentation(
          title: 'Kutty is ready',
          hint: 'Start speaking when you are ready.',
          color: Color(0xFF8065D8),
          icon: Icons.mic_none_rounded,
          intensity: 0.12,
          isActive: false,
          isProcessing: false,
        );

      case DashboardAssistantStatus.listening:
        return const _WaveformPresentation(
          title: 'Listening to you',
          hint: 'Speak clearly. Kutty is listening.',
          color: Color(0xFF32A879),
          icon: Icons.mic_rounded,
          intensity: 1.0,
          isActive: true,
          isProcessing: false,
        );

      case DashboardAssistantStatus.processing:
        return const _WaveformPresentation(
          title: 'Processing your request',
          hint: 'Kutty is understanding your command.',
          color: Color(0xFFE3A044),
          icon: Icons.psychology_rounded,
          intensity: 0.45,
          isActive: false,
          isProcessing: true,
        );

      case DashboardAssistantStatus.speaking:
        return const _WaveformPresentation(
          title: 'Kutty is speaking',
          hint: 'Listen to Kutty’s response.',
          color: Color(0xFF5D78D8),
          icon: Icons.volume_up_rounded,
          intensity: 0.85,
          isActive: true,
          isProcessing: false,
        );

      case DashboardAssistantStatus.paused:
        return const _WaveformPresentation(
          title: 'Assistant paused',
          hint: 'Open the assistant to continue.',
          color: Color(0xFFE3A044),
          icon: Icons.pause_circle_outline_rounded,
          intensity: 0.08,
          isActive: false,
          isProcessing: false,
        );

      case DashboardAssistantStatus.unavailable:
        return const _WaveformPresentation(
          title: 'Assistant unavailable',
          hint: 'Check microphone permissions and assistant settings.',
          color: Color(0xFFD66B6B),
          icon: Icons.mic_off_rounded,
          intensity: 0.05,
          isActive: false,
          isProcessing: false,
        );
    }
  }

  String _statusBadgeText(DashboardAssistantStatus status) {
    switch (status) {
      case DashboardAssistantStatus.ready:
        return 'READY';
      case DashboardAssistantStatus.listening:
        return 'LISTENING';
      case DashboardAssistantStatus.processing:
        return 'WORKING';
      case DashboardAssistantStatus.speaking:
        return 'SPEAKING';
      case DashboardAssistantStatus.paused:
        return 'PAUSED';
      case DashboardAssistantStatus.unavailable:
        return 'OFFLINE';
    }
  }
}

// =============================================================================
// WAVEFORM PRESENTATION MODEL
// =============================================================================

class _WaveformPresentation {
  final String title;
  final String hint;
  final Color color;
  final IconData icon;
  final double intensity;
  final bool isActive;
  final bool isProcessing;

  const _WaveformPresentation({
    required this.title,
    required this.hint,
    required this.color,
    required this.icon,
    required this.intensity,
    required this.isActive,
    required this.isProcessing,
  });
}

// =============================================================================
// WAVEFORM CUSTOM PAINTER
// =============================================================================

class _WaveformPainter extends CustomPainter {
  final double progress;
  final int barCount;
  final double maxBarHeight;
  final double minBarHeight;
  final Color color;
  final Color inactiveColor;
  final double intensity;
  final bool isActive;
  final bool isProcessing;

  const _WaveformPainter({
    required this.progress,
    required this.barCount,
    required this.maxBarHeight,
    required this.minBarHeight,
    required this.color,
    required this.inactiveColor,
    required this.intensity,
    required this.isActive,
    required this.isProcessing,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || barCount <= 0) {
      return;
    }

    final centerY = size.height / 2;

    final spacing = size.width / (barCount * 2 - 1);

    final barWidth = math.max(
      2.0,
      spacing * 0.72,
    );

    final availableHeight = math.min(
      maxBarHeight,
      size.height,
    );

    final paint = Paint()
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    for (int i = 0; i < barCount; i++) {
      final x = spacing / 2 + i * spacing;

      final normalizedPosition = barCount == 1
          ? 0.5
          : i / (barCount - 1);

      final waveHeight = _calculateBarHeight(
        index: i,
        normalizedPosition: normalizedPosition,
        availableHeight: availableHeight,
      );

      final clampedHeight = waveHeight.clamp(
        minBarHeight,
        availableHeight,
      );

      final top = centerY - clampedHeight / 2;

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x - barWidth / 2,
          top,
          barWidth,
          clampedHeight,
        ),
        Radius.circular(barWidth),
      );

      final barPaint = paint
        ..color = _barColor(normalizedPosition);

      canvas.drawRRect(rect, barPaint);
    }
  }

  double _calculateBarHeight({
    required int index,
    required double normalizedPosition,
    required double availableHeight,
  }) {
    final time = progress * math.pi * 2;

    // Several overlapping waves create a natural voice-wave appearance.
    final firstWave = math.sin(
      time * 2.0 + index * 0.55,
    );

    final secondWave = math.sin(
      time * 1.35 - index * 0.32,
    );

    final thirdWave = math.cos(
      time * 2.6 + index * 0.18,
    );

    final combinedWave =
        (firstWave * 0.48) +
            (secondWave * 0.32) +
            (thirdWave * 0.20);

    // Give the middle bars a little more height.
    final centerEmphasis =
        0.55 +
            0.45 *
                math.sin(
                  normalizedPosition * math.pi,
                ).abs();

    final animatedAmplitude =
        (combinedWave.abs() * 0.65) + 0.35;

    final activity = isActive
        ? 0.35 + (animatedAmplitude * 0.65)
        : isProcessing
        ? 0.30 + (animatedAmplitude * 0.35)
        : 0.15 + (animatedAmplitude * 0.10);

    final calculatedHeight =
        availableHeight *
            intensity *
            centerEmphasis *
            activity;

    return calculatedHeight.clamp(
      minBarHeight,
      availableHeight,
    );
  }

  Color _barColor(double normalizedPosition) {
    if (!isActive && !isProcessing) {
      return Color.lerp(
        inactiveColor,
        color,
        intensity,
      )!;
    }

    final edgeDistance =
        (normalizedPosition - 0.5).abs() * 2;

    final opacity = 1.0 - (edgeDistance * 0.22);

    return color.withValues(
      alpha: opacity.clamp(0.55, 1.0),
    );
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.barCount != barCount ||
        oldDelegate.maxBarHeight != maxBarHeight ||
        oldDelegate.minBarHeight != minBarHeight ||
        oldDelegate.color != color ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.intensity != intensity ||
        oldDelegate.isActive != isActive ||
        oldDelegate.isProcessing != isProcessing;
  }
}
