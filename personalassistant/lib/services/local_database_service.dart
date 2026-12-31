import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../data/database/app_database.dart';

/// Lifecycle state of the local database.
enum LocalDatabaseStatus {
  uninitialized,
  initializing,
  ready,
  error,
  closing,
  closed,
}

/// Result of a database operation.
@immutable
class LocalDatabaseResult<T> {
  const LocalDatabaseResult({
    required this.success,
    this.data,
    this.message,
    this.errorCode,
  });

  final bool success;
  final T? data;
  final String? message;
  final String? errorCode;

  factory LocalDatabaseResult.success({
    T? data,
    String? message,
  }) {
    return LocalDatabaseResult<T>(
      success: true,
      data: data,
      message: message,
    );
  }

  factory LocalDatabaseResult.failure({
    required String message,
    required String errorCode,
  }) {
    return LocalDatabaseResult<T>(
      success: false,
      message: message,
      errorCode: errorCode,
    );
  }
}

/// Result of a local database health check.
@immutable
class DatabaseHealthResult {
  const DatabaseHealthResult({
    required this.isHealthy,
    required this.connectionAvailable,
    required this.integrityCheckPassed,
    required this.foreignKeysEnabled,
    required this.message,
    this.checkedAt,
  });

  final bool isHealthy;
  final bool connectionAvailable;
  final bool integrityCheckPassed;
  final bool foreignKeysEnabled;
  final String message;
  final DateTime? checkedAt;
}

/// Central local database service for Kutty.
///
/// Uses the existing Drift AppDatabase as the only database schema owner.
///
/// Responsibilities:
/// - Initialize the shared Drift database.
/// - Check database availability.
/// - Verify SQLite integrity.
/// - Verify foreign-key enforcement.
/// - Provide safe database access to repositories.
/// - Provide transaction support.
/// - Close the database when application shutdown is intended.
///
/// This service does not:
/// - Create a second SQLite database.
/// - Define duplicate SQL tables.
/// - Store passwords in plaintext.
/// - Upload local data to a server.
/// - Delete user data during ordinary logout.
/// - Close the database when the app enters the background.
class LocalDatabaseService {
  LocalDatabaseService({
    AppDatabase? database,
    this.closeDatabaseOnDispose = true,
  }) : _database = database ?? AppDatabase(),
        _ownsDatabase = database == null;

  final AppDatabase _database;

  /// Whether this service created and owns the database instance.
  final bool _ownsDatabase;

  /// Whether this service should close the database during dispose.
  ///
  /// Set false when another service/provider owns the database lifecycle.
  final bool closeDatabaseOnDispose;

  LocalDatabaseStatus _status =
      LocalDatabaseStatus.uninitialized;

  bool _isDisposed = false;

  Future<void>? _initializationFuture;
  Future<void>? _closeFuture;

  String? _lastError;
  DateTime? _lastInitializedAt;

  /// Reactive database state.
  final ValueNotifier<LocalDatabaseStatus> statusNotifier =
  ValueNotifier<LocalDatabaseStatus>(
    LocalDatabaseStatus.uninitialized,
  );

  /// Reactive database error.
  final ValueNotifier<String?> errorNotifier =
  ValueNotifier<String?>(null);

  /// Current database status.
  LocalDatabaseStatus get status => _status;

  /// Whether the database is initialized and available.
  bool get isReady => _status == LocalDatabaseStatus.ready;

  /// Whether initialization is in progress.
  bool get isInitializing =>
      _status == LocalDatabaseStatus.initializing;

  /// Whether the database has been closed.
  bool get isClosed => _status == LocalDatabaseStatus.closed;

  /// Whether the service has been disposed.
  bool get isDisposed => _isDisposed;

  /// Latest safe error message.
  String? get lastError => _lastError;

  /// Last successful initialization time.
  DateTime? get lastInitializedAt => _lastInitializedAt;

  /// Shared Drift database instance.
  ///
  /// Access this only after successful initialization.
  AppDatabase get database {
    _ensureNotDisposed();

    if (!isReady) {
      throw StateError(
        'Local database is not ready. '
            'Call initialize() before accessing the database.',
      );
    }

    return _database;
  }

  /// Initializes the local database.
  ///
  /// Multiple calls share the same initialization operation.
  Future<LocalDatabaseResult<void>> initialize() async {
    if (_isDisposed) {
      return LocalDatabaseResult<void>.failure(
        message: 'Local database service has been disposed.',
        errorCode: 'DATABASE_SERVICE_DISPOSED',
      );
    }

    if (isReady) {
      return LocalDatabaseResult<void>.success(
        message: 'Local database is already initialized.',
      );
    }

    if (_closeFuture != null || isClosed) {
      return LocalDatabaseResult<void>.failure(
        message: 'The database has already been closed.',
        errorCode: 'DATABASE_CLOSED',
      );
    }

    final existingInitialization = _initializationFuture;

    if (existingInitialization != null) {
      try {
        await existingInitialization;

        if (isReady) {
          return LocalDatabaseResult<void>.success(
            message: 'Local database initialized.',
          );
        }

        return LocalDatabaseResult<void>.failure(
          message: _lastError ?? 'Database initialization failed.',
          errorCode: 'DATABASE_INITIALIZATION_FAILED',
        );
      } catch (error) {
        return LocalDatabaseResult<void>.failure(
          message: 'Database initialization failed.',
          errorCode: 'DATABASE_INITIALIZATION_FAILED',
        );
      }
    }

    _setStatus(LocalDatabaseStatus.initializing);
    _setError(null);

    final completer = Completer<void>();
    _initializationFuture = completer.future;

    try {
      await _performInitialization();

      if (_isDisposed) {
        throw StateError(
          'Database service was disposed during initialization.',
        );
      }

      _lastInitializedAt = DateTime.now();

      _setStatus(LocalDatabaseStatus.ready);

      completer.complete();

      return LocalDatabaseResult<void>.success(
        message: 'Local database initialized successfully.',
      );
    } catch (error, stackTrace) {
      debugPrint(
        'LocalDatabaseService initialization error: '
            '$error\n$stackTrace',
      );

      _setError(
        'Unable to initialize the local database.',
      );

      _setStatus(LocalDatabaseStatus.error);

      completer.completeError(error, stackTrace);

      return LocalDatabaseResult<void>.failure(
        message: _lastError!,
        errorCode: 'DATABASE_INITIALIZATION_FAILED',
      );
    } finally {
      _initializationFuture = null;
    }
  }

  /// Performs the actual database initialization and health checks.
  Future<void> _performInitialization() async {
    // Executes a real query so the lazy database connection is opened.
    await _database.customSelect(
      'SELECT 1 AS database_ready',
    ).getSingle();

    // Ensure foreign-key enforcement is active for this connection.
    //
    // AppDatabase should also configure this in its beforeOpen callback.
    await _database.customStatement(
      'PRAGMA foreign_keys = ON',
    );

    final foreignKeyResult = await _database.customSelect(
      'PRAGMA foreign_keys',
    ).getSingle();

    final foreignKeysEnabled =
        foreignKeyResult.read<int>('foreign_keys') == 1;

    if (!foreignKeysEnabled) {
      throw StateError(
        'SQLite foreign-key enforcement is not enabled.',
      );
    }

    // Check the SQLite database structure.
    final integrityResult = await _database.customSelect(
      'PRAGMA quick_check',
    ).get();

    if (integrityResult.isEmpty) {
      throw StateError(
        'SQLite integrity check returned no result.',
      );
    }

    final integrityMessage =
    integrityResult.first.read<String>('quick_check');

    if (integrityMessage.toLowerCase() != 'ok') {
      throw StateError(
        'SQLite integrity check failed.',
      );
    }

    // Check for foreign-key violations.
    final foreignKeyViolations = await _database.customSelect(
      'PRAGMA foreign_key_check',
    ).get();

    if (foreignKeyViolations.isNotEmpty) {
      throw StateError(
        'Database contains foreign-key violations.',
      );
    }
  }

  /// Performs a fresh database health check.
  Future<DatabaseHealthResult> checkHealth() async {
    if (_isDisposed || !isReady) {
      return DatabaseHealthResult(
        isHealthy: false,
        connectionAvailable: false,
        integrityCheckPassed: false,
        foreignKeysEnabled: false,
        message: 'Database is not initialized.',
        checkedAt: DateTime.now(),
      );
    }

    var connectionAvailable = false;
    var integrityCheckPassed = false;
    var foreignKeysEnabled = false;

    try {
      await _database.customSelect(
        'SELECT 1 AS database_ready',
      ).getSingle();

      connectionAvailable = true;

      final integrityRows = await _database.customSelect(
        'PRAGMA quick_check',
      ).get();

      integrityCheckPassed = integrityRows.isNotEmpty &&
          integrityRows.first
              .read<String>('quick_check')
              .toLowerCase() ==
              'ok';

      final foreignKeyRows = await _database.customSelect(
        'PRAGMA foreign_key_check',
      ).get();

      integrityCheckPassed =
          integrityCheckPassed && foreignKeyRows.isEmpty;

      final foreignKeyResult = await _database.customSelect(
        'PRAGMA foreign_keys',
      ).getSingle();

      foreignKeysEnabled =
          foreignKeyResult.read<int>('foreign_keys') == 1;

      final healthy = connectionAvailable &&
          integrityCheckPassed &&
          foreignKeysEnabled;

      return DatabaseHealthResult(
        isHealthy: healthy,
        connectionAvailable: connectionAvailable,
        integrityCheckPassed: integrityCheckPassed,
        foreignKeysEnabled: foreignKeysEnabled,
        message: healthy
            ? 'Local database is healthy.'
            : 'One or more database health checks failed.',
        checkedAt: DateTime.now(),
      );
    } catch (error, stackTrace) {
      debugPrint(
        'LocalDatabaseService health check error: '
            '$error\n$stackTrace',
      );

      return DatabaseHealthResult(
        isHealthy: false,
        connectionAvailable: connectionAvailable,
        integrityCheckPassed: integrityCheckPassed,
        foreignKeysEnabled: foreignKeysEnabled,
        message: 'Unable to verify local database health.',
        checkedAt: DateTime.now(),
      );
    }
  }

  /// Executes a database operation safely.
  ///
  /// Repositories should normally use the typed Drift database directly.
  /// This method is useful for operations that need a standard result.
  Future<LocalDatabaseResult<T>> execute<T>(
      Future<T> Function(AppDatabase database) operation,
      ) async {
    if (_isDisposed) {
      return LocalDatabaseResult<T>.failure(
        message: 'Database service has been disposed.',
        errorCode: 'DATABASE_SERVICE_DISPOSED',
      );
    }

    if (!isReady) {
      return LocalDatabaseResult<T>.failure(
        message: 'Database is not initialized.',
        errorCode: 'DATABASE_NOT_READY',
      );
    }

    try {
      final result = await operation(_database);

      return LocalDatabaseResult<T>.success(
        data: result,
        message: 'Database operation completed.',
      );
    } catch (error, stackTrace) {
      debugPrint(
        'LocalDatabaseService operation error: '
            '$error\n$stackTrace',
      );

      return LocalDatabaseResult<T>.failure(
        message: 'Unable to complete the database operation.',
        errorCode: 'DATABASE_OPERATION_FAILED',
      );
    }
  }

  /// Runs multiple database operations inside one SQLite transaction.
  ///
  /// If an operation throws, Drift rolls back the transaction.
  Future<LocalDatabaseResult<T>> transaction<T>(
      Future<T> Function() action,
      ) async {
    if (_isDisposed) {
      return LocalDatabaseResult<T>.failure(
        message: 'Database service has been disposed.',
        errorCode: 'DATABASE_SERVICE_DISPOSED',
      );
    }

    if (!isReady) {
      return LocalDatabaseResult<T>.failure(
        message: 'Database is not initialized.',
        errorCode: 'DATABASE_NOT_READY',
      );
    }

    try {
      final result = await _database.transaction<T>(
        action,
      );

      return LocalDatabaseResult<T>.success(
        data: result,
        message: 'Database transaction completed.',
      );
    } catch (error, stackTrace) {
      debugPrint(
        'LocalDatabaseService transaction error: '
            '$error\n$stackTrace',
      );

      return LocalDatabaseResult<T>.failure(
        message: 'Database transaction failed.',
        errorCode: 'DATABASE_TRANSACTION_FAILED',
      );
    }
  }

  /// Waits for database initialization if it is already in progress.
  Future<bool> waitUntilReady({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (_isDisposed || isClosed) {
      return false;
    }

    if (isReady) {
      return true;
    }

    final future = _initializationFuture;

    if (future == null) {
      return false;
    }

    try {
      await future.timeout(timeout);
      return isReady;
    } on TimeoutException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Closes the database explicitly.
  ///
  /// Call this only during actual application shutdown or when the
  /// database owner is intentionally releasing the database.
  ///
  /// Do not call this when the app enters the background.
  Future<void> close() {
    if (_closeFuture != null) {
      return _closeFuture!;
    }

    if (isClosed) {
      return Future<void>.value();
    }

    final completer = Completer<void>();
    _closeFuture = completer.future;

    _performClose(completer);

    return completer.future;
  }

  Future<void> _performClose(
      Completer<void> completer,
      ) async {
    _setStatus(LocalDatabaseStatus.closing);

    try {
      final initialization = _initializationFuture;

      if (initialization != null) {
        try {
          await initialization;
        } catch (_) {
          // Continue closing even if initialization failed.
        }
      }

      if (_ownsDatabase && closeDatabaseOnDispose) {
        await _database.close();
      }

      _setStatus(LocalDatabaseStatus.closed);

      completer.complete();
    } catch (error, stackTrace) {
      debugPrint(
        'LocalDatabaseService close error: '
            '$error\n$stackTrace',
      );

      _setError('Unable to close the local database.');

      _setStatus(LocalDatabaseStatus.error);

      completer.completeError(error, stackTrace);
    }
  }

  /// Updates the database service state.
  void _setStatus(LocalDatabaseStatus status) {
    _status = status;

    if (!_isDisposed) {
      statusNotifier.value = status;
    }
  }

  /// Updates the database service error.
  void _setError(String? message) {
    _lastError = message;

    if (!_isDisposed) {
      errorNotifier.value = message;
    }
  }

  void _ensureNotDisposed() {
    if (_isDisposed) {
      throw StateError(
        'LocalDatabaseService has already been disposed.',
      );
    }
  }

  /// Releases this service's resources.
  ///
  /// If this service owns the database, it closes it when configured to do so.
  /// If an external provider owns the database, it leaves the connection open.
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }

    if (_ownsDatabase && closeDatabaseOnDispose) {
      await close();
    }

    _isDisposed = true;

    statusNotifier.dispose();
    errorNotifier.dispose();
  }
}
