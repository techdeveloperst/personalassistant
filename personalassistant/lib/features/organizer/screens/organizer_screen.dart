
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routes/route_names.dart';
import '../providers/notes_provider.dart';
import '../providers/reminders_provider.dart';
import '../providers/alarms_provider.dart';

class OrganizerScreen extends StatefulWidget {
  const OrganizerScreen({super.key});

  @override
  State<OrganizerScreen> createState() => _OrganizerScreenState();
}

class _OrganizerScreenState extends State<OrganizerScreen> {
  static const Color _primary = Color(0xFF7254D8);
  static const Color _background = Color(0xFFF7F6FC);
  static const Color _dark = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);

  bool _initialized = false;
  bool _initializing = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initializeOrganizer();
      }
    });
  }

  Future<void> _initializeOrganizer() async {
    if (_initialized || _initializing || !mounted) return;

    _initializing = true;

    try {
      final notesProvider = context.read<NotesProvider>();
      final remindersProvider = context.read<RemindersProvider>();
      final alarmsProvider = context.read<AlarmsProvider>();

      await Future.wait([
        if (!notesProvider.isInitialized)
          notesProvider.initialize(),
        if (!remindersProvider.isInitialized)
          remindersProvider.initialize(),
        if (!alarmsProvider.isInitialized)
          alarmsProvider.initialize(),
      ]);

      _initialized = true;
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to load organizer data: $error');
      }
    } finally {
      _initializing = false;

      if (mounted) {
        setState(() {});
      }
    }
  }

  Future<void> _refreshOrganizer() async {
    try {
      final notesProvider = context.read<NotesProvider>();
      final remindersProvider = context.read<RemindersProvider>();
      final alarmsProvider = context.read<AlarmsProvider>();

      await Future.wait([
        notesProvider.refreshNotes(),
        remindersProvider.refreshReminders(),
        alarmsProvider.refreshAlarms(),
      ]);
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to refresh organizer data: $error');
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _openSection(String route) async {
    try {
      await Navigator.of(context).pushNamed(route);

      if (!mounted) return;

      await _refreshOrganizer();
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to open this section: $error');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer3<
        NotesProvider,
        RemindersProvider,
        AlarmsProvider>(
      builder: (
          context,
          notes,
          reminders,
          alarms,
          child,
          ) {
        final isLoading =
            notes.isLoading ||
                reminders.isLoading ||
                alarms.isLoading;

        final hasError =
            notes.hasError ||
                reminders.hasError ||
                alarms.hasError;

        return Scaffold(
          backgroundColor: _background,
          appBar: _buildAppBar(),
          body: SafeArea(
            child: RefreshIndicator(
              color: _primary,
              onRefresh: _refreshOrganizer,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  18,
                  12,
                  18,
                  30,
                ),
                children: [
                  _buildWelcomeCard(),
                  const SizedBox(height: 20),

                  _buildOverview(
                    notes: notes,
                    reminders: reminders,
                    alarms: alarms,
                  ),

                  const SizedBox(height: 25),

                  _buildSectionHeading(
                    title: 'Stay organised',
                    subtitle: 'Everything you need in one place',
                  ),

                  const SizedBox(height: 13),

                  _buildFeatureCard(
                    icon: Icons.sticky_note_2_rounded,
                    title: 'Notes',
                    subtitle:
                    'Save ideas, thoughts and important information.',
                    count: notes.activeCount,
                    countLabel: 'active notes',
                    color: const Color(0xFF7254D8),
                    lightColor: const Color(0xFFF0ECFF),
                    onTap: () => _openSection(RouteNames.notes),
                  ),

                  _buildFeatureCard(
                    icon: Icons.notifications_active_rounded,
                    title: 'Reminders',
                    subtitle:
                    'Never miss an important task or event.',
                    count: reminders.activeCount,
                    countLabel: 'active reminders',
                    color: const Color(0xFFE59A40),
                    lightColor: const Color(0xFFFFF4E7),
                    onTap: () =>
                        _openSection(RouteNames.reminders),
                  ),

                  _buildFeatureCard(
                    icon: Icons.alarm_rounded,
                    title: 'Alarms',
                    subtitle:
                    'Manage wake-up alarms and repeating schedules.',
                    count: alarms.activeCount,
                    countLabel: 'active alarms',
                    color: const Color(0xFF4E83D8),
                    lightColor: const Color(0xFFEDF3FF),
                    onTap: () => _openSection(RouteNames.alarms),
                  ),

                  const SizedBox(height: 23),

                  _buildSectionHeading(
                    title: 'Quick overview',
                    subtitle: 'Your organizer activity',
                  ),

                  const SizedBox(height: 13),

                  _buildActivityCard(
                    notes: notes,
                    reminders: reminders,
                    alarms: alarms,
                  ),

                  if (isLoading) ...[
                    const SizedBox(height: 18),
                    const LinearProgressIndicator(
                      color: _primary,
                      backgroundColor: Color(0xFFECE8FA),
                    ),
                  ],

                  if (hasError) ...[
                    const SizedBox(height: 18),
                    _buildErrorCard(
                      notes: notes,
                      reminders: reminders,
                      alarms: alarms,
                    ),
                  ],

                  const SizedBox(height: 15),

                  _buildTipCard(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------
  // APP BAR
  // ------------------------------------------------------------

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: _background,
      elevation: 0,
      centerTitle: false,
      titleSpacing: 20,
      title: const Text(
        'Organizer',
        style: TextStyle(
          color: _dark,
          fontSize: 21,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _refreshOrganizer,
          icon: const Icon(
            Icons.refresh_rounded,
            color: _dark,
          ),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  // ------------------------------------------------------------
  // WELCOME CARD
  // ------------------------------------------------------------

  Widget _buildWelcomeCard() {
    final hour = DateTime.now().hour;

    final greeting = hour < 12
        ? 'Good morning!'
        : hour < 17
        ? 'Good afternoon!'
        : 'Good evening!';

    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF7659DA),
            Color(0xFF9B83ED),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Let Kutty organise your day.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your notes, reminders and alarms are all here.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 65,
            height: 65,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.17),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              color: Colors.white,
              size: 38,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // OVERVIEW
  // ------------------------------------------------------------

  Widget _buildOverview({
    required NotesProvider notes,
    required RemindersProvider reminders,
    required AlarmsProvider alarms,
  }) {
    final total =
        notes.totalNotes +
            reminders.totalReminders +
            alarms.totalAlarms;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFECEAF3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your organizer overview',
            style: TextStyle(
              color: _dark,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '$total saved items in your organizer',
            style: const TextStyle(
              color: _muted,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 19),
          Row(
            children: [
              _overviewItem(
                icon: Icons.sticky_note_2_outlined,
                value: '${notes.totalNotes}',
                label: 'Notes',
                color: const Color(0xFF7254D8),
              ),
              _verticalDivider(),
              _overviewItem(
                icon: Icons.notifications_active_outlined,
                value: '${reminders.totalReminders}',
                label: 'Reminders',
                color: const Color(0xFFE59A40),
              ),
              _verticalDivider(),
              _overviewItem(
                icon: Icons.alarm_outlined,
                value: '${alarms.totalAlarms}',
                label: 'Alarms',
                color: const Color(0xFF4E83D8),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _overviewItem({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 23),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              color: _dark,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: _muted,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _verticalDivider() {
    return Container(
      width: 1,
      height: 54,
      color: const Color(0xFFECEAF3),
    );
  }

  // ------------------------------------------------------------
  // SECTION HEADING
  // ------------------------------------------------------------

  Widget _buildSectionHeading({
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: _dark,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            color: _muted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // FEATURE CARDS
  // ------------------------------------------------------------

  Widget _buildFeatureCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required int count,
    required String countLabel,
    required Color color,
    required Color lightColor,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              border: Border.all(
                color: const Color(0xFFECEAF3),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 53,
                  height: 53,
                  decoration: BoxDecoration(
                    color: lightColor,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    icon,
                    color: color,
                    size: 27,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: _dark,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$count $countLabel',
                        style: TextStyle(
                          color: color,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: color,
                  size: 17,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // ACTIVITY CARD
  // ------------------------------------------------------------

  Widget _buildActivityCard({
    required NotesProvider notes,
    required RemindersProvider reminders,
    required AlarmsProvider alarms,
  }) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: const Color(0xFFECEAF3),
        ),
      ),
      child: Column(
        children: [
          _activityRow(
            icon: Icons.push_pin_rounded,
            title: 'Pinned notes',
            value: '${notes.pinnedCount}',
            color: const Color(0xFF7254D8),
          ),
          _activityDivider(),
          _activityRow(
            icon: Icons.favorite_rounded,
            title: 'Favourite notes',
            value: '${notes.favoriteCount}',
            color: Colors.pink,
          ),
          _activityDivider(),
          _activityRow(
            icon: Icons.archive_rounded,
            title: 'Archived notes',
            value: '${notes.archivedCount}',
            color: const Color(0xFF8290A5),
          ),
          _activityDivider(),
          _activityRow(
            icon: Icons.today_rounded,
            title: 'Reminders today',
            value: '${reminders.todayCount}',
            color: const Color(0xFFE59A40),
          ),
          _activityDivider(),
          _activityRow(
            icon: Icons.warning_amber_rounded,
            title: 'Overdue reminders',
            value: '${reminders.overdueCount}',
            color: Colors.redAccent,
          ),
          _activityDivider(),
          _activityRow(
            icon: Icons.repeat_rounded,
            title: 'Repeating alarms',
            value: '${alarms.repeatingCount}',
            color: const Color(0xFF4E83D8),
          ),
        ],
      ),
    );
  }

  Widget _activityRow({
    required IconData icon,
    required String title,
    required String value,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 33,
            height: 33,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              color: color,
              size: 17,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: _dark,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: _dark,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _activityDivider() {
    return const Divider(
      height: 1,
      color: Color(0xFFF0EEF5),
    );
  }

  // ------------------------------------------------------------
  // ERROR CARD
  // ------------------------------------------------------------

  Widget _buildErrorCard({
    required NotesProvider notes,
    required RemindersProvider reminders,
    required AlarmsProvider alarms,
  }) {
    final errors = [
      notes.errorMessage,
      reminders.errorMessage,
      alarms.errorMessage,
    ].whereType<String>().toList();

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: Colors.redAccent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Some organizer data could not be loaded.',
                  style: TextStyle(
                    color: _dark,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (errors.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    errors.join('\n'),
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                    ),
                  ),
                ],
                TextButton(
                  onPressed: _refreshOrganizer,
                  child: const Text(
                    'Try again',
                    style: TextStyle(color: _primary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // TIP CARD
  // ------------------------------------------------------------

  Widget _buildTipCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEFEAFF),
        borderRadius: BorderRadius.circular(17),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lightbulb_outline_rounded,
            color: _primary,
            size: 22,
          ),
          SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'A little tip from Kutty',
                  style: TextStyle(
                    color: _dark,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Pin important notes, schedule reminders for your tasks, and use repeating alarms to build a consistent routine.',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
