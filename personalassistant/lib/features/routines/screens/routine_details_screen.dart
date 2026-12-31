import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/database/app_database.dart';
import '../../../data/repositories/routines_repository.dart';
import '../providers/routines_provider.dart';

class RoutineDetailsScreen extends StatefulWidget {
  const RoutineDetailsScreen({
    super.key,
    required this.routineId,
  });

  final int routineId;

  @override
  State<RoutineDetailsScreen> createState() =>
      _RoutineDetailsScreenState();
}

class _RoutineDetailsScreenState extends State<RoutineDetailsScreen> {
  RoutineWithActions? _details;

  bool _isLoading = true;
  bool _isActionInProgress = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDetails();
    });
  }

  // ---------------------------------------------------------------------------
  // Load routine and actions
  // ---------------------------------------------------------------------------

  Future<void> _loadDetails() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final provider = context.read<RoutinesProvider>();

      final details = await provider.getRoutineWithActions(
        widget.routineId,
      );

      if (!mounted) return;

      if (details == null) {
        setState(() {
          _details = null;
          _errorMessage =
          'This routine could not be found. It may have been deleted.';
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _details = details;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Unable to load routine details.';
        _isLoading = false;
      });

      debugPrint('RoutineDetailsScreen._loadDetails: $error');
    }
  }

  // ---------------------------------------------------------------------------
  // Enable / disable
  // ---------------------------------------------------------------------------

  Future<void> _toggleEnabled() async {
    final routine = _details?.routine;
    if (routine == null || _isActionInProgress) return;

    final newValue = !routine.isEnabled;

    final confirmed = await _confirm(
      title: newValue ? 'Enable routine?' : 'Disable routine?',
      message: newValue
          ? 'This routine will be available for its configured activation methods.'
          : 'This routine will no longer be available for activation.',
      confirmText: newValue ? 'Enable' : 'Disable',
      destructive: !newValue,
    );

    if (!confirmed || !mounted) return;

    await _performOperation(
          () => context.read<RoutinesProvider>().setRoutineEnabled(
        routineId: routine.id,
        enabled: newValue,
      ),
      successMessage:
      newValue ? 'Routine enabled.' : 'Routine disabled.',
    );
  }

  // ---------------------------------------------------------------------------
  // Pin
  // ---------------------------------------------------------------------------

  Future<void> _togglePinned() async {
    final routine = _details?.routine;
    if (routine == null || _isActionInProgress) return;

    final newValue = !routine.isPinned;

    await _performOperation(
          () => context.read<RoutinesProvider>().setPinned(
        routineId: routine.id,
        pinned: newValue,
      ),
      successMessage:
      newValue ? 'Routine pinned.' : 'Routine unpinned.',
    );
  }

  // ---------------------------------------------------------------------------
  // Favourite
  // ---------------------------------------------------------------------------

  Future<void> _toggleFavourite() async {
    final routine = _details?.routine;
    if (routine == null || _isActionInProgress) return;

    final newValue = !routine.isFavourite;

    await _performOperation(
          () => context.read<RoutinesProvider>().setFavourite(
        routineId: routine.id,
        favourite: newValue,
      ),
      successMessage: newValue
          ? 'Added to favourites.'
          : 'Removed from favourites.',
    );
  }

  // ---------------------------------------------------------------------------
  // Delete
  // ---------------------------------------------------------------------------

  Future<void> _deleteRoutine() async {
    final routine = _details?.routine;
    if (routine == null || _isActionInProgress) return;

    final confirmed = await _confirm(
      title: 'Delete routine?',
      message:
      'This routine and its actions will be moved to the deleted state. '
          'Its external scheduled task must also be cancelled by the scheduler.',
      confirmText: 'Delete',
      destructive: true,
    );

    if (!confirmed || !mounted) return;

    setState(() => _isActionInProgress = true);

    try {
      final result = await context
          .read<RoutinesProvider>()
          .deleteRoutine(routine.id);

      if (!mounted) return;

      if (result.isSuccess) {
        _showMessage(result.message ?? 'Routine deleted.');
        Navigator.of(context).pop(true);
      } else {
        _showMessage(
          result.message ?? 'Unable to delete routine.',
          isError: true,
        );
      }
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        'Unable to delete routine.',
        isError: true,
      );

      debugPrint('RoutineDetailsScreen._deleteRoutine: $error');
    } finally {
      if (mounted) {
        setState(() => _isActionInProgress = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Common repository operation
  // ---------------------------------------------------------------------------

  Future<void> _performOperation<T>(
      Future<RoutinesRepositoryResult<T>> Function() operation, {
        required String successMessage,
      }) async {
    if (_isActionInProgress) return;

    setState(() => _isActionInProgress = true);

    try {
      final result = await operation();

      if (!mounted) return;

      if (result.isSuccess) {
        _showMessage(result.message ?? successMessage);
        await _loadDetails();
      } else {
        _showMessage(
          result.message ?? 'The operation could not be completed.',
          isError: true,
        );
      }
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        'Something went wrong. Please try again.',
        isError: true,
      );

      debugPrint('RoutineDetailsScreen._performOperation: $error');
    } finally {
      if (mounted) {
        setState(() => _isActionInProgress = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Confirmation
  // ---------------------------------------------------------------------------

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmText,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          content: Text(
            message,
            style: const TextStyle(
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor:
                destructive ? AppColors.error : AppColors.primary,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(confirmText),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

  // ---------------------------------------------------------------------------
  // Snackbar
  // ---------------------------------------------------------------------------

  void _showMessage(
      String message, {
        bool isError = false,
      }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
          isError ? AppColors.error : AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // Main UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBackground,
        elevation: 0,
        title: const Text(
          'Routine Details',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: const IconThemeData(
          color: AppColors.textPrimary,
        ),
        actions: [
          if (_details != null)
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'pin':
                    _togglePinned();
                    break;
                  case 'favorite':
                    _toggleFavourite();
                    break;
                  case 'delete':
                    _deleteRoutine();
                    break;
                }
              },
              itemBuilder: (context) {
                final routine = _details!.routine;

                return [
                  PopupMenuItem(
                    value: 'pin',
                    child: _menuItem(
                      routine.isPinned
                          ? Icons.push_pin_outlined
                          : Icons.push_pin_rounded,
                      routine.isPinned ? 'Unpin routine' : 'Pin routine',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'favorite',
                    child: _menuItem(
                      routine.isFavourite
                          ? Icons.favorite
                          : Icons.favorite_border,
                      routine.isFavourite
                          ? 'Remove favourite'
                          : 'Add to favourites',
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'delete',
                    child: _menuItem(
                      Icons.delete_outline_rounded,
                      'Delete routine',
                      color: AppColors.error,
                    ),
                  ),
                ];
              },
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppColors.primary,
        ),
      );
    }

    if (_errorMessage != null || _details == null) {
      return _buildError();
    }

    final routine = _details!.routine;
    final actions = _details!.actions;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadDetails,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        children: [
          _buildHeader(routine),
          const SizedBox(height: 16),
          _buildQuickActions(routine),
          const SizedBox(height: 16),
          _buildOverview(routine, actions),
          const SizedBox(height: 16),
          _buildActivation(routine),
          const SizedBox(height: 16),
          if (routine.isScheduled ||
              routine.allowScheduledActivation) ...[
            _buildSchedule(routine),
            const SizedBox(height: 16),
          ],
          _buildExecutionSettings(routine),
          const SizedBox(height: 16),
          _buildActions(actions),
          const SizedBox(height: 16),
          _buildVoiceMessages(routine),
          const SizedBox(height: 16),
          _buildExecutionHistory(routine),
          const SizedBox(height: 16),
          _buildMetadata(routine),
          const SizedBox(height: 24),
          _buildBottomControls(routine),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Header
  // ---------------------------------------------------------------------------

  Widget _buildHeader(Routine routine) {
    final color = _routineColor(routine.colorHex);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color,
            Color.lerp(color, AppColors.secondary, 0.35)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 58,
                width: 58,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(
                  _routineIcon(routine.iconKey),
                  color: Colors.white,
                  size: 29,
                ),
              ),
              const Spacer(),
              _statusBadge(routine),
            ],
          ),
          const SizedBox(height: 19),
          Text(
            routine.name,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 22,
            ),
          ),
          if (routine.description != null &&
              routine.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              routine.description!,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 15),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _headerChip(
                Icons.category_outlined,
                _capitalize(routine.category),
              ),
              _headerChip(
                Icons.bolt_rounded,
                '${_details!.actions.length} actions',
              ),
              if (routine.isPinned)
                _headerChip(Icons.push_pin_rounded, 'Pinned'),
              if (routine.isFavourite)
                _headerChip(Icons.favorite_rounded, 'Favourite'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(Routine routine) {
    final status = routine.executionStatus;

    final label = _executionStatusLabel(status);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.19),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _headerChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Quick actions
  // ---------------------------------------------------------------------------

  Widget _buildQuickActions(Routine routine) {
    return Row(
      children: [
        Expanded(
          child: _quickAction(
            icon: routine.isEnabled
                ? Icons.pause_circle_outline_rounded
                : Icons.play_circle_outline_rounded,
            label: routine.isEnabled ? 'Disable' : 'Enable',
            color: routine.isEnabled
                ? AppColors.warning
                : AppColors.success,
            onTap: _isActionInProgress ? null : _toggleEnabled,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _quickAction(
            icon: routine.isPinned
                ? Icons.push_pin_rounded
                : Icons.push_pin_outlined,
            label: routine.isPinned ? 'Unpin' : 'Pin',
            color: AppColors.primary,
            onTap: _isActionInProgress ? null : _togglePinned,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _quickAction(
            icon: routine.isFavourite
                ? Icons.favorite
                : Icons.favorite_border_rounded,
            label: routine.isFavourite ? 'Saved' : 'Favourite',
            color: AppColors.error,
            onTap: _isActionInProgress ? null : _toggleFavourite,
          ),
        ),
      ],
    );
  }

  Widget _quickAction({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 7,
            vertical: 13,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Overview
  // ---------------------------------------------------------------------------

  Widget _buildOverview(
      Routine routine,
      List<RoutineAction> actions,
      ) {
    final enabledActions = actions
        .where((action) =>
    action.isEnabled && action.deletedAt == null)
        .length;

    final failedActions = actions
        .where((action) =>
    action.lastExecutionStatus == RoutineActionStatus.failed)
        .length;

    return _section(
      title: 'Overview',
      subtitle: 'Routine summary and activity.',
      icon: Icons.dashboard_outlined,
      children: [
        Row(
          children: [
            Expanded(
              child: _statCard(
                'Total actions',
                '${actions.length}',
                Icons.list_alt_rounded,
                AppColors.primary,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _statCard(
                'Enabled',
                '$enabledActions',
                Icons.check_circle_outline_rounded,
                AppColors.success,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _statCard(
                'Failed',
                '$failedActions',
                Icons.error_outline_rounded,
                AppColors.error,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _infoRow(
          Icons.play_circle_outline_rounded,
          'Execution status',
          _executionStatusLabel(routine.executionStatus),
        ),
        _infoRow(
          Icons.repeat_rounded,
          'Execution mode',
          _capitalize(routine.executionMode),
        ),
        _infoRow(
          Icons.error_outline_rounded,
          'Failure policy',
          _failurePolicyLabel(routine.failurePolicy),
        ),
        _infoRow(
          Icons.source_outlined,
          'Created through',
          _capitalize(routine.source),
        ),
      ],
    );
  }

  Widget _statCard(
      String label,
      String value,
      IconData icon,
      Color color,
      ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: AppColors.inputBackground,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 7),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Activation
  // ---------------------------------------------------------------------------

  Widget _buildActivation(Routine routine) {
    return _section(
      title: 'Activation methods',
      subtitle: 'Ways this routine can be started.',
      icon: Icons.touch_app_outlined,
      children: [
        _activationTile(
          icon: Icons.touch_app_rounded,
          title: 'Manual activation',
          subtitle: 'Start from the routines screen.',
          enabled: routine.allowManualActivation,
        ),
        _activationTile(
          icon: Icons.mic_none_rounded,
          title: 'Voice activation',
          subtitle: routine.activationPhrase?.isNotEmpty == true
              ? '"${routine.activationPhrase}"'
              : 'No activation phrase configured.',
          enabled: routine.allowVoiceActivation,
        ),
        _activationTile(
          icon: Icons.schedule_rounded,
          title: 'Scheduled activation',
          subtitle: routine.isScheduled
              ? 'Schedule is enabled'
              : 'No active schedule',
          enabled: routine.allowScheduledActivation,
        ),
      ],
    );
  }

  Widget _activationTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool enabled,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        children: [
          _leadingIcon(icon),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          _enabledBadge(enabled),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Schedule
  // ---------------------------------------------------------------------------

  Widget _buildSchedule(Routine routine) {
    return _section(
      title: 'Schedule',
      subtitle: 'Saved schedule configuration.',
      icon: Icons.calendar_month_outlined,
      children: [
        _infoRow(
          Icons.event_available_outlined,
          'Scheduled at',
          routine.scheduledAt == null
              ? 'Not set'
              : _formatDateTime(routine.scheduledAt!),
        ),
        _infoRow(
          Icons.repeat_rounded,
          'Repeat',
          _capitalize(routine.recurrenceType),
        ),
        _infoRow(
          Icons.event_busy_outlined,
          'Repeat ends',
          routine.recurrenceEndsAt == null
              ? 'No end date'
              : _formatDateTime(routine.recurrenceEndsAt!),
        ),
        _infoRow(
          Icons.public_rounded,
          'Timezone',
          routine.timezoneId?.isNotEmpty == true
              ? routine.timezoneId!
              : 'Device timezone',
        ),
        _infoRow(
          Icons.schedule_outlined,
          'Last scheduled',
          routine.lastScheduledAt == null
              ? 'Not scheduled yet'
              : _formatDateTime(routine.lastScheduledAt!),
        ),
        _infoRow(
          Icons.tag_rounded,
          'Schedule reference',
          routine.scheduleReference?.isNotEmpty == true
              ? routine.scheduleReference!
              : 'Not assigned',
        ),
        if (routine.recurrenceConfigJson.isNotEmpty &&
            routine.recurrenceConfigJson != '{}') ...[
          const Divider(color: AppColors.divider, height: 20),
          const Text(
            'Recurrence configuration',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 7),
          SelectableText(
            routine.recurrenceConfigJson,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Execution settings
  // ---------------------------------------------------------------------------

  Widget _buildExecutionSettings(Routine routine) {
    return _section(
      title: 'Execution settings',
      subtitle: 'Security and execution preferences.',
      icon: Icons.settings_suggest_outlined,
      children: [
        _settingRow(
          'Routine confirmation',
          'Ask before starting the routine.',
          routine.requiresConfirmation,
        ),
        _settingRow(
          'Unlocked device',
          'Require the device to be unlocked.',
          routine.requiresUnlockedDevice,
        ),
        _settingRow(
          'Speak before execution',
          'Kutty announces the routine start.',
          routine.speakBeforeExecution,
        ),
        _settingRow(
          'Speak after execution',
          'Kutty announces successful completion.',
          routine.speakAfterExecution,
        ),
        _settingRow(
          'Notifications',
          'Show routine execution notifications.',
          routine.notificationsEnabled,
        ),
        _settingRow(
          'Contains sensitive actions',
          'At least one action has additional security requirements.',
          routine.containsSensitiveActions,
        ),
      ],
    );
  }

  Widget _settingRow(
      String title,
      String subtitle,
      bool enabled,
      ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        children: [
          _leadingIcon(
            enabled
                ? Icons.check_circle_outline_rounded
                : Icons.remove_circle_outline_rounded,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          _enabledBadge(enabled),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Widget _buildActions(List<RoutineAction> actions) {
    final visibleActions = actions
        .where((action) => action.deletedAt == null)
        .toList()
      ..sort((a, b) => a.actionOrder.compareTo(b.actionOrder));

    return _section(
      title: 'Routine actions',
      subtitle: 'Actions are displayed in their saved execution order.',
      icon: Icons.account_tree_outlined,
      trailing: Text(
        '${visibleActions.length}',
        style: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
      children: [
        if (visibleActions.isEmpty)
          const _EmptyContent(
            icon: Icons.playlist_add_rounded,
            title: 'No actions added',
            subtitle: 'This routine does not contain any actions yet.',
          )
        else
          ...List.generate(visibleActions.length, (index) {
            final action = visibleActions[index];

            return _actionTile(
              action: action,
              isLast: index == visibleActions.length - 1,
            );
          }),
      ],
    );
  }

  Widget _actionTile({
    required RoutineAction action,
    required bool isLast,
  }) {
    final statusColor = _actionStatusColor(
      action.lastExecutionStatus,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.lavenderBackground,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(
                  child: Text(
                    '${action.actionOrder + 1}',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              if (!isLast)
                Container(
                  width: 2,
                  height: 52,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  color: AppColors.border,
                ),
            ],
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.inputBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderLight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          action.actionName,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      _enabledBadge(action.isEnabled),
                    ],
                  ),
                  if (action.description?.isNotEmpty == true) ...[
                    const SizedBox(height: 5),
                    Text(
                      action.description!,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _smallTag(action.category),
                      if (action.isOptional)
                        _smallTag('Optional'),
                      if (action.requiresConfirmation)
                        _smallTag('Confirmation'),
                      if (action.requiresUnlockedDevice)
                        _smallTag('Unlock required'),
                    ],
                  ),
                  const Divider(
                    height: 19,
                    color: AppColors.divider,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _tinyInfo(
                          Icons.timer_outlined,
                          '${action.delayBeforeMs} ms delay',
                        ),
                      ),
                      Expanded(
                        child: _tinyInfo(
                          Icons.hourglass_bottom_rounded,
                          '${action.timeoutMilliseconds} ms timeout',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Last status: ${_actionStatusLabel(action.lastExecutionStatus)}',
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (action.lastExecutedAt != null) ...[
                    const SizedBox(height: 5),
                    _tinyInfo(
                      Icons.history_rounded,
                      _formatDateTime(action.lastExecutedAt!),
                    ),
                  ],
                  if (action.lastExecutionErrorCode?.isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Error code: ${action.lastExecutionErrorCode}',
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Voice messages
  // ---------------------------------------------------------------------------

  Widget _buildVoiceMessages(Routine routine) {
    return _section(
      title: 'Kutty voice messages',
      subtitle: 'Configured spoken messages.',
      icon: Icons.record_voice_over_outlined,
      children: [
        _messageCard(
          title: 'Before execution',
          enabled: routine.speakBeforeExecution,
          message: routine.startMessage,
          icon: Icons.volume_up_outlined,
        ),
        const SizedBox(height: 10),
        _messageCard(
          title: 'After execution',
          enabled: routine.speakAfterExecution,
          message: routine.completionMessage,
          icon: Icons.campaign_outlined,
        ),
      ],
    );
  }

  Widget _messageCard({
    required String title,
    required bool enabled,
    required String? message,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.inputBackground,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _leadingIcon(icon),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  enabled
                      ? (message?.trim().isNotEmpty == true
                      ? message!
                      : 'No message configured.')
                      : 'Disabled',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          _enabledBadge(enabled),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Execution history
  // ---------------------------------------------------------------------------

  Widget _buildExecutionHistory(Routine routine) {
    return _section(
      title: 'Execution history',
      subtitle: 'Latest saved execution information.',
      icon: Icons.history_rounded,
      children: [
        _infoRow(
          Icons.numbers_rounded,
          'Total executions',
          '${routine.executionCount}',
        ),
        _infoRow(
          Icons.play_arrow_rounded,
          'Last executed',
          routine.lastExecutedAt == null
              ? 'Never executed'
              : _formatDateTime(routine.lastExecutedAt!),
        ),
        _infoRow(
          Icons.check_circle_outline_rounded,
          'Last completed',
          routine.lastCompletedAt == null
              ? 'Not available'
              : _formatDateTime(routine.lastCompletedAt!),
        ),
        if (routine.lastExecutionErrorCode?.isNotEmpty == true)
          _infoRow(
            Icons.error_outline_rounded,
            'Last error code',
            routine.lastExecutionErrorCode!,
            valueColor: AppColors.error,
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Metadata
  // ---------------------------------------------------------------------------

  Widget _buildMetadata(Routine routine) {
    return _section(
      title: 'Routine information',
      subtitle: 'Local database information.',
      icon: Icons.info_outline_rounded,
      children: [
        _infoRow(
          Icons.fingerprint_rounded,
          'Routine ID',
          '${routine.id}',
        ),
        _infoRow(
          Icons.calendar_today_outlined,
          'Created',
          _formatDateTime(routine.createdAt),
        ),
        _infoRow(
          Icons.update_rounded,
          'Last updated',
          _formatDateTime(routine.updatedAt),
        ),
        if (routine.deletedAt != null)
          _infoRow(
            Icons.delete_outline_rounded,
            'Deleted',
            _formatDateTime(routine.deletedAt!),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom controls
  // ---------------------------------------------------------------------------

  Widget _buildBottomControls(Routine routine) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: _isActionInProgress ? null : _toggleEnabled,
            icon: Icon(
              routine.isEnabled
                  ? Icons.pause_circle_outline_rounded
                  : Icons.play_circle_outline_rounded,
            ),
            label: Text(
              routine.isEnabled
                  ? 'Disable routine'
                  : 'Enable routine',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: routine.isEnabled
                  ? AppColors.warning
                  : AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed:
            _isActionInProgress ? null : _deleteRoutine,
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete routine'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.error,
              side: const BorderSide(color: AppColors.error),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),
        ),
        if (_isActionInProgress) ...[
          const SizedBox(height: 14),
          const LinearProgressIndicator(
            color: AppColors.primary,
            backgroundColor: AppColors.lavenderBackground,
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Shared components
  // ---------------------------------------------------------------------------

  Widget _section({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Widget> children,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 38,
                width: 38,
                decoration: BoxDecoration(
                  color: AppColors.lavenderBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 17),
          ...children,
        ],
      ),
    );
  }

  Widget _infoRow(
      IconData icon,
      String label,
      String value, {
        Color? valueColor,
      }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: AppColors.textTertiary,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: valueColor ?? AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _leadingIcon(IconData icon) {
    return Container(
      height: 34,
      width: 34,
      decoration: BoxDecoration(
        color: AppColors.lavenderBackground,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        icon,
        color: AppColors.primary,
        size: 18,
      ),
    );
  }

  Widget _enabledBadge(bool enabled) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: enabled
            ? AppColors.successLight
            : AppColors.inputBackground,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        enabled ? 'Enabled' : 'Disabled',
        style: TextStyle(
          color: enabled
              ? AppColors.successDark
              : AppColors.textSecondary,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _smallTag(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: AppColors.blueBackground,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.secondaryDark,
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _tinyInfo(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 12,
          color: AppColors.textTertiary,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 9,
            ),
          ),
        ),
      ],
    );
  }

  Widget _menuItem(
      IconData icon,
      String title, {
        Color color = AppColors.textPrimary,
      }) {
    return Row(
      children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(width: 11),
        Text(
          title,
          style: TextStyle(color: color),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Formatting
  // ---------------------------------------------------------------------------

  String _capitalize(String value) {
    if (value.isEmpty) return value;

    return value
        .split('_')
        .map(
          (part) => part.isEmpty
          ? part
          : '${part[0].toUpperCase()}${part.substring(1)}',
    )
        .join(' ');
  }

  /// Formats database timestamps safely.
  ///
  /// The Drift database stores these timestamps as Unix milliseconds (int),
  /// while some model properties may already be DateTime values.
  String _formatDateTime(dynamic value) {
    DateTime? dateTime;

    if (value is DateTime) {
      dateTime = value;
    } else if (value is int) {
      dateTime = DateTime.fromMillisecondsSinceEpoch(value).toLocal();
    } else if (value is num) {
      dateTime = DateTime.fromMillisecondsSinceEpoch(value.toInt()).toLocal();
    } else if (value is String) {
      final numericValue = int.tryParse(value);
      if (numericValue != null) {
        dateTime =
            DateTime.fromMillisecondsSinceEpoch(numericValue).toLocal();
      } else {
        dateTime = DateTime.tryParse(value)?.toLocal();
      }
    }

    if (dateTime == null) return 'Not available';

    final date = MaterialLocalizations.of(context)
        .formatMediumDate(dateTime);

    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(dateTime));

    return '$date • $time';
  }

  String _executionStatusLabel(String status) {
    switch (status) {
      case RoutineStatus.idle:
        return 'Not executed';
      case RoutineStatus.scheduled:
        return 'Scheduled';
      case RoutineStatus.running:
        return 'Running';
      case RoutineStatus.completed:
        return 'Completed';
      case RoutineStatus.failed:
        return 'Failed';
      case RoutineStatus.cancelled:
        return 'Cancelled';
      default:
        return _capitalize(status);
    }
  }

  String _actionStatusLabel(String status) {
    switch (status) {
      case RoutineActionStatus.pending:
        return 'Pending';
      case RoutineActionStatus.running:
        return 'Running';
      case RoutineActionStatus.completed:
        return 'Completed';
      case RoutineActionStatus.failed:
        return 'Failed';
      case RoutineActionStatus.skipped:
        return 'Skipped';
      case RoutineActionStatus.cancelled:
        return 'Cancelled';
      default:
        return _capitalize(status);
    }
  }

  String _failurePolicyLabel(String value) {
    switch (value) {
      case RoutineFailurePolicy.stop:
        return 'Stop routine';
      case RoutineFailurePolicy.continueRemaining:
        return 'Continue remaining actions';
      case RoutineFailurePolicy.askUser:
        return 'Ask user';
      default:
        return _capitalize(value);
    }
  }

  Color _actionStatusColor(String status) {
    switch (status) {
      case RoutineActionStatus.completed:
        return AppColors.success;
      case RoutineActionStatus.failed:
        return AppColors.error;
      case RoutineActionStatus.running:
        return AppColors.info;
      case RoutineActionStatus.cancelled:
        return AppColors.textSecondary;
      case RoutineActionStatus.skipped:
        return AppColors.warning;
      default:
        return AppColors.textTertiary;
    }
  }

  Color _routineColor(String? hex) {
    if (hex == null || hex.trim().isEmpty) {
      return AppColors.primary;
    }

    var value = hex.trim().replaceFirst('#', '');

    if (value.length == 6) {
      value = 'FF$value';
    }

    final parsed = int.tryParse(value, radix: 16);

    if (parsed == null) {
      return AppColors.primary;
    }

    return Color(parsed);
  }

  IconData _routineIcon(String? key) {
    switch (key) {
      case 'sunrise':
        return Icons.wb_twilight_rounded;
      case 'moon':
        return Icons.nightlight_round;
      case 'book':
        return Icons.menu_book_rounded;
      case 'briefcase':
        return Icons.work_outline_rounded;
      case 'heart':
        return Icons.favorite_border_rounded;
      case 'shopping':
        return Icons.shopping_bag_outlined;
      case 'coffee':
        return Icons.coffee_rounded;
      case 'home':
        return Icons.home_outlined;
      case 'calendar':
        return Icons.calendar_month_outlined;
      default:
        return Icons.auto_awesome_rounded;
    }
  }

  // ---------------------------------------------------------------------------
  // Error state
  // ---------------------------------------------------------------------------

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 52,
              color: AppColors.error,
            ),
            const SizedBox(height: 14),
            const Text(
              'Unable to load routine',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              _errorMessage ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _loadDetails,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyContent extends StatelessWidget {
  const _EmptyContent({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          Icon(
            icon,
            size: 35,
            color: AppColors.textTertiary,
          ),
          const SizedBox(height: 9),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
