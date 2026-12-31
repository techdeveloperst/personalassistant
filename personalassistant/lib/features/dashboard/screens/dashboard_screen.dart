import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routes/app_routes.dart';
import '../providers/dashboard_provider.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onOpenAssistant;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenAllActivities;
  final VoidCallback? onOpenAlarms;
  final VoidCallback? onOpenReminders;
  final VoidCallback? onOpenTasks;
  final VoidCallback? onOpenNotes;
  final ValueChanged<DashboardQuickAction>? onQuickAction;

  const DashboardScreen({
    super.key,
    this.onOpenAssistant,
    this.onOpenProfile,
    this.onOpenAllActivities,
    this.onOpenAlarms,
    this.onOpenReminders,
    this.onOpenTasks,
    this.onOpenNotes,
    this.onQuickAction,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      context.read<DashboardProvider>().initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DashboardProvider>(
      builder: (context, provider, child) {
        return Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          body: SafeArea(
            child: _buildBody(context, provider),
          ),
        );
      },
    );
  }

  /// Runs a supplied callback when the parent owns navigation.
  /// Otherwise, falls back to the named routes registered by MaterialApp.
  void _invokeOrNavigate(
      VoidCallback? callback,
      String route,
      String featureName,
      ) {
    if (!mounted) return;

    if (callback != null) {
      try {
        callback();
      } catch (error, stackTrace) {
        debugPrint('Dashboard callback for $featureName failed: $error');
        debugPrintStack(stackTrace: stackTrace);
        _showNavigationUnavailable(featureName);
      }
      return;
    }

    _navigateToRoute(route, featureName);
  }

  /// Returns only paths registered by MaterialApp.onGenerateRoute.
  /// Keep dashboard navigation aligned with the central AppRoutes constants.
  String? _resolveDashboardRoute(String route) {
    final value = route.trim();
    if (value.isEmpty) return null;

    switch (value) {
      case AppRoutes.organizer:
      case AppRoutes.notes:
      case AppRoutes.reminders:
      case AppRoutes.alarms:
      case AppRoutes.tasks:
      case AppRoutes.voiceAssistant:
      case AppRoutes.assistant:
      case AppRoutes.history:
      case AppRoutes.activityHistory:
      case AppRoutes.commandHistory:
      case AppRoutes.account:
        return value;
      default:
      // Do not pass unknown paths to Navigator.pushNamed.
        return null;
    }
  }

  void _navigateToRoute(String route, String featureName) {
    if (!mounted) return;

    final resolvedRoute = _resolveDashboardRoute(route);
    if (resolvedRoute == null || resolvedRoute.isEmpty) {
      _showNavigationUnavailable(featureName);
      return;
    }

    try {
      Navigator.of(context).pushNamed<dynamic>(resolvedRoute);
    } on FlutterError catch (error) {
      debugPrint(
        'Dashboard navigation to $resolvedRoute failed: $error',
      );
      _showNavigationUnavailable(featureName);
    } catch (error, stackTrace) {
      debugPrint('Dashboard navigation error: $error');
      debugPrintStack(stackTrace: stackTrace);
      _showNavigationUnavailable(featureName);
    }
  }

  void _showNavigationUnavailable(String featureName) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '$featureName is not connected yet. Please configure its route '
                'and provider in the app root.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ===========================================================================
  // BODY
  // ===========================================================================

  Widget _buildBody(
      BuildContext context,
      DashboardProvider provider,
      ) {
    if (provider.isLoading && !provider.isLoaded) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (provider.hasError && !provider.isLoaded) {
      return _buildInitialError(context, provider);
    }

    return RefreshIndicator(
      onRefresh: provider.refreshDashboard,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(context, provider),
                  const SizedBox(height: 24),
                  _buildGreeting(context, provider),
                  const SizedBox(height: 20),
                  _buildAssistantCard(context, provider),
                  const SizedBox(height: 24),
                  _buildSectionHeading(
                    context,
                    title: 'Your day at a glance',
                    subtitle: 'A quick look at your activities',
                  ),
                  const SizedBox(height: 14),
                  _buildSummaryGrid(context, provider),
                  const SizedBox(height: 26),
                  _buildSectionHeading(
                    context,
                    title: 'Quick actions',
                    subtitle: 'What would you like to do?',
                  ),
                  const SizedBox(height: 14),
                  _buildQuickActions(context, provider),
                  const SizedBox(height: 26),
                  _buildSectionHeading(
                    context,
                    title: 'Coming up',
                    subtitle: 'Your next scheduled activities',
                  ),
                  const SizedBox(height: 14),
                  _buildUpcomingSection(context, provider),
                  const SizedBox(height: 26),
                  _buildActivityHeading(context),
                  const SizedBox(height: 14),
                  _buildRecentActivities(context, provider),
                  const SizedBox(height: 20),
                  _buildConnectionFooter(context, provider),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // HEADER
  // ===========================================================================

  Widget _buildHeader(
      BuildContext context,
      DashboardProvider provider,
      ) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xFF8065D8),
                Color(0xFF5D78D8),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(15),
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
                  fontSize: 10,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                provider.assistantName,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        _buildHeaderButton(
          context,
          icon: Icons.refresh_rounded,
          tooltip: 'Refresh dashboard',
          onTap: provider.isRefreshing
              ? null
              : () => provider.refreshDashboard(),
        ),
        const SizedBox(width: 8),
        _buildHeaderButton(
          context,
          icon: Icons.person_outline_rounded,
          tooltip: 'Profile',
          onTap: () => _invokeOrNavigate(
            widget.onOpenProfile,
            AppRoutes.account,
            'Profile',
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderButton(
      BuildContext context, {
        required IconData icon,
        required String tooltip,
        VoidCallback? onTap,
      }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(
              icon,
              size: 21,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // GREETING
  // ===========================================================================

  Widget _buildGreeting(
      BuildContext context,
      DashboardProvider provider,
      ) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          provider.greeting,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          provider.greetingMessage,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 14,
              color: colors.primary,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                provider.formattedDate,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              Icons.access_time_rounded,
              size: 15,
              color: colors.primary,
            ),
            const SizedBox(width: 5),
            Text(
              provider.formattedTime,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ===========================================================================
  // ASSISTANT CARD
  // ===========================================================================

  Widget _buildAssistantCard(
      BuildContext context,
      DashboardProvider provider,
      ) {
    final status = provider.assistantStatus;

    final statusText = switch (status) {
      DashboardAssistantStatus.ready => 'Ready to help',
      DashboardAssistantStatus.listening => 'Listening to you...',
      DashboardAssistantStatus.processing => 'Processing your request...',
      DashboardAssistantStatus.speaking => 'Speaking...',
      DashboardAssistantStatus.paused => 'Assistant paused',
      DashboardAssistantStatus.unavailable => 'Assistant unavailable',
    };

    final statusIcon = switch (status) {
      DashboardAssistantStatus.ready => Icons.check_circle_rounded,
      DashboardAssistantStatus.listening => Icons.mic_rounded,
      DashboardAssistantStatus.processing => Icons.psychology_rounded,
      DashboardAssistantStatus.speaking => Icons.volume_up_rounded,
      DashboardAssistantStatus.paused => Icons.pause_circle_rounded,
      DashboardAssistantStatus.unavailable => Icons.error_outline_rounded,
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF8065D8),
            Color(0xFF5D78D8),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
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
          Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.smart_toy_rounded,
                  color: Colors.white,
                  size: 32,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hey, I am ${provider.assistantName}!',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(
                          statusIcon,
                          color: Colors.white.withValues(alpha: 0.95),
                          size: 15,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            statusText,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _buildAssistantStatusIndicator(status),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'Your personal assistant is here to make your day easier.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _invokeOrNavigate(
                widget.onOpenAssistant,
                AppRoutes.voiceAssistant,
                'Voice assistant',
              ),
              icon: const Icon(Icons.mic_rounded, size: 19),
              label: const Text('Talk to Kutty'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF6F65D4),
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssistantStatusIndicator(
      DashboardAssistantStatus status,
      ) {
    final isActive =
        status == DashboardAssistantStatus.listening ||
            status == DashboardAssistantStatus.processing ||
            status == DashboardAssistantStatus.speaking;

    return Container(
      width: 11,
      height: 11,
      decoration: BoxDecoration(
        color: isActive
            ? const Color(0xFF8FF0C1)
            : Colors.white.withValues(alpha: 0.8),
        shape: BoxShape.circle,
      ),
    );
  }

  // ===========================================================================
  // SECTION HEADING
  // ===========================================================================

  Widget _buildSectionHeading(
      BuildContext context, {
        required String title,
        required String subtitle,
      }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // SUMMARY GRID
  // ===========================================================================

  Widget _buildSummaryGrid(
      BuildContext context,
      DashboardProvider provider,
      ) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.65,
      children: [
        _buildSummaryCard(
          context,
          title: 'Pending tasks',
          value: provider.pendingTasks.toString(),
          icon: Icons.task_alt_rounded,
          color: const Color(0xFF6C75D8),
          onTap: () => _invokeOrNavigate(widget.onOpenTasks, AppRoutes.tasks, 'Tasks'),
        ),
        _buildSummaryCard(
          context,
          title: 'Alarms',
          value: provider.totalAlarms.toString(),
          icon: Icons.alarm_rounded,
          color: const Color(0xFFE39A52),
          onTap: () => _invokeOrNavigate(widget.onOpenAlarms, AppRoutes.alarms, 'Alarms'),
        ),
        _buildSummaryCard(
          context,
          title: 'Reminders',
          value: provider.upcomingReminders.toString(),
          icon: Icons.notifications_active_rounded,
          color: const Color(0xFF4DAF9A),
          onTap: () => _invokeOrNavigate(widget.onOpenReminders, AppRoutes.reminders, 'Reminders'),
        ),
        _buildSummaryCard(
          context,
          title: 'Notes',
          value: provider.totalNotes.toString(),
          icon: Icons.sticky_note_2_rounded,
          color: const Color(0xFF9A70CB),
          onTap: () => _invokeOrNavigate(widget.onOpenNotes, AppRoutes.notes, 'Notes'),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(
      BuildContext context, {
        required String title,
        required String value,
        required IconData icon,
        required Color color,
        VoidCallback? onTap,
      }) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: 23,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // QUICK ACTIONS
  // ===========================================================================

  Widget _buildQuickActions(
      BuildContext context,
      DashboardProvider provider,
      ) {
    final actions = provider.enabledQuickActions;

    if (actions.isEmpty) {
      return _buildDefaultQuickActions(context);
    }

    return GridView.builder(
      itemCount: actions.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 2.15,
      ),
      itemBuilder: (context, index) {
        final action = actions[index];

        return _buildQuickActionCard(
          context,
          title: action.title,
          subtitle: action.subtitle,
          icon: _iconFromName(action.iconName),
          onTap: () {
            if (widget.onQuickAction != null) {
              widget.onQuickAction!(action);
            } else {
              _navigateToRoute(action.route, action.title);
            }
          },
        );
      },
    );
  }

  Widget _buildDefaultQuickActions(BuildContext context) {
    final defaults = [
      _DefaultAction(
        title: 'Set alarm',
        subtitle: 'Create a new alarm',
        icon: Icons.alarm_add_rounded,
        callback: () => _invokeOrNavigate(widget.onOpenAlarms, AppRoutes.alarms, 'Alarms'),
      ),
      _DefaultAction(
        title: 'Add reminder',
        subtitle: 'Remember something',
        icon: Icons.notifications_active_rounded,
        callback: () => _invokeOrNavigate(widget.onOpenReminders, AppRoutes.reminders, 'Reminders'),
      ),
      _DefaultAction(
        title: 'Create note',
        subtitle: 'Save your thoughts',
        icon: Icons.note_add_rounded,
        callback: () => _invokeOrNavigate(widget.onOpenNotes, AppRoutes.notes, 'Notes'),
      ),
      _DefaultAction(
        title: 'My tasks',
        subtitle: 'View your to-do list',
        icon: Icons.checklist_rounded,
        callback: () => _invokeOrNavigate(widget.onOpenTasks, AppRoutes.tasks, 'Tasks'),
      ),
    ];

    return GridView.builder(
      itemCount: defaults.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 2.15,
      ),
      itemBuilder: (context, index) {
        final action = defaults[index];

        return _buildQuickActionCard(
          context,
          title: action.title,
          subtitle: action.subtitle,
          icon: action.icon,
          onTap: action.callback,
        );
      },
    );
  }

  Widget _buildQuickActionCard(
      BuildContext context, {
        required String title,
        required String subtitle,
        required IconData icon,
        VoidCallback? onTap,
      }) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 13,
            vertical: 12,
          ),
          child: Row(
            children: [
              Container(
                width: 39,
                height: 39,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: colors.primary,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFromName(String name) {
    switch (name.toLowerCase().trim()) {
      case 'alarm':
      case 'alarm-clock':
        return Icons.alarm_rounded;
      case 'reminder':
      case 'notifications':
        return Icons.notifications_active_rounded;
      case 'note':
      case 'notes':
        return Icons.note_alt_rounded;
      case 'task':
      case 'tasks':
        return Icons.checklist_rounded;
      case 'call':
      case 'phone':
        return Icons.call_rounded;
      case 'message':
      case 'sms':
        return Icons.message_rounded;
      case 'whatsapp':
        return Icons.chat_rounded;
      case 'bluetooth':
        return Icons.bluetooth_rounded;
      case 'apps':
      case 'app':
        return Icons.apps_rounded;
      case 'routine':
      case 'routines':
        return Icons.auto_awesome_motion_rounded;
      case 'timer':
        return Icons.timer_rounded;
      case 'calendar':
        return Icons.calendar_month_rounded;
      case 'mic':
      case 'microphone':
        return Icons.mic_rounded;
      case 'settings':
        return Icons.settings_rounded;
      default:
        return Icons.flash_on_rounded;
    }
  }

  // ===========================================================================
  // UPCOMING EVENTS
  // ===========================================================================

  Widget _buildUpcomingSection(
      BuildContext context,
      DashboardProvider provider,
      ) {
    final hasAlarm = provider.hasUpcomingAlarm;
    final hasReminder = provider.hasUpcomingReminder;

    if (!hasAlarm && !hasReminder) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(
              Icons.event_available_rounded,
              size: 27,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Nothing scheduled yet',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Your upcoming alarms and reminders will appear here.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (hasAlarm)
          _buildUpcomingCard(
            context,
            title: 'Next alarm',
            subtitle: provider.nextAlarmLabel ?? 'Scheduled alarm',
            time: _formatEventDate(provider.nextAlarm!),
            remaining: provider.timeUntilNextAlarm ?? '',
            icon: Icons.alarm_rounded,
            color: const Color(0xFFE39A52),
            onTap: () => _invokeOrNavigate(widget.onOpenAlarms, AppRoutes.alarms, 'Alarms'),
          ),
        if (hasAlarm && hasReminder) const SizedBox(height: 10),
        if (hasReminder)
          _buildUpcomingCard(
            context,
            title: 'Next reminder',
            subtitle: provider.nextReminderLabel ?? 'Scheduled reminder',
            time: _formatEventDate(provider.nextReminder!),
            remaining: provider.timeUntilNextReminder ?? '',
            icon: Icons.notifications_active_rounded,
            color: const Color(0xFF4DAF9A),
            onTap: () => _invokeOrNavigate(widget.onOpenReminders, AppRoutes.reminders, 'Reminders'),
          ),
      ],
    );
  }

  Widget _buildUpcomingCard(
      BuildContext context, {
        required String title,
        required String subtitle,
        required String time,
        required String remaining,
        required IconData icon,
        required Color color,
        VoidCallback? onTap,
      }) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      time,
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 15,
                    color: Colors.grey,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    remaining,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatEventDate(DateTime date) {
    final now = DateTime.now();
    final isToday =
        date.year == now.year &&
            date.month == now.month &&
            date.day == now.day;

    final isTomorrow =
        date.year == now.add(const Duration(days: 1)).year &&
            date.month == now.add(const Duration(days: 1)).month &&
            date.day == now.add(const Duration(days: 1)).day;

    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    final time = '$hour:$minute $period';

    if (isToday) return 'Today · $time';
    if (isTomorrow) return 'Tomorrow · $time';

    return '${date.day}/${date.month}/${date.year} · $time';
  }

  // ===========================================================================
  // RECENT ACTIVITY
  // ===========================================================================

  Widget _buildActivityHeading(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _buildSectionHeading(
            context,
            title: 'Recent activity',
            subtitle: 'Your latest assistant activities',
          ),
        ),
        TextButton(
          onPressed: () => _invokeOrNavigate(
            widget.onOpenAllActivities,
            AppRoutes.activityHistory,
            'Activity history',
          ),
          child: const Text('See all'),
        ),
      ],
    );
  }

  Widget _buildRecentActivities(
      BuildContext context,
      DashboardProvider provider,
      ) {
    final activities = provider.getRecentActivities(limit: 5);

    if (activities.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Icon(
              Icons.history_rounded,
              size: 32,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 9),
            const Text(
              'No recent activity',
              style: TextStyle(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Your recent commands and actions will appear here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          for (int index = 0; index < activities.length; index++) ...[
            _buildActivityTile(
              context,
              activities[index],
            ),
            if (index != activities.length - 1)
              Divider(
                height: 1,
                indent: 65,
                endIndent: 15,
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.45),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildActivityTile(
      BuildContext context,
      DashboardActivity activity,
      ) {
    final colors = Theme.of(context).colorScheme;

    final icon = _activityIcon(activity.type);

    final statusColor = activity.isSuccessful
        ? const Color(0xFF43A987)
        : const Color(0xFFD66B6B);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 13,
      ),
      child: Row(
        children: [
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              icon,
              color: colors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activity.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (activity.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    activity.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  _formatActivityTime(activity.createdAt),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            activity.isSuccessful
                ? Icons.check_circle_rounded
                : Icons.error_rounded,
            color: statusColor,
            size: 18,
          ),
        ],
      ),
    );
  }

  IconData _activityIcon(DashboardActivityType type) {
    switch (type) {
      case DashboardActivityType.voiceCommand:
        return Icons.mic_rounded;
      case DashboardActivityType.appLaunch:
        return Icons.apps_rounded;
      case DashboardActivityType.alarm:
        return Icons.alarm_rounded;
      case DashboardActivityType.reminder:
        return Icons.notifications_rounded;
      case DashboardActivityType.note:
        return Icons.note_alt_rounded;
      case DashboardActivityType.call:
        return Icons.call_rounded;
      case DashboardActivityType.message:
        return Icons.message_rounded;
      case DashboardActivityType.routine:
        return Icons.auto_awesome_motion_rounded;
      case DashboardActivityType.deviceControl:
        return Icons.tune_rounded;
      case DashboardActivityType.other:
        return Icons.bolt_rounded;
    }
  }

  String _formatActivityTime(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.isNegative) {
      return 'Just now';
    }

    if (difference.inMinutes < 1) {
      return 'Just now';
    }

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes} min ago';
    }

    if (difference.inHours < 24 &&
        now.day == date.day &&
        now.month == date.month &&
        now.year == date.year) {
      return '${difference.inHours} hr ago';
    }

    if (now.year == date.year &&
        now.month == date.month &&
        now.day - date.day == 1) {
      return 'Yesterday';
    }

    return '${date.day}/${date.month}/${date.year}';
  }

  // ===========================================================================
  // CONNECTION STATUS
  // ===========================================================================

  Widget _buildConnectionFooter(
      BuildContext context,
      DashboardProvider provider,
      ) {
    final colors = Theme.of(context).colorScheme;

    final Color statusColor;
    final IconData statusIcon;
    final String statusText;

    switch (provider.connectionStatus) {
      case DashboardConnectionStatus.online:
        statusColor = const Color(0xFF43A987);
        statusIcon = Icons.cloud_done_rounded;
        statusText = 'Internet connection available';
        break;

      case DashboardConnectionStatus.offline:
        statusColor = const Color(0xFFE39A52);
        statusIcon = Icons.cloud_off_rounded;
        statusText = 'Offline mode · Local features available';
        break;

      case DashboardConnectionStatus.checking:
        statusColor = colors.onSurfaceVariant;
        statusIcon = Icons.sync_rounded;
        statusText = 'Checking connection...';
        break;

      case DashboardConnectionStatus.unknown:
        statusColor = colors.onSurfaceVariant;
        statusIcon = Icons.help_outline_rounded;
        statusText = 'Connection status unknown';
        break;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            statusIcon,
            color: statusColor,
            size: 17,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              statusText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // ERROR STATE
  // ===========================================================================

  Widget _buildInitialError(
      BuildContext context,
      DashboardProvider provider,
      ) {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 52,
              color: colors.error,
            ),
            const SizedBox(height: 16),
            Text(
              'Unable to load dashboard',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              provider.errorMessage ??
                  'Something went wrong. Please try again.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: provider.loadDashboard,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// INTERNAL DEFAULT ACTION MODEL
// =============================================================================

class _DefaultAction {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback? callback;

  const _DefaultAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.callback,
  });
}

