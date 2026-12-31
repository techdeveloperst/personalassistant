import 'package:flutter/services.dart';

// =============================================================================
// BLUETOOTH ENUMS
// =============================================================================

enum BluetoothAdapterState {
  unknown,
  unavailable,
  disabled,
  enabling,
  enabled,
  disabling,
}

enum BluetoothPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  unavailable,
  unknown,
}

enum BluetoothOperationStatus {
  success,
  unsupported,
  permissionDenied,
  permissionPermanentlyDenied,
  adapterUnavailable,
  bluetoothDisabled,
  userCancelled,
  platformUnavailable,
  platformError,
  invalidResponse,
  error,
}

// =============================================================================
// BLUETOOTH RESULT
// =============================================================================

class BluetoothOperationResult {
  final BluetoothOperationStatus status;
  final String message;
  final BluetoothAdapterState? adapterState;
  final BluetoothPermissionStatus? permissionStatus;
  final bool? isSupported;
  final String? errorCode;
  final Object? error;

  const BluetoothOperationResult({
    required this.status,
    required this.message,
    this.adapterState,
    this.permissionStatus,
    this.isSupported,
    this.errorCode,
    this.error,
  });

  bool get isSuccess =>
      status == BluetoothOperationStatus.success;

  bool get isFailure => !isSuccess;

  factory BluetoothOperationResult.success({
    required String message,
    BluetoothAdapterState? adapterState,
    BluetoothPermissionStatus? permissionStatus,
    bool? isSupported,
  }) {
    return BluetoothOperationResult(
      status: BluetoothOperationStatus.success,
      message: message,
      adapterState: adapterState,
      permissionStatus: permissionStatus,
      isSupported: isSupported,
    );
  }

  factory BluetoothOperationResult.failure({
    required BluetoothOperationStatus status,
    required String message,
    String? errorCode,
    Object? error,
    BluetoothAdapterState? adapterState,
    BluetoothPermissionStatus? permissionStatus,
    bool? isSupported,
  }) {
    return BluetoothOperationResult(
      status: status,
      message: message,
      errorCode: errorCode,
      error: error,
      adapterState: adapterState,
      permissionStatus: permissionStatus,
      isSupported: isSupported,
    );
  }
}

// =============================================================================
// BLUETOOTH SNAPSHOT
// =============================================================================

class BluetoothSnapshot {
  final bool isSupported;
  final BluetoothAdapterState adapterState;
  final BluetoothPermissionStatus permissionStatus;
  final String? deviceName;
  final DateTime updatedAt;

  const BluetoothSnapshot({
    required this.isSupported,
    required this.adapterState,
    required this.permissionStatus,
    this.deviceName,
    required this.updatedAt,
  });

  bool get isEnabled =>
      adapterState == BluetoothAdapterState.enabled;

  bool get isAvailable =>
      isSupported &&
          adapterState != BluetoothAdapterState.unavailable;

  bool get hasPermission =>
      permissionStatus == BluetoothPermissionStatus.granted;

  factory BluetoothSnapshot.initial() {
    return BluetoothSnapshot(
      isSupported: false,
      adapterState: BluetoothAdapterState.unknown,
      permissionStatus: BluetoothPermissionStatus.unknown,
      updatedAt: DateTime.now(),
    );
  }

  factory BluetoothSnapshot.fromMap(Map<dynamic, dynamic> map) {
    return BluetoothSnapshot(
      isSupported: _readBool(map['isSupported']) ?? false,
      adapterState: _parseAdapterState(map['adapterState']),
      permissionStatus: _parsePermissionStatus(
        map['permissionStatus'],
      ),
      deviceName: map['deviceName']?.toString(),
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

  static BluetoothAdapterState _parseAdapterState(dynamic value) {
    final normalized = value?.toString().toLowerCase().trim();

    switch (normalized) {
      case 'on':
      case 'enabled':
      case '12':
        return BluetoothAdapterState.enabled;

      case 'off':
      case 'disabled':
      case '10':
        return BluetoothAdapterState.disabled;

      case 'turning_on':
      case 'turningon':
      case '11':
        return BluetoothAdapterState.enabling;

      case 'turning_off':
      case 'turningoff':
      case '13':
        return BluetoothAdapterState.disabling;

      case 'unavailable':
      case 'unsupported':
        return BluetoothAdapterState.unavailable;

      default:
        return BluetoothAdapterState.unknown;
    }
  }

  static BluetoothPermissionStatus _parsePermissionStatus(
      dynamic value,
      ) {
    final normalized = value?.toString().toLowerCase().trim();

    switch (normalized) {
      case 'granted':
      case 'allowed':
        return BluetoothPermissionStatus.granted;

      case 'denied':
        return BluetoothPermissionStatus.denied;

      case 'permanently_denied':
      case 'permanentlydenied':
        return BluetoothPermissionStatus.permanentlyDenied;

      case 'restricted':
        return BluetoothPermissionStatus.restricted;

      case 'unavailable':
      case 'unsupported':
        return BluetoothPermissionStatus.unavailable;

      default:
        return BluetoothPermissionStatus.unknown;
    }
  }
}

// =============================================================================
// BLUETOOTH PLATFORM CONTRACT
// =============================================================================

abstract class BluetoothPlatform {
  Future<bool> isSupported();

  Future<BluetoothSnapshot> getSnapshot();

  Future<BluetoothPermissionStatus> checkPermission();

  Future<BluetoothPermissionStatus> requestPermission();

  /// Attempts direct Bluetooth control only where Android permits it.
  Future<BluetoothOperationResult> setEnabled(bool enabled);

  /// Opens Android Bluetooth settings.
  Future<BluetoothOperationResult> openBluetoothSettings();

  /// Opens Android Bluetooth pairing/settings screen.
  Future<BluetoothOperationResult> openPairingSettings();
}

// =============================================================================
// METHOD CHANNEL BLUETOOTH PLATFORM
// =============================================================================

class MethodChannelBluetoothPlatform implements BluetoothPlatform {
  static const MethodChannel _channel = MethodChannel(
    'com.personalassistant.kutty/bluetooth',
  );

  @override
  Future<bool> isSupported() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'isBluetoothSupported',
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
  Future<BluetoothSnapshot> getSnapshot() async {
    final result = await _channel.invokeMethod<dynamic>(
      'getBluetoothSnapshot',
    );

    if (result is! Map) {
      throw const FormatException(
        'Invalid Bluetooth snapshot returned by Android.',
      );
    }

    return BluetoothSnapshot.fromMap(result);
  }

  @override
  Future<BluetoothPermissionStatus> checkPermission() async {
    try {
      final result = await _channel.invokeMethod<String>(
        'checkBluetoothPermission',
      );
      return _parsePermission(result);
    } on MissingPluginException {
      return BluetoothPermissionStatus.unavailable;
    } on PlatformException {
      return BluetoothPermissionStatus.unavailable;
    } catch (_) {
      return BluetoothPermissionStatus.unknown;
    }
  }

  @override
  Future<BluetoothPermissionStatus> requestPermission() async {
    try {
      final result = await _channel.invokeMethod<String>(
        'requestBluetoothPermission',
      );
      return _parsePermission(result);
    } on MissingPluginException {
      return BluetoothPermissionStatus.unavailable;
    } on PlatformException {
      return BluetoothPermissionStatus.unavailable;
    } catch (_) {
      return BluetoothPermissionStatus.unknown;
    }
  }

  @override
  Future<BluetoothOperationResult> setEnabled(bool enabled) async {
    final result = await _channel.invokeMethod<dynamic>(
      'setBluetoothEnabled',
      <String, dynamic>{
        'enabled': enabled,
      },
    );

    return _parseOperationResult(
      result,
      defaultMessage: enabled
          ? 'Bluetooth enable request completed.'
          : 'Bluetooth disable request completed.',
    );
  }

  @override
  Future<BluetoothOperationResult> openBluetoothSettings() async {
    final result = await _channel.invokeMethod<dynamic>(
      'openBluetoothSettings',
    );

    return _parseOperationResult(
      result,
      defaultMessage: 'Bluetooth settings opened.',
    );
  }

  @override
  Future<BluetoothOperationResult> openPairingSettings() async {
    final result = await _channel.invokeMethod<dynamic>(
      'openBluetoothPairingSettings',
    );

    return _parseOperationResult(
      result,
      defaultMessage: 'Bluetooth pairing settings opened.',
    );
  }

  BluetoothPermissionStatus _parsePermission(String? value) {
    switch (value?.toLowerCase().trim()) {
      case 'granted':
        return BluetoothPermissionStatus.granted;
      case 'denied':
        return BluetoothPermissionStatus.denied;
      case 'permanently_denied':
        return BluetoothPermissionStatus.permanentlyDenied;
      case 'restricted':
        return BluetoothPermissionStatus.restricted;
      case 'unavailable':
        return BluetoothPermissionStatus.unavailable;
      default:
        return BluetoothPermissionStatus.unknown;
    }
  }

  BluetoothOperationResult _parseOperationResult(
      dynamic result, {
        required String defaultMessage,
      }) {
    if (result is! Map) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.invalidResponse,
        message: 'Android returned an invalid Bluetooth response.',
      );
    }

    final statusValue = result['status']?.toString();
    final message = result['message']?.toString() ?? defaultMessage;

    final status = _parseOperationStatus(statusValue);

    return BluetoothOperationResult(
      status: status,
      message: message,
      errorCode: result['errorCode']?.toString(),
      isSupported: result['isSupported'] is bool
          ? result['isSupported'] as bool
          : null,
      adapterState: result['adapterState'] == null
          ? null
          : _parseAdapterState(result['adapterState']),
      permissionStatus: result['permissionStatus'] == null
          ? null
          : _parsePermission(result['permissionStatus'].toString()),
    );
  }

  BluetoothOperationStatus _parseOperationStatus(dynamic value) {
    switch (value?.toString().toLowerCase().trim()) {
      case 'success':
        return BluetoothOperationStatus.success;
      case 'unsupported':
        return BluetoothOperationStatus.unsupported;
      case 'permission_denied':
      case 'permissiondenied':
        return BluetoothOperationStatus.permissionDenied;
      case 'permission_permanently_denied':
      case 'permissionpermanentlydenied':
      case 'permanently_denied':
        return BluetoothOperationStatus.permissionPermanentlyDenied;
      case 'adapter_unavailable':
        return BluetoothOperationStatus.adapterUnavailable;
      case 'bluetooth_disabled':
        return BluetoothOperationStatus.bluetoothDisabled;
      case 'user_cancelled':
        return BluetoothOperationStatus.userCancelled;
      case 'platform_unavailable':
        return BluetoothOperationStatus.platformUnavailable;
      case 'platform_error':
        return BluetoothOperationStatus.platformError;
      case 'invalid_response':
        return BluetoothOperationStatus.invalidResponse;
      case 'error':
        return BluetoothOperationStatus.error;
      default:
        return BluetoothOperationStatus.invalidResponse;
    }
  }

  BluetoothAdapterState _parseAdapterState(dynamic value) {
    switch (value?.toString().toLowerCase().trim()) {
      case 'enabled':
      case 'on':
        return BluetoothAdapterState.enabled;
      case 'disabled':
      case 'off':
        return BluetoothAdapterState.disabled;
      case 'enabling':
      case 'turning_on':
        return BluetoothAdapterState.enabling;
      case 'disabling':
      case 'turning_off':
        return BluetoothAdapterState.disabling;
      case 'unavailable':
        return BluetoothAdapterState.unavailable;
      default:
        return BluetoothAdapterState.unknown;
    }
  }
}

// =============================================================================
// BLUETOOTH SERVICE
// =============================================================================

class BluetoothService {
  final BluetoothPlatform platform;

  BluetoothSnapshot _snapshot = BluetoothSnapshot.initial();

  BluetoothService({
    BluetoothPlatform? platform,
  }) : platform = platform ?? MethodChannelBluetoothPlatform();

  BluetoothSnapshot get snapshot => _snapshot;

  bool get isSupported => _snapshot.isSupported;

  bool get isEnabled => _snapshot.isEnabled;

  BluetoothAdapterState get adapterState => _snapshot.adapterState;

  BluetoothPermissionStatus get permissionStatus =>
      _snapshot.permissionStatus;

  // ===========================================================================
  // INITIALIZATION / REFRESH
  // ===========================================================================

  Future<BluetoothOperationResult> initialize() async {
    return refresh();
  }

  Future<BluetoothOperationResult> refresh() async {
    try {
      final supported = await platform.isSupported();

      if (!supported) {
        _snapshot = BluetoothSnapshot(
          isSupported: false,
          adapterState: BluetoothAdapterState.unavailable,
          permissionStatus: BluetoothPermissionStatus.unavailable,
          updatedAt: DateTime.now(),
        );

        return BluetoothOperationResult.failure(
          status: BluetoothOperationStatus.unsupported,
          message: 'Bluetooth is not supported on this device.',
          isSupported: false,
          adapterState: BluetoothAdapterState.unavailable,
          permissionStatus: BluetoothPermissionStatus.unavailable,
        );
      }

      final result = await platform.getSnapshot();

      _snapshot = result;

      return BluetoothOperationResult.success(
        message: 'Bluetooth status refreshed.',
        adapterState: result.adapterState,
        permissionStatus: result.permissionStatus,
        isSupported: result.isSupported,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.platformUnavailable,
        message: 'Bluetooth native service is not connected.',
        errorCode: 'missing_plugin',
        error: error,
      );
    } catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.error,
        message: 'Unable to read Bluetooth status.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // PERMISSION CHECK
  // ===========================================================================

  Future<BluetoothOperationResult> checkPermission() async {
    try {
      final permission = await platform.checkPermission();

      _updatePermission(permission);

      switch (permission) {
        case BluetoothPermissionStatus.granted:
          return BluetoothOperationResult.success(
            message: 'Bluetooth permission is granted.',
            permissionStatus: permission,
          );

        case BluetoothPermissionStatus.denied:
          return BluetoothOperationResult.failure(
            status: BluetoothOperationStatus.permissionDenied,
            message: 'Bluetooth permission has not been granted.',
            permissionStatus: permission,
          );

        case BluetoothPermissionStatus.permanentlyDenied:
          return BluetoothOperationResult.failure(
            status: BluetoothOperationStatus.permissionPermanentlyDenied,
            message: 'Bluetooth permission is permanently denied.',
            permissionStatus: permission,
          );

        case BluetoothPermissionStatus.restricted:
          return BluetoothOperationResult.failure(
            status: BluetoothOperationStatus.permissionDenied,
            message: 'Bluetooth permission is restricted on this device.',
            permissionStatus: permission,
          );

        case BluetoothPermissionStatus.unavailable:
          return BluetoothOperationResult.failure(
            status: BluetoothOperationStatus.platformUnavailable,
            message: 'Bluetooth permission service is unavailable.',
            permissionStatus: permission,
          );

        case BluetoothPermissionStatus.unknown:
          return BluetoothOperationResult.failure(
            status: BluetoothOperationStatus.error,
            message: 'Bluetooth permission status is unknown.',
            permissionStatus: permission,
          );
      }
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.platformUnavailable,
        message: 'Bluetooth permission service is not connected.',
        error: error,
      );
    } catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.error,
        message: 'Unable to check Bluetooth permission.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // REQUEST PERMISSION
  // ===========================================================================

  Future<BluetoothOperationResult> requestPermission() async {
    try {
      final permission = await platform.requestPermission();

      _updatePermission(permission);

      if (permission == BluetoothPermissionStatus.granted) {
        await refresh();

        return BluetoothOperationResult.success(
          message: 'Bluetooth permission granted.',
          permissionStatus: permission,
        );
      }

      if (permission == BluetoothPermissionStatus.permanentlyDenied) {
        return BluetoothOperationResult.failure(
          status: BluetoothOperationStatus.permissionPermanentlyDenied,
          message:
          'Bluetooth permission is permanently denied. Enable it in app settings.',
          permissionStatus: permission,
        );
      }

      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.permissionDenied,
        message: 'Bluetooth permission was not granted.',
        permissionStatus: permission,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.platformUnavailable,
        message: 'Bluetooth permission service is not connected.',
        error: error,
      );
    } catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.error,
        message: 'Unable to request Bluetooth permission.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // ENABLE / DISABLE
  // ===========================================================================

  Future<BluetoothOperationResult> enable() {
    return setEnabled(true);
  }

  Future<BluetoothOperationResult> disable() {
    return setEnabled(false);
  }

  Future<BluetoothOperationResult> toggle() async {
    final refreshResult = await refresh();

    if (!refreshResult.isSuccess) {
      return refreshResult;
    }

    return setEnabled(!_snapshot.isEnabled);
  }

  Future<BluetoothOperationResult> setEnabled(bool enabled) async {
    if (!_snapshot.isSupported) {
      final refreshResult = await refresh();

      if (!refreshResult.isSuccess) {
        return refreshResult;
      }
    }

    if (!_snapshot.isSupported) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.unsupported,
        message: 'This device does not support Bluetooth.',
      );
    }

    final permissionResult = await checkPermission();

    if (!permissionResult.isSuccess) {
      return permissionResult;
    }

    try {
      final result = await platform.setEnabled(enabled);

      // Android may refuse direct toggling on modern versions.
      // Never assume that a request means the adapter changed state.
      if (result.isSuccess) {
        await refresh();

        if (_snapshot.isEnabled == enabled) {
          return BluetoothOperationResult.success(
            message: enabled
                ? 'Bluetooth is enabled.'
                : 'Bluetooth is disabled.',
            adapterState: _snapshot.adapterState,
            permissionStatus: _snapshot.permissionStatus,
            isSupported: _snapshot.isSupported,
          );
        }

        return BluetoothOperationResult.failure(
          status: BluetoothOperationStatus.platformError,
          message:
          'Android did not confirm the requested Bluetooth state.',
          adapterState: _snapshot.adapterState,
          permissionStatus: _snapshot.permissionStatus,
          isSupported: _snapshot.isSupported,
        );
      }

      await refresh();
      return result;
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.platformUnavailable,
        message: 'Bluetooth native service is not connected.',
        error: error,
      );
    } catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.error,
        message: 'Unable to change Bluetooth state.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // OPEN ANDROID SETTINGS
  // ===========================================================================

  Future<BluetoothOperationResult> openSettings() async {
    try {
      final result = await platform.openBluetoothSettings();

      if (result.isSuccess) {
        return BluetoothOperationResult.success(
          message: 'Bluetooth settings opened. Change the setting there if needed.',
          adapterState: _snapshot.adapterState,
          permissionStatus: _snapshot.permissionStatus,
          isSupported: _snapshot.isSupported,
        );
      }

      return result;
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.platformUnavailable,
        message: 'Unable to open Bluetooth settings.',
        error: error,
      );
    } catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.error,
        message: 'Unable to open Bluetooth settings.',
        error: error,
      );
    }
  }

  Future<BluetoothOperationResult> openPairingSettings() async {
    try {
      return await platform.openPairingSettings();
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.platformUnavailable,
        message: 'Unable to open Bluetooth pairing settings.',
        error: error,
      );
    } catch (error) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.error,
        message: 'Unable to open Bluetooth pairing settings.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // INTERNAL HELPERS
  // ===========================================================================

  void _updatePermission(BluetoothPermissionStatus permission) {
    _snapshot = BluetoothSnapshot(
      isSupported: _snapshot.isSupported,
      adapterState: _snapshot.adapterState,
      permissionStatus: permission,
      deviceName: _snapshot.deviceName,
      updatedAt: DateTime.now(),
    );
  }

  BluetoothOperationResult _platformFailure(
      PlatformException error,
      ) {
    final code = error.code.toLowerCase();

    if (code.contains('permanent') && code.contains('permission')) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.permissionPermanentlyDenied,
        message: error.message ??
            'Bluetooth permission is permanently denied. Enable it in app settings.',
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('permission')) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.permissionDenied,
        message: error.message ?? 'Bluetooth permission was denied.',
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('unsupported')) {
      return BluetoothOperationResult.failure(
        status: BluetoothOperationStatus.unsupported,
        message: error.message ?? 'Bluetooth is unsupported.',
        errorCode: error.code,
        error: error,
      );
    }

    return BluetoothOperationResult.failure(
      status: BluetoothOperationStatus.platformError,
      message: error.message ?? 'Android Bluetooth operation failed.',
      errorCode: error.code,
      error: error,
    );
  }
}
