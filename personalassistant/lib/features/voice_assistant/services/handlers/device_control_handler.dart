import '../../../../services/native_bridge_service.dart';
import '../command_execution_service.dart';

/// Executes only the device controls exposed by the current NativeBridgeService.
class DeviceControlHandler implements CommandActionHandler {
  @override
  Future<CommandExecutionResult> execute(CommandExecutionContext context) async {
    final a = context.arguments;
    final operation = (a['operation'] ?? a['setting'] ?? a['action'] ?? '')
        .toString().toLowerCase();
    final enabled = a['enabled'] == true ||
        a['value'] == true ||
        a['enabled']?.toString().toLowerCase() == 'true';
    final bridge = context.nativeBridge;
    NativeBridgeResult<void> result;
    switch (operation) {
      case 'flashlight_on':
      case 'turn_on_flashlight':
        result = await bridge.setFlashlight(enabled: true);
        break;
      case 'flashlight_off':
      case 'turn_off_flashlight':
        result = await bridge.setFlashlight(enabled: false);
        break;
      case 'flashlight':
        result = await bridge.setFlashlight(enabled: enabled);
        break;
      case 'volume':
      case 'set_volume':
        final volume = int.tryParse((a['volume'] ?? a['value'] ?? '').toString());
        if (volume == null || volume < 0 || volume > 100) {
          return _invalid(context, 'Volume must be between 0 and 100.');
        }
        result = await bridge.setVolume(
          stream: (a['stream'] ?? 'music').toString(),
          volume: volume,
        );
        break;
      case 'settings':
      case 'open_settings':
        result = await bridge.openDeviceSettings(
          type: (a['type'] ?? 'general').toString(),
        );
        break;
      case 'dnd':
      case 'do_not_disturb':
        final dnd = await bridge.setDoNotDisturb(enabled: enabled);
        if (!dnd.isSuccess) {
          return CommandExecutionResult.failure(
            status: CommandExecutionStatus.actionUnsupported,
            message: dnd.message ?? 'Do Not Disturb control is unavailable.',
            actionId: context.actionId,
            errorCode: dnd.errorCode ?? 'DND_UNAVAILABLE',
          );
        }
        return CommandExecutionResult.success(
          actionId: context.actionId, executionId: context.executionId,
          message: 'Do Not Disturb setting updated.',
        );
      default:
        return _invalid(context, 'This device-control operation is not supported.');
    }
    if (!result.isSuccess) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: result.message ?? 'Android could not complete the device action.',
        actionId: context.actionId,
        errorCode: result.errorCode ?? 'DEVICE_CONTROL_FAILED',
      );
    }
    return CommandExecutionResult.success(
      actionId: context.actionId,
      executionId: context.executionId,
      message: 'Device setting updated.',
    );
  }

  CommandExecutionResult _invalid(CommandExecutionContext c, String message) =>
      CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: message,
        actionId: c.actionId,
        errorCode: 'UNSUPPORTED_DEVICE_ACTION',
      );
}
