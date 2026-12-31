
import 'app_exception.dart';

/// Represents the category of a failure in the application.
enum FailureType {
  unknown,
  general,
  database,
  localStorage,
  secureStorage,
  authentication,
  validation,
  permission,
  network,
  voice,
  appAccess,
  command,
  routine,
  scheduling,
  deviceControl,
  communication,
  security,
}

/// Base failure model.
///
/// Failures are safe representations of errors that can be passed
/// from repositories and services to providers and the UI.
///
/// Do not expose debug details, stack traces, or sensitive information
/// through the message displayed to the user.
class Failure {
  final FailureType type;
  final String code;
  final String message;
  final bool isRetryable;

  const Failure({
    required this.type,
    required this.code,
    required this.message,
    this.isRetryable = false,
  });

  /// Converts an application exception into a user-safe Failure.
  factory Failure.fromException(Object error) {
    if (error is AppException) {
      return Failure(
        type: _resolveType(error.code),
        code: error.code,
        message: error.userMessage,
        isRetryable: error.isRetryable,
      );
    }

    return const Failure(
      type: FailureType.unknown,
      code: 'UNKNOWN_ERROR',
      message: 'Something went wrong. Please try again.',
      isRetryable: false,
    );
  }

  /// Converts a failure into a safe display message.
  String get userMessage => message;

  /// Returns true when the failure is related to connectivity.
  bool get isNetworkFailure => type == FailureType.network;

  /// Returns true when the failure is related to permissions.
  bool get isPermissionFailure => type == FailureType.permission;

  /// Returns true when the failure is related to authentication.
  bool get isAuthenticationFailure =>
      type == FailureType.authentication;

  /// Resolves the failure category using the exception code.
  ///
  /// Exception codes should use descriptive prefixes, for example:
  /// DATABASE_..., AUTH_..., PERMISSION_..., VOICE_...
  static FailureType _resolveType(String code) {
    final normalizedCode = code.trim().toUpperCase();

    if (normalizedCode.startsWith('DATABASE_') ||
        normalizedCode.startsWith('DB_')) {
      return FailureType.database;
    }

    if (normalizedCode.startsWith('LOCAL_STORAGE_') ||
        normalizedCode.startsWith('STORAGE_')) {
      return FailureType.localStorage;
    }

    if (normalizedCode.startsWith('SECURE_STORAGE_')) {
      return FailureType.secureStorage;
    }

    if (normalizedCode.startsWith('AUTH_')) {
      return FailureType.authentication;
    }

    if (normalizedCode.startsWith('VALIDATION_')) {
      return FailureType.validation;
    }

    if (normalizedCode.startsWith('PERMISSION_')) {
      return FailureType.permission;
    }

    if (normalizedCode.startsWith('NETWORK_')) {
      return FailureType.network;
    }

    if (normalizedCode.startsWith('VOICE_')) {
      return FailureType.voice;
    }

    if (normalizedCode.startsWith('APP_ACCESS_')) {
      return FailureType.appAccess;
    }

    if (normalizedCode.startsWith('COMMAND_')) {
      return FailureType.command;
    }

    if (normalizedCode.startsWith('ROUTINE_')) {
      return FailureType.routine;
    }

    if (normalizedCode.startsWith('SCHEDULING_') ||
        normalizedCode.startsWith('ALARM_') ||
        normalizedCode.startsWith('REMINDER_') ||
        normalizedCode.startsWith('TIMER_')) {
      return FailureType.scheduling;
    }

    if (normalizedCode.startsWith('DEVICE_') ||
        normalizedCode.startsWith('BLUETOOTH_')) {
      return FailureType.deviceControl;
    }

    if (normalizedCode.startsWith('COMMUNICATION_') ||
        normalizedCode.startsWith('CALL_') ||
        normalizedCode.startsWith('MESSAGE_')) {
      return FailureType.communication;
    }

    if (normalizedCode.startsWith('SECURITY_')) {
      return FailureType.security;
    }

    if (normalizedCode.startsWith('APP_')) {
      return FailureType.general;
    }

    return FailureType.unknown;
  }

  @override
  String toString() {
    return 'Failure(type: $type, code: $code, '
        'message: $message, isRetryable: $isRetryable)';
  }
}

/// Represents an operation that completed successfully.
class AppResult<T> {
  final T? data;
  final Failure? failure;

  const AppResult._({
    this.data,
    this.failure,
  });

  factory AppResult.success(T data) {
    return AppResult<T>._(data: data);
  }

  factory AppResult.failure(Failure failure) {
    return AppResult<T>._(failure: failure);
  }

  bool get isSuccess => failure == null;

  bool get isFailure => failure != null;

  /// Returns the result data or null.
  T? get value => data;

  /// Returns the failure message or null.
  String? get errorMessage => failure?.userMessage;

  /// Returns the failure code or null.
  String? get errorCode => failure?.code;

  /// Returns true when the failed operation can be retried.
  bool get canRetry => failure?.isRetryable ?? false;

  /// Executes the appropriate callback based on the result.
  R fold<R>({
    required R Function(T data) onSuccess,
    required R Function(Failure failure) onFailure,
  }) {
    final currentFailure = failure;

    if (currentFailure != null) {
      return onFailure(currentFailure);
    }

    final currentData = data;

    if (currentData == null) {
      return onFailure(
        const Failure(
          type: FailureType.unknown,
          code: 'EMPTY_RESULT',
          message: 'The operation returned no result.',
        ),
      );
    }

    return onSuccess(currentData);
  }
}
