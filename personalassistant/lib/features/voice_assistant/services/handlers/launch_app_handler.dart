import '../../../../services/native_bridge_service.dart';
import '../command_execution_service.dart';

/// Launches only apps that Android's approved-app policy accepts.
class LaunchAppHandler implements CommandActionHandler {
  @override
  Future<CommandExecutionResult> execute(CommandExecutionContext context) async {
    final packageName = (context.arguments['packageName'] ??
            context.arguments['package_name'] ??
            context.arguments['package'] ??
            '').toString().trim();
    if (packageName.isEmpty) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'Please specify which approved app to open.',
        actionId: context.actionId,
        errorCode: 'PACKAGE_NAME_REQUIRED',
      );
    }
    final result = await context.nativeBridge.launchApprovedApp(
      packageName: packageName,
    );
    if (!result.isSuccess) {
      return CommandExecutionResult.failure(
        status: result.status == NativeBridgeStatus.permissionDenied ||
                result.status == NativeBridgeStatus.accessRequired
            ? CommandExecutionStatus.appApprovalRequired
            : CommandExecutionStatus.failed,
        message: result.message ?? 'Kutty could not open this app.',
        actionId: context.actionId,
        errorCode: result.errorCode ?? 'APP_LAUNCH_FAILED',
      );
    }
    return CommandExecutionResult.success(
      actionId: context.actionId,
      executionId: context.executionId,
      message: 'Opened the approved app.',
      data: {'packageName': packageName},
    );
  }
}
