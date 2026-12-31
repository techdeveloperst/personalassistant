import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Result statuses for command repository operations.
enum CommandRepositoryStatus {
  success,
  invalidInput,
  notAuthenticated,
  commandNotFound,
  duplicatePhrase,
  actionNotFound,
  actionDisabled,
  actionUnsupported,
  actionNotAllowedInRoutine,
  error,
}

/// Generic repository operation result.
class CommandRepositoryResult<T> {
  const CommandRepositoryResult({
    required this.status,
    this.data,
    this.message,
  });

  final CommandRepositoryStatus status;
  final T? data;
  final String? message;

  bool get isSuccess =>
      status == CommandRepositoryStatus.success;

  factory CommandRepositoryResult.success(
      T data, {
        String? message,
      }) {
    return CommandRepositoryResult<T>(
      status: CommandRepositoryStatus.success,
      data: data,
      message: message ?? 'Operation completed successfully.',
    );
  }

  factory CommandRepositoryResult.failure(
      CommandRepositoryStatus status,
      String message,
      ) {
    return CommandRepositoryResult<T>(
      status: status,
      message: message,
    );
  }
}

/// A custom command together with its registered action.
class ResolvedCustomCommand {
  const ResolvedCustomCommand({
    required this.command,
    required this.action,
  });

  final CustomCommand command;
  final CommandAction action;
}


/// A persisted record of one custom-command execution.
///
/// Records are stored locally in SQLite and are scoped to the local user.
class CommandExecutionRecord {
  const CommandExecutionRecord({
    required this.id,
    required this.userId,
    required this.commandId,
    required this.executionId,
    required this.actionId,
    required this.status,
    required this.startedAt,
    required this.completedAt,
    required this.durationInMilliseconds,
    this.errorCode,
    this.message,
  });

  final int id;
  final int userId;
  final int commandId;
  final String executionId;
  final String actionId;
  final String status;
  final DateTime startedAt;
  final DateTime completedAt;
  final int durationInMilliseconds;
  final String? errorCode;
  final String? message;

  bool get isSuccessful => status == 'success';
  bool get isFailed => status == 'failed';

  factory CommandExecutionRecord.fromMap(Map<String, Object?> map) {
    int readInt(Object? value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    DateTime readDate(Object? value) => DateTime.fromMillisecondsSinceEpoch(
      readInt(value),
    );

    return CommandExecutionRecord(
      id: readInt(map['id']),
      userId: readInt(map['user_id']),
      commandId: readInt(map['command_id']),
      executionId: map['execution_id']?.toString() ?? '',
      actionId: map['action_id']?.toString() ?? '',
      status: map['status']?.toString() ?? 'failed',
      startedAt: readDate(map['started_at']),
      completedAt: readDate(map['completed_at']),
      durationInMilliseconds: readInt(map['duration_ms']),
      errorCode: map['error_code']?.toString(),
      message: map['message']?.toString(),
    );
  }
}

/// Repository for Kutty's command management.
///
/// Built-in actions:
/// - Stored in command_actions.
/// - Registered by trusted application code.
/// - Only enabled and supported actions are returned.
///
/// Custom commands:
/// - Stored in custom_commands.
/// - Belong to one local user.
/// - Can only reference registered actions.
///
/// This repository does not execute actions.
/// Actual execution must go through the secure command
/// execution service and its permission/confirmation checks.
class CommandsRepository {
  CommandsRepository({
    required AppDatabase database,
    required int? Function() currentUserId,
  })  : _database = database,
        _currentUserId = currentUserId;

  final AppDatabase _database;

  /// Returns the currently authenticated local user's ID.
  ///
  /// Connect this to the authenticated local user's ID provider.
  final int? Function() _currentUserId;

  // ==========================================================
  // CONFIGURATION
  // ==========================================================

  static const int maximumCommandNameLength = 60;

  static const int maximumTriggerPhraseLength = 120;

  static const int maximumDescriptionLength = 300;

  static const int maximumArgumentsJsonLength = 10000;

  // ==========================================================
  // AUTHENTICATION
  // ==========================================================

  int? get _userId => _currentUserId();

  static const String _executionRecordsTable =
      'kutty_command_execution_records';

  bool _executionRecordsInitialized = false;
  Future<void>? _executionRecordsInitialization;

  /// Creates the local execution-record table without changing generated
  /// Drift table definitions or the existing command schema.
  Future<void> initializeExecutionRecords() async {
    if (_executionRecordsInitialized) return;

    final pending = _executionRecordsInitialization;
    if (pending != null) {
      await pending;
      return;
    }

    final future = _createExecutionRecordsTable();
    _executionRecordsInitialization = future;

    try {
      await future;
      _executionRecordsInitialized = true;
    } catch (_) {
      _executionRecordsInitialization = null;
      rethrow;
    }
  }

  Future<void> _createExecutionRecordsTable() async {
    await _database.transaction(() async {
      await _database.customStatement('''
        CREATE TABLE IF NOT EXISTS $_executionRecordsTable (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL,
          command_id INTEGER NOT NULL,
          execution_id TEXT NOT NULL,
          action_id TEXT NOT NULL,
          status TEXT NOT NULL,
          started_at INTEGER NOT NULL,
          completed_at INTEGER NOT NULL,
          duration_ms INTEGER NOT NULL DEFAULT 0,
          error_code TEXT,
          message TEXT,
          UNIQUE(user_id, execution_id)
        )
      ''');

      await _database.customStatement('''
        CREATE INDEX IF NOT EXISTS idx_kutty_command_exec_user_command
        ON $_executionRecordsTable (user_id, command_id, completed_at DESC)
      ''');

      await _database.customStatement('''
        CREATE INDEX IF NOT EXISTS idx_kutty_command_exec_user_date
        ON $_executionRecordsTable (user_id, completed_at DESC)
      ''');
    });
  }

  Future<void> _ensureExecutionRecordsInitialized() async {
    if (!_executionRecordsInitialized) {
      await initializeExecutionRecords();
    }
  }

  // ==========================================================
  // BUILT-IN ACTIONS
  // ==========================================================

  /// Get all registered actions.
  ///
  /// Includes disabled and unsupported actions so the UI can
  /// display their availability and status.
  Future<List<CommandAction>> getAllRegisteredActions() async {
    try {
      return await (_database.select(
        _database.commandActionsTable,
      )..where((table) {
        return table.isRegistered.equals(true);
      })).get();
    } catch (_) {
      return [];
    }
  }

  /// Get actions currently available for execution.
  ///
  /// An action must be:
  /// - Registered.
  /// - Enabled.
  /// - Supported by the current application build.
  Future<List<CommandAction>> getAvailableActions() async {
    try {
      return await (_database.select(
        _database.commandActionsTable,
      )..where((table) {
        return table.isRegistered.equals(true) &
        table.isEnabled.equals(true) &
        table.isSupported.equals(true);
      })).get();
    } catch (_) {
      return [];
    }
  }

  /// Get a registered action using its stable action ID.
  Future<CommandAction?> getActionById(
      String actionId,
      ) async {
    final normalizedId = actionId.trim();

    if (normalizedId.isEmpty) {
      return null;
    }

    return (_database.select(
      _database.commandActionsTable,
    )..where((table) {
      return table.actionId.equals(normalizedId) &
      table.isRegistered.equals(true);
    })).getSingleOrNull();
  }

  /// Check whether an action is available.
  Future<bool> isActionAvailable(String actionId) async {
    final action = await getActionById(actionId);

    return action != null &&
        action.isEnabled &&
        action.isSupported;
  }

  // ==========================================================
  // LIST CUSTOM COMMANDS
  // ==========================================================

  /// Get all active custom commands belonging to the
  /// currently authenticated local user.
  Future<List<CustomCommand>> getCustomCommands({
    bool includeDisabled = true,
  }) async {
    final userId = _userId;

    if (userId == null || userId <= 0) {
      return [];
    }

    final query = _database.select(
      _database.customCommandsTable,
    )..where((table) {
      final ownerCondition = table.userId.equals(userId);
      final notDeleted = table.deletedAt.isNull();

      if (includeDisabled) {
        return ownerCondition & notDeleted;
      }

      return ownerCondition &
      notDeleted &
      table.isEnabled.equals(true);
    });

    query.orderBy([
          (table) => OrderingTerm(
        expression: table.commandName,
        mode: OrderingMode.asc,
      ),
    ]);

    return query.get();
  }

  /// Get one custom command by ID.
  ///
  /// The command must belong to the currently authenticated user.
  Future<CustomCommand?> getCustomCommandById(
      int commandId,
      ) async {
    final userId = _userId;

    if (userId == null || userId <= 0 || commandId <= 0) {
      return null;
    }

    return (_database.select(
      _database.customCommandsTable,
    )..where((table) {
      return table.id.equals(commandId) &
      table.userId.equals(userId) &
      table.deletedAt.isNull();
    })).getSingleOrNull();
  }

  // ==========================================================
  // CREATE CUSTOM COMMAND
  // ==========================================================

  Future<CommandRepositoryResult<CustomCommand>>
  createCustomCommand({
    required String commandName,
    required String triggerPhrase,
    required String actionId,
    String? description,
    String argumentsJson = '{}',
    String category = 'general',
    bool requiresConfirmation = false,
    bool allowInRoutines = true,
  }) async {
    final userId = _userId;

    if (userId == null || userId <= 0) {
      return CommandRepositoryResult.failure(
        CommandRepositoryStatus.notAuthenticated,
        'Please log in before creating a command.',
      );
    }

    try {
      final name = commandName.trim();
      final phrase = _normalisePhrase(triggerPhrase);
      final normalizedActionId = actionId.trim();
      final cleanDescription = description?.trim();
      final cleanCategory = category.trim().toLowerCase();

      // ------------------------------------------------------
      // INPUT VALIDATION
      // ------------------------------------------------------

      final validationError = _validateCommandInput(
        commandName: name,
        triggerPhrase: phrase,
        actionId: normalizedActionId,
        description: cleanDescription,
        argumentsJson: argumentsJson,
        category: cleanCategory,
      );

      if (validationError != null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.invalidInput,
          validationError,
        );
      }

      // ------------------------------------------------------
      // VALIDATE ACTION REGISTRY
      // ------------------------------------------------------

      final action = await getActionById(
        normalizedActionId,
      );

      if (action == null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.actionNotFound,
          'The selected action is not registered.',
        );
      }

      if (!action.isEnabled) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.actionDisabled,
          'The selected action is disabled.',
        );
      }

      if (!action.isSupported) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.actionUnsupported,
          'The selected action is not supported yet.',
        );
      }

      // ------------------------------------------------------
      // CHECK ROUTINE COMPATIBILITY
      // ------------------------------------------------------

      if (allowInRoutines && !action.supportsRoutines) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.actionNotAllowedInRoutine,
          'This action cannot be used inside routines.',
        );
      }

      // ------------------------------------------------------
      // CHECK DUPLICATE PHRASE
      // ------------------------------------------------------

      final duplicate = await _findDuplicatePhrase(
        userId: userId,
        normalizedPhrase: phrase,
      );

      if (duplicate != null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.duplicatePhrase,
          'This trigger phrase is already assigned to another command.',
        );
      }

      // ------------------------------------------------------
      // SAVE COMMAND
      // ------------------------------------------------------

      final now = DateTime.now();

      final commandId = await _database
          .into(_database.customCommandsTable)
          .insert(
        CustomCommandsTableCompanion.insert(
          userId: userId,
          commandName: name,
          triggerPhrase: triggerPhrase.trim(),
          normalizedTriggerPhrase: phrase,
          actionId: normalizedActionId,
          argumentsJson: Value(argumentsJson),
          description: Value(cleanDescription),
          category: Value(
            cleanCategory.isEmpty ? 'general' : cleanCategory,
          ),
          requiresConfirmation: Value(
            requiresConfirmation || action.requiresConfirmation,
          ),
          allowInRoutines: Value(allowInRoutines),
          createdAt: now.millisecondsSinceEpoch,
          updatedAt: now.millisecondsSinceEpoch,
        ),
      );

      final createdCommand = await getCustomCommandById(
        commandId,
      );

      if (createdCommand == null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.error,
          'Command was saved but could not be retrieved.',
        );
      }

      return CommandRepositoryResult.success(
        createdCommand,
        message: 'Custom command created successfully.',
      );
    } catch (_) {
      return CommandRepositoryResult.failure(
        CommandRepositoryStatus.error,
        'Unable to create the custom command.',
      );
    }
  }

  // ==========================================================
  // UPDATE CUSTOM COMMAND
  // ==========================================================

  Future<CommandRepositoryResult<CustomCommand>>
  updateCustomCommand({
    required int commandId,
    required String commandName,
    required String triggerPhrase,
    required String actionId,
    String? description,
    String argumentsJson = '{}',
    String category = 'general',
    bool requiresConfirmation = false,
    bool allowInRoutines = true,
  }) async {
    final userId = _userId;

    if (userId == null || userId <= 0) {
      return CommandRepositoryResult.failure(
        CommandRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getCustomCommandById(commandId);

      if (existing == null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.commandNotFound,
          'Custom command not found.',
        );
      }

      final name = commandName.trim();
      final phrase = _normalisePhrase(triggerPhrase);
      final normalizedActionId = actionId.trim();
      final cleanDescription = description?.trim();
      final cleanCategory = category.trim().toLowerCase();

      final validationError = _validateCommandInput(
        commandName: name,
        triggerPhrase: phrase,
        actionId: normalizedActionId,
        description: cleanDescription,
        argumentsJson: argumentsJson,
        category: cleanCategory,
      );

      if (validationError != null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.invalidInput,
          validationError,
        );
      }

      final action = await getActionById(
        normalizedActionId,
      );

      if (action == null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.actionNotFound,
          'The selected action is not registered.',
        );
      }

      if (!action.isEnabled) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.actionDisabled,
          'The selected action is disabled.',
        );
      }

      if (!action.isSupported) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.actionUnsupported,
          'The selected action is not supported yet.',
        );
      }

      if (allowInRoutines && !action.supportsRoutines) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.actionNotAllowedInRoutine,
          'This action cannot be used inside routines.',
        );
      }

      final duplicate = await _findDuplicatePhrase(
        userId: userId,
        normalizedPhrase: phrase,
        excludeCommandId: commandId,
      );

      if (duplicate != null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.duplicatePhrase,
          'This trigger phrase is already assigned to another command.',
        );
      }

      final now = DateTime.now();

      await (_database.update(
        _database.customCommandsTable,
      )..where((table) {
        return table.id.equals(commandId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      })).write(
        CustomCommandsTableCompanion(
          commandName: Value(name),
          triggerPhrase: Value(triggerPhrase.trim()),
          normalizedTriggerPhrase: Value(phrase),
          actionId: Value(normalizedActionId),
          argumentsJson: Value(argumentsJson),
          description: Value(cleanDescription),
          category: Value(
            cleanCategory.isEmpty ? 'general' : cleanCategory,
          ),
          requiresConfirmation: Value(
            requiresConfirmation || action.requiresConfirmation,
          ),
          allowInRoutines: Value(allowInRoutines),
          updatedAt: Value(now.millisecondsSinceEpoch),
        ),
      );

      final updated = await getCustomCommandById(commandId);

      if (updated == null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.error,
          'Unable to retrieve the updated command.',
        );
      }

      return CommandRepositoryResult.success(
        updated,
        message: 'Custom command updated successfully.',
      );
    } catch (_) {
      return CommandRepositoryResult.failure(
        CommandRepositoryStatus.error,
        'Unable to update the custom command.',
      );
    }
  }

  // ==========================================================
  // ENABLE / DISABLE COMMAND
  // ==========================================================

  Future<CommandRepositoryResult<CustomCommand>>
  setCommandEnabled({
    required int commandId,
    required bool enabled,
  }) async {
    final userId = _userId;

    if (userId == null || userId <= 0) {
      return CommandRepositoryResult.failure(
        CommandRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final command = await getCustomCommandById(commandId);

      if (command == null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.commandNotFound,
          'Custom command not found.',
        );
      }

      // Do not enable a command whose action is unavailable.
      if (enabled) {
        final action = await getActionById(command.actionId);

        if (action == null) {
          return CommandRepositoryResult.failure(
            CommandRepositoryStatus.actionNotFound,
            'The command action is no longer registered.',
          );
        }

        if (!action.isEnabled) {
          return CommandRepositoryResult.failure(
            CommandRepositoryStatus.actionDisabled,
            'The selected action is disabled.',
          );
        }

        if (!action.isSupported) {
          return CommandRepositoryResult.failure(
            CommandRepositoryStatus.actionUnsupported,
            'The selected action is not supported.',
          );
        }
      }

      await (_database.update(
        _database.customCommandsTable,
      )..where((table) {
        return table.id.equals(commandId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      })).write(
        CustomCommandsTableCompanion(
          isEnabled: Value(enabled),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getCustomCommandById(commandId);

      if (updated == null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.error,
          'Unable to retrieve the updated command.',
        );
      }

      return CommandRepositoryResult.success(
        updated,
        message: enabled
            ? 'Command enabled.'
            : 'Command disabled.',
      );
    } catch (_) {
      return CommandRepositoryResult.failure(
        CommandRepositoryStatus.error,
        'Unable to change command status.',
      );
    }
  }

  // ==========================================================
  // DELETE COMMAND
  // ==========================================================

  /// Soft-delete a custom command.
  ///
  /// This preserves historical command records.
  Future<CommandRepositoryResult<bool>> deleteCustomCommand(
      int commandId,
      ) async {
    final userId = _userId;

    if (userId == null || userId <= 0) {
      return CommandRepositoryResult.failure(
        CommandRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final command = await getCustomCommandById(commandId);

      if (command == null) {
        return CommandRepositoryResult.failure(
          CommandRepositoryStatus.commandNotFound,
          'Custom command not found.',
        );
      }

      final now = DateTime.now();

      await (_database.update(
        _database.customCommandsTable,
      )..where((table) {
        return table.id.equals(commandId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      })).write(
        CustomCommandsTableCompanion(
          isEnabled: const Value(false),
          deletedAt: Value(now.millisecondsSinceEpoch),
          updatedAt: Value(now.millisecondsSinceEpoch),
        ),
      );

      return CommandRepositoryResult.success(
        true,
        message: 'Custom command deleted successfully.',
      );
    } catch (_) {
      return CommandRepositoryResult.failure(
        CommandRepositoryStatus.error,
        'Unable to delete the custom command.',
      );
    }
  }

  // ==========================================================
  // VOICE PHRASE MATCHING
  // ==========================================================

  /// Find a custom command by its exact normalised trigger phrase.
  ///
  /// This is exact matching, not fuzzy NLP matching.
  /// The voice/intent service may perform phrase recognition
  /// before calling this repository.
  Future<ResolvedCustomCommand?> findMatchingCommand(
      String recognisedPhrase,
      ) async {
    final userId = _userId;

    if (userId == null || userId <= 0) {
      return null;
    }

    final phrase = _normalisePhrase(recognisedPhrase);

    if (phrase.isEmpty) {
      return null;
    }

    final command = await (_database.select(
      _database.customCommandsTable,
    )..where((table) {
      return table.userId.equals(userId) &
      table.normalizedTriggerPhrase.equals(phrase) &
      table.isEnabled.equals(true) &
      table.deletedAt.isNull();
    })).getSingleOrNull();

    if (command == null) {
      return null;
    }

    final action = await getActionById(command.actionId);

    if (action == null ||
        !action.isRegistered ||
        !action.isEnabled ||
        !action.isSupported) {
      return null;
    }

    return ResolvedCustomCommand(
      command: command,
      action: action,
    );
  }

  /// Find a command by ID for execution.
  ///
  /// Rechecks ownership, command status and action availability.
  Future<ResolvedCustomCommand?> resolveCommandForExecution(
      int commandId,
      ) async {
    final command = await getCustomCommandById(commandId);

    if (command == null || !command.isEnabled) {
      return null;
    }

    final action = await getActionById(command.actionId);

    if (action == null ||
        !action.isRegistered ||
        !action.isEnabled ||
        !action.isSupported) {
      return null;
    }

    return ResolvedCustomCommand(
      command: command,
      action: action,
    );
  }

  // ==========================================================
  // ROUTINE VALIDATION
  // ==========================================================

  /// Checks whether a custom command is allowed in a routine.
  Future<bool> canUseCommandInRoutine(
      int commandId,
      ) async {
    final resolved = await resolveCommandForExecution(
      commandId,
    );

    if (resolved == null) {
      return false;
    }

    return resolved.command.allowInRoutines &&
        resolved.action.supportsRoutines;
  }

  // ==========================================================
  // USAGE TRACKING
  // ==========================================================

  /// Record a successful or failed execution.
  ///
  /// Call this after the execution service finishes.
  /// Never call it before the action has actually run.

  Future<void> recordCommandExecution({
    required int commandId,
    required bool successful,
    String? errorCode,
    String? executionId,
    String? actionId,
    String? message,
    DateTime? startedAt,
    int? durationInMilliseconds,
  }) async {
    final userId = _userId;
    if (userId == null || userId <= 0 || commandId <= 0) return;

    final command = await getCustomCommandById(commandId);
    if (command == null) return;

    await _ensureExecutionRecordsInitialized();

    final completedAt = DateTime.now();
    final actualStartedAt = startedAt ?? completedAt;
    final elapsed = durationInMilliseconds ??
        completedAt.difference(actualStartedAt).inMilliseconds;
    final safeDuration = elapsed < 0 ? 0 : elapsed;
    final normalizedExecutionId =
    executionId?.trim().isNotEmpty == true
        ? executionId!.trim()
        : 'exec_${completedAt.microsecondsSinceEpoch}_$commandId';
    final normalizedActionId =
    actionId?.trim().isNotEmpty == true ? actionId!.trim() : command.actionId;
    final status = successful ? 'success' : 'failed';

    // Keep the detailed record and command summary in one transaction.
    // A repeated executionId cannot increment usage twice.
    await _database.transaction(() async {
      final existing = await _database.customSelect(
        '''
        SELECT id
        FROM $_executionRecordsTable
        WHERE user_id = ? AND execution_id = ?
        LIMIT 1
        ''',
        variables: [
          Variable.withInt(userId),
          Variable.withString(normalizedExecutionId),
        ],
      ).getSingleOrNull();

      if (existing != null) return;

      await _database.customStatement(
        '''
        INSERT INTO $_executionRecordsTable (
          user_id, command_id, execution_id, action_id, status,
          started_at, completed_at, duration_ms, error_code, message
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          Variable.withInt(userId),
          Variable.withInt(commandId),
          Variable.withString(normalizedExecutionId),
          Variable.withString(normalizedActionId),
          Variable.withString(status),
          Variable.withInt(actualStartedAt.millisecondsSinceEpoch),
          Variable.withInt(completedAt.millisecondsSinceEpoch),
          Variable.withInt(safeDuration),
          errorCode == null
              ? const Variable<String>(null)
              : Variable.withString(errorCode),
          message == null
              ? const Variable<String>(null)
              : Variable.withString(message),
        ],
      );

      await (_database.update(
        _database.customCommandsTable,
      )..where((table) {
        return table.id.equals(commandId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      })).write(
        CustomCommandsTableCompanion(
          usageCount: successful
              ? Value(command.usageCount + 1)
              : Value(command.usageCount),
          lastUsedAt: Value(completedAt.millisecondsSinceEpoch),
          lastExecutionStatus: Value(status),
          lastExecutionErrorCode: Value(successful ? null : errorCode),
          updatedAt: Value(completedAt.millisecondsSinceEpoch),
        ),
      );
    });
  }

  /// Returns execution records for one of the current user's saved commands.
  Future<List<CommandExecutionRecord>> getCommandExecutionRecords({
    required int commandId,
    int limit = 50,
    int offset = 0,
  }) async {
    final userId = _userId;
    if (userId == null || userId <= 0 || commandId <= 0) return const [];

    // Ownership check prevents reading records for another local user's row.
    final command = await getCustomCommandById(commandId);
    if (command == null) return const [];

    await _ensureExecutionRecordsInitialized();

    final rows = await _database.customSelect(
      '''
      SELECT *
      FROM $_executionRecordsTable
      WHERE user_id = ? AND command_id = ?
      ORDER BY completed_at DESC, id DESC
      LIMIT ? OFFSET ?
      ''',
      variables: [
        Variable.withInt(userId),
        Variable.withInt(commandId),
        Variable.withInt(limit.clamp(1, 500).toInt()),
        Variable.withInt(offset < 0 ? 0 : offset),
      ],
    ).get();

    return List<CommandExecutionRecord>.unmodifiable(
      rows.map((row) => CommandExecutionRecord.fromMap(row.data)),
    );
  }

  /// Returns recent execution records for the current local user.
  Future<List<CommandExecutionRecord>> getRecentCommandExecutions({
    int limit = 50,
    int offset = 0,
  }) async {
    final userId = _userId;
    if (userId == null || userId <= 0) return const [];

    await _ensureExecutionRecordsInitialized();

    final rows = await _database.customSelect(
      '''
      SELECT *
      FROM $_executionRecordsTable
      WHERE user_id = ?
      ORDER BY completed_at DESC, id DESC
      LIMIT ? OFFSET ?
      ''',
      variables: [
        Variable.withInt(userId),
        Variable.withInt(limit.clamp(1, 500).toInt()),
        Variable.withInt(offset < 0 ? 0 : offset),
      ],
    ).get();

    return List<CommandExecutionRecord>.unmodifiable(
      rows.map((row) => CommandExecutionRecord.fromMap(row.data)),
    );
  }

  /// Deletes execution records for one of the current user's commands.
  Future<int> clearCommandExecutionRecords(int commandId) async {
    final userId = _userId;
    if (userId == null || userId <= 0 || commandId <= 0) return 0;

    final command = await getCustomCommandById(commandId);
    if (command == null) return 0;

    await _ensureExecutionRecordsInitialized();

    return _database.customUpdate(
      '''
      DELETE FROM $_executionRecordsTable
      WHERE user_id = ? AND command_id = ?
      ''',
      variables: [
        Variable.withInt(userId),
        Variable.withInt(commandId),
      ],
      updates: const {},
    );
  }

  /// Deletes all execution records belonging to the current local user.
  Future<int> clearAllCommandExecutionRecords() async {
    final userId = _userId;
    if (userId == null || userId <= 0) return 0;

    await _ensureExecutionRecordsInitialized();

    return _database.customUpdate(
      '''
      DELETE FROM $_executionRecordsTable
      WHERE user_id = ?
      ''',
      variables: [Variable.withInt(userId)],
      updates: const {},
    );
  }

  // ==========================================================
  // DUPLICATE PHRASE CHECK
  // ==========================================================

  Future<CustomCommand?> _findDuplicatePhrase({
    required int userId,
    required String normalizedPhrase,
    int? excludeCommandId,
  }) async {
    final query = _database.select(
      _database.customCommandsTable,
    )..where((table) {
      return table.userId.equals(userId) &
      table.normalizedTriggerPhrase.equals(
        normalizedPhrase,
      ) &
      table.deletedAt.isNull();
    });

    final commands = await query.get();

    for (final command in commands) {
      if (excludeCommandId != null &&
          command.id == excludeCommandId) {
        continue;
      }

      return command;
    }

    return null;
  }

  // ==========================================================
  // INPUT VALIDATION
  // ==========================================================

  String? _validateCommandInput({
    required String commandName,
    required String triggerPhrase,
    required String actionId,
    required String? description,
    required String argumentsJson,
    required String category,
  }) {
    if (commandName.isEmpty ||
        triggerPhrase.isEmpty ||
        actionId.isEmpty) {
      return 'Command name, trigger phrase and action are required.';
    }

    if (commandName.length > maximumCommandNameLength) {
      return 'Command name is too long.';
    }

    if (triggerPhrase.length > maximumTriggerPhraseLength) {
      return 'Trigger phrase is too long.';
    }

    if (description != null &&
        description.length > maximumDescriptionLength) {
      return 'Description is too long.';
    }

    if (argumentsJson.length > maximumArgumentsJsonLength) {
      return 'Command arguments are too large.';
    }

    if (category.isEmpty) {
      return 'Please select a command category.';
    }

    try {
      final decoded = jsonDecode(argumentsJson);

      if (decoded is! Map<String, dynamic>) {
        return 'Command arguments must be a JSON object.';
      }
    } on FormatException {
      return 'Command arguments contain invalid JSON.';
    }

    return null;
  }

  // ==========================================================
  // PHRASE NORMALISATION
  // ==========================================================

  /// Normalises recognised phrases for consistent matching.
  ///
  /// Example:
  /// "  Open   YouTube! "
  /// becomes:
  /// "open youtube"
  ///
  /// This does not perform translation or fuzzy matching.
  String _normalisePhrase(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
