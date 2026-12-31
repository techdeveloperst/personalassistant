import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Status returned by secure storage operations.
enum SecureStorageStatus {
  success,
  notFound,
  invalidInput,
  notInitialized,
  unsupportedPlatform,
  accessDenied,
  corruptedData,
  error,
}

/// Typed result for secure storage operations.
@immutable
class SecureStorageResult<T> {
  const SecureStorageResult({
    required this.status,
    this.data,
    this.message,
    this.errorCode,
  });

  final SecureStorageStatus status;
  final T? data;
  final String? message;
  final String? errorCode;

  bool get isSuccess => status == SecureStorageStatus.success;

  bool get isFailure => !isSuccess;

  bool get isNotFound => status == SecureStorageStatus.notFound;

  factory SecureStorageResult.success({
    T? data,
    String? message,
  }) {
    return SecureStorageResult<T>(
      status: SecureStorageStatus.success,
      data: data,
      message: message,
    );
  }

  factory SecureStorageResult.failure({
    required SecureStorageStatus status,
    required String message,
    String? errorCode,
  }) {
    return SecureStorageResult<T>(
      status: status,
      message: message,
      errorCode: errorCode,
    );
  }
}

/// Keys used internally by the secure storage service.
///
/// Do not use these constants directly from UI screens.
/// Use the corresponding service methods instead.
abstract final class SecureStorageKeys {
  static const String prefix = 'kutty_secure_v1';

  static const String currentUserId = '$prefix.current_user_id';

  static const String installationId = '$prefix.installation_id';

  static const String databaseKey = '$prefix.database_key';

  static const String databaseKeyVersion =
      '$prefix.database_key_version';

  static const String sessionPrefix = '$prefix.session';

  static const String userSecretPrefix = '$prefix.user';

  static const String recoveryPrefix = '$prefix.recovery';

  static const String localSecurityPrefix = '$prefix.security';
}

/// Secure storage service for the Kutty Personal Assistant.
///
/// Responsibilities:
/// - Store sensitive device-local secrets.
/// - Maintain the active local session identifier.
/// - Store a random database encryption key.
/// - Isolate user-specific secrets.
/// - Delete secrets belonging to a deleted local account.
/// - Provide safe typed results for storage operations.
///
/// Important:
/// - Never store plaintext passwords or PINs here.
/// - Password and recovery-PIN hashes belong in the Users table.
/// - Normal app data belongs in SQLite/Drift.
/// - Android Keystore-backed encryption is provided by
///   flutter_secure_storage on supported Android configurations.
/// - This service does not encrypt SQLite automatically.
class SecureStorageService {
  SecureStorageService({
    FlutterSecureStorage? storage,
  }) : _storage = storage ?? _defaultStorage;

  static const FlutterSecureStorage _defaultStorage =
  FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  bool _isInitialized = false;
  bool _isDisposed = false;

  Future<SecureStorageResult<void>>? _initializationFuture;

  static const int _databaseKeyLength = 32;

  static const int _databaseKeyVersionValue = 1;

  static const int _maxSecretLength = 16 * 1024;

  static const Duration _operationTimeout =
  Duration(seconds: 15);

  bool get isInitialized => _isInitialized;

  bool get isDisposed => _isDisposed;

  bool get isSupportedPlatform {
    if (kIsWeb) {
      return false;
    }

    return switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux => true,
      TargetPlatform.fuchsia => false,
    };
  }

  // ---------------------------------------------------------------------------
  // INITIALIZATION
  // ---------------------------------------------------------------------------

  /// Initializes the secure storage service.
  ///
  /// This performs a small read/write/delete test using a temporary key.
  /// The test value is not a credential and is deleted immediately.
  ///
  /// If secure storage is unavailable, the service returns a failure.
  /// It never falls back to ordinary SharedPreferences or plaintext files.
  Future<SecureStorageResult<void>> initialize() async {
    if (_isDisposed) {
      return _disposedResult<void>();
    }

    if (!isSupportedPlatform) {
      return _unsupportedResult<void>();
    }

    if (_isInitialized) {
      return SecureStorageResult<void>.success(
        message: 'Secure storage is already initialized.',
      );
    }

    if (_initializationFuture != null) {
      return _awaitInitialization();
    }

    final future = _performInitialization();
    _initializationFuture = future;

    try {
      return await future;
    } finally {
      _initializationFuture = null;
    }
  }

  Future<SecureStorageResult<void>> _awaitInitialization() async {
    try {
      return await _initializationFuture!;
    } catch (error) {
      debugPrint(
        'SecureStorageService initialization error: $error',
      );

      return _storageError<void>(
        'Secure storage initialization failed.',
        'INITIALIZATION_FAILED',
      );
    }
  }

  Future<SecureStorageResult<void>> _performInitialization() async {
    const testKey = '${SecureStorageKeys.prefix}.health_check';

    final testValue =
        'kutty-${DateTime.now().microsecondsSinceEpoch}';

    try {
      await _storage.write(
        key: testKey,
        value: testValue,
      ).timeout(_operationTimeout);

      final storedValue = await _storage.read(
        key: testKey,
      ).timeout(_operationTimeout);

      if (storedValue != testValue) {
        return _storageError<void>(
          'Secure storage verification failed.',
          'STORAGE_VERIFICATION_FAILED',
        );
      }

      await _storage.delete(
        key: testKey,
      ).timeout(_operationTimeout);

      _isInitialized = true;

      return SecureStorageResult<void>.success(
        message: 'Secure storage initialized successfully.',
      );
    } catch (error) {
      debugPrint(
        'SecureStorageService initialization failed: $error',
      );

      try {
        await _storage.delete(key: testKey);
      } catch (_) {
        // Do not hide the original initialization failure.
      }

      return _mapStorageException<void>(
        error,
        fallbackMessage: 'Unable to initialize secure storage.',
        fallbackCode: 'INITIALIZATION_FAILED',
      );
    }
  }

  /// Ensures that initialization has completed before an operation.
  Future<SecureStorageResult<void>> _ensureReady() async {
    if (_isDisposed) {
      return _disposedResult<void>();
    }

    if (_isInitialized) {
      return SecureStorageResult<void>.success();
    }

    final result = await initialize();

    if (!result.isSuccess) {
      return result;
    }

    return SecureStorageResult<void>.success();
  }

  // ---------------------------------------------------------------------------
  // GENERIC SECURE KEY-VALUE OPERATIONS
  // ---------------------------------------------------------------------------

  /// Writes a non-empty sensitive value under a namespaced key.
  ///
  /// This is a low-level API. Prefer the specific methods below
  /// for sessions, database keys and user secrets.
  Future<SecureStorageResult<void>> writeValue({
    required String key,
    required String value,
  }) async {
    final validation = _validateKeyAndValue(key, value);

    if (!validation.isSuccess) {
      return validation;
    }

    final ready = await _ensureReady();

    if (!ready.isSuccess) {
      return ready;
    }

    try {
      await _storage.write(
        key: _normalizeKey(key),
        value: value,
      ).timeout(_operationTimeout);

      return SecureStorageResult<void>.success(
        message: 'Secure value saved.',
      );
    } catch (error) {
      return _mapStorageException<void>(
        error,
        fallbackMessage: 'Unable to save secure value.',
        fallbackCode: 'WRITE_FAILED',
      );
    }
  }

  /// Reads a secure value.
  ///
  /// Returns notFound when the key does not exist.
  Future<SecureStorageResult<String>> readValue({
    required String key,
  }) async {
    if (!_isValidKey(key)) {
      return _invalidInput<String>(
        'A valid secure storage key is required.',
      );
    }

    final ready = await _ensureReady();

    if (!ready.isSuccess) {
      return _convertFailure<String>(ready);
    }

    try {
      final value = await _storage.read(
        key: _normalizeKey(key),
      ).timeout(_operationTimeout);

      if (value == null) {
        return SecureStorageResult<String>(
          status: SecureStorageStatus.notFound,
          message: 'Secure value was not found.',
          errorCode: 'VALUE_NOT_FOUND',
        );
      }

      return SecureStorageResult<String>.success(
        data: value,
      );
    } catch (error) {
      return _mapStorageException<String>(
        error,
        fallbackMessage: 'Unable to read secure value.',
        fallbackCode: 'READ_FAILED',
      );
    }
  }

  /// Checks whether a secure key exists.
  Future<SecureStorageResult<bool>> containsKey({
    required String key,
  }) async {
    if (!_isValidKey(key)) {
      return _invalidInput<bool>(
        'A valid secure storage key is required.',
      );
    }

    final ready = await _ensureReady();

    if (!ready.isSuccess) {
      return _convertFailure<bool>(ready);
    }

    try {
      final value = await _storage.read(
        key: _normalizeKey(key),
      ).timeout(_operationTimeout);

      return SecureStorageResult<bool>.success(
        data: value != null,
      );
    } catch (error) {
      return _mapStorageException<bool>(
        error,
        fallbackMessage: 'Unable to check secure value.',
        fallbackCode: 'CONTAINS_FAILED',
      );
    }
  }

  /// Deletes one secure value.
  Future<SecureStorageResult<void>> deleteValue({
    required String key,
  }) async {
    if (!_isValidKey(key)) {
      return _invalidInput<void>(
        'A valid secure storage key is required.',
      );
    }

    final ready = await _ensureReady();

    if (!ready.isSuccess) {
      return ready;
    }

    try {
      await _storage.delete(
        key: _normalizeKey(key),
      ).timeout(_operationTimeout);

      return SecureStorageResult<void>.success(
        message: 'Secure value deleted.',
      );
    } catch (error) {
      return _mapStorageException<void>(
        error,
        fallbackMessage: 'Unable to delete secure value.',
        fallbackCode: 'DELETE_FAILED',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // INSTALLATION IDENTIFIER
  // ---------------------------------------------------------------------------

  /// Returns a random installation identifier.
  ///
  /// The identifier is generated once and stored securely.
  /// It is not a user ID and must not be used as authentication.
  Future<SecureStorageResult<String>>
  getOrCreateInstallationId() async {
    final ready = await _ensureReady();

    if (!ready.isSuccess) {
      return _convertFailure<String>(ready);
    }

    final existing = await readValue(
      key: SecureStorageKeys.installationId,
    );

    if (existing.isSuccess && existing.data != null) {
      return existing;
    }

    if (!existing.isNotFound) {
      return existing;
    }

    final id = _generateRandomToken(24);

    final saved = await writeValue(
      key: SecureStorageKeys.installationId,
      value: id,
    );

    if (!saved.isSuccess) {
      return _convertFailure<String>(saved);
    }

    return SecureStorageResult<String>.success(
      data: id,
      message: 'Installation identifier created.',
    );
  }

  // ---------------------------------------------------------------------------
  // LOCAL SESSION
  // ---------------------------------------------------------------------------

  /// Saves the active local user's database ID.
  ///
  /// The caller must only call this after successful authentication.
  /// This identifier is not a password or authentication token.
  Future<SecureStorageResult<void>> saveCurrentUserId({
    required int userId,
  }) async {
    if (userId <= 0) {
      return _invalidInput<void>(
        'User ID must be greater than zero.',
      );
    }

    final ready = await _ensureReady();

    if (!ready.isSuccess) {
      return ready;
    }

    return writeValue(
      key: SecureStorageKeys.currentUserId,
      value: userId.toString(),
    );
  }

  /// Reads the active local user's ID.
  Future<SecureStorageResult<int>> getCurrentUserId() async {
    final result = await readValue(
      key: SecureStorageKeys.currentUserId,
    );

    if (!result.isSuccess) {
      if (result.isNotFound) {
        return SecureStorageResult<int>(
          status: SecureStorageStatus.notFound,
          message: 'No active local session was found.',
          errorCode: 'SESSION_NOT_FOUND',
        );
      }

      return _convertFailure<int>(result);
    }

    final userId = int.tryParse(result.data ?? '');

    if (userId == null || userId <= 0) {
      return SecureStorageResult<int>.failure(
        status: SecureStorageStatus.corruptedData,
        message: 'Stored session information is invalid.',
        errorCode: 'INVALID_SESSION_DATA',
      );
    }

    return SecureStorageResult<int>.success(
      data: userId,
    );
  }

  /// Checks whether a local session identifier exists.
  ///
  /// The authentication repository must still verify that the
  /// referenced user exists and is active in the database.
  Future<SecureStorageResult<bool>> hasActiveSession() async {
    final result = await getCurrentUserId();

    if (result.isSuccess) {
      return SecureStorageResult<bool>.success(
        data: true,
      );
    }

    if (result.isNotFound) {
      return SecureStorageResult<bool>.success(
        data: false,
      );
    }

    return _convertFailure<bool>(result);
  }

  /// Clears only the active session identifier.
  ///
  /// This does not delete the local account or its data.
  Future<SecureStorageResult<void>> clearCurrentSession() async {
    return deleteValue(
      key: SecureStorageKeys.currentUserId,
    );
  }

  // ---------------------------------------------------------------------------
  // PER-USER SECURE SECRETS
  // ---------------------------------------------------------------------------

  /// Stores a sensitive value belonging to one local user.
  ///
  /// Examples:
  /// - A user-specific encryption key.
  /// - A locally generated secret required by a feature.
  ///
  /// Do not store passwords, recovery PINs or ordinary profile data.
  Future<SecureStorageResult<void>> saveUserSecret({
    required int userId,
    required String secretName,
    required String value,
  }) async {
    if (userId <= 0) {
      return _invalidInput<void>(
        'User ID must be greater than zero.',
      );
    }

    if (!_isValidSecretName(secretName)) {
      return _invalidInput<void>(
        'Secret name is invalid.',
      );
    }

    if (value.isEmpty || value.length > _maxSecretLength) {
      return _invalidInput<void>(
        'Secret value is empty or exceeds the allowed size.',
      );
    }

    final key = _userSecretKey(
      userId: userId,
      secretName: secretName,
    );

    return writeValue(
      key: key,
      value: value,
    );
  }

  /// Reads a sensitive value belonging to one local user.
  Future<SecureStorageResult<String>> readUserSecret({
    required int userId,
    required String secretName,
  }) async {
    if (userId <= 0) {
      return _invalidInput<String>(
        'User ID must be greater than zero.',
      );
    }

    if (!_isValidSecretName(secretName)) {
      return _invalidInput<String>(
        'Secret name is invalid.',
      );
    }

    return readValue(
      key: _userSecretKey(
        userId: userId,
        secretName: secretName,
      ),
    );
  }

  /// Deletes a single sensitive value belonging to one local user.
  Future<SecureStorageResult<void>> deleteUserSecret({
    required int userId,
    required String secretName,
  }) async {
    if (userId <= 0) {
      return _invalidInput<void>(
        'User ID must be greater than zero.',
      );
    }

    if (!_isValidSecretName(secretName)) {
      return _invalidInput<void>(
        'Secret name is invalid.',
      );
    }

    return deleteValue(
      key: _userSecretKey(
        userId: userId,
        secretName: secretName,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // DATABASE ENCRYPTION KEY
  // ---------------------------------------------------------------------------

  /// Returns the existing database encryption key or creates one.
  ///
  /// The key is 256 bits (32 random bytes), generated with
  /// Random.secure and stored in secure storage.
  ///
  /// IMPORTANT:
  /// This method only manages the key. It does not enable SQLite
  /// encryption. A compatible encrypted SQLite implementation
  /// must be configured separately.
  ///
  /// Do not print, log, display or send this key to any service.
  Future<SecureStorageResult<String>>
  getOrCreateDatabaseEncryptionKey() async {
    final ready = await _ensureReady();

    if (!ready.isSuccess) {
      return _convertFailure<String>(ready);
    }

    final existing = await readValue(
      key: SecureStorageKeys.databaseKey,
    );

    if (existing.isSuccess && existing.data != null) {
      final decoded = _decodeDatabaseKey(existing.data!);

      if (decoded == null) {
        return SecureStorageResult<String>.failure(
          status: SecureStorageStatus.corruptedData,
          message:
          'The database encryption key is invalid. '
              'Database recovery is required.',
          errorCode: 'DATABASE_KEY_CORRUPTED',
        );
      }

      return existing;
    }

    if (!existing.isNotFound) {
      return _convertFailure<String>(existing);
    }

    final keyBytes = List<int>.generate(
      _databaseKeyLength,
          (_) => Random.secure().nextInt(256),
      growable: false,
    );

    final key = base64UrlEncode(keyBytes);

    final saved = await writeValue(
      key: SecureStorageKeys.databaseKey,
      value: key,
    );

    if (!saved.isSuccess) {
      return _convertFailure<String>(saved);
    }

    final versionSaved = await writeValue(
      key: SecureStorageKeys.databaseKeyVersion,
      value: _databaseKeyVersionValue.toString(),
    );

    if (!versionSaved.isSuccess) {
      // Do not leave an incomplete key configuration.
      await deleteValue(
        key: SecureStorageKeys.databaseKey,
      );

      return _convertFailure<String>(versionSaved);
    }

    return SecureStorageResult<String>.success(
      data: key,
      message: 'Database encryption key created.',
    );
  }

  /// Reads the database encryption key without generating a new one.
  ///
  /// This is useful when opening an existing encrypted database.
  /// Never silently generate a replacement key for an existing
  /// encrypted database because the old database would become
  /// inaccessible.
  Future<SecureStorageResult<String>>
  readDatabaseEncryptionKey() async {
    final result = await readValue(
      key: SecureStorageKeys.databaseKey,
    );

    if (!result.isSuccess) {
      return result;
    }

    if (_decodeDatabaseKey(result.data!) == null) {
      return SecureStorageResult<String>.failure(
        status: SecureStorageStatus.corruptedData,
        message: 'The database encryption key is invalid.',
        errorCode: 'DATABASE_KEY_CORRUPTED',
      );
    }

    return result;
  }

  /// Reads the stored database key version.
  Future<SecureStorageResult<int>>
  getDatabaseEncryptionKeyVersion() async {
    final result = await readValue(
      key: SecureStorageKeys.databaseKeyVersion,
    );

    if (!result.isSuccess) {
      return _convertFailure<int>(result);
    }

    final version = int.tryParse(result.data ?? '');

    if (version == null || version <= 0) {
      return SecureStorageResult<int>.failure(
        status: SecureStorageStatus.corruptedData,
        message: 'Database key version is invalid.',
        errorCode: 'INVALID_DATABASE_KEY_VERSION',
      );
    }

    return SecureStorageResult<int>.success(
      data: version,
    );
  }

  /// Deletes the database encryption key.
  ///
  /// WARNING:
  /// Deleting this key while an encrypted database still exists
  /// can make that database permanently inaccessible.
  ///
  /// Call this only after the database has been safely deleted
  /// or intentionally reset.
  Future<SecureStorageResult<void>>
  deleteDatabaseEncryptionKey() async {
    final ready = await _ensureReady();

    if (!ready.isSuccess) {
      return ready;
    }

    try {
      await _storage.delete(
        key: SecureStorageKeys.databaseKey,
      );

      await _storage.delete(
        key: SecureStorageKeys.databaseKeyVersion,
      );

      return SecureStorageResult<void>.success(
        message: 'Database encryption key deleted.',
      );
    } catch (error) {
      return _mapStorageException<void>(
        error,
        fallbackMessage:
        'Unable to delete the database encryption key.',
        fallbackCode: 'DATABASE_KEY_DELETE_FAILED',
      );
    }
  }

  List<int>? _decodeDatabaseKey(String value) {
    try {
      final decoded = base64Url.decode(
        base64Url.normalize(value),
      );

      if (decoded.length != _databaseKeyLength) {
        return null;
      }

      return decoded;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // USER ACCOUNT CLEANUP
  // ---------------------------------------------------------------------------

  /// Deletes secure secrets belonging to a local user.
  ///
  /// This method:
  /// - Removes the user's namespaced secrets.
  /// - Clears the active session if it belongs to that user.
  /// - Does not delete the global installation ID.
  /// - Does not delete the global database encryption key.
  ///
  /// The account deletion workflow must separately delete the
  /// user's SQLite/Drift records.
  Future<SecureStorageResult<void>> deleteUserSecrets({
    required int userId,
  }) async {
    if (userId <= 0) {
      return _invalidInput<void>(
        'User ID must be greater than zero.',
      );
    }

    final ready = await _ensureReady();

    if (!ready.isSuccess) {
      return ready;
    }

    try {
      final allValues = await _storage.readAll()
          .timeout(_operationTimeout);

      final prefix =
          '${SecureStorageKeys.userSecretPrefix}.$userId.';

      final keysToDelete = allValues.keys
          .where((key) => key.startsWith(prefix))
          .toList(growable: false);

      for (final key in keysToDelete) {
        await _storage.delete(
          key: key,
        ).timeout(_operationTimeout);
      }

      final currentUser = await getCurrentUserId();

      if (currentUser.isSuccess &&
          currentUser.data == userId) {
        await clearCurrentSession();
      } else if (!currentUser.isSuccess &&
          !currentUser.isNotFound) {
        return _convertFailure<void>(currentUser);
      }

      return SecureStorageResult<void>.success(
        message: 'User secure secrets deleted.',
      );
    } catch (error) {
      return _mapStorageException<void>(
        error,
        fallbackMessage:
        'Unable to delete all secure secrets for this user.',
        fallbackCode: 'USER_SECRET_CLEANUP_FAILED',
      );
    }
  }

  /// Deletes the active session and user-specific secure secrets.
  ///
  /// This does not delete the account from the database.
  Future<SecureStorageResult<void>>
  clearUserSecurityData({
    required int userId,
  }) async {
    return deleteUserSecrets(
      userId: userId,
    );
  }

  // ---------------------------------------------------------------------------
  // LOCAL SECURITY FLAGS
  // ---------------------------------------------------------------------------

  /// Stores a boolean security preference.
  ///
  /// Use this only for small sensitive security flags.
  /// Normal app preferences belong in AssistantSettingsTable.
  Future<SecureStorageResult<void>> saveSecurityFlag({
    required String flagName,
    required bool value,
  }) async {
    if (!_isValidSecretName(flagName)) {
      return _invalidInput<void>(
        'Security flag name is invalid.',
      );
    }

    return writeValue(
      key: '${SecureStorageKeys.localSecurityPrefix}.$flagName',
      value: value ? 'true' : 'false',
    );
  }

  /// Reads a boolean security preference.
  Future<SecureStorageResult<bool>> readSecurityFlag({
    required String flagName,
  }) async {
    if (!_isValidSecretName(flagName)) {
      return _invalidInput<bool>(
        'Security flag name is invalid.',
      );
    }

    final result = await readValue(
      key: '${SecureStorageKeys.localSecurityPrefix}.$flagName',
    );

    if (!result.isSuccess) {
      return _convertFailure<bool>(result);
    }

    switch (result.data) {
      case 'true':
        return SecureStorageResult<bool>.success(
          data: true,
        );

      case 'false':
        return SecureStorageResult<bool>.success(
          data: false,
        );

      default:
        return SecureStorageResult<bool>.failure(
          status: SecureStorageStatus.corruptedData,
          message: 'Stored security flag is invalid.',
          errorCode: 'INVALID_SECURITY_FLAG',
        );
    }
  }

  // ---------------------------------------------------------------------------
  // INTERNAL HELPERS
  // ---------------------------------------------------------------------------

  String _userSecretKey({
    required int userId,
    required String secretName,
  }) {
    return '${SecureStorageKeys.userSecretPrefix}.'
        '$userId.$secretName';
  }

  String _normalizeKey(String key) {
    return key.trim();
  }

  bool _isValidKey(String key) {
    final normalized = key.trim();

    if (normalized.isEmpty || normalized.length > 200) {
      return false;
    }

    // Prevent callers from using unnamespaced or unrelated keys.
    return normalized.startsWith(
      '${SecureStorageKeys.prefix}.',
    );
  }

  bool _isValidSecretName(String value) {
    final normalized = value.trim();

    if (normalized.isEmpty || normalized.length > 80) {
      return false;
    }

    return RegExp(
      r'^[a-zA-Z0-9_.-]+$',
    ).hasMatch(normalized);
  }

  SecureStorageResult<void> _validateKeyAndValue(
      String key,
      String value,
      ) {
    if (!_isValidKey(key)) {
      return _invalidInput<void>(
        'Secure storage key is invalid or outside the Kutty namespace.',
      );
    }

    if (value.isEmpty || value.length > _maxSecretLength) {
      return _invalidInput<void>(
        'Secure value is empty or exceeds the allowed size.',
      );
    }

    return SecureStorageResult<void>.success();
  }

  String _generateRandomToken(int byteLength) {
    final bytes = List<int>.generate(
      byteLength,
          (_) => Random.secure().nextInt(256),
      growable: false,
    );

    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  SecureStorageResult<T> _convertFailure<T>(
      SecureStorageResult<dynamic> result,
      ) {
    return SecureStorageResult<T>.failure(
      status: result.status,
      message: result.message ?? 'Secure storage operation failed.',
      errorCode: result.errorCode,
    );
  }

  SecureStorageResult<T> _invalidInput<T>(
      String message,
      ) {
    return SecureStorageResult<T>.failure(
      status: SecureStorageStatus.invalidInput,
      message: message,
      errorCode: 'INVALID_INPUT',
    );
  }

  SecureStorageResult<T> _unsupportedResult<T>() {
    return SecureStorageResult<T>.failure(
      status: SecureStorageStatus.unsupportedPlatform,
      message: 'Secure storage is not supported on this platform.',
      errorCode: 'UNSUPPORTED_PLATFORM',
    );
  }

  SecureStorageResult<T> _disposedResult<T>() {
    return SecureStorageResult<T>.failure(
      status: SecureStorageStatus.error,
      message: 'Secure storage service has been disposed.',
      errorCode: 'SERVICE_DISPOSED',
    );
  }

  SecureStorageResult<T> _storageError<T>(
      String message,
      String code,
      ) {
    return SecureStorageResult<T>.failure(
      status: SecureStorageStatus.error,
      message: message,
      errorCode: code,
    );
  }

  SecureStorageResult<T> _mapStorageException<T>(
      Object error, {
        required String fallbackMessage,
        required String fallbackCode,
      }) {
    debugPrint(
      'SecureStorageService error: $error',
    );

    final text = error.toString().toLowerCase();

    if (text.contains('permission') ||
        text.contains('denied') ||
        text.contains('authentication')) {
      return SecureStorageResult<T>.failure(
        status: SecureStorageStatus.accessDenied,
        message:
        'Secure storage access was denied by the device.',
        errorCode: 'SECURE_STORAGE_ACCESS_DENIED',
      );
    }

    if (error is TimeoutException) {
      return SecureStorageResult<T>.failure(
        status: SecureStorageStatus.error,
        message: 'Secure storage operation timed out.',
        errorCode: 'SECURE_STORAGE_TIMEOUT',
      );
    }

    return SecureStorageResult<T>.failure(
      status: SecureStorageStatus.error,
      message: fallbackMessage,
      errorCode: fallbackCode,
    );
  }

  // ---------------------------------------------------------------------------
  // DISPOSAL
  // ---------------------------------------------------------------------------

  /// Marks the service as disposed.
  ///
  /// Secure values are intentionally retained.
  /// Disposing a service must never erase account credentials.
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }

    final pendingInitialization = _initializationFuture;

    if (pendingInitialization != null) {
      try {
        await pendingInitialization;
      } catch (_) {
        // Disposal should continue even if initialization failed.
      }
    }

    _isDisposed = true;
    _isInitialized = false;
  }
}
