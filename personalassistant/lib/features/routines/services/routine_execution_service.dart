import 'dart:async';
import 'dart:convert';

import '../../../data/database/app_database.dart';
import '../../../data/repositories/routines_repository.dart';

/// Result returned by an individual trusted action executor.
class RoutineActionExecutionResult {
  const RoutineActionExecutionResult({
    required this.isSuccess,
    this.message,
    this.errorCode,
    this.data,
  });

  final bool isSuccess;
  final String? message;
  final String? errorCode;
  final Map<String, dynamic>? data;

  factory RoutineActionExecutionResult.success({
    String? message,
    Map<String, dynamic>? data,
  }) {
    return RoutineActionExecutionResult(
      isSuccess: true,
      message: message ?? 'Action completed.',
      data: data,
    );
  }

  factory RoutineActionExecutionResult.failure({
    required String message,
    String errorCode = 'ACTION_FAILED',
  }) {
    return RoutineActionExecutionResult(
      isSuccess: false,
      message: message,
      errorCode: errorCode,
    );
  }
}

/// Contract for executing a registered, trusted command.
///
/// Connect this interface to your actual command execution system.
/// Do not implement this by executing arbitrary code from routine JSON.
abstract interface class RoutineActionExecutor {
  Future<RoutineActionExecutionResult> execute({
    required String actionId,
    required Map<String, dynamic> arguments,
    required int routineId,
    required int actionRowId,
  });
}

/// Optional callback to request confirmation before an action runs.
///
/// Return true to continue, false to skip or stop the routine.
typedef RoutineConfirmationCallback = Future<bool> Function({
required Routine routine,
required RoutineAction action,
required String message,
});

/// Optional callback for evaluating a stored action condition.
///
/// Return true when the action should execute.
/// Conditions are not interpreted as executable code.
typedef RoutineConditionCallback = Future<bool> Function({
required Routine routine,
required RoutineAction action,
required Map<String, dynamic> condition,
});

/// Optional callback for the "ask user" failure policy.
///
/// Return true to continue with remaining actions.
/// Return false to stop the routine.
typedef RoutineFailureDecisionCallback = Future<bool> Function({
required Routine routine,
required RoutineAction action,
required String errorMessage,
});

enum RoutineExecutionStatus {
  success,
  failed,
  cancelled,
  confirmationRequired,
  routineNotFound,
  disabled,
  alreadyRunning,
  invalidConfiguration,
}

class RoutineExecutionResult {
  const RoutineExecutionResult({
    required this.status,
    required this.routineId,
    this.message,
    this.completedActions = 0,
    this.failedActions = 0,
    this.skippedActions = 0,
  });

  final RoutineExecutionStatus status;
  final int routineId;
  final String? message;
  final int completedActions;
  final int failedActions;
  final int skippedActions;

  bool get isSuccess =>
      status == RoutineExecutionStatus.success;

  bool get isFailure =>
      status == RoutineExecutionStatus.failed ||
          status == RoutineExecutionStatus.invalidConfiguration ||
          status == RoutineExecutionStatus.routineNotFound ||
          status == RoutineExecutionStatus.disabled ||
          status == RoutineExecutionStatus.confirmationRequired;

  bool get isCancelled =>
      status == RoutineExecutionStatus.cancelled;
}

/// Executes a saved routine using the repository and a trusted action
/// executor.
///
/// Responsibilities:
/// - Load the routine and its ordered actions.
/// - Validate routine availability.
/// - Apply confirmation and condition checks.
/// - Execute enabled actions in order.
/// - Apply configured delays and timeouts.
/// - Record each action's execution status.
/// - Apply the routine failure policy.
/// - Update the routine's final execution status.
///
/// This service does not directly access Android APIs. The injected
/// RoutineActionExecutor is responsible for safely executing registered
/// actions through your command/action system.
class RoutineExecutionService {
  RoutineExecutionService({
    required RoutinesRepository repository,
    required RoutineActionExecutor actionExecutor,
    RoutineConfirmationCallback? onConfirmationRequired,
    RoutineConditionCallback? conditionEvaluator,
    RoutineFailureDecisionCallback? onFailureDecision,
  })  : _repository = repository,
        _actionExecutor = actionExecutor,
        _onConfirmationRequired = onConfirmationRequired,
        _conditionEvaluator = conditionEvaluator,
        _onFailureDecision = onFailureDecision;

  final RoutinesRepository _repository;
  final RoutineActionExecutor _actionExecutor;

  final RoutineConfirmationCallback? _onConfirmationRequired;
  final RoutineConditionCallback? _conditionEvaluator;
  final RoutineFailureDecisionCallback? _onFailureDecision;

  final Set<int> _cancelledRoutineIds = <int>{};
  final Set<int> _runningRoutineIds = <int>{};

  bool isRunning(int routineId) =>
      _runningRoutineIds.contains(routineId);

  bool isCancelled(int routineId) =>
      _cancelledRoutineIds.contains(routineId);

  /// Requests cancellation of a running routine.
  ///
  /// Cancellation is checked between actions and during configured delays.
  /// An already-running native action must also support cancellation in
  /// its own executor if immediate interruption is required.
  void cancel(int routineId) {
    if (_runningRoutineIds.contains(routineId)) {
      _cancelledRoutineIds.add(routineId);
    }
  }

  /// Executes a routine by its local database ID.
  Future<RoutineExecutionResult> executeRoutine({
    required int routineId,
    bool manuallyTriggered = true,
  }) async {
    if (routineId <= 0) {
      return _result(
        routineId,
        RoutineExecutionStatus.invalidConfiguration,
        'Invalid routine ID.',
      );
    }

    if (_runningRoutineIds.contains(routineId)) {
      return _result(
        routineId,
        RoutineExecutionStatus.alreadyRunning,
        'This routine is already running.',
      );
    }

    _cancelledRoutineIds.remove(routineId);
    _runningRoutineIds.add(routineId);

    var completed = 0;
    var failed = 0;
    var skipped = 0;

    Routine? routine;

    try {
      final loaded = await _repository.getRoutineWithActions(routineId);

      if (loaded == null) {
        return _result(
          routineId,
          RoutineExecutionStatus.routineNotFound,
          'Routine not found or it does not belong to the current user.',
        );
      }

      routine = loaded.routine;

      if (!routine.isEnabled) {
        return _result(
          routineId,
          RoutineExecutionStatus.disabled,
          'This routine is disabled.',
        );
      }

      if (manuallyTriggered && !routine.allowManualActivation) {
        return _result(
          routineId,
          RoutineExecutionStatus.invalidConfiguration,
          'Manual activation is not enabled for this routine.',
        );
      }

      if (!manuallyTriggered &&
          !routine.allowVoiceActivation &&
          !routine.allowScheduledActivation) {
        return _result(
          routineId,
          RoutineExecutionStatus.invalidConfiguration,
          'This routine does not allow this activation method.',
        );
      }

      final actions = loaded.actions
          .where((action) => action.isEnabled)
          .toList()
        ..sort((a, b) => a.actionOrder.compareTo(b.actionOrder));

      if (actions.isEmpty) {
        return _result(
          routineId,
          RoutineExecutionStatus.invalidConfiguration,
          'This routine has no enabled actions.',
        );
      }

      if (routine.requiresUnlockedDevice) {
        // The executor must enforce this requirement using the platform
        // integration. This service does not assume the device is unlocked.
        // The routine-level confirmation callback can be used to request
        // an appropriate platform check before execution.
      }

      if (routine.requiresConfirmation) {
        final confirmed = await _requestRoutineConfirmation(
          routine: routine,
          firstAction: actions.first,
        );

        if (!confirmed) {
          return _result(
            routineId,
            RoutineExecutionStatus.confirmationRequired,
            'Routine execution was not confirmed.',
          );
        }
      }

      final started = await _repository.recordExecutionStarted(routineId);

      if (!started.isSuccess) {
        return _result(
          routineId,
          RoutineExecutionStatus.failed,
          started.message ?? 'Unable to start routine.',
        );
      }

      var shouldStop = false;
      String? routineError;

      for (final action in actions) {
        if (_cancelledRoutineIds.contains(routineId)) {
          await _markRemainingCancelled(
            routineId: routineId,
            actions: actions,
            currentActionOrder: action.actionOrder,
          );

          await _repository.markFailed(
            routineId: routineId,
            errorCode: 'ROUTINE_CANCELLED',
          );

          return _result(
            routineId,
            RoutineExecutionStatus.cancelled,
            'Routine execution was cancelled.',
            completed: completed,
            failed: failed,
            skipped: skipped,
          );
        }

        if (shouldStop) break;

        // Skip an action whose condition evaluates to false.
        if (action.conditionJson != null &&
            action.conditionJson!.trim().isNotEmpty) {
          final condition = _decodeJsonObject(
            action.conditionJson!,
          );

          if (condition == null) {
            failed++;

            await _updateActionStatus(
              routineId: routineId,
              action: action,
              status: RoutineActionStatus.failed,
              errorCode: 'INVALID_CONDITION_JSON',
            );

            routineError = 'Invalid condition for ${action.actionName}.';
            shouldStop = true;
            continue;
          }

          final evaluator = _conditionEvaluator;

          if (evaluator == null) {
            failed++;

            await _updateActionStatus(
              routineId: routineId,
              action: action,
              status: RoutineActionStatus.failed,
              errorCode: 'CONDITION_EVALUATOR_UNAVAILABLE',
            );

            routineError =
            'Condition evaluator is not configured for ${action.actionName}.';
            shouldStop = true;
            continue;
          }

          final conditionPassed = await evaluator(
            routine: routine,
            action: action,
            condition: condition,
          );

          if (!conditionPassed) {
            skipped++;

            await _updateActionStatus(
              routineId: routineId,
              action: action,
              status: RoutineActionStatus.skipped,
            );

            continue;
          }
        }

        // An action can independently require confirmation.
        if (action.requiresConfirmation) {
          final confirmed = await _requestActionConfirmation(
            routine: routine,
            action: action,
          );

          if (!confirmed) {
            skipped++;

            await _updateActionStatus(
              routineId: routineId,
              action: action,
              status: RoutineActionStatus.skipped,
              errorCode: 'USER_DECLINED_CONFIRMATION',
            );

            if (!action.isOptional) {
              routineError =
              'Confirmation was declined for ${action.actionName}.';
              shouldStop = true;
            }

            continue;
          }
        }

        // Apply delay before executing the action.
        if (action.delayBeforeMs > 0) {
          await _waitWithCancellation(
            routineId,
            action.delayBeforeMs,
          );
        }

        if (_cancelledRoutineIds.contains(routineId)) {
          await _markRemainingCancelled(
            routineId: routineId,
            actions: actions,
            currentActionOrder: action.actionOrder,
          );

          await _repository.markFailed(
            routineId: routineId,
            errorCode: 'ROUTINE_CANCELLED',
          );

          return _result(
            routineId,
            RoutineExecutionStatus.cancelled,
            'Routine execution was cancelled.',
            completed: completed,
            failed: failed,
            skipped: skipped,
          );
        }

        await _updateActionStatus(
          routineId: routineId,
          action: action,
          status: RoutineActionStatus.running,
        );

        final arguments = _decodeJsonObject(
          action.argumentsJson,
        );

        if (arguments == null) {
          failed++;

          await _updateActionStatus(
            routineId: routineId,
            action: action,
            status: RoutineActionStatus.failed,
            errorCode: 'INVALID_ACTION_ARGUMENTS',
          );

          routineError =
          'Invalid arguments for ${action.actionName}.';

          shouldStop = await _shouldStopAfterFailure(
            routine: routine,
            action: action,
            errorMessage: routineError,
          );

          continue;
        }

        if (action.actionId.trim().isEmpty) {
          failed++;
          routineError = 'Missing action identifier for ${action.actionName}.';
          await _updateActionStatus(
            routineId: routineId,
            action: action,
            status: RoutineActionStatus.failed,
            errorCode: 'MISSING_ACTION_ID',
          );
          shouldStop = await _shouldStopAfterFailure(
            routine: routine,
            action: action,
            errorMessage: routineError,
          );
          continue;
        }

        final executionResult = await _executeActionWithTimeout(
          routine: routine,
          action: action,
          arguments: arguments,
        );

        if (executionResult.isSuccess) {
          completed++;

          await _updateActionStatus(
            routineId: routineId,
            action: action,
            status: RoutineActionStatus.completed,
          );
        } else {
          failed++;

          final errorCode =
              executionResult.errorCode ?? 'ACTION_FAILED';

          await _updateActionStatus(
            routineId: routineId,
            action: action,
            status: RoutineActionStatus.failed,
            errorCode: errorCode,
          );

          routineError =
              executionResult.message ?? 'Action failed.';

          shouldStop = executionResult.errorCode == 'ACTION_TIMEOUT'
              ? true
              : await _shouldStopAfterFailure(
            routine: routine,
            action: action,
            errorMessage: routineError,
          );
        }
      }

      if (_cancelledRoutineIds.contains(routineId)) {
        await _repository.markFailed(
          routineId: routineId,
          errorCode: 'ROUTINE_CANCELLED',
        );

        return _result(
          routineId,
          RoutineExecutionStatus.cancelled,
          'Routine execution was cancelled.',
          completed: completed,
          failed: failed,
          skipped: skipped,
        );
      }

      if (failed > 0 || routineError != null) {
        await _repository.markFailed(
          routineId: routineId,
          errorCode: routineError ?? 'ROUTINE_ACTION_FAILED',
        );

        return _result(
          routineId,
          RoutineExecutionStatus.failed,
          routineError ?? 'One or more actions failed.',
          completed: completed,
          failed: failed,
          skipped: skipped,
        );
      }

      final finished = await _repository.markCompleted(routineId);

      if (!finished.isSuccess) {
        return _result(
          routineId,
          RoutineExecutionStatus.failed,
          finished.message ?? 'Unable to save routine completion.',
          completed: completed,
          failed: failed,
          skipped: skipped,
        );
      }

      return _result(
        routineId,
        RoutineExecutionStatus.success,
        'Routine completed successfully.',
        completed: completed,
        failed: failed,
        skipped: skipped,
      );
    } catch (error) {
      await _safelyMarkFailed(
        routineId: routineId,
        errorCode: 'ROUTINE_EXECUTION_ERROR',
      );

      return _result(
        routineId,
        RoutineExecutionStatus.failed,
        'Routine execution failed: $error',
        completed: completed,
        failed: failed,
        skipped: skipped,
      );
    } finally {
      _runningRoutineIds.remove(routineId);
      _cancelledRoutineIds.remove(routineId);
    }
  }

  // ---------------------------------------------------------------------------
  // Action execution
  // ---------------------------------------------------------------------------

  Future<RoutineActionExecutionResult> _executeActionWithTimeout({
    required Routine routine,
    required RoutineAction action,
    required Map<String, dynamic> arguments,
  }) async {
    try {
      final timeout = action.timeoutMilliseconds > 0
          ? action.timeoutMilliseconds
          : 10000;

      return await _actionExecutor
          .execute(
        actionId: action.actionId,
        arguments: arguments,
        routineId: routine.id,
        actionRowId: action.id,
      )
          .timeout(
        Duration(milliseconds: timeout),
        onTimeout: () {
          return RoutineActionExecutionResult.failure(
            message: 'Action timed out: ${action.actionName}.',
            errorCode: 'ACTION_TIMEOUT',
          );
        },
      );
    } on TimeoutException {
      return RoutineActionExecutionResult.failure(
        message: 'Action timed out: ${action.actionName}.',
        errorCode: 'ACTION_TIMEOUT',
      );
    } catch (error) {
      return RoutineActionExecutionResult.failure(
        message: 'Unable to execute ${action.actionName}: $error',
        errorCode: 'ACTION_EXECUTION_EXCEPTION',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Confirmation
  // ---------------------------------------------------------------------------

  Future<bool> _requestRoutineConfirmation({
    required Routine routine,
    required RoutineAction firstAction,
  }) async {
    final callback = _onConfirmationRequired;

    if (callback == null) {
      return false;
    }

    return callback(
      routine: routine,
      action: firstAction,
      message: 'Do you want to run "${routine.name}"?',
    );
  }

  Future<bool> _requestActionConfirmation({
    required Routine routine,
    required RoutineAction action,
  }) async {
    final callback = _onConfirmationRequired;

    if (callback == null) {
      return false;
    }

    return callback(
      routine: routine,
      action: action,
      message: 'Allow "${action.actionName}" to run?',
    );
  }

  // ---------------------------------------------------------------------------
  // Failure policy
  // ---------------------------------------------------------------------------

  Future<bool> _shouldStopAfterFailure({
    required Routine routine,
    required RoutineAction action,
    required String errorMessage,
  }) async {
    // An action can request that the routine stop on its own failure.
    if (action.stopRoutineOnFailure) {
      return true;
    }

    switch (routine.failurePolicy) {
      case RoutineFailurePolicy.continueRemaining:
        return false;

      case RoutineFailurePolicy.askUser:
        final callback = _onFailureDecision;

        // Fail closed: without a user decision callback, stop.
        if (callback == null) {
          return true;
        }

        final continueExecution = await callback(
          routine: routine,
          action: action,
          errorMessage: errorMessage,
        );

        return !continueExecution;

      case RoutineFailurePolicy.stop:
      default:
        return true;
    }
  }

  // ---------------------------------------------------------------------------
  // Database status helpers
  // ---------------------------------------------------------------------------

  Future<void> _updateActionStatus({
    required int routineId,
    required RoutineAction action,
    required String status,
    String? errorCode,
  }) async {
    final result = await _repository.updateActionExecutionStatus(
      routineId: routineId,
      actionRowId: action.id,
      status: status,
      errorCode: errorCode,
    );

    if (!result.isSuccess) {
      throw StateError(
        result.message ?? 'Unable to update action execution status.',
      );
    }
  }

  Future<void> _markRemainingCancelled({
    required int routineId,
    required List<RoutineAction> actions,
    required int currentActionOrder,
  }) async {
    for (final action in actions) {
      if (action.actionOrder >= currentActionOrder) {
        await _updateActionStatus(
          routineId: routineId,
          action: action,
          status: RoutineActionStatus.cancelled,
          errorCode: 'ROUTINE_CANCELLED',
        );
      }
    }
  }

  Future<void> _safelyMarkFailed({
    required int routineId,
    required String errorCode,
  }) async {
    try {
      await _repository.markFailed(
        routineId: routineId,
        errorCode: errorCode,
      );
    } catch (_) {
      // Preserve the original execution error.
    }
  }

  // ---------------------------------------------------------------------------
  // Delay and cancellation
  // ---------------------------------------------------------------------------

  Future<void> _waitWithCancellation(
      int routineId,
      int milliseconds,
      ) async {
    var remaining = milliseconds;

    while (remaining > 0) {
      if (_cancelledRoutineIds.contains(routineId)) {
        return;
      }

      final interval = remaining > 100 ? 100 : remaining;

      await Future<void>.delayed(
        Duration(milliseconds: interval),
      );

      remaining -= interval;
    }
  }

  // ---------------------------------------------------------------------------
  // JSON parsing
  // ---------------------------------------------------------------------------

  Map<String, dynamic>? _decodeJsonObject(String? jsonString) {
    if (jsonString == null || jsonString.trim().isEmpty) {
      return <String, dynamic>{};
    }

    try {
      final decoded = jsonDecode(jsonString);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      if (decoded is Map) {
        return decoded.map(
              (key, value) => MapEntry(
            key.toString(),
            value,
          ),
        );
      }

      return null;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Result helper
  // ---------------------------------------------------------------------------

  RoutineExecutionResult _result(
      int routineId,
      RoutineExecutionStatus status,
      String message, {
        int completed = 0,
        int failed = 0,
        int skipped = 0,
      }) {
    return RoutineExecutionResult(
      status: status,
      routineId: routineId,
      message: message,
      completedActions: completed,
      failedActions: failed,
      skippedActions: skipped,
    );
  }
}
