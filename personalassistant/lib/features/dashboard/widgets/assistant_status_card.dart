
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/dashboard_provider.dart';

class AssistantStatusCard extends StatelessWidget {
  /// Called when the user taps the assistant button.
  ///
  /// Connect this to your voice assistant screen.
  final VoidCallback? onTap;

  /// Optional assistant name override.
  /// If null, the name is read from DashboardProvider.
  final String? assistantName;

  /// Optional custom description.
  final String? subtitle;

  /// Displays the current assistant status indicator.
  final bool showStatus;

  /// Displays the assistant action button.
  final bool showActionButton;

  /// Uses a compact card layout.
  final bool compact;

  const AssistantStatusCard({
    super.key,
    this.onTap,
    this.assistantName,
    this.subtitle,
    this.showStatus = true,
    this.showActionButton = true,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<DashboardProvider>(
      builder: (context, provider, child) {
        final name = _resolveAssistantName(provider);
        final status = provider.assistantStatus;
        final presentation = _getStatusPresentation(status);

        return Container(
          width: double.infinity,
          padding: EdgeInsets.all(compact ? 16 : 20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xFF8065D8),
                Color(0xFF5D78D8),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(compact ? 20 : 24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF7868D5).withValues(alpha: 0.20),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(
                context,
                name: name,
                presentation: presentation,
              ),
              SizedBox(height: compact ? 13 : 18),
              Text(
                subtitle?.trim().isNotEmpty == true
                    ? subtitle!.trim()
                    : presentation.description,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.90),
                  fontSize: compact ? 12 : 13,
                  height: 1.5,
                ),
              ),
              if (showStatus) ...[
                SizedBox(height: compact ? 13 : 17),
                _buildStatusPanel(presentation),
              ],
              if (showActionButton) ...[
                SizedBox(height: compact ? 14 : 18),
                _buildActionButton(context, presentation),
              ],
            ],
          ),
        );
      },
    );
  }

  // ===========================================================================
  // ASSISTANT NAME
  // ===========================================================================

  String _resolveAssistantName(DashboardProvider provider) {
    final customName = assistantName?.trim();

    if (customName != null && customName.isNotEmpty) {
      return customName;
    }

    final providerName = provider.assistantName.trim();

    return providerName.isEmpty ? 'Kutty' : providerName;
  }

  // ===========================================================================
  // HEADER
  // ===========================================================================

  Widget _buildHeader(
      BuildContext context, {
        required String name,
        required _AssistantStatusPresentation presentation,
      }) {
    return Row(
      children: [
        _buildMascotIcon(presentation),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hey, I am $name!',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 15 : 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Your personal assistant',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: compact ? 10 : 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _buildActivityIndicator(presentation),
      ],
    );
  }

  // ===========================================================================
  // MASCOT ICON
  // ===========================================================================

  Widget _buildMascotIcon(
      _AssistantStatusPresentation presentation,
      ) {
    return Container(
      width: compact ? 48 : 55,
      height: compact ? 48 : 55,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.20),
          width: 1,
        ),
      ),
      child: Icon(
        presentation.icon,
        color: Colors.white,
        size: compact ? 27 : 32,
      ),
    );
  }

  // ===========================================================================
  // STATUS INDICATOR
  // ===========================================================================

  Widget _buildActivityIndicator(
      _AssistantStatusPresentation presentation,
      ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: presentation.indicatorColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            presentation.shortStatus,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // STATUS PANEL
  // ===========================================================================

  Widget _buildStatusPanel(
      _AssistantStatusPresentation presentation,
      ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 13,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Icon(
            presentation.statusIcon,
            color: Colors.white,
            size: 19,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              presentation.statusText,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (presentation.showProgress)
            const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(
                  Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // ACTION BUTTON
  // ===========================================================================

  Widget _buildActionButton(
      BuildContext context,
      _AssistantStatusPresentation presentation,
      ) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(
          presentation.buttonIcon,
          size: 19,
        ),
        label: Text(presentation.buttonText),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF6F65D4),
          disabledBackgroundColor: Colors.white.withValues(alpha: 0.65),
          disabledForegroundColor: const Color(0xFF6F65D4)
              .withValues(alpha: 0.65),
          elevation: 0,
          padding: EdgeInsets.symmetric(
            vertical: compact ? 11 : 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: TextStyle(
            fontSize: compact ? 12 : 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // STATUS PRESENTATION
  // ===========================================================================

  _AssistantStatusPresentation _getStatusPresentation(
      DashboardAssistantStatus status,
      ) {
    switch (status) {
      case DashboardAssistantStatus.ready:
        return const _AssistantStatusPresentation(
          shortStatus: 'READY',
          statusText: 'Kutty is ready to help you.',
          description:
          'Your personal assistant is ready. Tell Kutty what you need.',
          buttonText: 'Talk to Kutty',
          icon: Icons.smart_toy_rounded,
          statusIcon: Icons.check_circle_rounded,
          buttonIcon: Icons.mic_rounded,
          indicatorColor: Color(0xFF8FF0C1),
        );

      case DashboardAssistantStatus.listening:
        return const _AssistantStatusPresentation(
          shortStatus: 'LISTENING',
          statusText: 'Kutty is listening to your voice.',
          description:
          'Go ahead! Kutty is waiting for your voice command.',
          buttonText: 'Open voice assistant',
          icon: Icons.graphic_eq_rounded,
          statusIcon: Icons.mic_rounded,
          buttonIcon: Icons.open_in_new_rounded,
          indicatorColor: Color(0xFF8FF0C1),
        );

      case DashboardAssistantStatus.processing:
        return const _AssistantStatusPresentation(
          shortStatus: 'WORKING',
          statusText: 'Kutty is processing your request.',
          description:
          'Your request is being processed. Please wait a moment.',
          buttonText: 'Open voice assistant',
          icon: Icons.psychology_rounded,
          statusIcon: Icons.sync_rounded,
          buttonIcon: Icons.open_in_new_rounded,
          indicatorColor: Color(0xFFFFD58A),
          showProgress: true,
        );

      case DashboardAssistantStatus.speaking:
        return const _AssistantStatusPresentation(
          shortStatus: 'SPEAKING',
          statusText: 'Kutty is speaking to you.',
          description:
          'Kutty is responding. You can continue after the response.',
          buttonText: 'Open voice assistant',
          icon: Icons.volume_up_rounded,
          statusIcon: Icons.record_voice_over_rounded,
          buttonIcon: Icons.open_in_new_rounded,
          indicatorColor: Color(0xFF8FF0C1),
        );

      case DashboardAssistantStatus.paused:
        return const _AssistantStatusPresentation(
          shortStatus: 'PAUSED',
          statusText: 'The assistant is currently paused.',
          description:
          'Kutty is paused. Open the assistant to continue.',
          buttonText: 'Resume with Kutty',
          icon: Icons.pause_circle_outline_rounded,
          statusIcon: Icons.pause_circle_rounded,
          buttonIcon: Icons.play_arrow_rounded,
          indicatorColor: Color(0xFFFFD58A),
        );

      case DashboardAssistantStatus.unavailable:
        return const _AssistantStatusPresentation(
          shortStatus: 'UNAVAILABLE',
          statusText: 'The voice assistant is unavailable.',
          description:
          'Check your microphone permissions and assistant settings.',
          buttonText: 'Open assistant',
          icon: Icons.smart_toy_outlined,
          statusIcon: Icons.error_outline_rounded,
          buttonIcon: Icons.settings_rounded,
          indicatorColor: Color(0xFFFFA6A6),
        );
    }
  }
}

// =============================================================================
// INTERNAL STATUS PRESENTATION MODEL
// =============================================================================

class _AssistantStatusPresentation {
  final String shortStatus;
  final String statusText;
  final String description;
  final String buttonText;

  final IconData icon;
  final IconData statusIcon;
  final IconData buttonIcon;

  final Color indicatorColor;

  final bool showProgress;

  const _AssistantStatusPresentation({
    required this.shortStatus,
    required this.statusText,
    required this.description,
    required this.buttonText,
    required this.icon,
    required this.statusIcon,
    required this.buttonIcon,
    required this.indicatorColor,
    this.showProgress = false,
  });
}
