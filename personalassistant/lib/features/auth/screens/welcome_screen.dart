
import 'package:flutter/material.dart';

import 'login_screen.dart';
import 'registration_screen.dart';

class WelcomeScreen extends StatelessWidget {
  final VoidCallback? onGetStarted;
  final VoidCallback? onLogin;
  final String assistantName;

  const WelcomeScreen({
    super.key,
    this.onGetStarted,
    this.onLogin,
    this.assistantName = 'Kutty',
  });

  void _openRegistration(BuildContext context) {
    if (onGetStarted != null) {
      onGetStarted!.call();
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const RegistrationScreen(),
      ),
    );
  }

  void _openLogin(BuildContext context) {
    if (onLogin != null) {
      onLogin!.call();
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const LoginScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 26,
                      vertical: 20,
                    ),
                    child: Column(
                      children: [
                        _buildHeader(context),

                        const Spacer(),

                        _buildAssistantIllustration(context, size),

                        const SizedBox(height: 34),

                        _buildWelcomeText(context),

                        const SizedBox(height: 18),

                        _buildFeatureHighlights(context),

                        const Spacer(),

                        _buildActionButtons(context),

                        const SizedBox(height: 24),

                        _buildFooter(context),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // HEADER
  // ---------------------------------------------------------------------------

  Widget _buildHeader(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      children: [
        Container(
          height: 46,
          width: 46,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                colors.primary,
                colors.tertiary,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.smart_toy_rounded,
            color: Colors.white,
            size: 27,
          ),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PERSONAL ASSISTANT',
                style: TextStyle(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Your personal companion',
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),

        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 11,
            vertical: 7,
          ),
          decoration: BoxDecoration(
            color: colors.primaryContainer.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shield_outlined,
                size: 14,
                color: colors.primary,
              ),
              const SizedBox(width: 5),
              Text(
                'Private',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: colors.primary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // ASSISTANT ILLUSTRATION
  // ---------------------------------------------------------------------------

  Widget _buildAssistantIllustration(
      BuildContext context,
      Size screenSize,
      ) {
    final colors = Theme.of(context).colorScheme;

    final illustrationSize = screenSize.width < 360 ? 190.0 : 225.0;

    return SizedBox(
      height: illustrationSize + 30,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: illustrationSize,
            width: illustrationSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  colors.primary.withValues(alpha: 0.10),
                  colors.tertiary.withValues(alpha: 0.10),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),

          Container(
            height: illustrationSize * 0.72,
            width: illustrationSize * 0.72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.surface,
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.12),
                  blurRadius: 35,
                  spreadRadius: 5,
                ),
              ],
            ),
          ),

          Container(
            height: 140,
            width: 150,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  colors.primary,
                  colors.tertiary,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(42),
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.25),
                  blurRadius: 25,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  top: 13,
                  child: Container(
                    width: 5,
                    height: 13,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),

                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 10),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildRobotEye(),
                        const SizedBox(width: 25),
                        _buildRobotEye(),
                      ],
                    ),

                    const SizedBox(height: 16),

                    Container(
                      width: 35,
                      height: 9,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ],
                ),

                Positioned(
                  left: 9,
                  child: Container(
                    height: 32,
                    width: 9,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),

                Positioned(
                  right: 9,
                  child: Container(
                    height: 32,
                    width: 9,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ),

          Positioned(
            top: 14,
            right: illustrationSize * 0.12,
            child: _buildFloatingIcon(
              context,
              Icons.mic_rounded,
            ),
          ),

          Positioned(
            bottom: 15,
            left: illustrationSize * 0.10,
            child: _buildFloatingIcon(
              context,
              Icons.bolt_rounded,
            ),
          ),

          Positioned(
            bottom: 18,
            right: illustrationSize * 0.10,
            child: _buildFloatingIcon(
              context,
              Icons.favorite_rounded,
            ),
          ),

          Positioned(
            top: 35,
            left: illustrationSize * 0.10,
            child: Icon(
              Icons.auto_awesome,
              color: colors.tertiary,
              size: 23,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRobotEye() {
    return Container(
      height: 13,
      width: 13,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
    );
  }

  Widget _buildFloatingIcon(
      BuildContext context,
      IconData icon,
      ) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      height: 43,
      width: 43,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.12),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Icon(
        icon,
        color: colors.primary,
        size: 22,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // WELCOME TEXT
  // ---------------------------------------------------------------------------

  Widget _buildWelcomeText(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      children: [
        Text(
          'Meet $assistantName',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: -0.7,
            color: colors.onSurface,
          ),
        ),

        const SizedBox(height: 12),

        Text(
          'Your assistant. Your rules. Your device.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: colors.primary,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),

        const SizedBox(height: 12),

        Text(
          '$assistantName is here to help you manage everyday tasks '
              'with voice commands, reminders, notes, apps and device controls.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontSize: 14,
            height: 1.65,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // FEATURE HIGHLIGHTS
  // ---------------------------------------------------------------------------

  Widget _buildFeatureHighlights(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final features = [
      (
      icon: Icons.mic_rounded,
      title: 'Voice control',
      subtitle: 'Talk naturally',
      ),
      (
      icon: Icons.task_alt_rounded,
      title: 'Daily tasks',
      subtitle: 'Stay organised',
      ),
      (
      icon: Icons.security_rounded,
      title: 'Local privacy',
      subtitle: 'Device-first data',
      ),
    ];

    return Row(
      children: features.map((feature) {
        return Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(
              horizontal: 5,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest
                  .withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Icon(
                  feature.icon,
                  color: colors.primary,
                  size: 24,
                ),
                const SizedBox(height: 8),
                Text(
                  feature.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  feature.subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ---------------------------------------------------------------------------
  // ACTION BUTTONS
  // ---------------------------------------------------------------------------

  Widget _buildActionButtons(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: FilledButton(
            onPressed: () => _openRegistration(context),
            style: FilledButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(17),
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Get Started',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(width: 10),
                Icon(Icons.arrow_forward_rounded),
              ],
            ),
          ),
        ),

        const SizedBox(height: 13),

        SizedBox(
          height: 54,
          child: OutlinedButton(
            onPressed: () => _openLogin(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.primary,
              side: BorderSide(
                color: colors.primary.withValues(alpha: 0.5),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(17),
              ),
            ),
            child: const Text(
              'I already have an account',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // FOOTER
  // ---------------------------------------------------------------------------

  Widget _buildFooter(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.lock_outline_rounded,
          size: 13,
          color: colors.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            'Designed for private, device-first assistance',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }
}
