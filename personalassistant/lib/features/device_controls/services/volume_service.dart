import 'package:flutter/services.dart';

// =============================================================================
// VOLUME ENUMS
// =============================================================================

enum AudioVolumeStream {
  media,
  ringtone,
  alarm,
  notification,
  call,
  system,
}

enum VolumeOperationStatus {
  success,
  unsupported,
  invalidValue,
  permissionDenied,
  volumeRestricted,
  streamUnavailable,
  platformUnavailable,
  platformError,
  invalidResponse,
  error,
}

// =============================================================================
// VOLUME RESULT
// =============================================================================

class VolumeOperationResult {
  final VolumeOperationStatus status;
  final String message;
  final AudioVolumeStream? stream;
  final int? volume;
  final int? maxVolume;
  final String? errorCode;
  final Object? error;

  const VolumeOperationResult({
    required this.status,
    required this.message,
    this.stream,
    this.volume,
    this.maxVolume,
    this.errorCode,
    this.error,
  });

  bool get isSuccess => status == VolumeOperationStatus.success;

  bool get isFailure => !isSuccess;

  factory VolumeOperationResult.success({
    required String message,
    AudioVolumeStream? stream,
    int? volume,
    int? maxVolume,
  }) {
    return VolumeOperationResult(
      status: VolumeOperationStatus.success,
      message: message,
      stream: stream,
      volume: volume,
      maxVolume: maxVolume,
    );
  }

  factory VolumeOperationResult.failure({
    required VolumeOperationStatus status,
    required String message,
    AudioVolumeStream? stream,
    int? volume,
    int? maxVolume,
    String? errorCode,
    Object? error,
  }) {
    return VolumeOperationResult(
      status: status,
      message: message,
      stream: stream,
      volume: volume,
      maxVolume: maxVolume,
      errorCode: errorCode,
      error: error,
    );
  }
}

// =============================================================================
// VOLUME STREAM SNAPSHOT
// =============================================================================

class AudioStreamVolume {
  final AudioVolumeStream stream;
  final int currentVolume;
  final int maxVolume;
  final int minVolume;
  final bool isMuted;
  final bool isAvailable;

  const AudioStreamVolume({
    required this.stream,
    required this.currentVolume,
    required this.maxVolume,
    this.minVolume = 0,
    this.isMuted = false,
    this.isAvailable = true,
  });

  int get percentage {
    if (!isAvailable || maxVolume <= minVolume) {
      return 0;
    }

    final value = currentVolume - minVolume;
    final range = maxVolume - minVolume;

    return ((value / range) * 100).round().clamp(0, 100).toInt();
  }

  factory AudioStreamVolume.fromMap(
      Map<dynamic, dynamic> map,
      AudioVolumeStream expectedStream,
      ) {
    final rawMaximum = _readInt(map['maxVolume']) ?? 0;
    final rawMinimum = _readInt(map['minVolume']) ?? 0;
    final minimum = rawMinimum < 0 ? 0 : rawMinimum;
    final maximum = rawMaximum < minimum ? minimum : rawMaximum;
    final current = _readInt(map['currentVolume']) ?? minimum;

    return AudioStreamVolume(
      stream: expectedStream,
      currentVolume: current.clamp(minimum, maximum).toInt(),
      maxVolume: maximum,
      minVolume: minimum,
      isMuted: _readBool(map['isMuted']) ?? false,
      isAvailable: _readBool(map['isAvailable']) ?? true,
    );
  }

  static int? _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value);
    return null;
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
}

// =============================================================================
// VOLUME SNAPSHOT
// =============================================================================

class VolumeSnapshot {
  final bool isSupported;
  final Map<AudioVolumeStream, AudioStreamVolume> streams;
  final DateTime updatedAt;

  VolumeSnapshot({
    required this.isSupported,
    required Map<AudioVolumeStream, AudioStreamVolume> streams,
    required this.updatedAt,
  }) : streams = Map.unmodifiable(streams);

  AudioStreamVolume? volumeFor(AudioVolumeStream stream) {
    return streams[stream];
  }

  int? percentageFor(AudioVolumeStream stream) {
    return streams[stream]?.percentage;
  }

  int? currentVolumeFor(AudioVolumeStream stream) {
    return streams[stream]?.currentVolume;
  }

  int? maxVolumeFor(AudioVolumeStream stream) {
    return streams[stream]?.maxVolume;
  }

  bool? isMuted(AudioVolumeStream stream) {
    return streams[stream]?.isMuted;
  }

  bool get hasAvailableStreams =>
      streams.values.any((item) => item.isAvailable);

  factory VolumeSnapshot.initial() {
    return VolumeSnapshot(
      isSupported: false,
      streams: const {},
      updatedAt: DateTime.now(),
    );
  }

  factory VolumeSnapshot.fromMap(Map<dynamic, dynamic> map) {
    final rawStreams = map['streams'];
    final parsedStreams = <AudioVolumeStream, AudioStreamVolume>{};

    if (rawStreams is Map) {
      for (final entry in rawStreams.entries) {
        final stream = _parseStream(entry.key);

        if (stream == null || entry.value is! Map) {
          continue;
        }

        parsedStreams[stream] = AudioStreamVolume.fromMap(
          entry.value as Map,
          stream,
        );
      }
    }

    return VolumeSnapshot(
      isSupported: _readBool(map['isSupported']) ?? true,
      streams: parsedStreams,
      updatedAt: DateTime.now(),
    );
  }

  static AudioVolumeStream? _parseStream(dynamic value) {
    final normalized = value
        ?.toString()
        .toLowerCase()
        .trim()
        .replaceFirst('audiovolumestream.', '');

    switch (normalized) {
      case 'media':
        return AudioVolumeStream.media;
      case 'ringtone':
        return AudioVolumeStream.ringtone;
      case 'alarm':
        return AudioVolumeStream.alarm;
      case 'notification':
        return AudioVolumeStream.notification;
      case 'call':
      case 'voice_call':
        return AudioVolumeStream.call;
      case 'system':
        return AudioVolumeStream.system;
      default:
        return null;
    }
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
}

// =============================================================================
// VOLUME PLATFORM CONTRACT
// =============================================================================

abstract class VolumePlatform {
  Future<bool> isSupported();

  Future<VolumeSnapshot> getSnapshot();

  Future<VolumeOperationResult> setVolume({
    required AudioVolumeStream stream,
    required int percentage,
  });

  Future<VolumeOperationResult> setRawVolume({
    required AudioVolumeStream stream,
    required int volume,
  });

  Future<VolumeOperationResult> adjustVolume({
    required AudioVolumeStream stream,
    required int direction,
  });

  Future<VolumeOperationResult> setMuted({
    required AudioVolumeStream stream,
    required bool muted,
  });

  Future<VolumeOperationResult> openVolumeSettings();
}

// =============================================================================
// METHOD CHANNEL VOLUME PLATFORM
// =============================================================================

class MethodChannelVolumePlatform implements VolumePlatform {
  static const MethodChannel _channel = MethodChannel(
    'com.personalassistant.kutty/volume',
  );

  @override
  Future<bool> isSupported() async {
    final result = await _channel.invokeMethod<bool>(
      'isVolumeControlSupported',
    );

    return result ?? false;
  }

  @override
  Future<VolumeSnapshot> getSnapshot() async {
    final result = await _channel.invokeMethod<dynamic>(
      'getVolumeSnapshot',
    );

    if (result is! Map) {
      throw const FormatException(
        'Invalid volume snapshot returned by Android.',
      );
    }

    return VolumeSnapshot.fromMap(result);
  }

  @override
  Future<VolumeOperationResult> setVolume({
    required AudioVolumeStream stream,
    required int percentage,
  }) async {
    final result = await _channel.invokeMethod<dynamic>(
      'setVolume',
      <String, dynamic>{
        'stream': _streamToNative(stream),
        'percentage': percentage,
      },
    );

    return _parseResult(
      result,
      defaultMessage: 'Volume updated.',
      stream: stream,
    );
  }

  @override
  Future<VolumeOperationResult> setRawVolume({
    required AudioVolumeStream stream,
    required int volume,
  }) async {
    final result = await _channel.invokeMethod<dynamic>(
      'setRawVolume',
      <String, dynamic>{
        'stream': _streamToNative(stream),
        'volume': volume,
      },
    );

    return _parseResult(
      result,
      defaultMessage: 'Volume updated.',
      stream: stream,
    );
  }

  @override
  Future<VolumeOperationResult> adjustVolume({
    required AudioVolumeStream stream,
    required int direction,
  }) async {
    final result = await _channel.invokeMethod<dynamic>(
      'adjustVolume',
      <String, dynamic>{
        'stream': _streamToNative(stream),
        'direction': direction,
      },
    );

    return _parseResult(
      result,
      defaultMessage: 'Volume adjusted.',
      stream: stream,
    );
  }

  @override
  Future<VolumeOperationResult> setMuted({
    required AudioVolumeStream stream,
    required bool muted,
  }) async {
    final result = await _channel.invokeMethod<dynamic>(
      'setVolumeMuted',
      <String, dynamic>{
        'stream': _streamToNative(stream),
        'muted': muted,
      },
    );

    return _parseResult(
      result,
      defaultMessage: muted ? 'Volume muted.' : 'Volume unmuted.',
      stream: stream,
    );
  }

  @override
  Future<VolumeOperationResult> openVolumeSettings() async {
    final result = await _channel.invokeMethod<dynamic>(
      'openVolumeSettings',
    );

    return _parseResult(
      result,
      defaultMessage: 'Sound settings opened.',
    );
  }

  String _streamToNative(AudioVolumeStream stream) {
    switch (stream) {
      case AudioVolumeStream.media:
        return 'media';
      case AudioVolumeStream.ringtone:
        return 'ringtone';
      case AudioVolumeStream.alarm:
        return 'alarm';
      case AudioVolumeStream.notification:
        return 'notification';
      case AudioVolumeStream.call:
        return 'call';
      case AudioVolumeStream.system:
        return 'system';
    }
  }

  VolumeOperationResult _parseResult(
      dynamic result, {
        required String defaultMessage,
        AudioVolumeStream? stream,
      }) {
    if (result is! Map) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.invalidResponse,
        message: 'Android returned an invalid volume response.',
        stream: stream,
      );
    }

    return VolumeOperationResult(
      status: _parseStatus(result['status']),
      message: result['message']?.toString() ?? defaultMessage,
      stream: stream,
      volume: _readInt(result['volume']),
      maxVolume: _readInt(result['maxVolume']),
      errorCode: result['errorCode']?.toString(),
      error: result['error'],
    );
  }

  VolumeOperationStatus _parseStatus(dynamic value) {
    switch (value?.toString().toLowerCase().trim()) {
      case 'success':
        return VolumeOperationStatus.success;
      case 'unsupported':
        return VolumeOperationStatus.unsupported;
      case 'invalid_value':
      case 'invalid-value':
      case 'invalidvalue':
        return VolumeOperationStatus.invalidValue;
      case 'permission_denied':
        return VolumeOperationStatus.permissionDenied;
      case 'volume_restricted':
      case 'volume-restricted':
        return VolumeOperationStatus.volumeRestricted;
      case 'stream_unavailable':
      case 'stream-unavailable':
        return VolumeOperationStatus.streamUnavailable;
      case 'platform_unavailable':
        return VolumeOperationStatus.platformUnavailable;
      case 'platform_error':
        return VolumeOperationStatus.platformError;
      case 'invalid_response':
      case 'invalid-response':
        return VolumeOperationStatus.invalidResponse;
      default:
        return VolumeOperationStatus.error;
    }
  }

  int? _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value);
    return null;
  }
}

// =============================================================================
// VOLUME SERVICE
// =============================================================================

class VolumeService {
  final VolumePlatform platform;

  VolumeSnapshot _snapshot = VolumeSnapshot.initial();

  VolumeService({
    VolumePlatform? platform,
  }) : platform = platform ?? MethodChannelVolumePlatform();

  // ===========================================================================
  // GETTERS
  // ===========================================================================

  VolumeSnapshot get snapshot => _snapshot;

  bool get isSupported => _snapshot.isSupported;

  int? get mediaVolume =>
      _snapshot.percentageFor(AudioVolumeStream.media);

  int? get ringtoneVolume =>
      _snapshot.percentageFor(AudioVolumeStream.ringtone);

  int? get alarmVolume =>
      _snapshot.percentageFor(AudioVolumeStream.alarm);

  int? get notificationVolume =>
      _snapshot.percentageFor(AudioVolumeStream.notification);

  int? get callVolume =>
      _snapshot.percentageFor(AudioVolumeStream.call);

  // ===========================================================================
  // INITIALIZATION
  // ===========================================================================

  Future<VolumeOperationResult> initialize() async {
    return refresh();
  }

  // ===========================================================================
  // REFRESH
  // ===========================================================================

  Future<VolumeOperationResult> refresh() async {
    try {
      final supported = await platform.isSupported();

      if (!supported) {
        _snapshot = VolumeSnapshot(
          isSupported: false,
          streams: const {},
          updatedAt: DateTime.now(),
        );

        return VolumeOperationResult.failure(
          status: VolumeOperationStatus.unsupported,
          message: 'Volume control is not supported on this device.',
        );
      }

      final result = await platform.getSnapshot();

      _snapshot = result;

      return VolumeOperationResult.success(
        message: 'Device volume refreshed.',
      );
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.platformUnavailable,
        message: 'Volume native service is not connected.',
        errorCode: 'missing_plugin',
        error: error,
      );
    } on FormatException catch (error) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.invalidResponse,
        message: 'Android returned an invalid volume snapshot.',
        errorCode: 'invalid_snapshot',
        error: error,
      );
    } catch (error) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.error,
        message: 'Unable to read device volume.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // GET STREAM VOLUME
  // ===========================================================================

  AudioStreamVolume? getStreamVolume(AudioVolumeStream stream) {
    return _snapshot.volumeFor(stream);
  }

  int? getStreamPercentage(AudioVolumeStream stream) {
    return _snapshot.percentageFor(stream);
  }

  // ===========================================================================
  // SET MEDIA VOLUME
  // ===========================================================================

  Future<VolumeOperationResult> setMediaVolume(int percentage) {
    return setVolume(
      percentage,
      stream: AudioVolumeStream.media,
    );
  }

  // ===========================================================================
  // SET RINGTONE VOLUME
  // ===========================================================================

  Future<VolumeOperationResult> setRingtoneVolume(int percentage) {
    return setVolume(
      percentage,
      stream: AudioVolumeStream.ringtone,
    );
  }

  // ===========================================================================
  // SET ALARM VOLUME
  // ===========================================================================

  Future<VolumeOperationResult> setAlarmVolume(int percentage) {
    return setVolume(
      percentage,
      stream: AudioVolumeStream.alarm,
    );
  }

  // ===========================================================================
  // SET NOTIFICATION VOLUME
  // ===========================================================================

  Future<VolumeOperationResult> setNotificationVolume(int percentage) {
    return setVolume(
      percentage,
      stream: AudioVolumeStream.notification,
    );
  }

  // ===========================================================================
  // SET CALL VOLUME
  // ===========================================================================

  Future<VolumeOperationResult> setCallVolume(int percentage) {
    return setVolume(
      percentage,
      stream: AudioVolumeStream.call,
    );
  }

  // ===========================================================================
  // SET VOLUME BY PERCENTAGE
  // ===========================================================================

  Future<VolumeOperationResult> setVolume(
      int percentage, {
        AudioVolumeStream stream = AudioVolumeStream.media,
      }) async {
    if (percentage < 0 || percentage > 100) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.invalidValue,
        message: 'Volume must be between 0 and 100.',
        stream: stream,
      );
    }

    return _performOperation(
      stream: stream,
      operation: () => platform.setVolume(
        stream: stream,
        percentage: percentage,
      ),
      successMessage: 'Volume updated.',
    );
  }

  // ===========================================================================
  // SET RAW ANDROID VOLUME
  // ===========================================================================

  Future<VolumeOperationResult> setRawVolume(
      int volume, {
        AudioVolumeStream stream = AudioVolumeStream.media,
      }) async {
    if (volume < 0) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.invalidValue,
        message: 'Volume cannot be negative.',
        stream: stream,
      );
    }

    final currentStream = _snapshot.volumeFor(stream);

    if (currentStream == null || !currentStream.isAvailable) {
      final refreshResult = await refresh();

      if (!refreshResult.isSuccess) {
        return refreshResult;
      }
    }

    final updatedStream = _snapshot.volumeFor(stream);

    if (updatedStream == null || !updatedStream.isAvailable) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.streamUnavailable,
        message: 'This audio stream is unavailable.',
        stream: stream,
      );
    }

    if (volume > updatedStream.maxVolume) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.invalidValue,
        message:
        'Volume cannot exceed ${updatedStream.maxVolume}.',
        stream: stream,
        maxVolume: updatedStream.maxVolume,
      );
    }

    return _performOperation(
      stream: stream,
      operation: () => platform.setRawVolume(
        stream: stream,
        volume: volume,
      ),
      successMessage: 'Volume updated.',
    );
  }

  // ===========================================================================
  // INCREASE VOLUME
  // ===========================================================================

  Future<VolumeOperationResult> increaseVolume({
    AudioVolumeStream stream = AudioVolumeStream.media,
  }) {
    return adjustVolume(
      direction: 1,
      stream: stream,
    );
  }

  // ===========================================================================
  // DECREASE VOLUME
  // ===========================================================================

  Future<VolumeOperationResult> decreaseVolume({
    AudioVolumeStream stream = AudioVolumeStream.media,
  }) {
    return adjustVolume(
      direction: -1,
      stream: stream,
    );
  }

  // ===========================================================================
  // ADJUST VOLUME
  // ===========================================================================

  Future<VolumeOperationResult> adjustVolume({
    required int direction,
    AudioVolumeStream stream = AudioVolumeStream.media,
  }) async {
    if (direction != 1 && direction != -1) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.invalidValue,
        message: 'Volume direction must be 1 or -1.',
        stream: stream,
      );
    }

    return _performOperation(
      stream: stream,
      operation: () => platform.adjustVolume(
        stream: stream,
        direction: direction,
      ),
      successMessage: 'Volume adjusted.',
    );
  }

  // ===========================================================================
  // MUTE
  // ===========================================================================

  Future<VolumeOperationResult> mute({
    AudioVolumeStream stream = AudioVolumeStream.media,
  }) {
    return setMuted(
      true,
      stream: stream,
    );
  }

  // ===========================================================================
  // UNMUTE
  // ===========================================================================

  Future<VolumeOperationResult> unmute({
    AudioVolumeStream stream = AudioVolumeStream.media,
  }) {
    return setMuted(
      false,
      stream: stream,
    );
  }

  // ===========================================================================
  // SET MUTE STATE
  // ===========================================================================

  Future<VolumeOperationResult> setMuted(
      bool muted, {
        AudioVolumeStream stream = AudioVolumeStream.media,
      }) async {
    return _performOperation(
      stream: stream,
      operation: () => platform.setMuted(
        stream: stream,
        muted: muted,
      ),
      successMessage: muted ? 'Volume muted.' : 'Volume unmuted.',
    );
  }

  // ===========================================================================
  // OPEN ANDROID SOUND SETTINGS
  // ===========================================================================

  Future<VolumeOperationResult> openSettings() async {
    try {
      return await platform.openVolumeSettings();
    } on PlatformException catch (error) {
      return _platformFailure(error);
    } on MissingPluginException catch (error) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.platformUnavailable,
        message: 'Unable to open sound settings.',
        error: error,
      );
    } catch (error) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.error,
        message: 'Unable to open sound settings.',
        error: error,
      );
    }
  }

  // ===========================================================================
  // INTERNAL OPERATION HANDLER
  // ===========================================================================

  Future<VolumeOperationResult> _performOperation({
    required AudioVolumeStream stream,
    required Future<VolumeOperationResult> Function() operation,
    required String successMessage,
  }) async {
    if (!_snapshot.isSupported) {
      final refreshResult = await refresh();

      if (!refreshResult.isSuccess) {
        return refreshResult;
      }
    }

    if (!_snapshot.isSupported) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.unsupported,
        message: 'Volume control is not supported.',
        stream: stream,
      );
    }

    final currentStream = _snapshot.volumeFor(stream);

    if (currentStream == null || !currentStream.isAvailable) {
      final refreshResult = await refresh();

      if (!refreshResult.isSuccess) {
        return refreshResult;
      }
    }

    final updatedStream = _snapshot.volumeFor(stream);

    if (updatedStream == null || !updatedStream.isAvailable) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.streamUnavailable,
        message: 'The selected audio stream is unavailable.',
        stream: stream,
      );
    }

    try {
      final result = await operation();

      if (!result.isSuccess) {
        await refresh();
        return result;
      }

      final refreshResult = await refresh();

      if (!refreshResult.isSuccess) {
        return refreshResult;
      }

      final actualStream = _snapshot.volumeFor(stream);

      if (actualStream == null || !actualStream.isAvailable) {
        return VolumeOperationResult.failure(
          status: VolumeOperationStatus.streamUnavailable,
          message: 'Unable to verify the updated volume.',
          stream: stream,
        );
      }

      return VolumeOperationResult.success(
        message: result.message.isNotEmpty
            ? result.message
            : successMessage,
        stream: stream,
        volume: actualStream.currentVolume,
        maxVolume: actualStream.maxVolume,
      );
    } on PlatformException catch (error) {
      return _platformFailure(error, stream: stream);
    } on MissingPluginException catch (error) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.platformUnavailable,
        message: 'Volume native service is not connected.',
        stream: stream,
        error: error,
      );
    } catch (error) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.error,
        message: 'Unable to perform volume operation.',
        stream: stream,
        error: error,
      );
    }
  }

  // ===========================================================================
  // PLATFORM ERROR MAPPING
  // ===========================================================================

  VolumeOperationResult _platformFailure(
      PlatformException error, {
        AudioVolumeStream? stream,
      }) {
    final code = error.code.toLowerCase();

    if (code.contains('permission') || code.contains('security')) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.permissionDenied,
        message: error.message ?? 'Volume permission was denied.',
        stream: stream,
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('restricted')) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.volumeRestricted,
        message:
        error.message ?? 'This volume stream is restricted.',
        stream: stream,
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('stream_unavailable') ||
        code.contains('stream-unavailable')) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.streamUnavailable,
        message:
        error.message ?? 'This audio stream is unavailable.',
        stream: stream,
        errorCode: error.code,
        error: error,
      );
    }

    if (code.contains('unsupported')) {
      return VolumeOperationResult.failure(
        status: VolumeOperationStatus.unsupported,
        message: error.message ?? 'Volume control is unsupported.',
        stream: stream,
        errorCode: error.code,
        error: error,
      );
    }

    return VolumeOperationResult.failure(
      status: VolumeOperationStatus.platformError,
      message: error.message ?? 'Android volume operation failed.',
      stream: stream,
      errorCode: error.code,
      error: error,
    );
  }
}
