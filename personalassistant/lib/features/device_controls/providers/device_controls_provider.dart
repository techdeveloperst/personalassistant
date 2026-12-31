
import 'dart:async';

import 'package:flutter/foundation.dart';

// =============================================================================
// DEVICE CONTROL ENUMS
// =============================================================================

enum DeviceControlType {
  bluetooth,
  wifi,
  flashlight,
  doNotDisturb,
  volume,
  brightness,
}

enum DeviceControlPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  unavailable,
  unknown,
}

enum DeviceControlOperationStatus {
  success,
  unsupported,
  permissionDenied,
  permissionPermanentlyDenied,
  userCancelled,
  unavailable,
  invalidValue,
  platformError,
  error,
}

enum DeviceControlsLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

// =============================================================================
// DEVICE CONTROL RESULT
// =============================================================================

class DeviceControlResult {
  final DeviceControlOperationStatus status;
  final String message;
  final Object? data;
  final String? errorCode;
  final Object? error;

  const DeviceControlResult({
    required this.status,
    required this.message,
    this.data,
    this.errorCode,
    this.error,
  });

  bool get isSuccess =>
      status == DeviceControlOperationStatus.success;

  bool get isFailure => !isSuccess;

  factory DeviceControlResult.success({
    String message = 'Operation completed successfully.',
    Object? data,
  }) {
    return DeviceControlResult(
      status: DeviceControlOperationStatus.success,
      message: message,
      data: data,
    );
  }

  factory DeviceControlResult.failure({
    required DeviceControlOperationStatus status,
    required String message,
    String? errorCode,
    Object? error,
  }) {
    return DeviceControlResult(
      status: status,
      message: message,
      errorCode: errorCode,
      error: error,
    );
  }
}

// =============================================================================
// DEVICE INFORMATION MODEL
// =============================================================================

@immutable
class DeviceControlsSnapshot {
  final bool? bluetoothEnabled;
  final bool? wifiEnabled;
  final bool? flashlightEnabled;
  final bool? doNotDisturbEnabled;

  /// Current volume represented as a percentage from 0 to 100.
  final int? volume;

  /// Current brightness represented as a percentage from 0 to 100.
  final int? brightness;

  final int? batteryLevel;
  final bool? isCharging;

  final Map<DeviceControlType, DeviceControlPermissionStatus>
  permissions;

  final DateTime updatedAt;

  DeviceControlsSnapshot({
    this.bluetoothEnabled,
    this.wifiEnabled,
    this.flashlightEnabled,
    this.doNotDisturbEnabled,
    this.volume,
    this.brightness,
    this.batteryLevel,
    this.isCharging,
    Map<DeviceControlType, DeviceControlPermissionStatus> permissions =
    const {},
    DateTime? updatedAt,
  })  : permissions = Map.unmodifiable(permissions),
        updatedAt = updatedAt ?? DateTime.now();

  DeviceControlsSnapshot copyWith({
    bool? bluetoothEnabled,
    bool? wifiEnabled,
    bool? flashlightEnabled,
    bool? doNotDisturbEnabled,
    int? volume,
    int? brightness,
    int? batteryLevel,
    bool? isCharging,
    Map<DeviceControlType, DeviceControlPermissionStatus>? permissions,
    DateTime? updatedAt,
  }) {
    return DeviceControlsSnapshot(
      bluetoothEnabled: bluetoothEnabled ?? this.bluetoothEnabled,
      wifiEnabled: wifiEnabled ?? this.wifiEnabled,
      flashlightEnabled: flashlightEnabled ?? this.flashlightEnabled,
      doNotDisturbEnabled:
      doNotDisturbEnabled ?? this.doNotDisturbEnabled,
      volume: volume ?? this.volume,
      brightness: brightness ?? this.brightness,
      batteryLevel: batteryLevel ?? this.batteryLevel,
      isCharging: isCharging ?? this.isCharging,
      permissions: permissions ?? this.permissions,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  bool? valueFor(DeviceControlType type) {
    switch (type) {
      case DeviceControlType.bluetooth:
        return bluetoothEnabled;
      case DeviceControlType.wifi:
        return wifiEnabled;
      case DeviceControlType.flashlight:
        return flashlightEnabled;
      case DeviceControlType.doNotDisturb:
        return doNotDisturbEnabled;
      case DeviceControlType.volume:
      case DeviceControlType.brightness:
        return null;
    }
  }

  int? levelFor(DeviceControlType type) {
    switch (type) {
      case DeviceControlType.volume:
        return volume;
      case DeviceControlType.brightness:
        return brightness;
      case DeviceControlType.bluetooth:
      case DeviceControlType.wifi:
      case DeviceControlType.flashlight:
      case DeviceControlType.doNotDisturb:
        return null;
    }
  }
}

// =============================================================================
// DEVICE CONTROLS SERVICE CONTRACT
// =============================================================================

/// Implement this interface in:
/// lib/features/device_controls/services/device_controls_service.dart
///
/// The implementation should call the Android native layer through the
/// existing NativeBridgeService or dedicated MethodChannels.
///
/// Never report success unless Android confirms that the operation succeeded.
abstract class DeviceControlsService {
  Future<DeviceControlsSnapshot> getDeviceSnapshot();

  Future<DeviceControlPermissionStatus> checkPermission(
      DeviceControlType type,
      );

  Future<DeviceControlPermissionStatus> requestPermission(
      DeviceControlType type,
      );

  Future<DeviceControlResult> setBluetooth(bool enabled);

  Future<DeviceControlResult> setWifi(bool enabled);

  Future<DeviceControlResult> setFlashlight(bool enabled);

  Future<DeviceControlResult> setDoNotDisturb(bool enabled);

  Future<DeviceControlResult> setVolume(int percentage);

  Future<DeviceControlResult> setBrightness(int percentage);
}

// =============================================================================
// DEVICE CONTROLS PROVIDER
// =============================================================================

class DeviceControlsProvider extends ChangeNotifier {
  final DeviceControlsService service;

  DeviceControlsProvider({
    required this.service,
  });

  // ===========================================================================
  // INTERNAL STATE
  // ===========================================================================

  DeviceControlsSnapshot _snapshot = DeviceControlsSnapshot();

  DeviceControlsLoadStatus _loadStatus =
      DeviceControlsLoadStatus.initial;

  String? _errorMessage;
  String? _lastOperationMessage;

  final Map<DeviceControlType, bool> _operationLoading = {};

  final Map<DeviceControlType, DeviceControlPermissionStatus>
  _permissionStatuses = {};

  bool _isDisposed = false;
  bool _isInitialized = false;

  int _refreshRequestId = 0;

  // ===========================================================================
  // GETTERS
  // ===========================================================================

  DeviceControlsSnapshot get snapshot => _snapshot;

  DeviceControlsLoadStatus get loadStatus => _loadStatus;

  String? get errorMessage => _errorMessage;

  String? get lastOperationMessage => _lastOperationMessage;

  bool get isLoading =>
      _loadStatus == DeviceControlsLoadStatus.loading;

  bool get isRefreshing =>
      _loadStatus == DeviceControlsLoadStatus.refreshing;

  bool get isLoaded =>
      _loadStatus == DeviceControlsLoadStatus.loaded ||
          _loadStatus == DeviceControlsLoadStatus.refreshing;

  bool get hasError => _loadStatus == DeviceControlsLoadStatus.error;

  bool get hasSnapshot =>
      _snapshot.updatedAt != null &&
          (_snapshot.bluetoothEnabled != null ||
              _snapshot.wifiEnabled != null ||
              _snapshot.flashlightEnabled != null ||
              _snapshot.volume != null ||
              _snapshot.brightness != null ||
              _snapshot.batteryLevel != null);

  bool get bluetoothEnabled =>
      _snapshot.bluetoothEnabled ?? false;

  bool get wifiEnabled => _snapshot.wifiEnabled ?? false;

  bool get flashlightEnabled =>
      _snapshot.flashlightEnabled ?? false;

  bool get doNotDisturbEnabled =>
      _snapshot.doNotDisturbEnabled ?? false;

  int get volume => _snapshot.volume ?? 0;

  int get brightness => _snapshot.brightness ?? 0;

  int get batteryLevel => _snapshot.batteryLevel ?? 0;

  bool get isCharging => _snapshot.isCharging ?? false;

  int? get actualVolume => _snapshot.volume;

  int? get actualBrightness => _snapshot.brightness;

  int? get actualBatteryLevel => _snapshot.batteryLevel;

  bool isOperationLoading(DeviceControlType type) =>
      _operationLoading[type] ?? false;

  bool isPermissionGranted(DeviceControlType type) =>
      permissionStatus(type) == DeviceControlPermissionStatus.granted;

  DeviceControlPermissionStatus permissionStatus(
      DeviceControlType type,
      ) {
    return _permissionStatuses[type] ??
        _snapshot.permissions[type] ??
        DeviceControlPermissionStatus.unknown;
  }

  // ===========================================================================
  // INITIALIZATION
  // ===========================================================================

  Future<void> initialize() async {
    if (_isDisposed || _isInitialized) return;

    _isInitialized = true;
    await loadDeviceControls();
    await refreshPermissions();
  }

  // ===========================================================================
  // LOAD DEVICE INFORMATION
  // ===========================================================================

  Future<void> loadDeviceControls() async {
    if (_isDisposed) return;

    final requestId = ++_refreshRequestId;

    _setLoadStatus(DeviceControlsLoadStatus.loading);
    _errorMessage = null;
    _notify();

    try {
      final result = await service.getDeviceSnapshot();

      if (!_isCurrentRequest(requestId)) return;

      _snapshot = result;
      _permissionStatuses.addAll(result.permissions);

      _setLoadStatus(DeviceControlsLoadStatus.loaded);
    } catch (error) {
      if (!_isCurrentRequest(requestId)) return;

      _errorMessage = 'Unable to load device information.';
      _setLoadStatus(DeviceControlsLoadStatus.error);
      debugPrint('DeviceControlsProvider.loadDeviceControls: $error');
    }
  }

  // ===========================================================================
  // REFRESH
  // ===========================================================================

  Future<void> refreshDeviceControls() async {
    if (_isDisposed) return;

    final requestId = ++_refreshRequestId;
    final hadSnapshot = hasSnapshot;

    _errorMessage = null;

    _setLoadStatus(
      hadSnapshot
          ? DeviceControlsLoadStatus.refreshing
          : DeviceControlsLoadStatus.loading,
    );

    try {
      final result = await service.getDeviceSnapshot();

      if (!_isCurrentRequest(requestId)) return;

      _snapshot = result;
      _permissionStatuses.addAll(result.permissions);

      _setLoadStatus(DeviceControlsLoadStatus.loaded);
    } catch (error) {
      if (!_isCurrentRequest(requestId)) return;

      _errorMessage = 'Unable to refresh device information.';

      _setLoadStatus(
        hadSnapshot
            ? DeviceControlsLoadStatus.loaded
            : DeviceControlsLoadStatus.error,
      );

      debugPrint('DeviceControlsProvider.refreshDeviceControls: $error');
    }
  }

  // ===========================================================================
  // PERMISSIONS
  // ===========================================================================

  Future<void> refreshPermissions() async {
    if (_isDisposed) return;

    for (final type in DeviceControlType.values) {
      try {
        final status = await service.checkPermission(type);

        if (_isDisposed) return;

        _permissionStatuses[type] = status;
      } catch (error) {
        debugPrint(
          'DeviceControlsProvider.refreshPermissions '
              '(${type.name}): $error',
        );

        _permissionStatuses[type] =
            DeviceControlPermissionStatus.unavailable;
      }
    }

    _notify();
  }

  Future<DeviceControlPermissionStatus> requestControlPermission(
      DeviceControlType type,
      ) async {
    if (_isDisposed) {
      return DeviceControlPermissionStatus.unavailable;
    }

    try {
      final status = await service.requestPermission(type);

      if (_isDisposed) return status;

      _permissionStatuses[type] = status;
      _notify();

      return status;
    } catch (error) {
      debugPrint(
        'DeviceControlsProvider.requestControlPermission: $error',
      );

      if (!_isDisposed) {
        _permissionStatuses[type] =
            DeviceControlPermissionStatus.unavailable;
        _notify();
      }

      return DeviceControlPermissionStatus.unavailable;
    }
  }

  // ===========================================================================
  // BLUETOOTH
  // ===========================================================================

  Future<DeviceControlResult> toggleBluetooth() {
    return setBluetooth(!bluetoothEnabled);
  }

  Future<DeviceControlResult> setBluetooth(bool enabled) {
    return _performOperation(
      type: DeviceControlType.bluetooth,
      operation: () => service.setBluetooth(enabled),
      successMessage: enabled
          ? 'Bluetooth enabled.'
          : 'Bluetooth disabled.',
    );
  }

  // ===========================================================================
  // WI-FI
  // ===========================================================================

  Future<DeviceControlResult> toggleWifi() {
    return setWifi(!wifiEnabled);
  }

  Future<DeviceControlResult> setWifi(bool enabled) {
    return _performOperation(
      type: DeviceControlType.wifi,
      operation: () => service.setWifi(enabled),
      successMessage: enabled ? 'Wi-Fi enabled.' : 'Wi-Fi disabled.',
    );
  }

  // ===========================================================================
  // FLASHLIGHT
  // ===========================================================================

  Future<DeviceControlResult> toggleFlashlight() {
    return setFlashlight(!flashlightEnabled);
  }

  Future<DeviceControlResult> setFlashlight(bool enabled) {
    return _performOperation(
      type: DeviceControlType.flashlight,
      operation: () => service.setFlashlight(enabled),
      successMessage: enabled
          ? 'Flashlight enabled.'
          : 'Flashlight disabled.',
    );
  }

  // ===========================================================================
  // DO NOT DISTURB
  // ===========================================================================

  Future<DeviceControlResult> toggleDoNotDisturb() {
    return setDoNotDisturb(!doNotDisturbEnabled);
  }

  Future<DeviceControlResult> setDoNotDisturb(bool enabled) {
    return _performOperation(
      type: DeviceControlType.doNotDisturb,
      operation: () => service.setDoNotDisturb(enabled),
      successMessage: enabled
          ? 'Do Not Disturb enabled.'
          : 'Do Not Disturb disabled.',
    );
  }

  // ===========================================================================
  // VOLUME
  // ===========================================================================

  Future<DeviceControlResult> setVolume(int percentage) {
    final value = percentage.clamp(0, 100);

    return _performOperation(
      type: DeviceControlType.volume,
      operation: () => service.setVolume(value),
      successMessage: 'Volume updated.',
    );
  }

  // ===========================================================================
  // BRIGHTNESS
  // ===========================================================================

  Future<DeviceControlResult> setBrightness(int percentage) {
    final value = percentage.clamp(0, 100);

    return _performOperation(
      type: DeviceControlType.brightness,
      operation: () => service.setBrightness(value),
      successMessage: 'Brightness updated.',
    );
  }

  // ===========================================================================
  // COMMON OPERATION HANDLER
  // ===========================================================================

  Future<DeviceControlResult> _performOperation({
    required DeviceControlType type,
    required Future<DeviceControlResult> Function() operation,
    required String successMessage,
  }) async {
    if (_isDisposed) {
      return DeviceControlResult.failure(
        status: DeviceControlOperationStatus.unavailable,
        message: 'Device controls are unavailable.',
      );
    }

    if (isOperationLoading(type)) {
      return DeviceControlResult.failure(
        status: DeviceControlOperationStatus.error,
        message: 'This operation is already in progress.',
      );
    }

    _operationLoading[type] = true;
    _lastOperationMessage = null;
    _notify();

    try {
      final result = await operation();

      if (_isDisposed) return result;

      if (result.isSuccess) {
        _lastOperationMessage = result.message.isNotEmpty
            ? result.message
            : successMessage;

        // Read the actual Android state after the operation.
        // Do not optimistically assume the requested state was applied.
        await _refreshAfterOperation();
      } else {
        _lastOperationMessage = result.message;

        if (result.status ==
            DeviceControlOperationStatus.permissionDenied ||
            result.status ==
                DeviceControlOperationStatus.permissionPermanentlyDenied) {
          await _refreshSinglePermission(type);
        }
      }

      return result;
    } catch (error) {
      debugPrint(
        'DeviceControlsProvider operation (${type.name}): $error',
      );

      final result = DeviceControlResult.failure(
        status: DeviceControlOperationStatus.platformError,
        message: 'Unable to perform this device operation.',
        error: error,
      );

      if (!_isDisposed) {
        _lastOperationMessage = result.message;
      }

      return result;
    } finally {
      if (!_isDisposed) {
        _operationLoading[type] = false;
        _notify();
      }
    }
  }

  // ===========================================================================
  // REFRESH AFTER OPERATION
  // ===========================================================================

  Future<void> _refreshAfterOperation() async {
    if (_isDisposed) return;

    try {
      final result = await service.getDeviceSnapshot();

      if (_isDisposed) return;

      _snapshot = result;
      _permissionStatuses.addAll(result.permissions);
    } catch (error) {
      debugPrint(
        'DeviceControlsProvider._refreshAfterOperation: $error',
      );
    }
  }

  Future<void> _refreshSinglePermission(
      DeviceControlType type,
      ) async {
    if (_isDisposed) return;

    try {
      final status = await service.checkPermission(type);

      if (_isDisposed) return;

      _permissionStatuses[type] = status;
    } catch (error) {
      debugPrint(
        'DeviceControlsProvider._refreshSinglePermission: $error',
      );
    }
  }

  // ===========================================================================
  // RESET AND CLEANUP
  // ===========================================================================

  void clearError() {
    if (_isDisposed) return;

    _errorMessage = null;
    _notify();
  }

  void clearLastOperationMessage() {
    if (_isDisposed) return;

    _lastOperationMessage = null;
    _notify();
  }

  void reset() {
    if (_isDisposed) return;

    ++_refreshRequestId;

    _snapshot = DeviceControlsSnapshot();
    _loadStatus = DeviceControlsLoadStatus.initial;
    _errorMessage = null;
    _lastOperationMessage = null;

    _operationLoading.clear();
    _permissionStatuses.clear();

    _isInitialized = false;

    _notify();
  }

  // ===========================================================================
  // INTERNAL HELPERS
  // ===========================================================================

  void _setLoadStatus(DeviceControlsLoadStatus status) {
    _loadStatus = status;
    _notify();
  }

  bool _isCurrentRequest(int requestId) {
    return !_isDisposed && requestId == _refreshRequestId;
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    ++_refreshRequestId;
    super.dispose();
  }
}
