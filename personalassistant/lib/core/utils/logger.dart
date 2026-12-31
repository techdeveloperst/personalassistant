
import 'dart:developer' as developer;

/// Centralised logging utility for Personal Assistant - Kutty.
///
/// Features:
/// - Debug, info, warning, error and critical logs
/// - Feature-based log categories
/// - Optional error and stack trace details
/// - Debug-mode logging control
/// - Production-safe logging defaults
/// - Sensitive-data protection
/// - Consistent log formatting
///
/// IMPORTANT:
/// Never log passwords, recovery PINs, access tokens, private notes,
/// message contents, contact details or other sensitive user data.
abstract final class AppLogger {
  AppLogger._();

  // ---------------------------------------------------------------------------
  // CONFIGURATION
  // ---------------------------------------------------------------------------

  /// Whether debug logs are enabled.
  ///
  /// Set this to false in production builds.
  static bool _enabled = !const bool.fromEnvironment('dart.vm.product');

  /// Whether debug-level messages should be printed.
  static bool _debugEnabled = !const bool.fromEnvironment('dart.vm.product');

  /// Whether stack traces should be included in error logs.
  static bool _includeStackTrace = true;

  /// Optional application-wide log prefix.
  static const String _appName = 'Kutty';

  /// Configure logger behaviour during app startup.
  static void configure({
    bool? enabled,
    bool? debugEnabled,
    bool? includeStackTrace,
  }) {
    if (enabled != null) {
      _enabled = enabled;
    }

    if (debugEnabled != null) {
      _debugEnabled = debugEnabled;
    }

    if (includeStackTrace != null) {
      _includeStackTrace = includeStackTrace;
    }
  }

  /// Enables or disables all logging.
  static void setEnabled(bool value) {
    _enabled = value;
  }

  /// Enables or disables debug messages.
  static void setDebugEnabled(bool value) {
    _debugEnabled = value;
  }

  // ---------------------------------------------------------------------------
  // LOG LEVELS
  // ---------------------------------------------------------------------------

  /// Logs a debug message.
  ///
  /// Use for development-only details such as state transitions.
  static void debug(
      String message, {
        String tag = 'GENERAL',
        Object? data,
      }) {
    if (!_enabled || !_debugEnabled) return;

    _write(
      level: 500,
      levelName: 'DEBUG',
      message: message,
      tag: tag,
      data: data,
    );
  }

  /// Logs an informational message.
  ///
  /// Use for normal application events.
  static void info(
      String message, {
        String tag = 'GENERAL',
        Object? data,
      }) {
    if (!_enabled) return;

    _write(
      level: 800,
      levelName: 'INFO',
      message: message,
      tag: tag,
      data: data,
    );
  }

  /// Logs a warning message.
  ///
  /// Use for recoverable problems or unexpected conditions.
  static void warning(
      String message, {
        String tag = 'GENERAL',
        Object? error,
        StackTrace? stackTrace,
        Object? data,
      }) {
    if (!_enabled) return;

    _write(
      level: 900,
      levelName: 'WARNING',
      message: message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
      data: data,
    );
  }

  /// Logs an error message.
  ///
  /// Use when an operation fails.
  static void error(
      String message, {
        String tag = 'GENERAL',
        Object? error,
        StackTrace? stackTrace,
        Object? data,
      }) {
    if (!_enabled) return;

    _write(
      level: 1000,
      levelName: 'ERROR',
      message: message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
      data: data,
    );
  }

  /// Logs a critical application failure.
  ///
  /// Use for serious failures requiring attention.
  static void critical(
      String message, {
        String tag = 'GENERAL',
        Object? error,
        StackTrace? stackTrace,
        Object? data,
      }) {
    if (!_enabled) return;

    _write(
      level: 1200,
      levelName: 'CRITICAL',
      message: message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
      data: data,
    );
  }

  // ---------------------------------------------------------------------------
  // INTERNAL LOG WRITER
  // ---------------------------------------------------------------------------

  static void _write({
    required int level,
    required String levelName,
    required String message,
    required String tag,
    Object? error,
    StackTrace? stackTrace,
    Object? data,
  }) {
    final DateTime timestamp = DateTime.now();

    final String formattedTimestamp =
        '${timestamp.year.toString().padLeft(4, '0')}-'
        '${timestamp.month.toString().padLeft(2, '0')}-'
        '${timestamp.day.toString().padLeft(2, '0')} '
        '${timestamp.hour.toString().padLeft(2, '0')}:'
        '${timestamp.minute.toString().padLeft(2, '0')}:'
        '${timestamp.second.toString().padLeft(2, '0')}.'
        '${timestamp.millisecond.toString().padLeft(3, '0')}';

    final String safeTag = _sanitizeTag(tag);
    final String safeMessage = _sanitizeMessage(message);

    final StringBuffer buffer = StringBuffer()
      ..write('[$_appName]')
      ..write('[$formattedTimestamp]')
      ..write('[$levelName]')
      ..write('[$safeTag] ')
      ..write(safeMessage);

    if (data != null) {
      buffer
        ..write('\nData: ')
        ..write(_safeObject(data));
    }

    if (error != null) {
      buffer
        ..write('\nError: ')
        ..write(_safeObject(error));
    }

    final StackTrace? effectiveStackTrace =
        stackTrace ?? (error != null && _includeStackTrace ? StackTrace.current : null);

    if (effectiveStackTrace != null && _includeStackTrace) {
      buffer
        ..write('\nStack trace:\n')
        ..write(effectiveStackTrace);
    }

    developer.log(
      buffer.toString(),
      name: 'Kutty.$safeTag',
      level: level,
      error: error == null ? null : _safeObject(error),
      stackTrace: effectiveStackTrace,
      time: timestamp,
    );
  }

  // ---------------------------------------------------------------------------
  // FEATURE-SPECIFIC LOGGING
  // ---------------------------------------------------------------------------

  static void auth(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    info(
      message,
      tag: 'AUTH',
      data: error,
    );

    if (error != null) {
      AppLogger.error(
        'Authentication operation failed.',
        tag: 'AUTH',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void database(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      info(message, tag: 'DATABASE');
    } else {
      AppLogger.error(
        message,
        tag: 'DATABASE',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void voice(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      info(message, tag: 'VOICE');
    } else {
      AppLogger.error(
        message,
        tag: 'VOICE',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void command(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      debug(message, tag: 'COMMAND');
    } else {
      AppLogger.error(
        message,
        tag: 'COMMAND',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void permission(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      info(message, tag: 'PERMISSION');
    } else {
      warning(
        message,
        tag: 'PERMISSION',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void network(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      info(message, tag: 'NETWORK');
    } else {
      warning(
        message,
        tag: 'NETWORK',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void appAccess(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      info(message, tag: 'APP_ACCESS');
    } else {
      warning(
        message,
        tag: 'APP_ACCESS',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void routine(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      info(message, tag: 'ROUTINE');
    } else {
      AppLogger.error(
        message,
        tag: 'ROUTINE',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void scheduling(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      info(message, tag: 'SCHEDULING');
    } else {
      AppLogger.error(
        message,
        tag: 'SCHEDULING',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void deviceControl(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      info(message, tag: 'DEVICE_CONTROL');
    } else {
      warning(
        message,
        tag: 'DEVICE_CONTROL',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void communication(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      info(message, tag: 'COMMUNICATION');
    } else {
      warning(
        message,
        tag: 'COMMUNICATION',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static void security(
      String message, {
        Object? error,
        StackTrace? stackTrace,
      }) {
    if (error == null) {
      warning(message, tag: 'SECURITY');
    } else {
      critical(
        message,
        tag: 'SECURITY',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // OPERATION TRACKING
  // ---------------------------------------------------------------------------

  /// Logs the beginning of an operation.
  static void operationStarted(
      String operation, {
        String tag = 'OPERATION',
      }) {
    debug(
      'Operation started: $operation',
      tag: tag,
    );
  }

  /// Logs successful completion of an operation.
  static void operationCompleted(
      String operation, {
        String tag = 'OPERATION',
      }) {
    info(
      'Operation completed: $operation',
      tag: tag,
    );
  }

  /// Logs a failed operation.
  static void operationFailed(
      String operation, {
        String tag = 'OPERATION',
        Object? error,
        StackTrace? stackTrace,
      }) {
    AppLogger.error(
      'Operation failed: $operation',
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  // ---------------------------------------------------------------------------
  // ASSERTION / VALIDATION LOGGING
  // ---------------------------------------------------------------------------

  /// Logs an unexpected application state.
  static void stateWarning(
      String message, {
        String tag = 'STATE',
      }) {
    warning(message, tag: tag);
  }

  /// Logs a failed validation without exposing the input value.
  static void validationFailed(
      String fieldName, {
        String tag = 'VALIDATION',
      }) {
    warning(
      'Validation failed for field: ${_sanitizeTag(fieldName)}',
      tag: tag,
    );
  }

  // ---------------------------------------------------------------------------
  // SECURITY HELPERS
  // ---------------------------------------------------------------------------

  /// Sanitises log tags.
  static String _sanitizeTag(String tag) {
    final String cleaned = tag
        .replaceAll(RegExp(r'[\r\n\t]'), ' ')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_. -]'), '');

    return cleaned.trim().isEmpty ? 'GENERAL' : cleaned.trim();
  }

  /// Prevents multiline message injection.
  static String _sanitizeMessage(String message) {
    return message
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .replaceAll('\t', ' ')
        .trim();
  }

  /// Avoids printing arbitrary object contents.
  ///
  /// Objects are not automatically serialised because their toString()
  /// implementations may expose passwords, tokens or private user data.
  static String _safeObject(Object value) {
    if (value is String) {
      return _sanitizeMessage(value);
    }

    if (value is num || value is bool) {
      return value.toString();
    }

    return '<${value.runtimeType}>';
  }

  // ---------------------------------------------------------------------------
  // TEST / DIAGNOSTIC HELPERS
  // ---------------------------------------------------------------------------

  /// Logs a startup message.
  static void appStarted() {
    info(
      'Application started.',
      tag: 'APP',
    );
  }

  /// Logs a shutdown message.
  static void appStopped() {
    info(
      'Application stopped.',
      tag: 'APP',
    );
  }
}

/// Short alias for AppLogger.
///
/// Allows:
/// Logger.info('Message');
/// Logger.error('Something failed');
typedef Logger = AppLogger;
