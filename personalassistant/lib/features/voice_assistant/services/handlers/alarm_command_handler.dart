import '../../../organizer/models/alarm_model.dart';
import '../../../organizer/services/alarm_service.dart';
import '../command_execution_service.dart';

/// Stores an alarm locally and asks Android AlarmManager to schedule it.
/// A successful result is returned only when both operations succeed.
class AlarmCommandHandler implements CommandActionHandler {
  AlarmCommandHandler({required AlarmService alarmService})
      : _alarms = alarmService;
  final AlarmService _alarms;

  @override
  Future<CommandExecutionResult> execute(CommandExecutionContext context) async {
    final now = DateTime.now();
    final title = (context.arguments['title'] ?? 'Alarm').toString().trim();
    final rawTime = context.arguments['scheduledAt'] ??
        context.arguments['scheduled_at'] ??
        context.arguments['time'];
    final scheduledAt = rawTime is DateTime
        ? rawTime
        : DateTime.tryParse(rawTime?.toString() ?? '');
    if (scheduledAt == null || !scheduledAt.isAfter(now)) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'Please provide a future alarm date and time.',
        actionId: context.actionId,
        errorCode: 'INVALID_ALARM_TIME',
      );
    }
    final id = 'alarm_${context.executionId}';
    final alarm = AlarmModel(
      id: id,
      userId: context.userId.toString(),
      title: title.isEmpty ? 'Alarm' : title,
      scheduledAt: scheduledAt,
      createdAt: now,
      updatedAt: now,
    );
    try {
      await _alarms.insertAlarm(alarm);
      final native = await context.nativeBridge.scheduleAlarm(
        alarmId: _stableId(id),
        triggerAtMillis: scheduledAt.millisecondsSinceEpoch,
        title: alarm.title,
        message: (context.arguments['description'] ?? '').toString(),
      );
      if (!native.isSuccess) {
        await _alarms.deleteAlarm(userId: alarm.userId, alarmId: alarm.id);
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.actionUnsupported,
          message: native.message ??
              'The alarm was not scheduled by Android. No alarm was saved.',
          actionId: context.actionId,
          errorCode: native.errorCode ?? 'ANDROID_ALARM_SCHEDULING_FAILED',
        );
      }
      return CommandExecutionResult.success(
        actionId: context.actionId,
        executionId: context.executionId,
        message: 'Alarm scheduled for ${scheduledAt.toLocal()}.',
        data: {'alarmId': id, 'scheduledAt': scheduledAt.toIso8601String()},
      );
    } catch (e) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: 'Unable to save or schedule the alarm: $e',
        actionId: context.actionId,
        errorCode: 'ALARM_CREATE_FAILED',
      );
    }
  }

  int _stableId(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }
}
