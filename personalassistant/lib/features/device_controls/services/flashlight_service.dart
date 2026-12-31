import 'package:flutter/services.dart';

// =============================================================================
// FLASHLIGHT ENUMS
// =============================================================================

enum FlashlightState {
  on,
  off,
  unavailable,
  unknown,
}

enum FlashlightPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  unavailable,
  unknown,
}

enum FlashlightOperationStatus {
  success,
  unsupported,
  permissionDenied,
  permissionPermanentlyDenied,
  cameraBusy,
  cameraUnavailable,
  flashlightUnavailable,
  userCancelled,
  platformUnavailable,
  platformError,
  invalidResponse,
  error,
}

// =============================================================================
// FLASHLIGHT RESULT
// =============================================================================

class FlashlightOperationResult {
  final FlashlightOperationStatus status;
  final String message;
  final FlashlightState? state;
  final FlashlightPermissionStatus? permissionStatus;
  final String? errorCode;
  final Object? error;

  const FlashlightOperationResult({
    required this.status,
    required this.message,
    this.state,
    this.permissionStatus,
    this.errorCode,
    this.error,
  });

  bool get isSuccess => status == FlashlightOperationStatus.success;

  bool get isFailure => !isSuccess;

  factory FlashlightOperationResult.success({
    required String message,
    FlashlightState? state,
    FlashlightPermissionStatus? permissionStatus,
  }) {
    return FlashlightOperationResult(
      status: FlashlightOperationStatus.success,
      message: message,
      state: state,
      permissionStatus: permissionStatus,
    );
  }

  factory FlashlightOperationResult.failure({
    required FlashlightOperationStatus status,
    required String message,
    FlashlightState? state,
    FlashlightPermissionStatus? permissionStatus,
    String? errorCode,
    Object? error,
  }) {
    return FlashlightOperationResult(
      status: status,
      message: message,
      state: state,
      permissionStatus: permissionStatus,
      errorCode: errorCode,
      error: error,
    );
  }
}

// =============================================================================
// FLASHLIGHT SNAPSHOT
// =============================================================================

class FlashlightSnapshot {
  final bool isSupported;
  final FlashlightState state;
  final FlashlightPermissionStatus permissionStatus;
  final String? cameraId;
  final DateTime updatedAt;

  const FlashlightSnapshot({
    required this.isSupported,
    required this.state,
    required this.permissionStatus,
    this.cameraId,
    required this.updatedAt,
  });

  bool get isEnabled => state == FlashlightState.on;

  bool get isAvailable =>
      isSupported && state != FlashlightState.unavailable;

  factory FlashlightSnapshot.initial() {
    return FlashlightSnapshot(
      isSupported: false,
      state: FlashlightState.unknown,
      permissionStatus: FlashlightPermissionStatus.unknown,
      updatedAt: DateTime.now(),
    );
  }

  factory FlashlightSnapshot.fromMap(Map<dynamic, dynamic> map) {
    return FlashlightSnapshot(
      isSupported: _readBool(map['isSupported']) ?? false,
      state: _parseState(map['state'] ?? map['isEnabled']),
      permissionStatus: _parsePermission(
        map['permissionStatus'],
      ),
      cameraId: map['cameraId']?.toString(),
      updatedAt: DateTime.now(),
    );
  }

  static bool? _readBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;

    if (value is String) {
      final normalized = value.toLowerCase().trim();

      if (normalized == 'true' || normalized == '1') {
        return true;
      }

      if (normalized == 'false' || normalized == '0') {
        return false;
      }
    }

    return null;
  }

  static FlashlightState _parseState(dynamic value) {
    if (value is bool) {
      return value ? FlashlightState.on : FlashlightState.off;
    }

    switch (value?.toString().toLowerCase().trim()) {
      case 'on':
      case 'true':
      case 'enabled':
        return FlashlightState.on;

      case 'off':
      case 'false':
      case 'disabled':
        return FlashlightState.off;

      case 'unavailable':
      case 'unsupported':
        return FlashlightState.unavailable;

      default:
        return FlashlightState.unknown;
    }
  }

  static FlashlightPermissionStatus _parsePermission(dynamic value) {
    switch (value?.toString().toLowerCase().trim()) {
      case 'granted':
        return FlashlightPermissionStatus.granted;

      case 'denied':
        return FlashlightPermissionStatus.denied;

      case 'permanently_denied':
      case 'permanentlydenied':
      case 'permanent_denial':
        return FlashlightPermissionStatus.permanentlyDenied;

      case 'restricted':
        return FlashlightPermissionStatus.restricted;

      case 'unavailable':
        return FlashlightPermissionStatus.unavailable;

      default:
        return FlashlightPermissionStatus.unknown;
    }
  }
}

// =============================================================================
// FLASHLIGHT PLATFORM CONTRACT
// =============================================================================

abstract class FlashlightPlatform {
  Future<bool> isSupported();

  Future<FlashlightSnapshot> getSnapshot();

  Future<FlashlightPermissionStatus> checkPermission();

  Future<FlashlightPermissionStatus> requestPermission();

  Future<FlashlightOperationResult> setEnabled(bool enabled);

  Future<FlashlightOperationResult> openCameraSettings();
}

// =============================================================================
// METHOD CHANNEL FLASHLIGHT PLATFORM
// =============================================================================

class MethodChannelFlashlightPlatform implements FlashlightPlatform {
  static const MethodChannel _channel = MethodChannel(
    'com.personalassistant.kutty/flashlight',
  );

  @override
  Future<bool> isSupported() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'isFlashlightSupported',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<FlashlightSnapshot> getSnapshot() async {
    final result = await _channel.invokeMethod<dynamic>(
      'getFlashlightSnapshot',
    );

    if (result is! Map) {
      throw const FormatException(
        'Invalid flashlight snapshot returned by Android.',
      );
    }

    return FlashlightSnapshot.fromMap(result);
  }

  @override
  Future<FlashlightPermissionStatus> checkPermission() async {
    try {
      final result = await _channel.invokeMethod<String>(
        'checkFlashlightPermission',
      );
      return _parsePermission(result);
    } on MissingPluginException {
      return FlashlightPermissionStatus.unavailable;
    } on PlatformException {
      return FlashlightPermissionStatus.unavailable;
    } catch (_) {
      return FlashlightPermissionStatus.unknown;
    }
  }

  @override
  Future<FlashlightPermissionStatus> requestPermission() async {
    try {
      final result = await _channel.invokeMethod<String>(
        'requestFlashlightPermission',
      );
      return _parsePermission(result);
    } on MissingPluginException {
      return FlashlightPermissionStatus.unavailable;
    } on PlatformException {
      return FlashlightPermissionStatus.unavailable;
    } catch (_) {
      return FlashlightPermissionStatus.unknown;
    }
  }

  @override
  Future<FlashlightOperationResult> setEnabled(bool enabled) async {
    final result = await _channel.invokeMethod<dynamic>(
      'setFlashlightEnabled',
      <String, dynamic>{
        'enabled': enabled,
      },
    );

    return _parseOperationResult(
      result,
      defaultMessage: enabled
          ? 'Flashlight enabled.'
          : 'Flashlight disabled.',
    );
  }

  @override
  Future<FlashlightOperationResult> openCameraSettings() async {
    final result = await _channel.invokeMethod<dynamic>(
      'openCameraSettings',
    );

    return _parseOperationResult(
      result,
      defaultMessage: 'Camera settings opened.',
    );
  }

  FlashlightPermissionStatus _parsePermission(String? value) {
    switch (value?.toLowerCase().trim()) {
      case 'granted':
        return FlashlightPermissionStatus.granted;

      case 'denied':
        return FlashlightPermissionStatus.denied;

      case 'permanently_denied':
        return FlashlightPermissionStatus.permanentlyDenied;

      case 'restricted':
        return FlashlightPermissionStatus.restricted;

      case 'unavailable':
        return FlashlightPermissionStatus.unavailable;

      default:
        return FlashlightPermissionStatus.unknown;
    }
  }

  FlashlightOperationResult _parseOperationResult(
      dynamic result, {
        required String defaultMessage,
      }) {
    if (result is! Map) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.invalidResponse,
        message: 'Android returned an invalid flashlight response.',
      );
    }

    return FlashlightOperationResult(
      status: _parseOperationStatus(result['status']),
      message: result['message']?.toString() ?? defaultMessage,
      state: result['state'] == null
          ? null
          : FlashlightSnapshot._parseState(result['state']),
      permissionStatus: result['permissionStatus'] == null
          ? null
          : _parsePermission(
        result['permissionStatus'].toString(),
      ),
      errorCode: result['errorCode']?.toString(),
    );
  }

  FlashlightOperationStatus _parseOperationStatus(dynamic value) {
    switch (value?.toString().toLowerCase().trim()) {
      case 'success':
        return FlashlightOperationStatus.success;

      case 'unsupported':
        return FlashlightOperationStatus.unsupported;

      case 'permission_denied':
      case 'permissiondenied':
        return FlashlightOperationStatus.permissionDenied;

      case 'permission_permanently_denied':
      case 'permissionpermanentlydenied':
      case 'permanently_denied':
        return FlashlightOperationStatus.permissionPermanentlyDenied;

      case 'camera_busy':
        return FlashlightOperationStatus.cameraBusy;

      case 'camera_unavailable':
        return FlashlightOperationStatus.cameraUnavailable;

      case 'flashlight_unavailable':
        return FlashlightOperationStatus.flashlightUnavailable;

      case 'user_cancelled':
        return FlashlightOperationStatus.userCancelled;

      case 'platform_unavailable':
        return FlashlightOperationStatus.platformUnavailable;

      case 'platform_error':
        return FlashlightOperationStatus.platformError;

      default:
        return FlashlightOperationStatus.error;
    }
  }
}

// =============================================================================
// FLASHLIGHT SERVICE
// =============================================================================

class FlashlightService {
  final FlashlightPlatform platform;

  FlashlightSnapshot _snapshot = FlashlightSnapshot.initial();

  FlashlightService({
    FlashlightPlatform? platform,
  }) : platform = platform ?? MethodChannelFlashlightPlatform();

  // ===========================================================================
  // GETTERS
  // ===========================================================================

  FlashlightSnapshot get snapshot => _snapshot;

  bool get isSupported => _snapshot.isSupported;

  bool get isEnabled => _snapshot.isEnabled;

  bool get isAvailable => _snapshot.isAvailable;

  FlashlightState get state => _snapshot.state;

  FlashlightPermissionStatus get permissionStatus =>
      _snapshot.permissionStatus;

  // ===========================================================================
  // INITIALIZATION
  // ===========================================================================

  Future<FlashlightOperationResult> initialize() async {
    return refresh();
  }

  // ===========================================================================
  // REFRESH STATUS
  // ===========================================================================

  Future<FlashlightOperationResult> refresh() async {
    try {
      final supported = await platform.isSupported();

      if (!supported) {
        _snapshot = FlashlightSnapshot(
          isSupported: false,
          state: FlashlightState.unavailable,
          permissionStatus: FlashlightPermissionStatus.unavailable,
          updatedAt: DateTime.now(),
        );

        return FlashlightOperationResult.failure(
          status: FlashlightOperationStatus.unsupported,
          message: 'This device does not have a supported flashlight.',
          state: FlashlightState.unavailable,
          permissionStatus: FlashlightPermissionStatus.unavailable,
        );
      }

      final result = await platform.getSnapshot();

      _snapshot = result;

      return FlashlightOperationResult.success(
        message: 'Flashlight status refreshed.',
        state: result.state,
        permissionStatus: result.permissionStatus,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.platformUnavailable,
        message: 'Flashlight native service is not connected.',
        errorCode: 'missing_plugin',
        error: error,
      );
    } catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.error,
        message: 'Unable to read flashlight status.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // CHECK PERMISSION
  // ===========================================================================

  Future<FlashlightOperationResult> checkPermission() async {
    try {
      final permission = await platform.checkPermission();

      _updatePermission(permission);

      switch (permission) {
        case FlashlightPermissionStatus.granted:
          return FlashlightOperationResult.success(
            message: 'Flashlight access is available.',
            permissionStatus: permission,
          );

        case FlashlightPermissionStatus.denied:
          return FlashlightOperationResult.failure(
            status: FlashlightOperationStatus.permissionDenied,
            message: 'Camera permission is required on this device.',
            permissionStatus: permission,
          );

        case FlashlightPermissionStatus.permanentlyDenied:
          return FlashlightOperationResult.failure(
            status:
            FlashlightOperationStatus.permissionPermanentlyDenied,
            message:
            'Camera permission is permanently denied. Enable it in app settings.',
            permissionStatus: permission,
          );

        case FlashlightPermissionStatus.restricted:
          return FlashlightOperationResult.failure(
            status: FlashlightOperationStatus.permissionDenied,
            message: 'Camera access is restricted on this device.',
            permissionStatus: permission,
          );

        case FlashlightPermissionStatus.unavailable:
          return FlashlightOperationResult.failure(
            status: FlashlightOperationStatus.platformUnavailable,
            message: 'Flashlight permission service is unavailable.',
            permissionStatus: permission,
          );

        case FlashlightPermissionStatus.unknown:
          return FlashlightOperationResult.failure(
            status: FlashlightOperationStatus.error,
            message: 'Unable to determine flashlight permission status.',
            permissionStatus: permission,
          );
      }
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.platformUnavailable,
        message: 'Flashlight permission service is not connected.',
        error: error,
      );
    } catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.error,
        message: 'Unable to check flashlight permission.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // REQUEST PERMISSION
  // ===========================================================================

  Future<FlashlightOperationResult> requestPermission() async {
    try {
      final permission = await platform.requestPermission();

      _updatePermission(permission);

      if (permission == FlashlightPermissionStatus.granted) {
        await refresh();

        return FlashlightOperationResult.success(
          message: 'Flashlight permission granted.',
          permissionStatus: permission,
        );
      }

      if (permission == FlashlightPermissionStatus.permanentlyDenied) {
        return FlashlightOperationResult.failure(
          status:
          FlashlightOperationStatus.permissionPermanentlyDenied,
          message:
          'Enable camera permission from Android app settings.',
          permissionStatus: permission,
        );
      }

      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.permissionDenied,
        message: 'Flashlight permission was not granted.',
        permissionStatus: permission,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.platformUnavailable,
        message: 'Flashlight permission service is not connected.',
        error: error,
      );
    } catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.error,
        message: 'Unable to request flashlight permission.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // ENABLE
  // ===========================================================================

  Future<FlashlightOperationResult> enable() {
    return setEnabled(true);
  }

  // ===========================================================================
  // DISABLE
  // ===========================================================================

  Future<FlashlightOperationResult> disable() {
    return setEnabled(false);
  }

  // ===========================================================================
  // TOGGLE
  // ===========================================================================

  Future<FlashlightOperationResult> toggle() async {
    final refreshResult = await refresh();

    if (!refreshResult.isSuccess) {
      return refreshResult;
    }

    return setEnabled(!_snapshot.isEnabled);
  }

  // ===========================================================================
  // SET ENABLED / DISABLED
  // ===========================================================================

  Future<FlashlightOperationResult> setEnabled(bool enabled) async {
    if (!_snapshot.isSupported) {
      final refreshResult = await refresh();

      if (!refreshResult.isSuccess) {
        return refreshResult;
      }
    }

    if (!_snapshot.isSupported) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.unsupported,
        message: 'This device does not support a flashlight.',
      );
    }

    // Some Android implementations can control the torch without CAMERA
    // permission through CameraManager.setTorchMode(). The native layer
    // decides whether permission is actually required on this device.
    final permissionResult = await checkPermission();

    if (!permissionResult.isSuccess &&
        permissionResult.status !=
            FlashlightOperationStatus.unsupported) {
      return permissionResult;
    }

    try {
      final result = await platform.setEnabled(enabled);

      if (!result.isSuccess) {
        await refresh();
        return result;
      }

      // Verify the real hardware state. A successful channel response
      // alone does not prove the torch changed.
      final refreshResult = await refresh();

      if (!refreshResult.isSuccess) {
        return refreshResult;
      }

      if (_snapshot.isEnabled != enabled) {
        return FlashlightOperationResult.failure(
          status: FlashlightOperationStatus.platformError,
          message:
          'Android did not confirm the requested flashlight state.',
          state: _snapshot.state,
          permissionStatus: _snapshot.permissionStatus,
        );
      }

      return FlashlightOperationResult.success(
        message: enabled
            ? 'Flashlight is turned on.'
            : 'Flashlight is turned off.',
        state: _snapshot.state,
        permissionStatus: _snapshot.permissionStatus,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.platformUnavailable,
        message: 'Flashlight native service is not connected.',
        error: error,
      );
    } catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.error,
        message: 'Unable to change flashlight state.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // OPEN CAMERA SETTINGS
  // ===========================================================================

  Future<FlashlightOperationResult> openSettings() async {
    try {
      return await platform.openCameraSettings();
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.platformUnavailable,
        message: 'Unable to open camera settings.',
        error: error,
      );
    } catch (error) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.error,
        message: 'Unable to open camera settings.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // INTERNAL HELPERS
  // ===========================================================================

  void _updatePermission(FlashlightPermissionStatus permission) {
    _snapshot = FlashlightSnapshot(
      isSupported: _snapshot.isSupported,
      state: _snapshot.state,
      permissionStatus: permission,
      cameraId: _snapshot.cameraId,
      updatedAt: DateTime.now(),
    );
  }

  FlashlightOperationResult _platformFailure(
      PlatformException error,
      ) {
    final code = error.code.toLowerCase();

    if (code.contains('permanent') && code.contains('permission')) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.permissionPermanentlyDenied,
        message: error.message ??
            'Camera permission is permanently denied. Enable it in app settings.',
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('permission')) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.permissionDenied,
        message: error.message ?? 'Flashlight permission was denied.',
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('camera_in_use') ||
        code.contains('camera_busy')) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.cameraBusy,
        message:
        'The camera is currently in use. Close the camera app and try again.',
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('camera_unavailable')) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.cameraUnavailable,
        message: 'The camera hardware is currently unavailable.',
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('flashlight_unavailable') ||
        code.contains('no_flash')) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.flashlightUnavailable,
        message: 'The flashlight is not available.',
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('unsupported')) {
      return FlashlightOperationResult.failure(
        status: FlashlightOperationStatus.unsupported,
        message: error.message ?? 'Flashlight is not supported.',
        errorCode: error.code,
        error: error,
      );
    }

    return FlashlightOperationResult.failure(
      status: FlashlightOperationStatus.platformError,
      message: error.message ?? 'Android flashlight operation failed.',
      errorCode: error.code,
      error: error,
    );
  }
}
