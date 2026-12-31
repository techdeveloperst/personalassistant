
import 'package:flutter/material.dart';

/// Reusable header for all authentication screens.
///
/// Usage:
/// AuthHeader(
///   title: 'Welcome Back!',
///   subtitle: 'Sign in to continue with Kutty.',
/// )
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    this.title,
    this.subtitle,
    this.assistantName = 'Kutty',
    this.showBranding = true,
    this.showMascot = true,
    this.showBackButton = false,
    this.onBackPressed,
    this.alignment = CrossAxisAlignment.center,
    this.compact = false,
  });

  final String? title;
  final String? subtitle;
  final String assistantName;
  final bool showBranding;
  final bool showMascot;
  final bool showBackButton;
  final VoidCallback? onBackPressed;
  final CrossAxisAlignment alignment;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isCompact = compact;

    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showBackButton)
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              onPressed: onBackPressed ?? () {
                Navigator.of(context).maybePop();
              },
              tooltip: 'Go back',
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          ),

        if (showBranding) ...[
          if (showMascot)
            _KuttyMascot(
              size: isCompact ? 64 : 88,
            ),

          SizedBox(height: isCompact ? 10 : 16),

          Text(
            'PERSONAL ASSISTANT',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.0,
            ),
          ),

          const SizedBox(height: 5),

          Text(
            assistantName,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),

          if (!isCompact) ...[
            const SizedBox(height: 5),
            Text(
              'Your personal assistant, always ready to help.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],

        if (title != null && title!.trim().isNotEmpty) ...[
          SizedBox(height: isCompact ? 18 : 28),

          Text(
            title!,
            textAlign: alignment == CrossAxisAlignment.center
                ? TextAlign.center
                : TextAlign.start,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ],

        if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            textAlign: alignment == CrossAxisAlignment.center
                ? TextAlign.center
                : TextAlign.start,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}

class _KuttyMascot extends StatelessWidget {
  const _KuttyMascot({
    required this.size,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary,
            colors.tertiary,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.20),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.smart_toy_rounded,
            size: size * 0.60,
            color: colors.onPrimary,
          ),

          Positioned(
            top: size * 0.15,
            right: size * 0.16,
            child: Container(
              width: size * 0.12,
              height: size * 0.12,
              decoration: BoxDecoration(
                color: colors.secondary,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
