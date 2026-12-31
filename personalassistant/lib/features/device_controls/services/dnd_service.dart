import 'package:flutter/services.dart';

// =============================================================================
// DND ENUMS
// =============================================================================

enum DndMode {
  off,
  priorityOnly,
  alarmsOnly,
  totalSilence,
  unknown,
}

enum DndPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  unavailable,
  unknown,
}

enum DndOperationStatus {
  success,
  permissionDenied,
  permissionPermanentlyDenied,
  unsupported,
  userCancelled,
  platformUnavailable,
  platformError,
  invalidResponse,
  error,
}

// =============================================================================
// DND RESULT
// =============================================================================

class DndOperationResult {
  final DndOperationStatus status;
  final String message;
  final DndMode? mode;
  final DndPermissionStatus? permissionStatus;
  final String? errorCode;
  final Object? error;

  const DndOperationResult({
    required this.status,
    required this.message,
    this.mode,
    this.permissionStatus,
    this.errorCode,
    this.error,
  });

  bool get isSuccess => status == DndOperationStatus.success;

  bool get isFailure => !isSuccess;

  factory DndOperationResult.success({
    required String message,
    DndMode? mode,
    DndPermissionStatus? permissionStatus,
  }) {
    return DndOperationResult(
      status: DndOperationStatus.success,
      message: message,
      mode: mode,
      permissionStatus: permissionStatus,
    );
  }

  factory DndOperationResult.failure({
    required DndOperationStatus status,
    required String message,
    DndMode? mode,
    DndPermissionStatus? permissionStatus,
    String? errorCode,
    Object? error,
  }) {
    return DndOperationResult(
      status: status,
      message: message,
      mode: mode,
      permissionStatus: permissionStatus,
      errorCode: errorCode,
      error: error,
    );
  }
}

// =============================================================================
// DND SNAPSHOT
// =============================================================================

class DndSnapshot {
  final bool isSupported;
  final bool isEnabled;
  final DndMode mode;
  final DndPermissionStatus permissionStatus;
  final DateTime updatedAt;

  const DndSnapshot({
    required this.isSupported,
    required this.isEnabled,
    required this.mode,
    required this.permissionStatus,
    required this.updatedAt,
  });

  bool get hasPermission =>
      permissionStatus == DndPermissionStatus.granted;

  factory DndSnapshot.initial() {
    return DndSnapshot(
      isSupported: false,
      isEnabled: false,
      mode: DndMode.unknown,
      permissionStatus: DndPermissionStatus.unknown,
      updatedAt: DateTime.now(),
    );
  }

  factory DndSnapshot.fromMap(Map<dynamic, dynamic> map) {
    final mode = _parseMode(map['mode'] ?? map['interruptionFilter']);

    final enabledValue = _readBool(map['isEnabled']);
    final inferredEnabled = mode == DndMode.unknown
        ? false
        : mode != DndMode.off;

    return DndSnapshot(
      isSupported: _readBool(map['isSupported']) ?? true,
      isEnabled: enabledValue ?? inferredEnabled,
      mode: mode,
      permissionStatus: _parsePermission(
        map['permissionStatus'],
      ),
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

  static DndMode _parseMode(dynamic value) {
    if (value is num) {
      switch (value.toInt()) {
      // Android NotificationManager.INTERRUPTION_FILTER_* values:
      // ALL = 1, PRIORITY = 2, NONE = 3, ALARMS = 4.
        case 1:
          return DndMode.off;
        case 2:
          return DndMode.priorityOnly;
        case 3:
          return DndMode.totalSilence;
        case 4:
          return DndMode.alarmsOnly;
        default:
          return DndMode.unknown;
      }
    }

    switch (value?.toString().toLowerCase().trim()) {
      case 'off':
      case 'all':
      case 'interruption_filter_all':
        return DndMode.off;

      case 'priority':
      case 'priority_only':
      case 'priorityonly':
        return DndMode.priorityOnly;

      case 'alarms':
      case 'alarms_only':
      case 'alarmsonly':
        return DndMode.alarmsOnly;

      case 'none':
      case 'total_silence':
      case 'totalsilence':
        return DndMode.totalSilence;

      default:
        return DndMode.unknown;
    }
  }

  static DndPermissionStatus _parsePermission(dynamic value) {
    switch (value?.toString().toLowerCase().trim()) {
      case 'granted':
        return DndPermissionStatus.granted;

      case 'denied':
        return DndPermissionStatus.denied;

      case 'permanently_denied':
      case 'permanentlydenied':
        return DndPermissionStatus.permanentlyDenied;

      case 'restricted':
        return DndPermissionStatus.restricted;

      case 'unavailable':
        return DndPermissionStatus.unavailable;

      default:
        return DndPermissionStatus.unknown;
    }
  }
}

// =============================================================================
// DND PLATFORM CONTRACT
// =============================================================================

abstract class DndPlatform {
  Future<DndSnapshot> getSnapshot();

  Future<DndPermissionStatus> checkPermission();

  /// Opens Android Notification Policy Access settings.
  Future<DndOperationResult> requestPermission();

  /// Sets DND to total silence when enabled, or off when disabled.
  Future<DndOperationResult> setEnabled(bool enabled);

  /// Sets a specific Android interruption filter.
  Future<DndOperationResult> setMode(DndMode mode);

  /// Opens Android's general Do Not Disturb settings.
  Future<DndOperationResult> openDndSettings();
}

// =============================================================================
// METHOD CHANNEL DND PLATFORM
// =============================================================================

class MethodChannelDndPlatform implements DndPlatform {
  static const MethodChannel _channel = MethodChannel(
    'com.personalassistant.kutty/dnd',
  );

  @override
  Future<DndSnapshot> getSnapshot() async {
    final result = await _channel.invokeMethod<dynamic>(
      'getDndSnapshot',
    );

    if (result is! Map) {
      throw const FormatException(
        'Invalid DND snapshot returned by Android.',
      );
    }

    return DndSnapshot.fromMap(result);
  }

  @override
  Future<DndPermissionStatus> checkPermission() async {
    final result = await _channel.invokeMethod<dynamic>(
      'checkDndPermission',
    );

    return _parsePermission(result);
  }

  @override
  Future<DndOperationResult> requestPermission() async {
    final result = await _channel.invokeMethod<dynamic>(
      'requestDndPermission',
    );

    return _parseOperationResult(
      result,
      defaultMessage: 'DND permission settings opened.',
    );
  }

  @override
  Future<DndOperationResult> setEnabled(bool enabled) async {
    final result = await _channel.invokeMethod<dynamic>(
      'setDndEnabled',
      <String, dynamic>{
        'enabled': enabled,
      },
    );

    return _parseOperationResult(
      result,
      defaultMessage: enabled
          ? 'Do Not Disturb enabled.'
          : 'Do Not Disturb disabled.',
    );
  }

  @override
  Future<DndOperationResult> setMode(DndMode mode) async {
    final result = await _channel.invokeMethod<dynamic>(
      'setDndMode',
      <String, dynamic>{
        'mode': _modeToNative(mode),
      },
    );

    return _parseOperationResult(
      result,
      defaultMessage: 'Do Not Disturb mode updated.',
    );
  }

  @override
  Future<DndOperationResult> openDndSettings() async {
    final result = await _channel.invokeMethod<dynamic>(
      'openDndSettings',
    );

    return _parseOperationResult(
      result,
      defaultMessage: 'Do Not Disturb settings opened.',
    );
  }

  String _modeToNative(DndMode mode) {
    switch (mode) {
      case DndMode.off:
        return 'off';
      case DndMode.priorityOnly:
        return 'priority';
      case DndMode.alarmsOnly:
        return 'alarms';
      case DndMode.totalSilence:
        return 'none';
      case DndMode.unknown:
        return 'unknown';
    }
  }

  DndPermissionStatus _parsePermission(dynamic value) {
    switch (value?.toString().toLowerCase().trim()) {
      case 'granted':
        return DndPermissionStatus.granted;
      case 'denied':
        return DndPermissionStatus.denied;
      case 'permanently_denied':
        return DndPermissionStatus.permanentlyDenied;
      case 'restricted':
        return DndPermissionStatus.restricted;
      case 'unavailable':
        return DndPermissionStatus.unavailable;
      default:
        return DndPermissionStatus.unknown;
    }
  }

  DndOperationResult _parseOperationResult(
      dynamic result, {
        required String defaultMessage,
      }) {
    if (result is! Map) {
      return DndOperationResult.failure(
        status: DndOperationStatus.invalidResponse,
        message: 'Android returned an invalid DND response.',
      );
    }

    final status = _parseOperationStatus(result['status']);
    final message =
        result['message']?.toString() ?? defaultMessage;

    return DndOperationResult(
      status: status,
      message: message,
      mode: result['mode'] == null
          ? null
          : DndSnapshot._parseMode(result['mode']),
      permissionStatus: result['permissionStatus'] == null
          ? null
          : _parsePermission(
        result['permissionStatus'].toString(),
      ),
      errorCode: result['errorCode']?.toString(),
      error: result['error'],
    );
  }

  DndOperationStatus _parseOperationStatus(dynamic value) {
    switch (value?.toString().toLowerCase().trim()) {
      case 'success':
        return DndOperationStatus.success;
      case 'permission_denied':
      case 'denied':
        return DndOperationStatus.permissionDenied;
      case 'permission_permanently_denied':
      case 'permanently_denied':
        return DndOperationStatus.permissionPermanentlyDenied;
      case 'unsupported':
        return DndOperationStatus.unsupported;
      case 'user_cancelled':
        return DndOperationStatus.userCancelled;
      case 'platform_unavailable':
        return DndOperationStatus.platformUnavailable;
      case 'platform_error':
        return DndOperationStatus.platformError;
      default:
        return DndOperationStatus.error;
    }
  }
}

// =============================================================================
// DND SERVICE
// =============================================================================

class DndService {
  final DndPlatform platform;

  DndSnapshot _snapshot = DndSnapshot.initial();

  DndService({
    DndPlatform? platform,
  }) : platform = platform ?? MethodChannelDndPlatform();

  // ===========================================================================
  // GETTERS
  // ===========================================================================

  DndSnapshot get snapshot => _snapshot;

  bool get isSupported => _snapshot.isSupported;

  bool get isEnabled => _snapshot.isEnabled;

  DndMode get mode => _snapshot.mode;

  DndPermissionStatus get permissionStatus =>
      _snapshot.permissionStatus;

  bool get hasPermission =>
      _snapshot.permissionStatus == DndPermissionStatus.granted;

  // ===========================================================================
  // INITIALIZATION
  // ===========================================================================

  Future<DndOperationResult> initialize() async {
    return refresh();
  }

  // ===========================================================================
  // REFRESH DND STATUS
  // ===========================================================================

  Future<DndOperationResult> refresh() async {
    try {
      final result = await platform.getSnapshot();

      _snapshot = result;

      if (!result.isSupported) {
        return DndOperationResult.failure(
          status: DndOperationStatus.unsupported,
          message: 'Do Not Disturb is not supported on this device.',
          permissionStatus: result.permissionStatus,
        );
      }

      return DndOperationResult.success(
        message: 'Do Not Disturb status refreshed.',
        mode: result.mode,
        permissionStatus: result.permissionStatus,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.platformUnavailable,
        message: 'DND native service is not connected.',
        errorCode: 'missing_plugin',
        error: error,
      );
    } catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.error,
        message: 'Unable to read Do Not Disturb status.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // CHECK PERMISSION
  // ===========================================================================

  Future<DndOperationResult> checkPermission() async {
    try {
      final permission = await platform.checkPermission();

      _updatePermission(permission);

      switch (permission) {
        case DndPermissionStatus.granted:
          return DndOperationResult.success(
            message: 'Notification Policy Access is granted.',
            permissionStatus: permission,
          );

        case DndPermissionStatus.denied:
          return DndOperationResult.failure(
            status: DndOperationStatus.permissionDenied,
            message:
            'Notification Policy Access is required to control DND.',
            permissionStatus: permission,
          );

        case DndPermissionStatus.permanentlyDenied:
          return DndOperationResult.failure(
            status: DndOperationStatus.permissionPermanentlyDenied,
            message:
            'Notification Policy Access has not been granted. Enable it in Android settings.',
            permissionStatus: permission,
          );

        case DndPermissionStatus.restricted:
          return DndOperationResult.failure(
            status: DndOperationStatus.permissionDenied,
            message:
            'Notification Policy Access is restricted on this device.',
            permissionStatus: permission,
          );

        case DndPermissionStatus.unavailable:
          return DndOperationResult.failure(
            status: DndOperationStatus.unsupported,
            message:
            'Notification Policy Access is unavailable on this device.',
            permissionStatus: permission,
          );

        case DndPermissionStatus.unknown:
          return DndOperationResult.failure(
            status: DndOperationStatus.error,
            message: 'Unable to determine DND permission status.',
            permissionStatus: permission,
          );
      }
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.platformUnavailable,
        message: 'DND permission service is not connected.',
        error: error,
      );
    } catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.error,
        message: 'Unable to check DND permission.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // REQUEST PERMISSION
  // ===========================================================================

  Future<DndOperationResult> requestPermission() async {
    try {
      final result = await platform.requestPermission();

      if (!result.isSuccess) {
        return result;
      }

      // Opening Android settings does not mean permission was granted.
      // Recheck the actual access state.
      final permissionResult = await checkPermission();

      if (permissionResult.isSuccess) {
        await refresh();

        return DndOperationResult.success(
          message: 'Notification Policy Access granted.',
          permissionStatus: DndPermissionStatus.granted,
          mode: _snapshot.mode,
        );
      }

      return DndOperationResult.failure(
        status: permissionResult.status ==
            DndOperationStatus.permissionPermanentlyDenied
            ? DndOperationStatus.permissionPermanentlyDenied
            : DndOperationStatus.permissionDenied,
        message:
        'Return from Android settings after granting Notification Policy Access.',
        permissionStatus: permissionResult.permissionStatus ??
            DndPermissionStatus.denied,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.platformUnavailable,
        message: 'Unable to open DND permission settings.',
        error: error,
      );
    } catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.error,
        message: 'Unable to request DND permission.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // ENABLE DND
  // ===========================================================================

  Future<DndOperationResult> enable() {
    return setEnabled(true);
  }

  // ===========================================================================
  // DISABLE DND
  // ===========================================================================

  Future<DndOperationResult> disable() {
    return setEnabled(false);
  }

  // ===========================================================================
  // TOGGLE DND
  // ===========================================================================

  Future<DndOperationResult> toggle() async {
    final refreshResult = await refresh();

    if (!refreshResult.isSuccess) {
      return refreshResult;
    }

    return setEnabled(!_snapshot.isEnabled);
  }

  // ===========================================================================
  // SET DND ENABLED / DISABLED
  // ===========================================================================

  Future<DndOperationResult> setEnabled(bool enabled) async {
    final permissionResult = await checkPermission();

    if (!permissionResult.isSuccess) {
      return permissionResult;
    }

    try {
      final result = await platform.setEnabled(enabled);

      if (!result.isSuccess) {
        await refresh();
        return result;
      }

      final refreshResult = await refresh();

      if (!refreshResult.isSuccess) {
        return refreshResult;
      }

      if (_snapshot.isEnabled != enabled) {
        return DndOperationResult.failure(
          status: DndOperationStatus.platformError,
          message:
          'Android did not confirm the requested DND state.',
          mode: _snapshot.mode,
          permissionStatus: _snapshot.permissionStatus,
        );
      }

      return DndOperationResult.success(
        message: enabled
            ? 'Do Not Disturb is enabled.'
            : 'Do Not Disturb is disabled.',
        mode: _snapshot.mode,
        permissionStatus: _snapshot.permissionStatus,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.platformUnavailable,
        message: 'DND native service is not connected.',
        error: error,
      );
    } catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.error,
        message: 'Unable to change Do Not Disturb state.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // SET SPECIFIC DND MODE
  // ===========================================================================

  Future<DndOperationResult> setMode(DndMode mode) async {
    if (mode == DndMode.unknown) {
      return DndOperationResult.failure(
        status: DndOperationStatus.error,
        message: 'Invalid Do Not Disturb mode.',
      );
    }

    final permissionResult = await checkPermission();

    if (!permissionResult.isSuccess) {
      return permissionResult;
    }

    try {
      final result = await platform.setMode(mode);

      if (!result.isSuccess) {
        await refresh();
        return result;
      }

      final refreshResult = await refresh();

      if (!refreshResult.isSuccess) {
        return refreshResult;
      }

      if (_snapshot.mode != mode) {
        return DndOperationResult.failure(
          status: DndOperationStatus.platformError,
          message:
          'Android did not confirm the requested DND mode.',
          mode: _snapshot.mode,
          permissionStatus: _snapshot.permissionStatus,
        );
      }

      return DndOperationResult.success(
        message: 'Do Not Disturb mode updated.',
        mode: _snapshot.mode,
        permissionStatus: _snapshot.permissionStatus,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.platformUnavailable,
        message: 'DND native service is not connected.',
        error: error,
      );
    } catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.error,
        message: 'Unable to update DND mode.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // CONVENIENCE MODE METHODS
  // ===========================================================================

  Future<DndOperationResult> enablePriorityOnly() {
    return setMode(DndMode.priorityOnly);
  }

  Future<DndOperationResult> enableAlarmsOnly() {
    return setMode(DndMode.alarmsOnly);
  }

  Future<DndOperationResult> enableTotalSilence() {
    return setMode(DndMode.totalSilence);
  }

  // ===========================================================================
  // OPEN ANDROID DND SETTINGS
  // ===========================================================================

  Future<DndOperationResult> openSettings() async {
    try {
      return await platform.openDndSettings();
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.platformUnavailable,
        message: 'Unable to open DND settings.',
        error: error,
      );
    } catch (error) {
      return DndOperationResult.failure(
        status: DndOperationStatus.error,
        message: 'Unable to open DND settings.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // INTERNAL HELPERS
  // ===========================================================================

  void _updatePermission(DndPermissionStatus permission) {
    _snapshot = DndSnapshot(
      isSupported: _snapshot.isSupported,
      isEnabled: _snapshot.isEnabled,
      mode: _snapshot.mode,
      permissionStatus: permission,
      updatedAt: DateTime.now(),
    );
  }

  DndOperationResult _platformFailure(PlatformException error) {
    final code = error.code.toLowerCase();

    if (code.contains('permission')) {
      return DndOperationResult.failure(
        status: code.contains('permanent')
            ? DndOperationStatus.permissionPermanentlyDenied
            : DndOperationStatus.permissionDenied,
        message:
        error.message ?? 'Notification Policy Access is required.',
        permissionStatus: code.contains('permanent')
            ? DndPermissionStatus.permanentlyDenied
            : DndPermissionStatus.denied,
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('unsupported')) {
      return DndOperationResult.failure(
        status: DndOperationStatus.unsupported,
        message: error.message ?? 'DND is not supported.',
        errorCode: error.code,
        error: error,
      );
    }

    return DndOperationResult.failure(
      status: DndOperationStatus.platformError,
      message: error.message ?? 'Android DND operation failed.',
      errorCode: error.code,
      error: error,
    );
  }
}
