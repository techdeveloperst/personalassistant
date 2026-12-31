import 'package:flutter/foundation.dart';

import '../../../data/database/app_database.dart';
import '../../../data/repositories/routines_repository.dart';

/// Loading state for the routines feature.
enum RoutinesLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

/// Filter options for the routines list.
enum RoutinesFilter {
  all,
  enabled,
  disabled,
  pinned,
  favorites,
  scheduled,
  manual,
  voice,
  failed,
  running,
}

/// Provider for managing Kutty routines.
///
/// Responsibilities:
/// - Load and display routines belonging to the current local user.
/// - Create, update, enable, disable, pin and favourite routines.
/// - Manage routine actions through the repository.
/// - Search and filter routines.
/// - Manage scheduling and execution status.
/// - Keep routine data synchronized with the local Drift database.
///
/// Action execution itself belongs to the routine execution service.
/// This provider must never execute arbitrary commands.
class RoutinesProvider extends ChangeNotifier {
  RoutinesProvider({
    required RoutinesRepository repository,
  }) : _repository = repository;

  final RoutinesRepository _repository;

  // ---------------------------------------------------------------------------
  // State
  // ---------------------------------------------------------------------------

  RoutinesLoadStatus _loadStatus = RoutinesLoadStatus.initial;

  RoutinesFilter _selectedFilter = RoutinesFilter.all;

  String _searchQuery = '';

  String? _errorMessage;

  bool _isUpdating = false;

  final List<Routine> _routines = [];

  final Map<int, List<RoutineAction>> _actionsByRoutine = {};

  final Set<int> _updatingRoutineIds = {};

  final Set<int> _updatingActionIds = {};

  int _totalRoutineCount = 0;

  int _enabledRoutineCount = 0;

  bool _disposed = false;

  // Request generations prevent older asynchronous reads from overwriting
  // newer state (for example, a refresh started before clear()).
  int _loadGeneration = 0;
  int _stateGeneration = 0;

  // Reference counts keep loading indicators correct when operations overlap.
  int _updateCount = 0;
  final Map<int, int> _routineUpdateCounts = {};
  final Map<int, int> _actionUpdateCounts = {};

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  RoutinesLoadStatus get loadStatus => _loadStatus;

  RoutinesFilter get selectedFilter => _selectedFilter;

  String get searchQuery => _searchQuery;

  String? get errorMessage => _errorMessage;

  bool get isInitialized =>
      _loadStatus == RoutinesLoadStatus.loaded ||
          _loadStatus == RoutinesLoadStatus.error;

  bool get isLoading =>
      _loadStatus == RoutinesLoadStatus.loading;

  bool get isRefreshing =>
      _loadStatus == RoutinesLoadStatus.refreshing;

  bool get isUpdating => _isUpdating;

  bool get hasError => _errorMessage != null;

  List<Routine> get routines => List.unmodifiable(_routines);

  int get totalRoutineCount => _totalRoutineCount;

  int get enabledRoutineCount => _enabledRoutineCount;

  int get disabledRoutineCount =>
      _totalRoutineCount - _enabledRoutineCount;

  int get activeCount => enabledRoutineCount;

  int get inactiveCount => disabledRoutineCount;

  int get pinnedCount =>
      _routines.where((routine) => routine.isPinned).length;

  int get favoriteCount =>
      _routines.where((routine) => routine.isFavourite).length;

  int get scheduledCount =>
      _routines.where((routine) => routine.isScheduled).length;

  int get runningCount =>
      _routines
          .where((routine) =>
      routine.executionStatus == RoutineStatus.running)
          .length;

  int get failedCount =>
      _routines
          .where((routine) =>
      routine.executionStatus == RoutineStatus.failed)
          .length;

  int get completedCount =>
      _routines
          .where((routine) =>
      routine.executionStatus == RoutineStatus.completed)
          .length;

  int get manualActivationCount =>
      _routines.where((routine) => routine.allowManualActivation).length;

  int get voiceActivationCount =>
      _routines.where((routine) => routine.allowVoiceActivation).length;

  bool get hasRoutines => _routines.isNotEmpty;

  bool get hasEnabledRoutines =>
      _routines.any((routine) => routine.isEnabled);

  bool get hasDisabledRoutines =>
      _routines.any((routine) => !routine.isEnabled);

  bool get hasPinnedRoutines =>
      _routines.any((routine) => routine.isPinned);

  bool get hasFavoriteRoutines =>
      _routines.any((routine) => routine.isFavourite);

  bool get hasScheduledRoutines =>
      _routines.any((routine) => routine.isScheduled);

  bool get hasSearchQuery => _searchQuery.trim().isNotEmpty;

  bool get hasFilteredRoutines => filteredRoutines.isNotEmpty;

  int get filteredRoutinesCount => filteredRoutines.length;

  /// Routines matching the current search and filter.
  List<Routine> get filteredRoutines {
    Iterable<Routine> result = _routines;

    final query = _searchQuery.trim().toLowerCase();

    if (query.isNotEmpty) {
      result = result.where((routine) {
        final name = routine.name.toLowerCase();
        final description =
        (routine.description ?? '').toLowerCase();
        final category = routine.category.toLowerCase();
        final phrase =
        (routine.activationPhrase ?? '').toLowerCase();

        return name.contains(query) ||
            description.contains(query) ||
            category.contains(query) ||
            phrase.contains(query);
      });
    }

    switch (_selectedFilter) {
      case RoutinesFilter.all:
        break;

      case RoutinesFilter.enabled:
        result = result.where((routine) => routine.isEnabled);
        break;

      case RoutinesFilter.disabled:
        result = result.where((routine) => !routine.isEnabled);
        break;

      case RoutinesFilter.pinned:
        result = result.where((routine) => routine.isPinned);
        break;

      case RoutinesFilter.favorites:
        result = result.where((routine) => routine.isFavourite);
        break;

      case RoutinesFilter.scheduled:
        result = result.where((routine) => routine.isScheduled);
        break;

      case RoutinesFilter.manual:
        result = result.where(
              (routine) => routine.allowManualActivation,
        );
        break;

      case RoutinesFilter.voice:
        result = result.where(
              (routine) => routine.allowVoiceActivation,
        );
        break;

      case RoutinesFilter.failed:
        result = result.where(
              (routine) =>
          routine.executionStatus == RoutineStatus.failed,
        );
        break;

      case RoutinesFilter.running:
        result = result.where(
              (routine) =>
          routine.executionStatus == RoutineStatus.running,
        );
        break;
    }

    return List.unmodifiable(result);
  }

  // ---------------------------------------------------------------------------
  // Routine action getters
  // ---------------------------------------------------------------------------

  /// Returns cached actions for a routine.
  ///
  /// Call loadRoutineActions() before using this getter if the
  /// actions have not already been loaded.
  List<RoutineAction> getActionsForRoutine(int routineId) {
    return List.unmodifiable(
      _actionsByRoutine[routineId] ?? const <RoutineAction>[],
    );
  }

  bool hasLoadedActions(int routineId) =>
      _actionsByRoutine.containsKey(routineId);

  bool isRoutineUpdating(int routineId) =>
      _updatingRoutineIds.contains(routineId);

  bool isActionUpdating(int actionRowId) =>
      _updatingActionIds.contains(actionRowId);

  int getActionCount(int routineId) =>
      getActionsForRoutine(routineId).length;

  int getEnabledActionCount(int routineId) {
    return getActionsForRoutine(routineId)
        .where((action) => action.isEnabled && action.deletedAt == null)
        .length;
  }

  // ---------------------------------------------------------------------------
  // Initialization and loading
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    if (_loadStatus == RoutinesLoadStatus.loading ||
        _loadStatus == RoutinesLoadStatus.loaded) {
      return;
    }

    await loadRoutines();
  }

  Future<void> loadRoutines() async {
    if (_disposed) return;

    final request = ++_loadGeneration;
    final state = _stateGeneration;
    _setLoadStatus(RoutinesLoadStatus.loading);
    _errorMessage = null;

    try {
      final results = await Future.wait([
        _repository.getRoutines(),
        _repository.getRoutineCount(),
        _repository.getEnabledRoutineCount(),
      ]);

      if (_disposed ||
          request != _loadGeneration ||
          state != _stateGeneration) {
        return;
      }

      _routines
        ..clear()
        ..addAll(results[0] as List<Routine>);
      _totalRoutineCount = results[1] as int;
      _enabledRoutineCount = results[2] as int;
      _sortRoutines();
      _setLoadStatus(RoutinesLoadStatus.loaded);
    } catch (error) {
      if (_disposed ||
          request != _loadGeneration ||
          state != _stateGeneration) {
        return;
      }
      _errorMessage = 'Unable to load routines. Please try again.';
      _setLoadStatus(RoutinesLoadStatus.error);
      debugPrint('RoutinesProvider.loadRoutines: $error');
    }
  }

  Future<void> refreshRoutines() async {
    if (_disposed) return;

    final request = ++_loadGeneration;
    final state = _stateGeneration;
    _setLoadStatus(RoutinesLoadStatus.refreshing);
    _errorMessage = null;

    try {
      final results = await Future.wait([
        _repository.getRoutines(),
        _repository.getRoutineCount(),
        _repository.getEnabledRoutineCount(),
      ]);

      if (_disposed ||
          request != _loadGeneration ||
          state != _stateGeneration) {
        return;
      }

      _routines
        ..clear()
        ..addAll(results[0] as List<Routine>);
      _totalRoutineCount = results[1] as int;
      _enabledRoutineCount = results[2] as int;
      _sortRoutines();

      final validIds = _routines.map((routine) => routine.id).toSet();
      _actionsByRoutine.removeWhere(
            (routineId, _) => !validIds.contains(routineId),
      );
      _setLoadStatus(RoutinesLoadStatus.loaded);
    } catch (error) {
      if (_disposed ||
          request != _loadGeneration ||
          state != _stateGeneration) {
        return;
      }
      _errorMessage = 'Unable to refresh routines.';
      _setLoadStatus(RoutinesLoadStatus.error);
      debugPrint('RoutinesProvider.refreshRoutines: $error');
    }
  }

  // ---------------------------------------------------------------------------
  // Get individual routine
  // ---------------------------------------------------------------------------

  Future<Routine?> getRoutineById(int routineId) async {
    try {
      final routine = await _repository.getRoutineById(routineId);
      if (_disposed) return null;
      return routine;
    } catch (error) {
      _setError('Unable to retrieve this routine.');
      debugPrint('RoutinesProvider.getRoutineById: $error');
      return null;
    }
  }

  Future<RoutineWithActions?> getRoutineWithActions(
      int routineId,
      ) async {
    try {
      final result = await _repository.getRoutineWithActions(routineId);

      if (result != null) {
        _actionsByRoutine[routineId] =
        List<RoutineAction>.unmodifiable(result.actions);

        _notify();
      }

      return result;
    } catch (error) {
      _setError('Unable to load routine details.');
      debugPrint('RoutinesProvider.getRoutineWithActions: $error');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Create routine
  // ---------------------------------------------------------------------------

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
    _beginUpdate();

    try {
      final result = await _repository.createRoutine(
        name: name,
        description: description,
        iconKey: iconKey,
        colorHex: colorHex,
        category: category,
        activationPhrase: activationPhrase,
        actions: actions,
        isEnabled: isEnabled,
        isPinned: isPinned,
        isFavourite: isFavourite,
        executionMode: executionMode,
        failurePolicy: failurePolicy,
        requiresConfirmation: requiresConfirmation,
        requiresUnlockedDevice: requiresUnlockedDevice,
        allowVoiceActivation: allowVoiceActivation,
        allowManualActivation: allowManualActivation,
        allowScheduledActivation: allowScheduledActivation,
        recurrenceType: recurrenceType,
        recurrenceConfig: recurrenceConfig,
        scheduledAt: scheduledAt,
        recurrenceEndsAt: recurrenceEndsAt,
        timezoneId: timezoneId,
        isScheduled: isScheduled,
        speakBeforeExecution: speakBeforeExecution,
        startMessage: startMessage,
        speakAfterExecution: speakAfterExecution,
        completionMessage: completionMessage,
        notificationsEnabled: notificationsEnabled,
        source: source,
        metadata: metadata,
      );

      if (result.isSuccess) {
        await refreshRoutines();
      } else {
        _setError(result.message ?? 'Unable to create routine.');
      }

      return result;
    } catch (error) {
      _setError('Unable to create routine.');
      debugPrint('RoutinesProvider.createRoutine: $error');

      return _failure<Routine>(
        RoutinesRepositoryStatus.error,
        'Unable to create routine.',
      );
    } finally {
      _endUpdate();
    }
  }

  // ---------------------------------------------------------------------------
  // Update routine details
  // ---------------------------------------------------------------------------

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
    _markRoutineUpdating(routineId, true);

    try {
      final result = await _repository.updateRoutine(
        routineId: routineId,
        name: name,
        description: description,
        iconKey: iconKey,
        colorHex: colorHex,
        category: category,
        activationPhrase: activationPhrase,
        requiresConfirmation: requiresConfirmation,
        requiresUnlockedDevice: requiresUnlockedDevice,
        allowVoiceActivation: allowVoiceActivation,
        allowManualActivation: allowManualActivation,
        speakBeforeExecution: speakBeforeExecution,
        startMessage: startMessage,
        speakAfterExecution: speakAfterExecution,
        completionMessage: completionMessage,
        notificationsEnabled: notificationsEnabled,
      );

      if (result.isSuccess && result.data != null) {
        _replaceRoutine(result.data!);
      } else {
        _setError(result.message ?? 'Unable to update routine.');
      }

      return result;
    } catch (error) {
      _setError('Unable to update routine.');
      debugPrint('RoutinesProvider.updateRoutine: $error');

      return _failure<Routine>(
        RoutinesRepositoryStatus.error,
        'Unable to update routine.',
      );
    } finally {
      _markRoutineUpdating(routineId, false);
    }
  }

  // ---------------------------------------------------------------------------
  // Enable / disable routine
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<Routine>> setRoutineEnabled({
    required int routineId,
    required bool enabled,
  }) async {
    _markRoutineUpdating(routineId, true);

    try {
      final result = await _repository.setRoutineEnabled(
        routineId: routineId,
        enabled: enabled,
      );

      if (result.isSuccess && result.data != null) {
        _replaceRoutine(result.data!);
      } else {
        _setError(result.message ?? 'Unable to change routine status.');
      }

      return result;
    } catch (error) {
      _setError('Unable to change routine status.');
      debugPrint('RoutinesProvider.setRoutineEnabled: $error');

      return _failure<Routine>(
        RoutinesRepositoryStatus.error,
        'Unable to change routine status.',
      );
    } finally {
      _markRoutineUpdating(routineId, false);
    }
  }

  Future<RoutinesRepositoryResult<Routine>> enableRoutine(
      int routineId,
      ) {
    return setRoutineEnabled(
      routineId: routineId,
      enabled: true,
    );
  }

  Future<RoutinesRepositoryResult<Routine>> disableRoutine(
      int routineId,
      ) {
    return setRoutineEnabled(
      routineId: routineId,
      enabled: false,
    );
  }

  // ---------------------------------------------------------------------------
  // Pin / unpin
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<Routine>> setPinned({
    required int routineId,
    required bool pinned,
  }) async {
    _markRoutineUpdating(routineId, true);

    try {
      final result = await _repository.setPinned(
        routineId: routineId,
        pinned: pinned,
      );

      if (result.isSuccess && result.data != null) {
        _replaceRoutine(result.data!);
      } else {
        _setError(result.message ?? 'Unable to update pinned status.');
      }

      return result;
    } catch (error) {
      _setError('Unable to update pinned status.');
      debugPrint('RoutinesProvider.setPinned: $error');

      return _failure<Routine>(
        RoutinesRepositoryStatus.error,
        'Unable to update pinned status.',
      );
    } finally {
      _markRoutineUpdating(routineId, false);
    }
  }

  Future<RoutinesRepositoryResult<Routine>> togglePinned(
      Routine routine,
      ) {
    return setPinned(
      routineId: routine.id,
      pinned: !routine.isPinned,
    );
  }

  // ---------------------------------------------------------------------------
  // Favourite / unfavourite
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<Routine>> setFavourite({
    required int routineId,
    required bool favourite,
  }) async {
    _markRoutineUpdating(routineId, true);

    try {
      final result = await _repository.setFavourite(
        routineId: routineId,
        favourite: favourite,
      );

      if (result.isSuccess && result.data != null) {
        _replaceRoutine(result.data!);
      } else {
        _setError(result.message ?? 'Unable to update favourite status.');
      }

      return result;
    } catch (error) {
      _setError('Unable to update favourite status.');
      debugPrint('RoutinesProvider.setFavourite: $error');

      return _failure<Routine>(
        RoutinesRepositoryStatus.error,
        'Unable to update favourite status.',
      );
    } finally {
      _markRoutineUpdating(routineId, false);
    }
  }

  Future<RoutinesRepositoryResult<Routine>> toggleFavourite(
      Routine routine,
      ) {
    return setFavourite(
      routineId: routine.id,
      favourite: !routine.isFavourite,
    );
  }

  // ---------------------------------------------------------------------------
  // Delete / restore
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<bool>> deleteRoutine(
      int routineId,
      ) async {
    _markRoutineUpdating(routineId, true);

    try {
      final result = await _repository.deleteRoutine(routineId);

      if (result.isSuccess) {
        _routines.removeWhere((routine) => routine.id == routineId);
        _actionsByRoutine.remove(routineId);
        await _refreshCounts();
        _notify();
      } else {
        _setError(result.message ?? 'Unable to delete routine.');
      }

      return result;
    } catch (error) {
      _setError('Unable to delete routine.');
      debugPrint('RoutinesProvider.deleteRoutine: $error');

      return _failure<bool>(
        RoutinesRepositoryStatus.error,
        'Unable to delete routine.',
      );
    } finally {
      _markRoutineUpdating(routineId, false);
    }
  }

  Future<RoutinesRepositoryResult<Routine>> restoreRoutine(
      int routineId,
      ) async {
    _beginUpdate();

    try {
      final result = await _repository.restoreRoutine(routineId);

      if (result.isSuccess) {
        await refreshRoutines();
      } else {
        _setError(result.message ?? 'Unable to restore routine.');
      }

      return result;
    } catch (error) {
      _setError('Unable to restore routine.');
      debugPrint('RoutinesProvider.restoreRoutine: $error');

      return _failure<Routine>(
        RoutinesRepositoryStatus.error,
        'Unable to restore routine.',
      );
    } finally {
      _endUpdate();
    }
  }

  // ---------------------------------------------------------------------------
  // Routine actions: load
  // ---------------------------------------------------------------------------

  Future<List<RoutineAction>> loadRoutineActions(
      int routineId, {
        bool forceRefresh = false,
      }) async {
    if (!forceRefresh && _actionsByRoutine.containsKey(routineId)) {
      return getActionsForRoutine(routineId);
    }

    final state = _stateGeneration;
    try {
      final actions = await _repository.getRoutineActions(routineId);

      if (_disposed || state != _stateGeneration) return const [];

      _actionsByRoutine[routineId] =
      List<RoutineAction>.unmodifiable(actions);

      _notify();

      return getActionsForRoutine(routineId);
    } catch (error) {
      _setError('Unable to load routine actions.');
      debugPrint('RoutinesProvider.loadRoutineActions: $error');
      return const [];
    }
  }

  // ---------------------------------------------------------------------------
  // Routine actions: add
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<RoutineAction>> addAction({
    required int routineId,
    required RoutineActionInput action,
  }) async {
    _beginUpdate();

    try {
      final result = await _repository.addAction(
        routineId: routineId,
        action: action,
      );

      if (result.isSuccess) {
        await loadRoutineActions(
          routineId,
          forceRefresh: true,
        );

        await _refreshRoutine(routineId);
      } else {
        _setError(result.message ?? 'Unable to add routine action.');
      }

      return result;
    } catch (error) {
      _setError('Unable to add routine action.');
      debugPrint('RoutinesProvider.addAction: $error');

      return _failure<RoutineAction>(
        RoutinesRepositoryStatus.error,
        'Unable to add routine action.',
      );
    } finally {
      _endUpdate();
    }
  }

  // ---------------------------------------------------------------------------
  // Routine actions: update
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<RoutineAction>> updateAction({
    required int routineId,
    required int actionRowId,
    required RoutineActionInput action,
  }) async {
    _markActionUpdating(actionRowId, true);

    try {
      final result = await _repository.updateAction(
        routineId: routineId,
        actionRowId: actionRowId,
        action: action,
      );

      if (result.isSuccess) {
        await loadRoutineActions(
          routineId,
          forceRefresh: true,
        );

        await _refreshRoutine(routineId);
      } else {
        _setError(result.message ?? 'Unable to update routine action.');
      }

      return result;
    } catch (error) {
      _setError('Unable to update routine action.');
      debugPrint('RoutinesProvider.updateAction: $error');

      return _failure<RoutineAction>(
        RoutinesRepositoryStatus.error,
        'Unable to update routine action.',
      );
    } finally {
      _markActionUpdating(actionRowId, false);
    }
  }

  // ---------------------------------------------------------------------------
  // Routine actions: enable / disable
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<bool>> setActionEnabled({
    required int routineId,
    required int actionRowId,
    required bool enabled,
  }) async {
    _markActionUpdating(actionRowId, true);

    try {
      final result = await _repository.setActionEnabled(
        routineId: routineId,
        actionRowId: actionRowId,
        enabled: enabled,
      );

      if (result.isSuccess) {
        await loadRoutineActions(
          routineId,
          forceRefresh: true,
        );

        await _refreshRoutine(routineId);
      } else {
        _setError(result.message ?? 'Unable to change action status.');
      }

      return result;
    } catch (error) {
      _setError('Unable to change action status.');
      debugPrint('RoutinesProvider.setActionEnabled: $error');

      return _failure<bool>(
        RoutinesRepositoryStatus.error,
        'Unable to change action status.',
      );
    } finally {
      _markActionUpdating(actionRowId, false);
    }
  }

  // ---------------------------------------------------------------------------
  // Routine actions: remove
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<bool>> removeAction({
    required int routineId,
    required int actionRowId,
  }) async {
    _markActionUpdating(actionRowId, true);

    try {
      final result = await _repository.removeAction(
        routineId: routineId,
        actionRowId: actionRowId,
      );

      if (result.isSuccess) {
        await loadRoutineActions(
          routineId,
          forceRefresh: true,
        );

        await _refreshRoutine(routineId);
      } else {
        _setError(result.message ?? 'Unable to remove routine action.');
      }

      return result;
    } catch (error) {
      _setError('Unable to remove routine action.');
      debugPrint('RoutinesProvider.removeAction: $error');

      return _failure<bool>(
        RoutinesRepositoryStatus.error,
        'Unable to remove routine action.',
      );
    } finally {
      _markActionUpdating(actionRowId, false);
    }
  }

  // ---------------------------------------------------------------------------
  // Routine actions: reorder
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<bool>> reorderActions({
    required int routineId,
    required List<int> actionRowIds,
  }) async {
    _beginUpdate();

    try {
      final result = await _repository.reorderActions(
        routineId: routineId,
        actionRowIds: actionRowIds,
      );

      if (result.isSuccess) {
        await loadRoutineActions(
          routineId,
          forceRefresh: true,
        );

        await _refreshRoutine(routineId);
      } else {
        _setError(result.message ?? 'Unable to reorder routine actions.');
      }

      return result;
    } catch (error) {
      _setError('Unable to reorder routine actions.');
      debugPrint('RoutinesProvider.reorderActions: $error');

      return _failure<bool>(
        RoutinesRepositoryStatus.error,
        'Unable to reorder routine actions.',
      );
    } finally {
      _endUpdate();
    }
  }

  // ---------------------------------------------------------------------------
  // Routine action execution status
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<bool>> updateActionExecutionStatus({
    required int routineId,
    required int actionRowId,
    required String status,
    String? errorCode,
  }) async {
    try {
      final result =
      await _repository.updateActionExecutionStatus(
        routineId: routineId,
        actionRowId: actionRowId,
        status: status,
        errorCode: errorCode,
      );

      if (result.isSuccess) {
        await loadRoutineActions(
          routineId,
          forceRefresh: true,
        );
      } else {
        _setError(result.message ?? 'Unable to update action status.');
      }

      return result;
    } catch (error) {
      _setError('Unable to update action status.');
      debugPrint(
        'RoutinesProvider.updateActionExecutionStatus: $error',
      );

      return _failure<bool>(
        RoutinesRepositoryStatus.error,
        'Unable to update action status.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Scheduling
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<Routine>> updateSchedule({
    required int routineId,
    required bool isScheduled,
    DateTime? scheduledAt,
    String? recurrenceType,
    Map<String, dynamic>? recurrenceConfig,
    DateTime? recurrenceEndsAt,
    String? timezoneId,
  }) async {
    _markRoutineUpdating(routineId, true);

    try {
      final result = await _repository.updateSchedule(
        routineId: routineId,
        isScheduled: isScheduled,
        scheduledAt: scheduledAt,
        recurrenceType: recurrenceType,
        recurrenceConfig: recurrenceConfig,
        recurrenceEndsAt: recurrenceEndsAt,
        timezoneId: timezoneId,
      );

      if (result.isSuccess && result.data != null) {
        _replaceRoutine(result.data!);
      } else {
        _setError(result.message ?? 'Unable to update routine schedule.');
      }

      return result;
    } catch (error) {
      _setError('Unable to update routine schedule.');
      debugPrint('RoutinesProvider.updateSchedule: $error');

      return _failure<Routine>(
        RoutinesRepositoryStatus.error,
        'Unable to update routine schedule.',
      );
    } finally {
      _markRoutineUpdating(routineId, false);
    }
  }

  Future<RoutinesRepositoryResult<Routine>> markScheduleCreated({
    required int routineId,
    required String scheduleReference,
  }) async {
    final result = await _repository.markScheduleCreated(
      routineId: routineId,
      scheduleReference: scheduleReference,
    );

    await _applyRoutineResult(result);

    return result;
  }

  Future<RoutinesRepositoryResult<Routine>> markScheduleFailed({
    required int routineId,
    required String errorCode,
  }) async {
    final result = await _repository.markScheduleFailed(
      routineId: routineId,
      errorCode: errorCode,
    );

    await _applyRoutineResult(result);

    return result;
  }

  // ---------------------------------------------------------------------------
  // Execution lifecycle
  // ---------------------------------------------------------------------------

  Future<RoutinesRepositoryResult<Routine>> markRunning(
      int routineId,
      ) async {
    final result = await _repository.markRunning(routineId);
    await _applyRoutineResult(result);
    return result;
  }

  Future<RoutinesRepositoryResult<Routine>> markCompleted(
      int routineId,
      ) async {
    final result = await _repository.markCompleted(routineId);
    await _applyRoutineResult(result);
    return result;
  }

  Future<RoutinesRepositoryResult<Routine>> markFailed({
    required int routineId,
    required String errorCode,
  }) async {
    final result = await _repository.markFailed(
      routineId: routineId,
      errorCode: errorCode,
    );

    await _applyRoutineResult(result);

    return result;
  }

  Future<RoutinesRepositoryResult<Routine>> recordExecutionStarted(
      int routineId,
      ) async {
    final result =
    await _repository.recordExecutionStarted(routineId);

    await _applyRoutineResult(result);

    return result;
  }

  // ---------------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------------

  Future<void> searchRoutines(String query) async {
    _searchQuery = query;
    _notify();
  }

  void clearSearch() {
    _searchQuery = '';
    _notify();
  }

  Future<List<Routine>> searchInDatabase(String query) async {
    try {
      return await _repository.searchRoutines(query);
    } catch (error) {
      _setError('Unable to search routines.');
      debugPrint('RoutinesProvider.searchInDatabase: $error');
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // Filters
  // ---------------------------------------------------------------------------

  void setFilter(RoutinesFilter filter) {
    if (_selectedFilter == filter) return;

    _selectedFilter = filter;
    _notify();
  }

  void resetFilter() {
    _selectedFilter = RoutinesFilter.all;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Activation phrase
  // ---------------------------------------------------------------------------

  Future<Routine?> findByActivationPhrase(String phrase) async {
    try {
      return await _repository.findByActivationPhrase(phrase);
    } catch (error) {
      _setError('Unable to find a routine for this phrase.');
      debugPrint(
        'RoutinesProvider.findByActivationPhrase: $error',
      );
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Counts
  // ---------------------------------------------------------------------------

  Future<void> refreshCounts() => _refreshCounts();

  Future<void> _refreshCounts() async {
    final state = _stateGeneration;
    try {
      final results = await Future.wait([
        _repository.getRoutineCount(),
        _repository.getEnabledRoutineCount(),
      ]);

      if (_disposed || state != _stateGeneration) return;

      _totalRoutineCount = results[0];
      _enabledRoutineCount = results[1];

      _notify();
    } catch (error) {
      debugPrint('RoutinesProvider._refreshCounts: $error');
    }
  }

  // ---------------------------------------------------------------------------
  // Internal synchronization
  // ---------------------------------------------------------------------------

  Future<void> _refreshRoutine(int routineId) async {
    try {
      final routine = await _repository.getRoutineById(routineId);

      if (routine != null) {
        _replaceRoutine(routine);
      }
    } catch (error) {
      debugPrint('RoutinesProvider._refreshRoutine: $error');
    }
  }

  Future<void> _applyRoutineResult(
      RoutinesRepositoryResult<Routine> result,
      ) async {
    if (result.isSuccess && result.data != null) {
      _replaceRoutine(result.data!);
    } else {
      _setError(result.message ?? 'Routine operation failed.');
    }
  }

  void _replaceRoutine(Routine routine) {
    if (_disposed) return;

    final index = _routines.indexWhere(
          (item) => item.id == routine.id,
    );

    if (index >= 0) {
      _routines[index] = routine;
    } else if (routine.deletedAt == null) {
      _routines.add(routine);
    }

    _sortRoutines();
    _notify();

    // Update counts asynchronously after the local list has changed.
    _refreshCounts();
  }

  void _sortRoutines() {
    _routines.sort((a, b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }

      return b.updatedAt.compareTo(a.updatedAt);
    });
  }

  // ---------------------------------------------------------------------------
  // UI state helpers
  // ---------------------------------------------------------------------------

  void _setLoadStatus(RoutinesLoadStatus status) {
    if (_disposed) return;

    _loadStatus = status;
    _notify();
  }

  void _setError(String message) {
    if (_disposed) return;

    _errorMessage = message;
    _notify();
  }

  void clearError() {
    _errorMessage = null;
    _notify();
  }

  void _beginUpdate() {
    if (_disposed) return;
    _updateCount++;
    _isUpdating = _updateCount > 0;
    _errorMessage = null;
    _notify();
  }

  void _endUpdate() {
    if (_disposed) return;
    if (_updateCount > 0) _updateCount--;
    _isUpdating = _updateCount > 0;
    _notify();
  }

  void _markRoutineUpdating(int routineId, bool updating) {
    if (_disposed) return;

    final current = _routineUpdateCounts[routineId] ?? 0;
    if (updating) {
      _routineUpdateCounts[routineId] = current + 1;
      _updatingRoutineIds.add(routineId);
    } else if (current <= 1) {
      _routineUpdateCounts.remove(routineId);
      _updatingRoutineIds.remove(routineId);
    } else {
      _routineUpdateCounts[routineId] = current - 1;
    }
    _notify();
  }

  void _markActionUpdating(int actionRowId, bool updating) {
    if (_disposed) return;

    final current = _actionUpdateCounts[actionRowId] ?? 0;
    if (updating) {
      _actionUpdateCounts[actionRowId] = current + 1;
      _updatingActionIds.add(actionRowId);
    } else if (current <= 1) {
      _actionUpdateCounts.remove(actionRowId);
      _updatingActionIds.remove(actionRowId);
    } else {
      _actionUpdateCounts[actionRowId] = current - 1;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  RoutinesRepositoryResult<T> _failure<T>(
      RoutinesRepositoryStatus status,
      String message,
      ) {
    return RoutinesRepositoryResult<T>.failure(
      status,
      message,
    );
  }

  // ---------------------------------------------------------------------------
  // Reset
  // ---------------------------------------------------------------------------

  void clear() {
    _stateGeneration++;
    _loadGeneration++;
    _routines.clear();
    _actionsByRoutine.clear();
    _updatingRoutineIds.clear();
    _updatingActionIds.clear();
    _routineUpdateCounts.clear();
    _actionUpdateCounts.clear();
    _updateCount = 0;

    _totalRoutineCount = 0;
    _enabledRoutineCount = 0;

    _searchQuery = '';
    _selectedFilter = RoutinesFilter.all;
    _errorMessage = null;
    _isUpdating = false;
    _loadStatus = RoutinesLoadStatus.initial;

    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _stateGeneration++;
    _loadGeneration++;
    super.dispose();
  }
}