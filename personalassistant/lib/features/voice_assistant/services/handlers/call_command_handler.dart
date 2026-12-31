import '../../../../services/native_bridge_service.dart';
import '../command_execution_service.dart';

/// Opens the dialer by default. A direct call is only attempted after
/// CommandExecutionService has obtained explicit confirmation.
class CallCommandHandler implements CommandActionHandler {
  @override
  Future<CommandExecutionResult> execute(CommandExecutionContext context) async {
    final number = (context.arguments['phoneNumber'] ??
            context.arguments['phone_number'] ??
            context.arguments['number'] ?? '').toString().trim();
    if (number.isEmpty) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'Please provide a phone number or contact.',
        actionId: context.actionId,
        errorCode: 'PHONE_NUMBER_REQUIRED',
      );
    }
    final direct = context.arguments['direct'] == true ||
        context.arguments['makeCall'] == true;
    final result = direct
        ? await context.nativeBridge.makePhoneCall(
            phoneNumber: number,
            confirmed: context.confirmed,
          )
        : await context.nativeBridge.openDialer(phoneNumber: number);
    if (!result.isSuccess) {
      return CommandExecutionResult.failure(
        status: result.status == NativeBridgeStatus.notImplemented
            ? CommandExecutionStatus.actionUnsupported
            : CommandExecutionStatus.failed,
        message: result.message ?? 'Android could not start the call action.',
        actionId: context.actionId,
        errorCode: result.errorCode ?? 'CALL_ACTION_FAILED',
      );
    }
    return CommandExecutionResult.success(
      actionId: context.actionId,
      executionId: context.executionId,
      message: direct ? 'Call request completed.' : 'Dialer opened with the number.',
      data: {'phoneNumber': number, 'directCall': direct},
    );
  }
}
