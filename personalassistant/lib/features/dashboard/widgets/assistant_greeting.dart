
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/dashboard_provider.dart';

class AssistantGreeting extends StatefulWidget {
  /// Optional logged-in user's name.
  ///
  /// If omitted, the greeting will use a general welcome message.
  final String? userName;

  /// Optional custom welcome message.
  final String? subtitle;

  /// Whether to display the date and time.
  final bool showDateTime;

  /// Whether to use a smaller greeting layout.
  final bool compact;

  const AssistantGreeting({
    super.key,
    this.userName,
    this.subtitle,
    this.showDateTime = true,
    this.compact = false,
  });

  @override
  State<AssistantGreeting> createState() => _AssistantGreetingState();
}

class _AssistantGreetingState extends State<AssistantGreeting> {
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();

    // Keep the dashboard's shared time state up to date.
    _clockTimer = Timer.periodic(
      const Duration(minutes: 1),
          (_) {
        if (!mounted) return;

        context.read<DashboardProvider>().updateCurrentTime();
      },
    );
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DashboardProvider>(
      builder: (context, provider, child) {
        final colors = Theme.of(context).colorScheme;

        final name = widget.userName?.trim() ?? '';
        final hasName = name.isNotEmpty;

        final greetingTitle = hasName
            ? '${provider.greeting}, $name!'
            : '${provider.greeting}!';

        final subtitle = widget.subtitle?.trim().isNotEmpty == true
            ? widget.subtitle!.trim()
            : 'How can I help you today?';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildGreetingTitle(
              context,
              greetingTitle,
            ),
            SizedBox(height: widget.compact ? 4 : 7),
            _buildSubtitle(
              context,
              subtitle,
            ),
            if (widget.showDateTime) ...[
              SizedBox(height: widget.compact ? 9 : 13),
              _buildDateTime(
                context,
                provider,
              ),
            ],
          ],
        );
      },
    );
  }

  // ===========================================================================
  // GREETING TITLE
  // ===========================================================================

  Widget _buildGreetingTitle(
      BuildContext context,
      String title,
      ) {
    return Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        fontSize: widget.compact ? 22 : 27,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
        height: 1.2,
      ),
    );
  }

  // ===========================================================================
  // SUBTITLE
  // ===========================================================================

  Widget _buildSubtitle(
      BuildContext context,
      String subtitle,
      ) {
    return Text(
      subtitle,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: widget.compact ? 12 : 14,
        height: 1.45,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  // ===========================================================================
  // DATE AND TIME
  // ===========================================================================

  Widget _buildDateTime(
      BuildContext context,
      DashboardProvider provider,
      ) {
    final colors = Theme.of(context).colorScheme;

    return Wrap(
      spacing: 14,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _buildDateTimeItem(
          context,
          icon: Icons.calendar_today_rounded,
          text: provider.formattedDate,
          color: colors.primary,
        ),
        _buildDateTimeItem(
          context,
          icon: Icons.access_time_rounded,
          text: provider.formattedTime,
          color: colors.primary,
        ),
      ],
    );
  }

  Widget _buildDateTimeItem(
      BuildContext context, {
        required IconData icon,
        required String text,
        required Color color,
      }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: widget.compact ? 13 : 15,
          color: color,
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: widget.compact ? 10 : 12,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
