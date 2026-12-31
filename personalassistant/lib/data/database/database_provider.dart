
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app_database.dart';

// ============================================================
// DATABASE STATUS
// ============================================================

enum DatabaseStatus {
  initializing,
  ready,
  error,
  disposed,
}

// ============================================================
// DATABASE PROVIDER
// ============================================================

/// Owns one shared AppDatabase instance.
///
/// The database is initialized once and exposed to descendants
/// only after initialization and integrity checks succeed.
class DatabaseProvider extends StatefulWidget {
  const DatabaseProvider({
    super.key,
    required this.child,
    this.onDatabaseReady,
  });

  final Widget child;

  /// Optional database initialization callback.
  final Future<void> Function(AppDatabase database)? onDatabaseReady;

  // ==========================================================
  // ACCESS METHODS
  // ==========================================================

  /// Returns the ready shared database instance.
  static AppDatabase of(BuildContext context) {
    final scope = maybeOf(context);

    if (scope == null) {
      throw FlutterError(
        'DatabaseProvider.of() called without a DatabaseProvider '
            'in the widget tree.',
      );
    }

    final database = scope.database;

    if (scope.status != DatabaseStatus.ready || database == null) {
      throw FlutterError(
        'Kutty database is not ready. '
            'Current status: ${scope.status.name}.',
      );
    }

    return database;
  }

  /// Gets the nearest database scope and listens for changes.
  static DatabaseProviderScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<
        DatabaseProviderScope>();
  }

  /// Gets the nearest scope without listening for changes.
  static DatabaseProviderScope? read(BuildContext context) {
    final element = context.getElementForInheritedWidgetOfExactType<
        DatabaseProviderScope>();

    return element?.widget as DatabaseProviderScope?;
  }

  @override
  State<DatabaseProvider> createState() => _DatabaseProviderState();
}

// ============================================================
// DATABASE PROVIDER STATE
// ============================================================

class _DatabaseProviderState extends State<DatabaseProvider> {
  AppDatabase? _database;

  DatabaseStatus _status = DatabaseStatus.initializing;

  Object? _error;
  StackTrace? _stackTrace;

  bool _disposed = false;
  bool _initializationInProgress = false;

  int _initializationGeneration = 0;

  @override
  void initState() {
    super.initState();
    _initializeDatabase();
  }

  // ==========================================================
  // INITIALIZE DATABASE
  // ==========================================================

  Future<void> _initializeDatabase() async {
    if (_disposed || !mounted || _initializationInProgress) {
      return;
    }

    _initializationInProgress = true;

    final generation = ++_initializationGeneration;

    AppDatabase? candidateDatabase;

    try {
      candidateDatabase = AppDatabase();

      // Opening the database also triggers Drift migrations.
      await candidateDatabase
          .customSelect('SELECT 1;')
          .getSingle();

      // Check SQLite integrity.
      final integrity =
      await candidateDatabase.checkDatabaseIntegrity();

      if (integrity.trim().toLowerCase() != 'ok') {
        throw StateError(
          'Database integrity check failed: $integrity',
        );
      }

      // Verify foreign-key enforcement.
      final foreignKeysEnabled =
      await candidateDatabase.areForeignKeysEnabled();

      if (!foreignKeysEnabled) {
        throw StateError(
          'SQLite foreign-key enforcement is disabled.',
        );
      }

      // Verify existing foreign-key relationships.
      final foreignKeysValid =
      await candidateDatabase.checkForeignKeyIntegrity();

      if (!foreignKeysValid) {
        throw StateError(
          'Database contains foreign-key violations.',
        );
      }

      // Run optional database-dependent initialization.
      await widget.onDatabaseReady?.call(candidateDatabase);

      // Prevent an outdated initialization from publishing its instance.
      if (_disposed ||
          !mounted ||
          generation != _initializationGeneration) {
        await _closeDatabaseSafely(candidateDatabase);
        return;
      }

      // Transfer ownership to this provider.
      _database = candidateDatabase;
      candidateDatabase = null;

      setState(() {
        _status = DatabaseStatus.ready;
        _error = null;
        _stackTrace = null;
      });
    } catch (error, stackTrace) {
      if (candidateDatabase != null) {
        await _closeDatabaseSafely(candidateDatabase);
      }

      if (_disposed ||
          !mounted ||
          generation != _initializationGeneration) {
        return;
      }

      _error = error;
      _stackTrace = stackTrace;

      setState(() {
        _status = DatabaseStatus.error;
      });

      debugPrint('Kutty database initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (generation == _initializationGeneration) {
        _initializationInProgress = false;
      }
    }
  }

  // ==========================================================
  // SAFE DATABASE CLOSE
  // ==========================================================

  Future<void> _closeDatabaseSafely(AppDatabase database) async {
    try {
      await database.close();
    } catch (error, stackTrace) {
      debugPrint('Kutty database cleanup failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  // ==========================================================
  // RETRY
  // ==========================================================

  Future<void> retry() async {
    if (_disposed || !mounted) return;

    if (_status == DatabaseStatus.initializing ||
        _status == DatabaseStatus.ready) {
      return;
    }

    setState(() {
      _status = DatabaseStatus.initializing;
      _error = null;
      _stackTrace = null;
    });

    await _initializeDatabase();
  }

  // ==========================================================
  // DISPOSE
  // ==========================================================

  @override
  void dispose() {
    _disposed = true;
    ++_initializationGeneration;

    final database = _database;
    _database = null;

    _status = DatabaseStatus.disposed;

    if (database != null) {
      _closeDatabaseSafely(database);
    }

    super.dispose();
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return DatabaseProviderScope(
      database: _database,
      status: _status,
      error: _error,
      stackTrace: _stackTrace,
      retry: retry,
      child: widget.child,
    );
  }
}

// ============================================================
// DATABASE INHERITED SCOPE
// ============================================================

class DatabaseProviderScope extends InheritedWidget {
  const DatabaseProviderScope({
    super.key,
    required this.database,
    required this.status,
    required this.retry,
    this.error,
    this.stackTrace,
    required super.child,
  });

  final AppDatabase? database;

  final DatabaseStatus status;

  final Object? error;

  final StackTrace? stackTrace;

  final Future<void> Function() retry;

  bool get isReady =>
      status == DatabaseStatus.ready && database != null;

  bool get hasError => status == DatabaseStatus.error;

  bool get isLoading => status == DatabaseStatus.initializing;

  @override
  bool updateShouldNotify(DatabaseProviderScope oldWidget) {
    return database != oldWidget.database ||
        status != oldWidget.status ||
        error != oldWidget.error ||
        stackTrace != oldWidget.stackTrace;
  }
}
