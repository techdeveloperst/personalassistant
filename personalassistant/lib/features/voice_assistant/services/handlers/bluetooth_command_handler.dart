import '../../../../services/native_bridge_service.dart';
import '../command_execution_service.dart';

/// Bluetooth operations use Android's Bluetooth channel and its permission flow.
class BluetoothCommandHandler implements CommandActionHandler {
  @override
  Future<CommandExecutionResult> execute(CommandExecutionContext context) async {
    final operation = (context.arguments['operation'] ??
            context.arguments['action'] ?? '').toString().toLowerCase();
    final bridge = context.nativeBridge;
    if (operation == 'status' || operation == 'check' || operation == 'state') {
      final state = await bridge.getBluetoothState();
      if (!state.isSuccess) {
        return CommandExecutionResult.failure(
          status: CommandExecutionStatus.failed,
          message: state.message ?? 'Unable to read Bluetooth status.',
          actionId: context.actionId,
          errorCode: state.errorCode ?? 'BLUETOOTH_STATUS_FAILED',
        );
      }
      return CommandExecutionResult.success(
        actionId: context.actionId, executionId: context.executionId,
        message: 'Bluetooth status retrieved.',
        data: state.data,
      );
    }
    final permission = await bridge.checkBluetoothPermission();
    if (!permission.isSuccess || permission.data != true) {
      return CommandExecutionResult.permissionRequired(
        actionId: context.actionId,
        message: permission.message ?? 'Bluetooth permission is required.',
      );
    }
    final result = switch (operation) {
      'enable' || 'on' || 'turn_on' => await bridge.requestBluetoothEnable(),
      'disable' || 'off' || 'turn_off' => await bridge.requestBluetoothDisable(),
      'settings' || 'open_settings' => await bridge.openBluetoothSettings(),
      'pair' || 'pairing' => await bridge.openPairingSettings(),
      _ => null,
    };
    if (result == null) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: 'Unsupported Bluetooth operation.',
        actionId: context.actionId,
        errorCode: 'UNKNOWN_BLUETOOTH_OPERATION',
      );
    }
    if (!result.isSuccess) {
      return CommandExecutionResult.failure(
        status: result.status == NativeBridgeStatus.notImplemented
            ? CommandExecutionStatus.actionUnsupported
            : CommandExecutionStatus.failed,
        message: result.message ?? 'Bluetooth operation failed.',
        actionId: context.actionId,
        errorCode: result.errorCode ?? 'BLUETOOTH_OPERATION_FAILED',
      );
    }
    return CommandExecutionResult.success(
      actionId: context.actionId,
      executionId: context.executionId,
      message: 'Bluetooth request completed.',
    );
  }
}
