import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/alarm_model.dart';

/// Storage and native-scheduling contract used by [AlarmsProvider].
///
/// Implementations should persist alarm data locally and delegate actual
/// Android scheduling/cancellation to the native AlarmManager bridge.
///
/// [scheduleAlarm] may throw [UnsupportedError] when native scheduling has
/// not yet been connected. In that case the provider keeps the alarm saved,
/// but marks it as not scheduled and exposes a warning to the UI. It never
/// reports that an alarm is scheduled when the platform has not confirmed it.
abstract class AlarmDataSource {
  Future<List<AlarmModel>> getAlarms({
    required String userId,
  });

  Future<void> insertAlarm(AlarmModel alarm);

  Future<void> updateAlarm(AlarmModel alarm);

  Future<void> deleteAlarm({
    required String userId,
    required String alarmId,
  });

  Future<void> cancelScheduledAlarm({
    required String userId,
    required String alarmId,
  });

  Future<void> scheduleAlarm(AlarmModel alarm);
}

enum AlarmsLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

enum AlarmsFilter {
  all,
  active,
  disabled,
  ringing,
  snoozed,
  completed,
  cancelled,
}

class AlarmsProvider extends ChangeNotifier {
  final AlarmDataSource dataSource;

  String _userId;

  AlarmsProvider({
    required this.dataSource,
    required String userId,
  }) : _userId = userId.trim() {
    if (_userId.isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }
  }

  final List<AlarmModel> _alarms = <AlarmModel>[];
  final Set<String> _updatingAlarmIds = <String>{};

  /// IDs that have been persisted but whose platform schedule has not been
  /// confirmed during this provider session.
  final Set<String> _unscheduledAlarmIds = <String>{};

  AlarmsLoadStatus _loadStatus = AlarmsLoadStatus.initial;
  AlarmsFilter _selectedFilter = AlarmsFilter.all;

  String _searchQuery = '';
  String? _errorMessage;
  String? _warningMessage;

  bool _isInitialized = false;
  int _generation = 0;

  Future<void>? _loadOperation;
  Future<void>? _refreshOperation;

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  String get userId => _userId;

  AlarmsLoadStatus get loadStatus => _loadStatus;

  AlarmsFilter get selectedFilter => _selectedFilter;

  String get searchQuery => _searchQuery;

  String? get errorMessage => _errorMessage;

  String? get warningMessage => _warningMessage;

  bool get isInitialized => _isInitialized;

  bool get isLoading => _loadStatus == AlarmsLoadStatus.loading;

  bool get isRefreshing => _loadStatus == AlarmsLoadStatus.refreshing;

  bool get isUpdating => _updatingAlarmIds.isNotEmpty;

  bool get hasError => _errorMessage != null;

  bool get hasWarning => _warningMessage != null;

  List<AlarmModel> get alarms => List<AlarmModel>.unmodifiable(_alarms);

  int get totalAlarms => _alarms.length;

  int get activeCount => _alarms.where((alarm) => alarm.isActive).length;

  int get disabledCount => _alarms.where((alarm) => alarm.isDisabled).length;

  int get ringingCount => _alarms.where((alarm) => alarm.isRinging).length;

  int get snoozedCount => _alarms.where((alarm) => alarm.isSnoozed).length;

  int get completedCount => _alarms.where((alarm) => alarm.isCompleted).length;

  int get cancelledCount => _alarms.where((alarm) => alarm.isCancelled).length;

  int get repeatingCount => _alarms.where((alarm) => alarm.isRepeating).length;

  int get upcomingCount => _alarms.where((alarm) {
    return alarm.isActive && alarm.calculateNextOccurrence() != null;
  }).length;

  int get unscheduledCount => _unscheduledAlarmIds.length;

  bool get hasAlarms => _alarms.isNotEmpty;

  bool get hasActiveAlarms => activeCount > 0;

  bool get hasUpcomingAlarms => upcomingCount > 0;

  List<AlarmModel> get filteredAlarms {
    final query = _searchQuery.trim().toLowerCase();

    final result = _alarms.where((alarm) {
      if (!_matchesFilter(alarm)) return false;
      if (query.isEmpty) return true;

      return alarm.title.toLowerCase().contains(query) ||
          alarm.description.toLowerCase().contains(query) ||
          alarm.repeatLabel.toLowerCase().contains(query);
    }).toList()
      ..sort(_compareAlarms);

    return List<AlarmModel>.unmodifiable(result);
  }

  bool get hasFilteredAlarms => filteredAlarms.isNotEmpty;

  // ---------------------------------------------------------------------------
  // INITIALIZATION / LOADING
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    if (_disposed || _isInitialized) return;
    await loadAlarms();
  }

  Future<void> loadAlarms() {
    if (_disposed) return Future<void>.value();

    final existing = _loadOperation;
    if (existing != null) return existing;

    if (_isInitialized) return Future<void>.value();

    final operation = _loadAlarmsInternal();
    _loadOperation = operation;

    return operation.whenComplete(() {
      if (identical(_loadOperation, operation)) {
        _loadOperation = null;
      }
    });
  }

  Future<void> _loadAlarmsInternal() async {
    final generation = _generation;
    final requestedUserId = _userId;

    _loadStatus = AlarmsLoadStatus.loading;
    _errorMessage = null;
    _warningMessage = null;
    _notifyIfAlive();

    try {
      final result = await dataSource.getAlarms(userId: requestedUserId);
      if (!_isCurrentRequest(generation, requestedUserId)) return;

      _replaceAlarms(result, requestedUserId);
      await _restorePlatformSchedules();
      if (!_isCurrentRequest(generation, requestedUserId)) return;
      _isInitialized = true;
      _loadStatus = AlarmsLoadStatus.loaded;
      _errorMessage = null;
    } catch (error) {
      if (!_isCurrentRequest(generation, requestedUserId)) return;
      _setError('Unable to load alarms: $error');
    }

    _notifyIfAlive();
  }

  Future<void> refreshAlarms() {
    if (_disposed) return Future<void>.value();

    final existing = _refreshOperation;
    if (existing != null) return existing;

    if (isLoading || isUpdating) return Future<void>.value();

    final operation = _refreshAlarmsInternal();
    _refreshOperation = operation;

    return operation.whenComplete(() {
      if (identical(_refreshOperation, operation)) {
        _refreshOperation = null;
      }
    });
  }

  Future<void> _refreshAlarmsInternal() async {
    final generation = _generation;
    final requestedUserId = _userId;

    _loadStatus = AlarmsLoadStatus.refreshing;
    _errorMessage = null;
    _warningMessage = null;
    _notifyIfAlive();

    try {
      final result = await dataSource.getAlarms(userId: requestedUserId);
      if (!_isCurrentRequest(generation, requestedUserId)) return;

      _replaceAlarms(result, requestedUserId);
      await _restorePlatformSchedules();
      if (!_isCurrentRequest(generation, requestedUserId)) return;
      _isInitialized = true;
      _loadStatus = AlarmsLoadStatus.loaded;
      _errorMessage = null;
    } catch (error) {
      if (!_isCurrentRequest(generation, requestedUserId)) return;
      _loadStatus = _isInitialized
          ? AlarmsLoadStatus.loaded
          : AlarmsLoadStatus.error;
      _errorMessage = 'Unable to refresh alarms: $error';
    }

    _notifyIfAlive();
  }

  void _replaceAlarms(List<AlarmModel> result, String requestedUserId) {
    _alarms
      ..clear()
      ..addAll(result.where((alarm) {
        return alarm.userId == requestedUserId &&
            alarm.isValid &&
            !alarm.isDeleted;
      }));

    final currentIds = _alarms.map((alarm) => alarm.id).toSet();
    _unscheduledAlarmIds.removeWhere((id) => !currentIds.contains(id));
    _sortAlarms();
  }

  // ---------------------------------------------------------------------------
  // CREATE
  // ---------------------------------------------------------------------------

  Future<bool> addAlarm(AlarmModel alarm) async {
    if (!_belongsToCurrentUser(alarm)) {
      return _fail('This alarm does not belong to the current user.');
    }

    if (!alarm.isValid || alarm.isDeleted) {
      return _fail('Please provide valid alarm details.');
    }

    if (alarm.status != AlarmStatus.active) {
      return _fail('A new alarm must be active.');
    }

    if (_findAlarm(alarm.id) != null) {
      return _fail('An alarm with this ID already exists.');
    }

    return _performUpdate(alarm.id, () async {
      await dataSource.insertAlarm(alarm);

      try {
        final scheduled = await _trySchedule(alarm);
        _alarms.add(alarm);
        _sortAlarms();

        if (!scheduled) {
          _setSchedulingWarning(alarm.id);
        }
        return true;
      } catch (_) {
        // A real scheduling failure should not leave a misleading active
        // record behind. UnsupportedError is handled by _trySchedule and is
        // deliberately not treated as a failed save.
        try {
          await dataSource.deleteAlarm(
            userId: _userId,
            alarmId: alarm.id,
          );
        } catch (_) {
          // Preserve the original scheduling exception.
        }
        rethrow;
      }
    });
  }

  // ---------------------------------------------------------------------------
  // UPDATE
  // ---------------------------------------------------------------------------

  Future<bool> updateAlarm(AlarmModel updatedAlarm) async {
    if (!_belongsToCurrentUser(updatedAlarm)) {
      return _fail('This alarm does not belong to the current user.');
    }

    if (!updatedAlarm.isValid || updatedAlarm.isDeleted) {
      return _fail('Invalid alarm details.');
    }

    final index = _alarms.indexWhere((alarm) => alarm.id == updatedAlarm.id);
    if (index < 0) return _fail('Alarm not found.');

    final oldAlarm = _alarms[index];

    return _performUpdate(updatedAlarm.id, () async {
      await dataSource.updateAlarm(updatedAlarm);

      try {
        await _tryCancel(
          oldAlarm.id,
          userId: oldAlarm.userId,
        );

        var scheduled = true;
        if (_shouldSchedule(updatedAlarm)) {
          scheduled = await _trySchedule(updatedAlarm);
        }

        _alarms[index] = updatedAlarm;
        if (scheduled) {
          _unscheduledAlarmIds.remove(updatedAlarm.id);
        } else {
          _setSchedulingWarning(updatedAlarm.id);
        }

        _sortAlarms();
        return true;
      } catch (_) {
        // Restore persisted data and best-effort restore the previous
        // platform schedule if this was a genuine scheduling failure.
        try {
          await dataSource.updateAlarm(oldAlarm);
        } catch (_) {
          // Keep the original exception.
        }

        if (_shouldSchedule(oldAlarm)) {
          try {
            await _trySchedule(oldAlarm);
          } catch (_) {
            // Keep the original exception.
          }
        }
        rethrow;
      }
    });
  }

  // ---------------------------------------------------------------------------
  // ENABLE / DISABLE
  // ---------------------------------------------------------------------------

  Future<bool> enableAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);
    if (alarm == null) return _fail('Alarm not found.');
    return updateAlarm(alarm.enable());
  }

  Future<bool> disableAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);
    if (alarm == null) return _fail('Alarm not found.');
    return updateAlarm(alarm.disable());
  }

  // ---------------------------------------------------------------------------
  // DELETE
  // ---------------------------------------------------------------------------

  Future<bool> deleteAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);
    if (alarm == null) return _fail('Alarm not found.');

    return _performUpdate(alarmId, () async {
      await _tryCancel(
        alarmId,
        userId: alarm.userId,
      );
      await dataSource.deleteAlarm(
        userId: alarm.userId,
        alarmId: alarmId,
      );

      _alarms.removeWhere((item) => item.id == alarmId);
      _unscheduledAlarmIds.remove(alarmId);
      return true;
    });
  }

  // ---------------------------------------------------------------------------
  // RINGING / SNOOZE / COMPLETE / CANCEL
  // ---------------------------------------------------------------------------

  Future<bool> markAsRinging(String alarmId) async {
    final alarm = _findAlarm(alarmId);
    if (alarm == null || !alarm.isActive) {
      return _fail('Active alarm not found.');
    }
    return updateAlarm(alarm.startRinging());
  }

  Future<bool> snoozeAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);
    if (alarm == null) return _fail('Alarm not found.');

    if (!alarm.canSnooze) {
      return _fail('This alarm cannot be snoozed.');
    }

    try {
      return await updateAlarm(alarm.snooze());
    } on StateError catch (error) {
      return _fail(error.message.toString());
    }
  }

  Future<bool> completeAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);
    if (alarm == null) return _fail('Alarm not found.');
    return updateAlarm(alarm.complete());
  }

  Future<bool> cancelAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);
    if (alarm == null) return _fail('Alarm not found.');
    return updateAlarm(alarm.cancel());
  }

  // ---------------------------------------------------------------------------
  // SEARCH / FILTERS
  // --------------------------------------------------------------------------------------

  void searchAlarms(String query) {
    final normalized = query.trim();
    if (_searchQuery == normalized) return;
    _searchQuery = normalized;
    _notifyIfAlive();
  }

  void clearSearch() {
    if (_searchQuery.isEmpty) return;
    _searchQuery = '';
    _notifyIfAlive();
  }

  void setFilter(AlarmsFilter filter) {
    if (_selectedFilter == filter) return;
    _selectedFilter = filter;
    _notifyIfAlive();
  }

  void resetFilter() {
    if (_selectedFilter == AlarmsFilter.all && _searchQuery.isEmpty) return;
    _selectedFilter = AlarmsFilter.all;
    _searchQuery = '';
    _notifyIfAlive();
  }

  bool _matchesFilter(AlarmModel alarm) {
    switch (_selectedFilter) {
      case AlarmsFilter.all:
        return true;
      case AlarmsFilter.active:
        return alarm.isActive;
      case AlarmsFilter.disabled:
        return alarm.isDisabled;
      case AlarmsFilter.ringing:
        return alarm.isRinging;
      case AlarmsFilter.snoozed:
        return alarm.isSnoozed;
      case AlarmsFilter.completed:
        return alarm.isCompleted;
      case AlarmsFilter.cancelled:
        return alarm.isCancelled;
    }
  }

  // ---------------------------------------------------------------------------
  // LOOKUP
  // ---------------------------------------------------------------------------

  AlarmModel? getAlarmById(String alarmId) => _findAlarm(alarmId);

  List<AlarmModel> getAlarmsByStatus(AlarmStatus status) {
    return List<AlarmModel>.unmodifiable(
      _alarms.where((alarm) => alarm.status == status),
    );
  }

  bool isAlarmScheduled(String alarmId) {
    final alarm = _findAlarm(alarmId);
    return alarm != null &&
        _shouldSchedule(alarm) &&
        !_unscheduledAlarmIds.contains(alarmId);
  }

  bool isAlarmUpdating(String alarmId) =>
      _updatingAlarmIds.contains(alarmId);

  AlarmModel? get nextUpcomingAlarm {
    final upcoming = _alarms
        .where((alarm) => alarm.isActive)
        .map((alarm) {
      final occurrence = alarm.calculateNextOccurrence();
      return occurrence == null
          ? null
          : (alarm: alarm, occurrence: occurrence);
    })
        .whereType<({AlarmModel alarm, DateTime occurrence})>()
        .toList()
      ..sort((a, b) => a.occurrence.compareTo(b.occurrence));

    return upcoming.isEmpty ? null : upcoming.first.alarm;
  }

  DateTime? get nextAlarmTime =>
      nextUpcomingAlarm?.calculateNextOccurrence();

  // ---------------------------------------------------------------------------
  // USER SWITCHING
  // ---------------------------------------------------------------------------

  Future<void> switchUser(String newUserId) async {
    if (_disposed) return;

    final normalized = newUserId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }
    if (_userId == normalized) return;

    // Invalidate any in-flight loads. Mutations already in progress are
    // allowed to finish against their original user-scoped data source calls.
    _generation++;
    _userId = normalized;

    _alarms.clear();
    _unscheduledAlarmIds.clear();
    _updatingAlarmIds.clear();

    _isInitialized = false;
    _loadStatus = AlarmsLoadStatus.initial;
    _selectedFilter = AlarmsFilter.all;
    _searchQuery = '';
    _errorMessage = null;
    _warningMessage = null;

    _notifyIfAlive();
    await loadAlarms();
  }

  // ---------------------------------------------------------------------------
  // ERROR / WARNING HELPERS
  // ---------------------------------------------------------------------------

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;

    if (_loadStatus == AlarmsLoadStatus.error) {
      _loadStatus = _isInitialized
          ? AlarmsLoadStatus.loaded
          : AlarmsLoadStatus.initial;
    }
    _notifyIfAlive();
  }

  void clearWarning() {
    if (_warningMessage == null) return;
    _warningMessage = null;
    _notifyIfAlive();
  }

  bool _fail(String message) {
    _errorMessage = message;
    _notifyIfAlive();
    return false;
  }

  void _setError(String message) {
    _errorMessage = message;
    _loadStatus = AlarmsLoadStatus.error;
  }

  void _setSchedulingWarning(String alarmId) {
    _unscheduledAlarmIds.add(alarmId);
    _warningMessage =
    'Alarm saved on this device, but automatic ringing is not '
        'available yet because Android alarm scheduling is not connected.';
  }

  // ---------------------------------------------------------------------------
  // SCHEDULING HELPERS
  // ---------------------------------------------------------------------------

  /// Re-register eligible alarms after loading local records. Android may
  /// clear scheduled alarms after reboot, so the service should make this
  /// operation idempotent by using the stable platform alarm ID.
  Future<void> _restorePlatformSchedules() async {
    for (final alarm in List<AlarmModel>.of(_alarms)) {
      if (!_shouldSchedule(alarm)) continue;

      try {
        final scheduled = await _trySchedule(alarm);
        if (!scheduled) {
          _setSchedulingWarning(alarm.id);
        }
      } catch (error) {
        _unscheduledAlarmIds.add(alarm.id);
        _warningMessage =
        'Some alarms could not be restored after loading: $error';
      }
    }
  }

  Future<bool> _trySchedule(AlarmModel alarm) async {
    if (!_shouldSchedule(alarm)) return true;

    try {
      await dataSource.scheduleAlarm(alarm);
      _unscheduledAlarmIds.remove(alarm.id);
      return true;
    } on UnsupportedError {
      // The local record remains saved. The UI can show the warning and
      // avoid claiming that Android will ring automatically.
      _unscheduledAlarmIds.add(alarm.id);
      return false;
    }
  }

  Future<void> _tryCancel(
      String alarmId, {
        required String userId,
      }) async {
    try {
      await dataSource.cancelScheduledAlarm(
        userId: userId,
        alarmId: alarmId,
      );
    } on UnsupportedError {
      // Deleting or editing the local record is still allowed, but a
      // platform schedule may remain until the native bridge is connected.
      _warningMessage =
      'Android alarm cancellation is not connected yet.';
    }
  }

  bool _shouldSchedule(AlarmModel alarm) {
    return !alarm.isDeleted &&
        (alarm.status == AlarmStatus.active ||
            alarm.status == AlarmStatus.snoozed) &&
        alarm.calculateNextOccurrence() != null;
  }

  // ---------------------------------------------------------------------------
  // INTERNAL HELPERS
  // ---------------------------------------------------------------------------

  AlarmModel? _findAlarm(String alarmId) {
    for (final alarm in _alarms) {
      if (alarm.id == alarmId) return alarm;
    }
    return null;
  }

  bool _belongsToCurrentUser(AlarmModel alarm) =>
      alarm.userId == _userId;

  bool _isCurrentRequest(int generation, String requestedUserId) {
    return generation == _generation && requestedUserId == _userId;
  }

  int _compareAlarms(AlarmModel a, AlarmModel b) {
    if (a.isActive != b.isActive) return a.isActive ? -1 : 1;

    final aNext = a.calculateNextOccurrence();
    final bNext = b.calculateNextOccurrence();

    if (aNext == null && bNext == null) {
      return b.updatedAt.compareTo(a.updatedAt);
    }
    if (aNext == null) return 1;
    if (bNext == null) return -1;
    return aNext.compareTo(bNext);
  }

  void _sortAlarms() => _alarms.sort(_compareAlarms);

  Future<bool> _performUpdate(
      String alarmId,
      Future<bool> Function() operation,
      ) async {
    if (_updatingAlarmIds.contains(alarmId)) {
      return _fail('This alarm is already being updated.');
    }

    _updatingAlarmIds.add(alarmId);
    _errorMessage = null;
    _notifyIfAlive();

    try {
      final result = await operation();
      if (result) _errorMessage = null;
      return result;
    } catch (error) {
      _errorMessage = 'Alarm operation failed: $error';
      return false;
    } finally {
      _updatingAlarmIds.remove(alarmId);
      _notifyIfAlive();
    }
  }

  void _notifyIfAlive() {
    if (!_disposed) notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
