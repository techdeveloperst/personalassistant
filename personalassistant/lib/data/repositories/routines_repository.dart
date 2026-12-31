import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/tables/routines_table.dart';
import '../database/tables/routine_actions_table.dart';

/// Routine lifecycle states.
abstract final class RoutineStatus {
  static const String idle = 'idle';
  static const String scheduled = 'scheduled';
  static const String running = 'running';
  static const String completed = 'completed';
  static const String failed = 'failed';
  static const String cancelled = 'cancelled';
}

/// Routine execution modes.
abstract final class RoutineExecutionMode {
  static const String sequential = 'sequential';
  static const String conditional = 'conditional';
}

/// What Kutty should do when an action fails.
abstract final class RoutineFailurePolicy {
  static const String stop = 'stop';
  static const String continueRemaining = 'continue';
  static const String askUser = 'ask_user';
}

/// Routine recurrence types.
abstract final class RoutineRecurrence {
  static const String once = 'none';
  static const String daily = 'daily';
  static const String weekly = 'weekly';
  static const String monthly = 'monthly';
  static const String yearly = 'yearly';
  static const String custom = 'custom';
}

/// Routine action execution states.
abstract final class RoutineActionStatus {
  static const String pending = 'pending';
  static const String running = 'running';
  static const String completed = 'completed';
  static const String failed = 'failed';
  static const String skipped = 'skipped';
  static const String cancelled = 'cancelled';
}

/// Repository operation results.
enum RoutinesRepositoryStatus {
  success,
  invalidInput,
  notAuthenticated,
  routineNotFound,
  actionNotFound,
  duplicateActivationPhrase,
  unsupportedAction,
  invalidActionArguments,
  error,
}

/// Generic repository result.
class RoutinesRepositoryResult<T> {
  const RoutinesRepositoryResult({
    required this.status,
    this.data,
    this.message,
  });

  final RoutinesRepositoryStatus status;
  final T? data;
  final String? message;

  bool get isSuccess => status == RoutinesRepositoryStatus.success;

  bool get isFailure => !isSuccess;

  factory RoutinesRepositoryResult.success(T data, {String? message}) {
    return RoutinesRepositoryResult<T>(
      status: RoutinesRepositoryStatus.success,
      data: data,
      message: message ?? 'Operation completed successfully.',
    );
  }

  factory RoutinesRepositoryResult.failure(
      RoutinesRepositoryStatus status,
      String message,
      ) {
    return RoutinesRepositoryResult<T>(status: status, message: message);
  }
}

/// Input model used when creating or adding routine actions.
///
/// actionId must match a registered action in CommandActionsTable.
class RoutineActionInput {
  const RoutineActionInput({
    required this.actionId,
    required this.actionName,
    this.description,
    this.category = 'general',
    this.arguments = const {},
    this.isEnabled = true,
    this.isOptional = false,
    this.requiresConfirmation = false,
    this.requiresUnlockedDevice = false,
    this.waitForPreviousAction = true,
    this.delayBeforeMs = 0,
    this.timeoutMilliseconds = 10000,
    this.isCancellable = true,
    this.stopRoutineOnFailure = true,
    this.condition,
    this.iconKey,
    this.metadata,
  });

  final String actionId;
  final String actionName;
  final String? description;
  final String category;
  final Map<String, dynamic> arguments;
  final bool isEnabled;
  final bool isOptional;
  final bool requiresConfirmation;
  final bool requiresUnlockedDevice;
  final bool waitForPreviousAction;
  final int delayBeforeMs;
  final int timeoutMilliseconds;
  final bool isCancellable;
  final bool stopRoutineOnFailure;
  final Map<String, dynamic>? condition;
  final String? iconKey;
  final Map<String, dynamic>? metadata;
}

/// Local-first repository for Kutty routines.
///
/// Routine definitions are stored in SQLite.
/// Action execution is handled separately by the trusted
/// command execution service.
class RoutinesRepository {
  RoutinesRepository({
    required this._database,
    required this._currentUserId,
  });

  final AppDatabase _database;
  final String? Function() _currentUserId;

  static const int maximumNameLength = 100;
  static const int maximumDescriptionLength = 2000;
  static const int maximumPhraseLength = 150;
  static const int maximumActionsPerRoutine = 50;
  static const int maximumActionDelayMs = 300000;
  static const int maximumActionTimeoutMs = 120000;
  static const int maximumJsonLength = 20000;

  static const Set<String> _recurrenceTypes = {
    RoutineRecurrence.once,
    RoutineRecurrence.daily,
    RoutineRecurrence.weekly,
    RoutineRecurrence.monthly,
    RoutineRecurrence.yearly,
    RoutineRecurrence.custom,
  };

  static const Set<String> _executionModes = {
    RoutineExecutionMode.sequential,
    RoutineExecutionMode.conditional,
  };

  static const Set<String> _failurePolicies = {
    RoutineFailurePolicy.stop,
    RoutineFailurePolicy.continueRemaining,
    RoutineFailurePolicy.askUser,
  };

  // ==========================================================
  // CURRENT USER
  // ==========================================================

  String? get _userId {
    final id = _currentUserId();

    if (id == null || id.trim().isEmpty) {
      return null;
    }

    return id;
  }

  // ==========================================================
  // NORMALISATION
  // ==========================================================

  String _normalisePhrase(String phrase) {
    return phrase.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  String _normaliseName(String name) {
    return name.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  // ==========================================================
  // CREATE ROUTINE
  // ==========================================================

  Future<RoutinesRepositoryResult<Routine>> createRoutine({
    required String name,
    String? description,
    String? iconKey,
    String? colorHex,
    String category = 'general',
    String? activationPhrase,
    List<RoutineActionInput> actions = const [],
    bool isEnabled = true,
    bool isPinned = false,
    bool isFavourite = false,
    String executionMode = RoutineExecutionMode.sequential,
    String failurePolicy = RoutineFailurePolicy.stop,
    bool requiresConfirmation = false,
    bool requiresUnlockedDevice = false,
    bool allowVoiceActivation = true,
    bool allowManualActivation = true,
    bool allowScheduledActivation = false,
    String recurrenceType = RoutineRecurrence.once,
    Map<String, dynamic>? recurrenceConfig,
    DateTime? scheduledAt,
    DateTime? recurrenceEndsAt,
    String? timezoneId,
    bool isScheduled = false,
    bool speakBeforeExecution = false,
    String? startMessage,
    bool speakAfterExecution = false,
    String? completionMessage,
    bool notificationsEnabled = true,
    String source = 'manual',
    Map<String, dynamic>? metadata,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in before creating a routine.',
      );
    }

    try {
      final cleanName = _normaliseName(name);
      final cleanPhrase = activationPhrase == null
          ? null
          : _normalisePhrase(activationPhrase);

      final cleanCategory = category.trim().toLowerCase();
      final cleanMode = executionMode.trim().toLowerCase();
      final cleanFailurePolicy = failurePolicy.trim().toLowerCase();
      final cleanRecurrence = recurrenceType.trim().toLowerCase();
      final cleanSource = source.trim().toLowerCase();

      final config = recurrenceConfig ?? <String, dynamic>{};

      final validationError = _validateRoutine(
        name: cleanName,
        description: description,
        activationPhrase: cleanPhrase,
        actions: actions,
        executionMode: cleanMode,
        failurePolicy: cleanFailurePolicy,
        recurrenceType: cleanRecurrence,
        recurrenceConfig: config,
        scheduledAt: scheduledAt,
        recurrenceEndsAt: recurrenceEndsAt,
        timezoneId: timezoneId,
        isScheduled: isScheduled,
        allowVoiceActivation: allowVoiceActivation,
        allowManualActivation: allowManualActivation,
        allowScheduledActivation: allowScheduledActivation,
        isEnabled: isEnabled,
      );

      if (validationError != null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.invalidInput,
          validationError,
        );
      }

      if (cleanPhrase != null && cleanPhrase.isNotEmpty) {
        final duplicate = await _activationPhraseExists(
          userId: userId,
          phrase: cleanPhrase,
        );

        if (duplicate) {
          return RoutinesRepositoryResult.failure(
            RoutinesRepositoryStatus.duplicateActivationPhrase,
            'This activation phrase is already used by another routine.',
          );
        }
      }

      final actionValidation = await _validateActions(actions);

      if (actionValidation != null) {
        return RoutinesRepositoryResult.failure(
          actionValidation.status,
          actionValidation.message,
        );
      }

      final now = DateTime.now().millisecondsSinceEpoch;

      final routineId = await _database.transaction(() async {
        final id = await _database
            .into(_database.routinesTable)
            .insert(
          RoutinesTableCompanion.insert(
            userId: userId,
            name: cleanName,
            description: Value(description?.trim()),
            iconKey: Value(iconKey),
            colorHex: Value(colorHex),
            category: Value(
              cleanCategory.isEmpty ? 'general' : cleanCategory,
            ),
            activationPhrase: Value(cleanPhrase),
            normalizedActivationPhrase: Value(
              cleanPhrase == null || cleanPhrase.isEmpty
                  ? null
                  : cleanPhrase,
            ),
            isEnabled: Value(isEnabled),
            isPinned: Value(isPinned),
            isFavourite: Value(isFavourite),
            executionMode: Value(cleanMode),
            failurePolicy: Value(cleanFailurePolicy),
            requiresConfirmation: Value(requiresConfirmation),
            requiresUnlockedDevice: Value(requiresUnlockedDevice),
            allowVoiceActivation: Value(allowVoiceActivation),
            allowManualActivation: Value(allowManualActivation),
            allowScheduledActivation: Value(allowScheduledActivation),
            recurrenceType: Value(cleanRecurrence),
            recurrenceConfigJson: Value(jsonEncode(config)),
            scheduledAt: Value(scheduledAt?.millisecondsSinceEpoch),
            recurrenceEndsAt: Value(
              recurrenceEndsAt?.millisecondsSinceEpoch,
            ),
            timezoneId: Value(timezoneId?.trim()),
            isScheduled: Value(isScheduled),
            scheduleReference: const Value(null),
            lastScheduledAt: const Value(null),
            lastExecutedAt: const Value(null),
            lastCompletedAt: const Value(null),
            executionStatus: Value(
              isScheduled ? RoutineStatus.scheduled : RoutineStatus.idle,
            ),
            executionCount: const Value(0),
            lastExecutionErrorCode: const Value(null),
            speakBeforeExecution: Value(speakBeforeExecution),
            startMessage: Value(startMessage?.trim()),
            speakAfterExecution: Value(speakAfterExecution),
            completionMessage: Value(completionMessage?.trim()),
            notificationsEnabled: Value(notificationsEnabled),
            containsSensitiveActions: Value(
              actions.any(
                    (action) =>
                action.requiresConfirmation ||
                    action.requiresUnlockedDevice,
              ),
            ),
            source: Value(cleanSource.isEmpty ? 'manual' : cleanSource),
            metadataJson: Value(
              metadata == null ? null : jsonEncode(metadata),
            ),
            createdAt: now,
            updatedAt: now,
            deletedAt: const Value(null),
          ),
        );

        for (var index = 0; index < actions.length; index++) {
          await _insertAction(
            routineId: id,
            actionOrder: index,
            action: actions[index],
          );
        }

        return id;
      });

      final created = await getRoutineById(routineId);

      if (created == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Routine was saved but could not be retrieved.',
        );
      }

      return RoutinesRepositoryResult.success(
        created,
        message: 'Routine created successfully.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to create the routine.',
      );
    }
  }

  // ==========================================================
  // INSERT ACTION
  // ==========================================================

  Future<int> _insertAction({
    required int routineId,
    required int actionOrder,
    required RoutineActionInput action,
  }) {
    return _database
        .into(_database.routineActionsTable)
        .insert(
      RoutineActionsTableCompanion.insert(
        routineId: routineId,
        actionOrder: actionOrder,
        actionId: action.actionId.trim(),
        actionName: action.actionName.trim(),
        description: Value(action.description?.trim()),
        category: Value(action.category.trim().toLowerCase()),
        argumentsJson: Value(jsonEncode(action.arguments)),
        isEnabled: Value(action.isEnabled),
        isOptional: Value(action.isOptional),
        requiresConfirmation: Value(action.requiresConfirmation),
        requiresUnlockedDevice: Value(action.requiresUnlockedDevice),
        waitForPreviousAction: Value(action.waitForPreviousAction),
        delayBeforeMs: Value(action.delayBeforeMs),
        timeoutMilliseconds: Value(action.timeoutMilliseconds),
        isCancellable: Value(action.isCancellable),
        stopRoutineOnFailure: Value(action.stopRoutineOnFailure),
        conditionJson: Value(
          action.condition == null ? null : jsonEncode(action.condition),
        ),
        lastExecutionStatus: const Value(RoutineActionStatus.pending),
        lastExecutedAt: const Value(null),
        lastExecutionErrorCode: const Value(null),
        iconKey: Value(action.iconKey),
        metadataJson: Value(
          action.metadata == null ? null : jsonEncode(action.metadata),
        ),
        createdAt: DateTime.now().millisecondsSinceEpoch,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        deletedAt: const Value(null),
      ),
    );
  }

  // ==========================================================
  // GET ROUTINE
  // ==========================================================

  Future<Routine?> getRoutineById(int routineId) async {
    final userId = _userId;

    if (userId == null || routineId <= 0) {
      return null;
    }

    return (_database.select(_database.routinesTable)..where((table) {
      return table.id.equals(routineId) &
      table.userId.equals(userId) &
      table.deletedAt.isNull();
    }))
        .getSingleOrNull();
  }

  // ==========================================================
  // GET ROUTINE ACTIONS
  // ==========================================================

  Future<List<RoutineAction>> getRoutineActions(
      int routineId, {
        bool includeDisabled = true,
      }) async {
    final routine = await getRoutineById(routineId);

    if (routine == null) {
      return [];
    }

    final query = _database.select(_database.routineActionsTable)
      ..where((table) {
        var condition =
        table.routineId.equals(routineId) & table.deletedAt.isNull();

        if (!includeDisabled) {
          condition = condition & table.isEnabled.equals(true);
        }

        return condition;
      });

    query.orderBy([
          (table) =>
          OrderingTerm(expression: table.actionOrder, mode: OrderingMode.asc),
    ]);

    return query.get();
  }

  // ==========================================================
  // GET ROUTINE WITH ACTIONS
  // ==========================================================

  Future<RoutineWithActions?> getRoutineWithActions(int routineId) async {
    final routine = await getRoutineById(routineId);

    if (routine == null) {
      return null;
    }

    final actions = await getRoutineActions(routineId);

    return RoutineWithActions(routine: routine, actions: actions);
  }

  // ==========================================================
  // LIST ROUTINES
  // ==========================================================

  Future<List<Routine>> getRoutines({
    bool includeDisabled = true,
    bool includeScheduled = true,
    bool includeSensitive = true,
    bool pinnedFirst = true,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return [];
    }

    final query = _database.select(_database.routinesTable)
      ..where((table) {
        var condition = table.userId.equals(userId) & table.deletedAt.isNull();

        if (!includeDisabled) {
          condition = condition & table.isEnabled.equals(true);
        }

        if (!includeScheduled) {
          condition = condition & table.isScheduled.equals(false);
        }

        if (!includeSensitive) {
          condition = condition & table.containsSensitiveActions.equals(false);
        }

        return condition;
      });

    query.orderBy([
      if (pinnedFirst)
            (table) =>
            OrderingTerm(expression: table.isPinned, mode: OrderingMode.desc),
          (table) =>
          OrderingTerm(expression: table.updatedAt, mode: OrderingMode.desc),
    ]);

    return query.get();
  }

  Future<List<Routine>> getEnabledRoutines() {
    return getRoutines(includeDisabled: false);
  }

  Future<List<Routine>> getPinnedRoutines() async {
    final userId = _userId;

    if (userId == null) {
      return [];
    }

    return (_database.select(_database.routinesTable)
      ..where((table) {
        return table.userId.equals(userId) &
        table.isPinned.equals(true) &
        table.isEnabled.equals(true) &
        table.deletedAt.isNull();
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.updatedAt,
          mode: OrderingMode.desc,
        ),
      ]))
        .get();
  }

  // ==========================================================
  // FIND BY ACTIVATION PHRASE
  // ==========================================================

  Future<Routine?> findByActivationPhrase(String phrase) async {
    final userId = _userId;

    if (userId == null) {
      return null;
    }

    final normalized = _normalisePhrase(phrase);

    if (normalized.isEmpty) {
      return null;
    }

    return (_database.select(_database.routinesTable)..where((table) {
      return table.userId.equals(userId) &
      table.normalizedActivationPhrase.equals(normalized) &
      table.isEnabled.equals(true) &
      table.allowVoiceActivation.equals(true) &
      table.deletedAt.isNull();
    }))
        .getSingleOrNull();
  }

  // ==========================================================
  // UPDATE ROUTINE DETAILS
  // ==========================================================

  Future<RoutinesRepositoryResult<Routine>> updateRoutine({
    required int routineId,
    required String name,
    String? description,
    String? iconKey,
    String? colorHex,
    String? category,
    String? activationPhrase,
    bool? requiresConfirmation,
    bool? requiresUnlockedDevice,
    bool? allowVoiceActivation,
    bool? allowManualActivation,
    bool? speakBeforeExecution,
    String? startMessage,
    bool? speakAfterExecution,
    String? completionMessage,
    bool? notificationsEnabled,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getRoutineById(routineId);

      if (existing == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      final cleanName = _normaliseName(name);

      if (cleanName.isEmpty || cleanName.length > maximumNameLength) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.invalidInput,
          'Please enter a valid routine name.',
        );
      }

      final cleanPhrase = activationPhrase == null
          ? existing.normalizedActivationPhrase
          : _normalisePhrase(activationPhrase);

      if (cleanPhrase != null && cleanPhrase.isNotEmpty) {
        final duplicate = await _activationPhraseExists(
          userId: userId,
          phrase: cleanPhrase,
          excludingRoutineId: routineId,
        );

        if (duplicate) {
          return RoutinesRepositoryResult.failure(
            RoutinesRepositoryStatus.duplicateActivationPhrase,
            'This activation phrase is already used.',
          );
        }
      }

      await (_database.update(_database.routinesTable)..where((table) {
        return table.id.equals(routineId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutinesTableCompanion(
          name: Value(cleanName),
          description: Value(description?.trim()),
          iconKey: Value(iconKey),
          colorHex: Value(colorHex),
          category: Value(
            (category ?? existing.category).trim().toLowerCase(),
          ),
          activationPhrase: Value(
            activationPhrase == null
                ? existing.activationPhrase
                : cleanPhrase,
          ),
          normalizedActivationPhrase: Value(cleanPhrase),
          requiresConfirmation: Value(
            requiresConfirmation ?? existing.requiresConfirmation,
          ),
          requiresUnlockedDevice: Value(
            requiresUnlockedDevice ?? existing.requiresUnlockedDevice,
          ),
          allowVoiceActivation: Value(
            allowVoiceActivation ?? existing.allowVoiceActivation,
          ),
          allowManualActivation: Value(
            allowManualActivation ?? existing.allowManualActivation,
          ),
          speakBeforeExecution: Value(
            speakBeforeExecution ?? existing.speakBeforeExecution,
          ),
          startMessage: Value(
            startMessage?.trim() ?? existing.startMessage,
          ),
          speakAfterExecution: Value(
            speakAfterExecution ?? existing.speakAfterExecution,
          ),
          completionMessage: Value(
            completionMessage?.trim() ?? existing.completionMessage,
          ),
          notificationsEnabled: Value(
            notificationsEnabled ?? existing.notificationsEnabled,
          ),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getRoutineById(routineId);

      if (updated == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Unable to retrieve the updated routine.',
        );
      }

      return RoutinesRepositoryResult.success(
        updated,
        message: 'Routine updated successfully.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to update the routine.',
      );
    }
  }

  // ==========================================================
  // ENABLE / DISABLE
  // ==========================================================

  Future<RoutinesRepositoryResult<Routine>> setRoutineEnabled({
    required int routineId,
    required bool enabled,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getRoutineById(routineId);

      if (existing == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      await (_database.update(_database.routinesTable)..where((table) {
        return table.id.equals(routineId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutinesTableCompanion(
          isEnabled: Value(enabled),
          executionStatus: Value(
            enabled
                ? (existing.isScheduled
                ? RoutineStatus.scheduled
                : RoutineStatus.idle)
                : RoutineStatus.cancelled,
          ),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getRoutineById(routineId);

      if (updated == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Unable to retrieve the routine.',
        );
      }

      return RoutinesRepositoryResult.success(
        updated,
        message: enabled ? 'Routine enabled.' : 'Routine disabled.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to change routine status.',
      );
    }
  }

  // ==========================================================
  // PIN / FAVOURITE
  // ==========================================================

  Future<RoutinesRepositoryResult<Routine>> setPinned({
    required int routineId,
    required bool pinned,
  }) async {
    return _updateRoutineFlag(routineId: routineId, pinned: pinned);
  }

  Future<RoutinesRepositoryResult<Routine>> setFavourite({
    required int routineId,
    required bool favourite,
  }) async {
    return _updateRoutineFlag(routineId: routineId, favourite: favourite);
  }

  Future<RoutinesRepositoryResult<Routine>> _updateRoutineFlag({
    required int routineId,
    bool? pinned,
    bool? favourite,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getRoutineById(routineId);

      if (existing == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      await (_database.update(_database.routinesTable)..where((table) {
        return table.id.equals(routineId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutinesTableCompanion(
          isPinned: pinned == null ? const Value.absent() : Value(pinned),
          isFavourite: favourite == null
              ? const Value.absent()
              : Value(favourite),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getRoutineById(routineId);

      if (updated == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Unable to retrieve the routine.',
        );
      }

      return RoutinesRepositoryResult.success(updated);
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to update the routine.',
      );
    }
  }

  // ==========================================================
  // ADD ACTION
  // ==========================================================

  Future<RoutinesRepositoryResult<RoutineAction>> addAction({
    required int routineId,
    required RoutineActionInput action,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final routine = await getRoutineById(routineId);

      if (routine == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      final actions = await getRoutineActions(routineId);

      if (actions.length >= maximumActionsPerRoutine) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.invalidInput,
          'A routine can contain at most $maximumActionsPerRoutine actions.',
        );
      }

      final validation = await _validateActions([action]);

      if (validation != null) {
        return RoutinesRepositoryResult.failure(
          validation.status,
          validation.message,
        );
      }

      final newId = await _database.transaction(() async {
        final id = await _insertAction(
          routineId: routineId,
          actionOrder: actions.length,
          action: action,
        );

        await (_database.update(_database.routinesTable)..where((table) {
          return table.id.equals(routineId) & table.userId.equals(userId);
        }))
            .write(
          RoutinesTableCompanion(
            containsSensitiveActions: Value(
              routine.containsSensitiveActions ||
                  action.requiresConfirmation ||
                  action.requiresUnlockedDevice,
            ),
            updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
          ),
        );

        return id;
      });

      final inserted =
      await (_database.select(_database.routineActionsTable)
        ..where((table) {
          return table.id.equals(newId) & table.deletedAt.isNull();
        }))
          .getSingleOrNull();

      if (inserted == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Action was added but could not be retrieved.',
        );
      }

      return RoutinesRepositoryResult.success(
        inserted,
        message: 'Action added to routine.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to add action.',
      );
    }
  }

  // ==========================================================
  // UPDATE ACTION
  // ==========================================================

  Future<RoutinesRepositoryResult<RoutineAction>> updateAction({
    required int routineId,
    required int actionRowId,
    required RoutineActionInput action,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final routine = await getRoutineById(routineId);

      if (routine == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      final existing =
      await (_database.select(_database.routineActionsTable)
        ..where((table) {
          return table.id.equals(actionRowId) &
          table.routineId.equals(routineId) &
          table.deletedAt.isNull();
        }))
          .getSingleOrNull();

      if (existing == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.actionNotFound,
          'Routine action not found.',
        );
      }

      final validation = await _validateActions([action]);

      if (validation != null) {
        return RoutinesRepositoryResult.failure(
          validation.status,
          validation.message,
        );
      }

      await (_database.update(_database.routineActionsTable)..where((table) {
        return table.id.equals(actionRowId) &
        table.routineId.equals(routineId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutineActionsTableCompanion(
          actionId: Value(action.actionId.trim()),
          actionName: Value(action.actionName.trim()),
          description: Value(action.description?.trim()),
          category: Value(action.category.trim().toLowerCase()),
          argumentsJson: Value(jsonEncode(action.arguments)),
          isEnabled: Value(action.isEnabled),
          isOptional: Value(action.isOptional),
          requiresConfirmation: Value(action.requiresConfirmation),
          requiresUnlockedDevice: Value(action.requiresUnlockedDevice),
          waitForPreviousAction: Value(action.waitForPreviousAction),
          delayBeforeMs: Value(action.delayBeforeMs),
          timeoutMilliseconds: Value(action.timeoutMilliseconds),
          isCancellable: Value(action.isCancellable),
          stopRoutineOnFailure: Value(action.stopRoutineOnFailure),
          conditionJson: Value(
            action.condition == null ? null : jsonEncode(action.condition),
          ),
          iconKey: Value(action.iconKey),
          metadataJson: Value(
            action.metadata == null ? null : jsonEncode(action.metadata),
          ),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      await _refreshSensitiveActionFlag(routineId);

      final updated =
      await (_database.select(_database.routineActionsTable)
        ..where((table) {
          return table.id.equals(actionRowId);
        }))
          .getSingleOrNull();

      if (updated == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Unable to retrieve the updated action.',
        );
      }

      return RoutinesRepositoryResult.success(
        updated,
        message: 'Routine action updated.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to update the routine action.',
      );
    }
  }

  // ==========================================================
  // ENABLE / DISABLE ACTION
  // ==========================================================

  Future<RoutinesRepositoryResult<bool>> setActionEnabled({
    required int routineId,
    required int actionRowId,
    required bool enabled,
  }) async {
    final routine = await getRoutineById(routineId);

    if (routine == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.routineNotFound,
        'Routine not found.',
      );
    }

    final existing =
    await (_database.select(_database.routineActionsTable)..where((table) {
      return table.id.equals(actionRowId) &
      table.routineId.equals(routineId) &
      table.deletedAt.isNull();
    }))
        .getSingleOrNull();

    if (existing == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.actionNotFound,
        'Routine action not found.',
      );
    }

    try {
      await (_database.update(_database.routineActionsTable)..where((table) {
        return table.id.equals(actionRowId) &
        table.routineId.equals(routineId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutineActionsTableCompanion(
          isEnabled: Value(enabled),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      await _refreshSensitiveActionFlag(routineId);

      return RoutinesRepositoryResult.success(
        true,
        message: enabled ? 'Action enabled.' : 'Action disabled.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to change action status.',
      );
    }
  }

  // ==========================================================
  // REMOVE ACTION
  // ==========================================================

  Future<RoutinesRepositoryResult<bool>> removeAction({
    required int routineId,
    required int actionRowId,
  }) async {
    final routine = await getRoutineById(routineId);

    if (routine == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.routineNotFound,
        'Routine not found.',
      );
    }

    final action =
    await (_database.select(_database.routineActionsTable)..where((table) {
      return table.id.equals(actionRowId) &
      table.routineId.equals(routineId) &
      table.deletedAt.isNull();
    }))
        .getSingleOrNull();

    if (action == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.actionNotFound,
        'Routine action not found.',
      );
    }

    try {
      await _database.transaction(() async {
        await (_database.update(_database.routineActionsTable)..where((table) {
          return table.id.equals(actionRowId) &
          table.routineId.equals(routineId) &
          table.deletedAt.isNull();
        }))
            .write(
          RoutineActionsTableCompanion(
            deletedAt: Value(DateTime.now().millisecondsSinceEpoch),
            isEnabled: const Value(false),
            updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
          ),
        );

        await _compactActionOrder(routineId);
      });

      await _refreshSensitiveActionFlag(routineId);

      return RoutinesRepositoryResult.success(
        true,
        message: 'Action removed from routine.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to remove routine action.',
      );
    }
  }

  // ==========================================================
  // REORDER ACTIONS
  // ==========================================================

  /// actionRowIds must contain every active action ID exactly once.
  Future<RoutinesRepositoryResult<bool>> reorderActions({
    required int routineId,
    required List<int> actionRowIds,
  }) async {
    final routine = await getRoutineById(routineId);

    if (routine == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.routineNotFound,
        'Routine not found.',
      );
    }

    try {
      final existing = await getRoutineActions(routineId);

      final existingIds = existing.map((e) => e.id).toSet();
      final requestedIds = actionRowIds.toSet();

      if (actionRowIds.length != existing.length ||
          requestedIds.length != actionRowIds.length ||
          requestedIds.length != existingIds.length ||
          !requestedIds.containsAll(existingIds)) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.invalidInput,
          'The reorder list must contain every active action exactly once.',
        );
      }

      await _database.transaction(() async {
        // Move rows to temporary negative positions first.
        // This avoids collisions with the unique routineId/actionOrder
        // constraint during reordering.
        for (var i = 0; i < actionRowIds.length; i++) {
          await (_database.update(_database.routineActionsTable)
            ..where((table) {
              return table.id.equals(actionRowIds[i]) &
              table.routineId.equals(routineId);
            }))
              .write(
            RoutineActionsTableCompanion(
              actionOrder: Value(-(i + 1)),
              updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
            ),
          );
        }

        for (var i = 0; i < actionRowIds.length; i++) {
          await (_database.update(_database.routineActionsTable)
            ..where((table) {
              return table.id.equals(actionRowIds[i]) &
              table.routineId.equals(routineId);
            }))
              .write(
            RoutineActionsTableCompanion(
              actionOrder: Value(i),
              updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
            ),
          );
        }

        await (_database.update(_database.routinesTable)..where((table) {
          return table.id.equals(routineId);
        }))
            .write(
          RoutinesTableCompanion(
            updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
          ),
        );
      });

      return RoutinesRepositoryResult.success(
        true,
        message: 'Routine actions reordered.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to reorder routine actions.',
      );
    }
  }

  Future<void> _compactActionOrder(int routineId) async {
    final actions = await getRoutineActions(routineId);

    for (var i = 0; i < actions.length; i++) {
      if (actions[i].actionOrder == i) {
        continue;
      }

      await (_database.update(_database.routineActionsTable)..where((table) {
        return table.id.equals(actions[i].id) &
        table.routineId.equals(routineId);
      }))
          .write(
        RoutineActionsTableCompanion(
          actionOrder: Value(-(i + 1)),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );
    }

    for (var i = 0; i < actions.length; i++) {
      await (_database.update(_database.routineActionsTable)..where((table) {
        return table.id.equals(actions[i].id) &
        table.routineId.equals(routineId);
      }))
          .write(
        RoutineActionsTableCompanion(
          actionOrder: Value(i),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );
    }
  }

  // ==========================================================
  // REFRESH SENSITIVE FLAG
  // ==========================================================

  Future<void> _refreshSensitiveActionFlag(int routineId) async {
    final routine = await getRoutineById(routineId);

    if (routine == null) {
      return;
    }

    final actions = await getRoutineActions(routineId, includeDisabled: false);

    final hasSensitiveAction = actions.any(
          (action) => action.requiresConfirmation || action.requiresUnlockedDevice,
    );

    await (_database.update(_database.routinesTable)..where((table) {
      return table.id.equals(routineId) &
      table.userId.equals(_userId!) &
      table.deletedAt.isNull();
    }))
        .write(
      RoutinesTableCompanion(
        containsSensitiveActions: Value(hasSensitiveAction),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  // ==========================================================
  // ROUTINE SCHEDULE CONFIGURATION
  // ==========================================================

  Future<RoutinesRepositoryResult<Routine>> updateSchedule({
    required int routineId,
    required bool isScheduled,
    DateTime? scheduledAt,
    String? recurrenceType,
    Map<String, dynamic>? recurrenceConfig,
    DateTime? recurrenceEndsAt,
    String? timezoneId,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getRoutineById(routineId);

      if (existing == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      final finalRecurrence = (recurrenceType ?? existing.recurrenceType)
          .trim()
          .toLowerCase();

      final finalScheduledAt =
          scheduledAt?.millisecondsSinceEpoch ?? existing.scheduledAt;

      final finalEndsAt =
          recurrenceEndsAt?.millisecondsSinceEpoch ?? existing.recurrenceEndsAt;

      final finalTimezone = timezoneId ?? existing.timezoneId;

      final config =
          recurrenceConfig ?? _decodeJsonMap(existing.recurrenceConfigJson);

      if (isScheduled) {
        if (!existing.allowScheduledActivation) {
          return RoutinesRepositoryResult.failure(
            RoutinesRepositoryStatus.invalidInput,
            'Scheduled activation is disabled for this routine.',
          );
        }

        if (finalScheduledAt == null) {
          return RoutinesRepositoryResult.failure(
            RoutinesRepositoryStatus.invalidInput,
            'A scheduled date and time are required.',
          );
        }

        if (finalTimezone == null || finalTimezone.trim().isEmpty) {
          return RoutinesRepositoryResult.failure(
            RoutinesRepositoryStatus.invalidInput,
            'A timezone is required.',
          );
        }

        if (!_recurrenceTypes.contains(finalRecurrence)) {
          return RoutinesRepositoryResult.failure(
            RoutinesRepositoryStatus.invalidInput,
            'Invalid recurrence type.',
          );
        }

        if (finalEndsAt != null && finalEndsAt < finalScheduledAt) {
          return RoutinesRepositoryResult.failure(
            RoutinesRepositoryStatus.invalidInput,
            'Recurrence end cannot be before the scheduled time.',
          );
        }

        if (finalRecurrence == RoutineRecurrence.custom && config.isEmpty) {
          return RoutinesRepositoryResult.failure(
            RoutinesRepositoryStatus.invalidInput,
            'Custom recurrence requires configuration.',
          );
        }
      }

      await (_database.update(_database.routinesTable)..where((table) {
        return table.id.equals(routineId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutinesTableCompanion(
          isScheduled: Value(isScheduled),
          scheduledAt: Value(isScheduled ? finalScheduledAt : null),
          recurrenceType: Value(finalRecurrence),
          recurrenceConfigJson: Value(jsonEncode(config)),
          recurrenceEndsAt: Value(isScheduled ? finalEndsAt : null),
          timezoneId: Value(isScheduled ? finalTimezone?.trim() : null),
          scheduleReference: const Value(null),
          lastScheduledAt: const Value(null),
          executionStatus: Value(
            isScheduled ? RoutineStatus.scheduled : RoutineStatus.idle,
          ),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getRoutineById(routineId);

      if (updated == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Unable to retrieve the updated routine.',
        );
      }

      return RoutinesRepositoryResult.success(
        updated,
        message: isScheduled
            ? 'Routine schedule updated.'
            : 'Routine schedule removed.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to update routine schedule.',
      );
    }
  }

  // ==========================================================
  // SCHEDULER STATUS
  // ==========================================================

  /// Called after the scheduler successfully creates a schedule.
  Future<RoutinesRepositoryResult<Routine>> markScheduleCreated({
    required int routineId,
    required String scheduleReference,
    DateTime? scheduledTime,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final routine = await getRoutineById(routineId);

      if (routine == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      if (!routine.isEnabled || !routine.isScheduled) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.invalidInput,
          'Routine is not enabled for scheduling.',
        );
      }

      await (_database.update(_database.routinesTable)..where((table) {
        return table.id.equals(routineId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutinesTableCompanion(
          scheduleReference: Value(scheduleReference),
          lastScheduledAt: Value(
            scheduledTime?.millisecondsSinceEpoch ??
                DateTime.now().millisecondsSinceEpoch,
          ),
          executionStatus: Value(RoutineStatus.scheduled),
          lastExecutionErrorCode: const Value(null),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getRoutineById(routineId);

      if (updated == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Unable to retrieve the routine.',
        );
      }

      return RoutinesRepositoryResult.success(updated);
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to record the schedule.',
      );
    }
  }

  /// Called when routine scheduling fails.
  Future<RoutinesRepositoryResult<Routine>> markScheduleFailed({
    required int routineId,
    required String errorCode,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final routine = await getRoutineById(routineId);

      if (routine == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      await (_database.update(_database.routinesTable)..where((table) {
        return table.id.equals(routineId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutinesTableCompanion(
          scheduleReference: const Value(null),
          executionStatus: Value(RoutineStatus.failed),
          lastExecutionErrorCode: Value(errorCode.trim()),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final updated = await getRoutineById(routineId);

      if (updated == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Unable to retrieve the routine.',
        );
      }

      return RoutinesRepositoryResult.success(updated);
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to record schedule failure.',
      );
    }
  }

  // ==========================================================
  // EXECUTION STATUS
  // ==========================================================

  /// Marks a routine as running.
  ///
  /// The execution service must call this before executing
  /// the routine's actions.
  Future<RoutinesRepositoryResult<Routine>> markRunning(int routineId) async {
    return _updateExecutionStatus(
      routineId: routineId,
      status: RoutineStatus.running,
      setLastExecutedAt: true,
    );
  }

  /// Marks a routine as successfully completed.
  Future<RoutinesRepositoryResult<Routine>> markCompleted(int routineId) async {
    return _updateExecutionStatus(
      routineId: routineId,
      status: RoutineStatus.completed,
      setLastCompletedAt: true,
      incrementExecutionCount: true,
    );
  }

  /// Marks a routine as failed.
  Future<RoutinesRepositoryResult<Routine>> markFailed({
    required int routineId,
    required String errorCode,
  }) async {
    return _updateExecutionStatus(
      routineId: routineId,
      status: RoutineStatus.failed,
      errorCode: errorCode,
    );
  }

  /// Marks a running routine as cancelled without recording it as a failure.
  ///
  /// RoutineExecutionService should call this when the user cancels execution.
  Future<RoutinesRepositoryResult<Routine>> markCancelled(
      int routineId, {
        String errorCode = 'ROUTINE_CANCELLED',
      }) async {
    return _updateExecutionStatus(
      routineId: routineId,
      status: RoutineStatus.cancelled,
      errorCode: errorCode,
    );
  }

  Future<RoutinesRepositoryResult<Routine>> _updateExecutionStatus({
    required int routineId,
    required String status,
    bool setLastExecutedAt = false,
    bool setLastCompletedAt = false,
    bool incrementExecutionCount = false,
    String? errorCode,
  }) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final existing = await getRoutineById(routineId);

      if (existing == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      final now = DateTime.now().millisecondsSinceEpoch;

      await (_database.update(_database.routinesTable)..where((table) {
        return table.id.equals(routineId) &
        table.userId.equals(userId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutinesTableCompanion(
          executionStatus: Value(status),
          lastExecutedAt: setLastExecutedAt
              ? Value(now)
              : const Value.absent(),
          lastCompletedAt: setLastCompletedAt
              ? Value(now)
              : const Value.absent(),
          executionCount: incrementExecutionCount
              ? Value(existing.executionCount + 1)
              : const Value.absent(),
          lastExecutionErrorCode: Value(errorCode),
          updatedAt: Value(now),
        ),
      );

      final updated = await getRoutineById(routineId);

      if (updated == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Unable to retrieve the routine.',
        );
      }

      return RoutinesRepositoryResult.success(updated);
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to update routine execution status.',
      );
    }
  }

  // ==========================================================
  // ACTION EXECUTION STATUS
  // ==========================================================

  Future<RoutinesRepositoryResult<bool>> updateActionExecutionStatus({
    required int routineId,
    required int actionRowId,
    required String status,
    String? errorCode,
  }) async {
    final routine = await getRoutineById(routineId);

    if (routine == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.routineNotFound,
        'Routine not found.',
      );
    }

    const validStatuses = {
      RoutineActionStatus.pending,
      RoutineActionStatus.running,
      RoutineActionStatus.completed,
      RoutineActionStatus.failed,
      RoutineActionStatus.skipped,
      RoutineActionStatus.cancelled,
    };

    if (!validStatuses.contains(status)) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.invalidInput,
        'Invalid action execution status.',
      );
    }

    final action =
    await (_database.select(_database.routineActionsTable)..where((table) {
      return table.id.equals(actionRowId) &
      table.routineId.equals(routineId) &
      table.deletedAt.isNull();
    }))
        .getSingleOrNull();

    if (action == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.actionNotFound,
        'Routine action not found.',
      );
    }

    try {
      await (_database.update(_database.routineActionsTable)..where((table) {
        return table.id.equals(actionRowId) &
        table.routineId.equals(routineId) &
        table.deletedAt.isNull();
      }))
          .write(
        RoutineActionsTableCompanion(
          lastExecutionStatus: Value(status),
          lastExecutedAt: Value(DateTime.now().millisecondsSinceEpoch),
          lastExecutionErrorCode: Value(errorCode),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      return RoutinesRepositoryResult.success(true);
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to update action execution status.',
      );
    }
  }

  // ==========================================================
  // USAGE
  // ==========================================================

  Future<RoutinesRepositoryResult<Routine>> recordExecutionStarted(
      int routineId,
      ) async {
    return markRunning(routineId);
  }

  // ==========================================================
  // SEARCH
  // ==========================================================

  Future<List<Routine>> searchRoutines(String searchText) async {
    final userId = _userId;

    if (userId == null) {
      return [];
    }

    final term = searchText.trim();

    if (term.isEmpty) {
      return getRoutines();
    }

    final pattern = '%${_escapeLike(term)}%';

    return (_database.select(_database.routinesTable)
      ..where((table) {
        return table.userId.equals(userId) &
        table.deletedAt.isNull() &
        (table.name.like(pattern) |
        table.description.like(pattern) |
        table.category.like(pattern) |
        table.activationPhrase.like(pattern));
      })
      ..orderBy([
            (table) => OrderingTerm(
          expression: table.isPinned,
          mode: OrderingMode.desc,
        ),
            (table) => OrderingTerm(
          expression: table.updatedAt,
          mode: OrderingMode.desc,
        ),
      ]))
        .get();
  }

  // ==========================================================
  // DELETE ROUTINE
  // ==========================================================

  /// Soft-deletes a routine and its actions.
  ///
  /// The caller must cancel its external scheduled task.
  Future<RoutinesRepositoryResult<bool>> deleteRoutine(int routineId) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final routine = await getRoutineById(routineId);

      if (routine == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Routine not found.',
        );
      }

      final now = DateTime.now().millisecondsSinceEpoch;

      await _database.transaction(() async {
        await (_database.update(_database.routineActionsTable)..where((table) {
          return table.routineId.equals(routineId) &
          table.deletedAt.isNull();
        }))
            .write(
          RoutineActionsTableCompanion(
            deletedAt: Value(now),
            isEnabled: const Value(false),
            updatedAt: Value(now),
          ),
        );

        await (_database.update(_database.routinesTable)..where((table) {
          return table.id.equals(routineId) &
          table.userId.equals(userId) &
          table.deletedAt.isNull();
        }))
            .write(
          RoutinesTableCompanion(
            deletedAt: Value(now),
            isEnabled: const Value(false),
            isScheduled: const Value(false),
            scheduleReference: const Value(null),
            executionStatus: Value(RoutineStatus.cancelled),
            updatedAt: Value(now),
          ),
        );
      });

      return RoutinesRepositoryResult.success(
        true,
        message: 'Routine deleted.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to delete the routine.',
      );
    }
  }

  // ==========================================================
  // RESTORE ROUTINE
  // ==========================================================

  Future<RoutinesRepositoryResult<Routine>> restoreRoutine(
      int routineId,
      ) async {
    final userId = _userId;

    if (userId == null) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.notAuthenticated,
        'Please log in first.',
      );
    }

    try {
      final deleted =
      await (_database.select(_database.routinesTable)..where((table) {
        return table.id.equals(routineId) &
        table.userId.equals(userId) &
        table.deletedAt.isNotNull();
      }))
          .getSingleOrNull();

      if (deleted == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.routineNotFound,
          'Deleted routine not found.',
        );
      }

      await (_database.update(_database.routinesTable)..where((table) {
        return table.id.equals(routineId) &
        table.userId.equals(userId) &
        table.deletedAt.isNotNull();
      }))
          .write(
        RoutinesTableCompanion(
          deletedAt: const Value(null),
          isEnabled: const Value(false),
          isScheduled: const Value(false),
          scheduleReference: const Value(null),
          executionStatus: Value(RoutineStatus.idle),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

      final restored = await getRoutineById(routineId);

      if (restored == null) {
        return RoutinesRepositoryResult.failure(
          RoutinesRepositoryStatus.error,
          'Unable to retrieve the restored routine.',
        );
      }

      return RoutinesRepositoryResult.success(
        restored,
        message: 'Routine restored.',
      );
    } catch (_) {
      return RoutinesRepositoryResult.failure(
        RoutinesRepositoryStatus.error,
        'Unable to restore the routine.',
      );
    }
  }

  // ==========================================================
  // COUNTS
  // ==========================================================

  Future<int> getRoutineCount() async {
    final userId = _userId;

    if (userId == null) {
      return 0;
    }

    final count = _database.routinesTable.id.count();

    final query = _database.selectOnly(_database.routinesTable)
      ..addColumns([count])
      ..where(
        _database.routinesTable.userId.equals(userId) &
        _database.routinesTable.deletedAt.isNull(),
      );

    final result = await query.getSingle();

    return result.read(count) ?? 0;
  }

  Future<int> getEnabledRoutineCount() async {
    final userId = _userId;

    if (userId == null) {
      return 0;
    }

    final count = _database.routinesTable.id.count();

    final query = _database.selectOnly(_database.routinesTable)
      ..addColumns([count])
      ..where(
        _database.routinesTable.userId.equals(userId) &
        _database.routinesTable.isEnabled.equals(true) &
        _database.routinesTable.deletedAt.isNull(),
      );

    final result = await query.getSingle();

    return result.read(count) ?? 0;
  }

  // ==========================================================
  // VALIDATE ACTIONS
  // ==========================================================

  Future<_RoutineValidationError?> _validateActions(
      List<RoutineActionInput> actions,
      ) async {
    if (actions.length > maximumActionsPerRoutine) {
      return const _RoutineValidationError(
        RoutinesRepositoryStatus.invalidInput,
        'Too many actions in this routine.',
      );
    }

    for (final action in actions) {
      final actionId = action.actionId.trim();
      final actionName = action.actionName.trim();

      if (actionId.isEmpty || actionName.isEmpty) {
        return const _RoutineValidationError(
          RoutinesRepositoryStatus.invalidInput,
          'Every routine action needs an action ID and name.',
        );
      }

      if (action.delayBeforeMs < 0 ||
          action.delayBeforeMs > maximumActionDelayMs) {
        return const _RoutineValidationError(
          RoutinesRepositoryStatus.invalidInput,
          'Invalid action delay.',
        );
      }

      if (action.timeoutMilliseconds <= 0 ||
          action.timeoutMilliseconds > maximumActionTimeoutMs) {
        return const _RoutineValidationError(
          RoutinesRepositoryStatus.invalidInput,
          'Invalid action timeout.',
        );
      }

      final argumentsJson = jsonEncode(action.arguments);

      if (argumentsJson.length > maximumJsonLength) {
        return const _RoutineValidationError(
          RoutinesRepositoryStatus.invalidActionArguments,
          'Action arguments are too large.',
        );
      }

      if (action.condition != null &&
          jsonEncode(action.condition).length > maximumJsonLength) {
        return const _RoutineValidationError(
          RoutinesRepositoryStatus.invalidInput,
          'Action condition is too large.',
        );
      }

      final registered =
      await (_database.select(_database.commandActionsTable)
        ..where((table) {
          return table.actionId.equals(actionId) &
          table.isRegistered.equals(true) &
          table.isEnabled.equals(true) &
          table.isSupported.equals(true);
        }))
          .getSingleOrNull();

      if (registered == null) {
        return _RoutineValidationError(
          RoutinesRepositoryStatus.unsupportedAction,
          'Action "$actionName" is not currently supported by Kutty.',
        );
      }

      if (!registered.supportsRoutines) {
        return _RoutineValidationError(
          RoutinesRepositoryStatus.unsupportedAction,
          'Action "$actionName" cannot be used in routines.',
        );
      }

      if (registered.isDestructive && !action.requiresConfirmation) {
        return _RoutineValidationError(
          RoutinesRepositoryStatus.invalidInput,
          'Destructive action "$actionName" must require confirmation.',
        );
      }

      if (registered.requiresConfirmation && !action.requiresConfirmation) {
        return _RoutineValidationError(
          RoutinesRepositoryStatus.invalidInput,
          'Action "$actionName" requires confirmation.',
        );
      }

      if (registered.requiresUnlockedDevice && !action.requiresUnlockedDevice) {
        return _RoutineValidationError(
          RoutinesRepositoryStatus.invalidInput,
          'Action "$actionName" requires an unlocked device.',
        );
      }
    }

    return null;
  }

  // ==========================================================
  // ROUTINE VALIDATION
  // ==========================================================

  String? _validateRoutine({
    required String name,
    required String? description,
    required String? activationPhrase,
    required List<RoutineActionInput> actions,
    required String executionMode,
    required String failurePolicy,
    required String recurrenceType,
    required Map<String, dynamic> recurrenceConfig,
    required DateTime? scheduledAt,
    required DateTime? recurrenceEndsAt,
    required String? timezoneId,
    required bool isScheduled,
    required bool allowVoiceActivation,
    required bool allowManualActivation,
    required bool allowScheduledActivation,
    required bool isEnabled,
  }) {
    if (name.isEmpty || name.length > maximumNameLength) {
      return 'Please enter a valid routine name.';
    }

    if ((description?.length ?? 0) > maximumDescriptionLength) {
      return 'Routine description is too long.';
    }

    if (activationPhrase != null &&
        activationPhrase.length > maximumPhraseLength) {
      return 'Activation phrase is too long.';
    }

    if (actions.isEmpty) {
      return 'Add at least one action to the routine.';
    }

    if (!_executionModes.contains(executionMode)) {
      return 'Invalid routine execution mode.';
    }

    if (!_failurePolicies.contains(failurePolicy)) {
      return 'Invalid routine failure policy.';
    }

    if (!_recurrenceTypes.contains(recurrenceType)) {
      return 'Invalid recurrence type.';
    }

    if (!allowVoiceActivation &&
        !allowManualActivation &&
        !allowScheduledActivation) {
      return 'Enable at least one routine activation method.';
    }

    if (isScheduled && !allowScheduledActivation) {
      return 'Scheduled activation is not enabled for this routine.';
    }

    if (isScheduled && !isEnabled) {
      return 'Enable the routine before scheduling it.';
    }

    if (isScheduled && scheduledAt == null) {
      return 'A scheduled date and time are required.';
    }

    if (isScheduled && (timezoneId == null || timezoneId.trim().isEmpty)) {
      return 'Timezone is required for scheduled routines.';
    }

    if (scheduledAt != null &&
        recurrenceEndsAt != null &&
        recurrenceEndsAt.isBefore(scheduledAt)) {
      return 'Recurrence end cannot be before the scheduled time.';
    }

    if (recurrenceType == RoutineRecurrence.custom &&
        recurrenceConfig.isEmpty) {
      return 'Custom recurrence requires configuration.';
    }

    if (jsonEncode(recurrenceConfig).length > maximumJsonLength) {
      return 'Recurrence configuration is too large.';
    }

    return null;
  }

  // ==========================================================
  // ACTIVATION PHRASE DUPLICATE CHECK
  // ==========================================================

  Future<bool> _activationPhraseExists({
    required String userId,
    required String phrase,
    int? excludingRoutineId,
  }) async {
    final query = _database.select(_database.routinesTable)
      ..where((table) {
        var condition =
        table.userId.equals(userId) &
        table.normalizedActivationPhrase.equals(phrase) &
        table.deletedAt.isNull();

        if (excludingRoutineId != null) {
          condition = condition & table.id.isNotValue(excludingRoutineId);
        }

        return condition;
      });

    return (await query.getSingleOrNull()) != null;
  }

  // ==========================================================
  // JSON
  // ==========================================================

  Map<String, dynamic> _decodeJsonMap(String? json) {
    if (json == null || json.isEmpty) {
      return <String, dynamic>{};
    }

    try {
      final decoded = jsonDecode(json);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  String _escapeLike(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }
}

/// Routine together with its ordered actions.
class RoutineWithActions {
  const RoutineWithActions({required this.routine, required this.actions});

  final Routine routine;
  final List<RoutineAction> actions;
}

/// Internal validation result.
class _RoutineValidationError {
  const _RoutineValidationError(this.status, this.message);

  final RoutinesRepositoryStatus status;
  final String message;
}
