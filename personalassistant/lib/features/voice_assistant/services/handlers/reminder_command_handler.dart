import '../../../organizer/models/reminder_model.dart';
import '../../../organizer/services/reminders_service.dart';
import '../command_execution_service.dart';

/// Stores a reminder locally and registers its Android scheduled notification.
class ReminderCommandHandler implements CommandActionHandler {
  ReminderCommandHandler({required RemindersService reminders})
      : _reminders = reminders;
  final RemindersService _reminders;

  @override
  Future<CommandExecutionResult> execute(CommandExecutionContext context) async {
    final now = DateTime.now();
    final title = (context.arguments['title'] ?? '').toString().trim();
    final rawTime = context.arguments['scheduledAt'] ??
        context.arguments['scheduled_at'] ??
        context.arguments['time'];
    final scheduledAt = rawTime is DateTime
        ? rawTime
        : DateTime.tryParse(rawTime?.toString() ?? '');
    if (title.isEmpty || scheduledAt == null || !scheduledAt.isAfter(now)) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'A reminder needs a title and a future date and time.',
        actionId: context.actionId,
        errorCode: 'INVALID_REMINDER_ARGUMENTS',
      );
    }
    final id = 'reminder_${context.executionId}';
    final reminder = ReminderModel(
      id: id,
      userId: context.userId.toString(),
      title: title,
      description: (context.arguments['description'] ?? '').toString(),
      scheduledAt: scheduledAt,
      createdAt: now,
      updatedAt: now,
    );
    try {
      await _reminders.insertReminder(reminder);
      final native = await context.nativeBridge.scheduleReminder(
        reminderId: _stableId(id),
        triggerAtMillis: scheduledAt.millisecondsSinceEpoch,
        title: title,
        message: reminder.description,
      );
      if (!native.isSuccess) {
        await _reminders.deleteReminder(
          userId: reminder.userId,
          reminderId: reminder.id,
        );
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.actionUnsupported,
          message: native.message ??
              'Android did not schedule the reminder. No reminder was saved.',
          actionId: context.actionId,
          errorCode: native.errorCode ?? 'ANDROID_REMINDER_SCHEDULING_FAILED',
        );
      }
      return CommandExecutionResult.success(
        actionId: context.actionId,
        executionId: context.executionId,
        message: 'Reminder scheduled.',
        data: {'reminderId': id, 'scheduledAt': scheduledAt.toIso8601String()},
      );
    } catch (e) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: 'Unable to save or schedule the reminder: $e',
        actionId: context.actionId,
        errorCode: 'REMINDER_CREATE_FAILED',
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
