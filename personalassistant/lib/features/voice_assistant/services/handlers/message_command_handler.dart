import '../../../../services/native_bridge_service.dart';
import '../command_execution_service.dart';

/// Prepares a WhatsApp message using Android. It does not silently send SMS.
class MessageCommandHandler implements CommandActionHandler {
  @override
  Future<CommandExecutionResult> execute(CommandExecutionContext context) async {
    final number = (context.arguments['phoneNumber'] ??
            context.arguments['phone_number'] ??
            context.arguments['number'] ?? '').toString().trim();
    final message = (context.arguments['message'] ??
            context.arguments['text'] ?? '').toString().trim();
    if (number.isEmpty || message.isEmpty) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'Please provide both a phone number and message.',
        actionId: context.actionId,
        errorCode: 'MESSAGE_ARGUMENTS_REQUIRED',
      );
    }
    final result = await context.nativeBridge.prepareWhatsAppMessage(
      phoneNumber: number,
      message: message,
      confirmed: context.confirmed,
    );
    if (!result.isSuccess) {
      return CommandExecutionResult.failure(
        status: result.status == NativeBridgeStatus.notImplemented
            ? CommandExecutionStatus.actionUnsupported
            : CommandExecutionStatus.failed,
        message: result.message ?? 'Android could not prepare the message.',
        actionId: context.actionId,
        errorCode: result.errorCode ?? 'MESSAGE_PREPARATION_FAILED',
      );
    }
    return CommandExecutionResult.success(
      actionId: context.actionId,
      executionId: context.executionId,
      message: 'WhatsApp message screen prepared. Review and send it there.',
      data: {'phoneNumber': number},
    );
  }
}
