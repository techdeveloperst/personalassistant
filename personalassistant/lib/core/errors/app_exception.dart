
/// Centralised exception handling for Personal Assistant – Kutty.
///
/// All application-level exceptions should extend AppException.
///
/// Design principles:
/// - Consistent error codes.
/// - Safe messages for users.
/// - Technical details for debugging.
/// - No exposure of passwords, tokens or sensitive personal data.
/// - Feature-specific exceptions.
/// - No dependency on external packages.

abstract class AppException implements Exception {
  const AppException({
    required this.code,
    required this.message,
    this.debugMessage,
    this.cause,
    this.stackTrace,
  });

  /// Unique identifier for the error.
  final String code;

  /// Safe message that can be displayed to the user.
  final String message;

  /// Optional technical explanation for debugging.
  ///
  /// Never display this directly to the user.
  final String? debugMessage;

  /// Original error, if available.
  ///
  /// Be careful not to log sensitive information contained in this object.
  final Object? cause;

  /// Original stack trace, if available.
  final StackTrace? stackTrace;

  /// Safe display message.
  String get userMessage => message;

  /// Whether this error can potentially be resolved by retrying.
  bool get isRetryable => false;

  @override
  String toString() {
    return '$runtimeType(code: $code, message: $message)';
  }
}

// =============================================================================
// 1. GENERAL APPLICATION EXCEPTIONS
// =============================================================================

class GeneralAppException extends AppException {
  const GeneralAppException({
    super.code = 'APP_GENERAL_ERROR',
    super.message = 'Something went wrong. Please try again.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class InitializationException extends AppException {
  const InitializationException({
    super.code = 'APP_INITIALIZATION_FAILED',
    super.message = 'Unable to start the application.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class ConfigurationException extends AppException {
  const ConfigurationException({
    super.code = 'APP_CONFIGURATION_ERROR',
    super.message = 'Application configuration is invalid.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class FeatureNotAvailableException extends AppException {
  const FeatureNotAvailableException({
    super.code = 'FEATURE_NOT_AVAILABLE',
    super.message = 'This feature is currently unavailable.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class OperationCancelledException extends AppException {
  const OperationCancelledException({
    super.code = 'OPERATION_CANCELLED',
    super.message = 'The operation was cancelled.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 2. DATABASE EXCEPTIONS
// =============================================================================

class DatabaseException extends AppException {
  const DatabaseException({
    super.code = 'DATABASE_ERROR',
    super.message = 'A local database error occurred.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DatabaseInitializationException extends DatabaseException {
  const DatabaseInitializationException({
    super.code = 'DATABASE_INITIALIZATION_FAILED',
    super.message = 'Unable to initialise local storage.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DatabaseConnectionException extends DatabaseException {
  const DatabaseConnectionException({
    super.code = 'DATABASE_CONNECTION_FAILED',
    super.message = 'Unable to access the local database.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DatabaseQueryException extends DatabaseException {
  const DatabaseQueryException({
    super.code = 'DATABASE_QUERY_FAILED',
    super.message = 'Unable to retrieve the requested information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DatabaseInsertException extends DatabaseException {
  const DatabaseInsertException({
    super.code = 'DATABASE_INSERT_FAILED',
    super.message = 'Unable to save the information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DatabaseUpdateException extends DatabaseException {
  const DatabaseUpdateException({
    super.code = 'DATABASE_UPDATE_FAILED',
    super.message = 'Unable to update the information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DatabaseDeleteException extends DatabaseException {
  const DatabaseDeleteException({
    super.code = 'DATABASE_DELETE_FAILED',
    super.message = 'Unable to delete the information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DatabaseMigrationException extends DatabaseException {
  const DatabaseMigrationException({
    super.code = 'DATABASE_MIGRATION_FAILED',
    super.message = 'Unable to update local database structure.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DatabaseConstraintException extends DatabaseException {
  const DatabaseConstraintException({
    super.code = 'DATABASE_CONSTRAINT_ERROR',
    super.message = 'The information conflicts with existing data.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DatabaseRecordNotFoundException extends DatabaseException {
  const DatabaseRecordNotFoundException({
    super.code = 'DATABASE_RECORD_NOT_FOUND',
    super.message = 'The requested information could not be found.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 3. LOCAL STORAGE EXCEPTIONS
// =============================================================================

class LocalStorageException extends AppException {
  const LocalStorageException({
    super.code = 'LOCAL_STORAGE_ERROR',
    super.message = 'Unable to access local storage.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class SecureStorageException extends LocalStorageException {
  const SecureStorageException({
    super.code = 'SECURE_STORAGE_ERROR',
    super.message = 'Unable to access secure storage.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class StorageReadException extends LocalStorageException {
  const StorageReadException({
    super.code = 'STORAGE_READ_FAILED',
    super.message = 'Unable to read stored information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class StorageWriteException extends LocalStorageException {
  const StorageWriteException({
    super.code = 'STORAGE_WRITE_FAILED',
    super.message = 'Unable to save information locally.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class StorageDeleteException extends LocalStorageException {
  const StorageDeleteException({
    super.code = 'STORAGE_DELETE_FAILED',
    super.message = 'Unable to remove stored information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class EncryptionException extends LocalStorageException {
  const EncryptionException({
    super.code = 'ENCRYPTION_FAILED',
    super.message = 'Unable to protect the stored information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DecryptionException extends LocalStorageException {
  const DecryptionException({
    super.code = 'DECRYPTION_FAILED',
    super.message = 'Unable to access protected information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 4. AUTHENTICATION EXCEPTIONS
// =============================================================================

class AuthenticationException extends AppException {
  const AuthenticationException({
    super.code = 'AUTHENTICATION_ERROR',
    super.message = 'Authentication failed.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class InvalidCredentialsException extends AuthenticationException {
  const InvalidCredentialsException({
    super.code = 'AUTH_INVALID_CREDENTIALS',
    super.message = 'Invalid username or password.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AccountNotFoundException extends AuthenticationException {
  const AccountNotFoundException({
    super.code = 'AUTH_ACCOUNT_NOT_FOUND',
    super.message = 'Account not found.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AccountAlreadyExistsException extends AuthenticationException {
  const AccountAlreadyExistsException({
    super.code = 'AUTH_ACCOUNT_ALREADY_EXISTS',
    super.message = 'An account with these details already exists.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AccountDisabledException extends AuthenticationException {
  const AccountDisabledException({
    super.code = 'AUTH_ACCOUNT_DISABLED',
    super.message = 'This account is currently unavailable.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class SessionExpiredException extends AuthenticationException {
  const SessionExpiredException({
    super.code = 'AUTH_SESSION_EXPIRED',
    super.message = 'Your session has expired. Please login again.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class PasswordValidationException extends AuthenticationException {
  const PasswordValidationException({
    super.code = 'AUTH_PASSWORD_INVALID',
    super.message = 'The password does not meet the requirements.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class PasswordMismatchException extends AuthenticationException {
  const PasswordMismatchException({
    super.code = 'AUTH_PASSWORD_MISMATCH',
    super.message = 'Passwords do not match.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class RecoveryFailedException extends AuthenticationException {
  const RecoveryFailedException({
    super.code = 'AUTH_RECOVERY_FAILED',
    super.message = 'Unable to recover the account.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AccountDeletionException extends AuthenticationException {
  const AccountDeletionException({
    super.code = 'AUTH_ACCOUNT_DELETION_FAILED',
    super.message = 'Unable to delete the account.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 5. VALIDATION EXCEPTIONS
// =============================================================================

class ValidationException extends AppException {
  const ValidationException({
    super.code = 'VALIDATION_ERROR',
    super.message = 'Please check the entered information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class RequiredFieldException extends ValidationException {
  const RequiredFieldException({
    super.code = 'VALIDATION_REQUIRED_FIELD',
    super.message = 'This field is required.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class InvalidInputException extends ValidationException {
  const InvalidInputException({
    super.code = 'VALIDATION_INVALID_INPUT',
    super.message = 'Please enter valid information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DuplicateEntryException extends ValidationException {
  const DuplicateEntryException({
    super.code = 'VALIDATION_DUPLICATE_ENTRY',
    super.message = 'This information already exists.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 6. PERMISSION EXCEPTIONS
// =============================================================================

class PermissionAppException extends AppException {
  const PermissionAppException({
    super.code = 'PERMISSION_ERROR',
    super.message = 'Permission is required for this feature.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class PermissionDeniedException extends PermissionAppException {
  const PermissionDeniedException({
    super.code = 'PERMISSION_DENIED',
    super.message = 'The required permission was denied.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class PermissionPermanentlyDeniedException
    extends PermissionAppException {
  const PermissionPermanentlyDeniedException({
    super.code = 'PERMISSION_PERMANENTLY_DENIED',
    super.message =
    'Permission was permanently denied. Enable it in Android settings.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class SpecialPermissionRequiredException
    extends PermissionAppException {
  const SpecialPermissionRequiredException({
    super.code = 'SPECIAL_PERMISSION_REQUIRED',
    super.message =
    'Please enable the required access in Android settings.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class PermissionUnavailableException extends PermissionAppException {
  const PermissionUnavailableException({
    super.code = 'PERMISSION_UNAVAILABLE',
    super.message = 'This permission is unavailable on this device.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class PermissionCheckException extends PermissionAppException {
  const PermissionCheckException({
    super.code = 'PERMISSION_CHECK_FAILED',
    super.message = 'Unable to check permission status.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 7. NETWORK AND CONNECTIVITY EXCEPTIONS
// =============================================================================

class NetworkException extends AppException {
  const NetworkException({
    super.code = 'NETWORK_ERROR',
    super.message = 'A network error occurred.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });

  @override
  bool get isRetryable => true;
}

class NoInternetException extends NetworkException {
  const NoInternetException({
    super.code = 'NETWORK_NO_INTERNET',
    super.message =
    'An internet connection is required for this feature.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class ConnectionTimeoutException extends NetworkException {
  const ConnectionTimeoutException({
    super.code = 'NETWORK_TIMEOUT',
    super.message = 'The connection timed out. Please try again.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class ServiceUnavailableException extends NetworkException {
  const ServiceUnavailableException({
    super.code = 'NETWORK_SERVICE_UNAVAILABLE',
    super.message = 'The online service is currently unavailable.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class ServerException extends NetworkException {
  const ServerException({
    super.code = 'NETWORK_SERVER_ERROR',
    super.message = 'The online service encountered an error.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 8. VOICE AND SPEECH EXCEPTIONS
// =============================================================================

class VoiceAssistantException extends AppException {
  const VoiceAssistantException({
    super.code = 'VOICE_ASSISTANT_ERROR',
    super.message = 'Kutty encountered a voice assistant error.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class SpeechRecognitionException extends VoiceAssistantException {
  const SpeechRecognitionException({
    super.code = 'VOICE_RECOGNITION_FAILED',
    super.message = 'Unable to recognise your speech. Please try again.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class SpeechRecognitionUnavailableException
    extends VoiceAssistantException {
  const SpeechRecognitionUnavailableException({
    super.code = 'VOICE_RECOGNITION_UNAVAILABLE',
    super.message = 'Speech recognition is unavailable on this device.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class OfflineSpeechUnavailableException
    extends VoiceAssistantException {
  const OfflineSpeechUnavailableException({
    super.code = 'OFFLINE_SPEECH_UNAVAILABLE',
    super.message =
    'Offline speech recognition is not available on this device.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class TextToSpeechException extends VoiceAssistantException {
  const TextToSpeechException({
    super.code = 'TEXT_TO_SPEECH_FAILED',
    super.message = 'Unable to speak the response.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class WakeWordException extends VoiceAssistantException {
  const WakeWordException({
    super.code = 'WAKE_WORD_ERROR',
    super.message = 'Unable to detect the wake phrase.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class WakeWordModelException extends VoiceAssistantException {
  const WakeWordModelException({
    super.code = 'WAKE_WORD_MODEL_ERROR',
    super.message = 'Unable to load the wake phrase detection model.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class VoiceServiceException extends VoiceAssistantException {
  const VoiceServiceException({
    super.code = 'VOICE_SERVICE_ERROR',
    super.message = 'Unable to start the voice assistant service.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 9. APP ACCESS AND APPLICATION EXCEPTIONS
// =============================================================================

class AppAccessException extends AppException {
  const AppAccessException({
    super.code = 'APP_ACCESS_ERROR',
    super.message = 'Unable to access this application.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AppNotInstalledException extends AppAccessException {
  const AppNotInstalledException({
    super.code = 'APP_NOT_INSTALLED',
    super.message = 'This application is not installed.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AppBlockedException extends AppAccessException {
  const AppBlockedException({
    super.code = 'APP_ACCESS_BLOCKED',
    super.message = 'Kutty is not allowed to access this application.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AppLaunchException extends AppAccessException {
  const AppLaunchException({
    super.code = 'APP_LAUNCH_FAILED',
    super.message = 'Unable to open this application.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AppDiscoveryException extends AppAccessException {
  const AppDiscoveryException({
    super.code = 'APP_DISCOVERY_FAILED',
    super.message = 'Unable to discover installed applications.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AppActionNotSupportedException extends AppAccessException {
  const AppActionNotSupportedException({
    super.code = 'APP_ACTION_NOT_SUPPORTED',
    super.message = 'This application does not support that action.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 10. COMMAND ENGINE EXCEPTIONS
// =============================================================================

class CommandException extends AppException {
  const CommandException({
    super.code = 'COMMAND_ERROR',
    super.message = 'Unable to process this command.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class UnknownCommandException extends CommandException {
  const UnknownCommandException({
    super.code = 'COMMAND_UNKNOWN',
    super.message = "Sorry, I don't understand that command.",
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class UnsupportedActionException extends CommandException {
  const UnsupportedActionException({
    super.code = 'COMMAND_ACTION_UNSUPPORTED',
    super.message = 'This action is not supported.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class CommandExecutionException extends CommandException {
  const CommandExecutionException({
    super.code = 'COMMAND_EXECUTION_FAILED',
    super.message = 'Unable to complete the command.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class CommandConfirmationRequiredException extends CommandException {
  const CommandConfirmationRequiredException({
    super.code = 'COMMAND_CONFIRMATION_REQUIRED',
    super.message = 'Please confirm this action before continuing.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class CommandArgumentsException extends CommandException {
  const CommandArgumentsException({
    super.code = 'COMMAND_INVALID_ARGUMENTS',
    super.message = 'The command contains invalid information.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 11. ROUTINE EXCEPTIONS
// =============================================================================

class RoutineException extends AppException {
  const RoutineException({
    super.code = 'ROUTINE_ERROR',
    super.message = 'Unable to process this routine.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class RoutineNotFoundException extends RoutineException {
  const RoutineNotFoundException({
    super.code = 'ROUTINE_NOT_FOUND',
    super.message = 'The requested routine could not be found.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class RoutineExecutionException extends RoutineException {
  const RoutineExecutionException({
    super.code = 'ROUTINE_EXECUTION_FAILED',
    super.message = 'Unable to complete the routine.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class RoutineActionException extends RoutineException {
  const RoutineActionException({
    super.code = 'ROUTINE_ACTION_FAILED',
    super.message = 'One of the routine actions could not be completed.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 12. SCHEDULING EXCEPTIONS
// =============================================================================

class SchedulingException extends AppException {
  const SchedulingException({
    super.code = 'SCHEDULING_ERROR',
    super.message = 'Unable to schedule this operation.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class AlarmSchedulingException extends SchedulingException {
  const AlarmSchedulingException({
    super.code = 'ALARM_SCHEDULING_FAILED',
    super.message = 'Unable to schedule the alarm.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class ReminderSchedulingException extends SchedulingException {
  const ReminderSchedulingException({
    super.code = 'REMINDER_SCHEDULING_FAILED',
    super.message = 'Unable to schedule the reminder.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class NotificationSchedulingException extends SchedulingException {
  const NotificationSchedulingException({
    super.code = 'NOTIFICATION_SCHEDULING_FAILED',
    super.message = 'Unable to schedule the notification.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 13. DEVICE CONTROL EXCEPTIONS
// =============================================================================

class DeviceControlException extends AppException {
  const DeviceControlException({
    super.code = 'DEVICE_CONTROL_ERROR',
    super.message = 'Unable to perform this device action.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class BluetoothException extends DeviceControlException {
  const BluetoothException({
    super.code = 'BLUETOOTH_ERROR',
    super.message = 'Unable to perform the Bluetooth operation.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class BluetoothUnavailableException extends BluetoothException {
  const BluetoothUnavailableException({
    super.code = 'BLUETOOTH_UNAVAILABLE',
    super.message = 'Bluetooth is unavailable on this device.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class BluetoothConnectionException extends BluetoothException {
  const BluetoothConnectionException({
    super.code = 'BLUETOOTH_CONNECTION_FAILED',
    super.message = 'Unable to connect to the Bluetooth device.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class DoNotDisturbException extends DeviceControlException {
  const DoNotDisturbException({
    super.code = 'DND_CONTROL_FAILED',
    super.message = 'Unable to change Do Not Disturb settings.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class FlashlightException extends DeviceControlException {
  const FlashlightException({
    super.code = 'FLASHLIGHT_CONTROL_FAILED',
    super.message = 'Unable to control the flashlight.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class CameraException extends DeviceControlException {
  const CameraException({
    super.code = 'CAMERA_OPERATION_FAILED',
    super.message = 'Unable to perform the camera operation.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 14. COMMUNICATION EXCEPTIONS
// =============================================================================

class CommunicationException extends AppException {
  const CommunicationException({
    super.code = 'COMMUNICATION_ERROR',
    super.message = 'Unable to complete the communication action.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class ContactNotFoundException extends CommunicationException {
  const ContactNotFoundException({
    super.code = 'CONTACT_NOT_FOUND',
    super.message = 'The requested contact could not be found.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class CallFailedException extends CommunicationException {
  const CallFailedException({
    super.code = 'CALL_FAILED',
    super.message = 'Unable to start the call.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class MessagingFailedException extends CommunicationException {
  const MessagingFailedException({
    super.code = 'MESSAGE_ACTION_FAILED',
    super.message = 'Unable to open the messaging action.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class MessagingAppUnavailableException extends CommunicationException {
  const MessagingAppUnavailableException({
    super.code = 'MESSAGING_APP_UNAVAILABLE',
    super.message = 'The messaging application is not installed.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

// =============================================================================
// 15. SECURITY EXCEPTIONS
// =============================================================================

class SecurityAppException extends AppException {
  const SecurityAppException({
    super.code = 'SECURITY_ERROR',
    super.message = 'This operation could not be completed securely.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class UnauthorizedActionException extends SecurityAppException {
  const UnauthorizedActionException({
    super.code = 'SECURITY_UNAUTHORIZED_ACTION',
    super.message = 'You are not authorised to perform this action.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class UserDataIsolationException extends SecurityAppException {
  const UserDataIsolationException({
    super.code = 'SECURITY_USER_DATA_ISOLATION',
    super.message = 'Unable to access the requested account data.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class SensitiveActionBlockedException extends SecurityAppException {
  const SensitiveActionBlockedException({
    super.code = 'SECURITY_SENSITIVE_ACTION_BLOCKED',
    super.message = 'This sensitive action requires confirmation.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}

class IntegrityCheckException extends SecurityAppException {
  const IntegrityCheckException({
    super.code = 'SECURITY_INTEGRITY_CHECK_FAILED',
    super.message = 'A security verification failed.',
    super.debugMessage,
    super.cause,
    super.stackTrace,
  });
}
