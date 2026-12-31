
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/alarm_model.dart';

/// Storage and scheduling contract for the alarm provider.
///
/// Your AlarmService should implement this interface.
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

  final List<AlarmModel> _alarms = [];

  AlarmsLoadStatus _loadStatus = AlarmsLoadStatus.initial;
  AlarmsFilter _selectedFilter = AlarmsFilter.all;

  String _searchQuery = '';
  String? _errorMessage;

  bool _isInitialized = false;
  bool _isUpdating = false;

  int _generation = 0;

  final Set<String> _updatingAlarmIds = {};

  // ---------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------

  String get userId => _userId;

  AlarmsLoadStatus get loadStatus => _loadStatus;

  AlarmsFilter get selectedFilter => _selectedFilter;

  String get searchQuery => _searchQuery;

  String? get errorMessage => _errorMessage;

  bool get isInitialized => _isInitialized;

  bool get isLoading =>
      _loadStatus == AlarmsLoadStatus.loading;

  bool get isRefreshing =>
      _loadStatus == AlarmsLoadStatus.refreshing;

  bool get isUpdating => _isUpdating;

  bool get hasError => _errorMessage != null;

  List<AlarmModel> get alarms =>
      List.unmodifiable(_alarms);

  int get totalAlarms => _alarms.length;

  int get activeCount =>
      _alarms.where((alarm) => alarm.isActive).length;

  int get disabledCount =>
      _alarms.where((alarm) => alarm.isDisabled).length;

  int get ringingCount =>
      _alarms.where((alarm) => alarm.isRinging).length;

  int get snoozedCount =>
      _alarms.where((alarm) => alarm.isSnoozed).length;

  int get completedCount =>
      _alarms.where((alarm) => alarm.isCompleted).length;

  int get cancelledCount =>
      _alarms.where((alarm) => alarm.isCancelled).length;

  int get repeatingCount =>
      _alarms.where((alarm) => alarm.isRepeating).length;

  int get upcomingCount =>
      _alarms.where((alarm) {
        return alarm.isActive &&
            alarm.calculateNextOccurrence() != null;
      }).length;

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
    }).toList();

    result.sort(_compareAlarms);

    return List.unmodifiable(result);
  }

  bool get hasFilteredAlarms => filteredAlarms.isNotEmpty;

  // ---------------------------------------------------------
  // INITIALIZATION
  // ---------------------------------------------------------

  Future<void> initialize() async {
    if (_isInitialized || isLoading) return;

    await loadAlarms();
  }

  // ---------------------------------------------------------
  // LOAD ALARMS
  // ---------------------------------------------------------

  Future<void> loadAlarms() async {
    if (isLoading) return;

    final generation = _generation;
    final requestedUserId = _userId;

    _loadStatus = AlarmsLoadStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await dataSource.getAlarms(
        userId: requestedUserId,
      );

      if (!_isCurrentRequest(generation, requestedUserId)) {
        return;
      }

      _alarms
        ..clear()
        ..addAll(
          result.where(
                (alarm) =>
            alarm.userId == requestedUserId &&
                alarm.isValid &&
                !alarm.isDeleted,
          ),
        );

      _sortAlarms();

      _isInitialized = true;
      _loadStatus = AlarmsLoadStatus.loaded;
      _errorMessage = null;
    } catch (error) {
      if (!_isCurrentRequest(generation, requestedUserId)) {
        return;
      }

      _setError(
        'Unable to load alarms: $error',
      );
    }

    notifyListeners();
  }

  // ---------------------------------------------------------
  // REFRESH
  // ---------------------------------------------------------

  Future<void> refreshAlarms() async {
    if (isLoading || isRefreshing || _isUpdating) return;

    final generation = _generation;
    final requestedUserId = _userId;

    _loadStatus = AlarmsLoadStatus.refreshing;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await dataSource.getAlarms(
        userId: requestedUserId,
      );

      if (!_isCurrentRequest(generation, requestedUserId)) {
        return;
      }

      _alarms
        ..clear()
        ..addAll(
          result.where(
                (alarm) =>
            alarm.userId == requestedUserId &&
                alarm.isValid &&
                !alarm.isDeleted,
          ),
        );

      _sortAlarms();

      _isInitialized = true;
      _loadStatus = AlarmsLoadStatus.loaded;
      _errorMessage = null;
    } catch (error) {
      if (!_isCurrentRequest(generation, requestedUserId)) {
        return;
      }

      _loadStatus = AlarmsLoadStatus.loaded;
      _errorMessage = 'Unable to refresh alarms: $error';
    }

    notifyListeners();
  }

  // ---------------------------------------------------------
  // CREATE ALARM
  // ---------------------------------------------------------

  Future<bool> addAlarm(AlarmModel alarm) async {
    if (!_belongsToCurrentUser(alarm)) {
      return _fail('Invalid alarm user.');
    }

    if (!alarm.isValid) {
      return _fail('Please provide valid alarm details.');
    }

    if (_findAlarm(alarm.id) != null) {
      return _fail('An alarm with this ID already exists.');
    }

    if (alarm.isDeleted ||
        alarm.status == AlarmStatus.cancelled ||
        alarm.status == AlarmStatus.completed ||
        alarm.status == AlarmStatus.disabled) {
      return _fail('A new alarm must be active.');
    }

    return _performUpdate(
      alarm.id,
          () async {
        await dataSource.insertAlarm(alarm);

        try {
          await dataSource.scheduleAlarm(alarm);
        } catch (_) {
          await dataSource.deleteAlarm(
            userId: _userId,
            alarmId: alarm.id,
          );
          rethrow;
        }

        _alarms.add(alarm);
        _sortAlarms();
        return true;
      },
    );
  }

  // ---------------------------------------------------------
  // UPDATE ALARM
  // ---------------------------------------------------------

  Future<bool> updateAlarm(AlarmModel updatedAlarm) async {
    if (!_belongsToCurrentUser(updatedAlarm)) {
      return _fail('Invalid alarm user.');
    }

    if (!updatedAlarm.isValid) {
      return _fail('Invalid alarm details.');
    }

    final index = _alarms.indexWhere(
          (alarm) => alarm.id == updatedAlarm.id,
    );

    if (index == -1) {
      return _fail('Alarm not found.');
    }

    final oldAlarm = _alarms[index];

    return _performUpdate(
      updatedAlarm.id,
          () async {
        await dataSource.updateAlarm(updatedAlarm);

        try {
          await dataSource.cancelScheduledAlarm(
            userId: _userId,
            alarmId: oldAlarm.id,
          );

          if (_shouldSchedule(updatedAlarm)) {
            await dataSource.scheduleAlarm(updatedAlarm);
          }
        } catch (_) {
          // Best-effort restoration of the previous schedule.
          if (_shouldSchedule(oldAlarm)) {
            try {
              await dataSource.scheduleAlarm(oldAlarm);
            } catch (_) {
              // Keep the original error.
            }
          }
          rethrow;
        }

        _alarms[index] = updatedAlarm;
        _sortAlarms();
        return true;
      },
    );
  }

  // ---------------------------------------------------------
  // ENABLE / DISABLE
  // ---------------------------------------------------------

  Future<bool> enableAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);

    if (alarm == null) {
      return _fail('Alarm not found.');
    }

    final updated = alarm.enable();

    return updateAlarm(updated);
  }

  Future<bool> disableAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);

    if (alarm == null) {
      return _fail('Alarm not found.');
    }

    final updated = alarm.disable();

    return updateAlarm(updated);
  }

  // ---------------------------------------------------------
  // DELETE ALARM
  // ---------------------------------------------------------

  Future<bool> deleteAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);

    if (alarm == null) {
      return _fail('Alarm not found.');
    }

    return _performUpdate(
      alarmId,
          () async {
        await dataSource.cancelScheduledAlarm(
          userId: _userId,
          alarmId: alarmId,
        );

        await dataSource.deleteAlarm(
          userId: _userId,
          alarmId: alarmId,
        );

        _alarms.removeWhere(
              (item) => item.id == alarmId,
        );

        return true;
      },
    );
  }

  // ---------------------------------------------------------
  // RINGING
  // ---------------------------------------------------------

  Future<bool> markAsRinging(String alarmId) async {
    final alarm = _findAlarm(alarmId);

    if (alarm == null || !alarm.isActive) {
      return _fail('Active alarm not found.');
    }

    return updateAlarm(alarm.startRinging());
  }

  // ---------------------------------------------------------
  // SNOOZE
  // ---------------------------------------------------------

  Future<bool> snoozeAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);

    if (alarm == null) {
      return _fail('Alarm not found.');
    }

    if (!alarm.canSnooze) {
      return _fail('This alarm cannot be snoozed.');
    }

    final updated = alarm.snooze();

    return updateAlarm(updated);
  }

  // ---------------------------------------------------------
  // COMPLETE
  // ---------------------------------------------------------

  Future<bool> completeAlarm(String alarmId) async {
    final alarm = _findAlarm(alarmId);

    if (alarm == null) {
      return _fail('Alarm not found.');
    }

    return updateAlarm(alarm.complete());
  }

  // ---------------------------------------------------------
  // SEARCH
  // ---------------------------------------------------------

  void searchAlarms(String query) {
    _searchQuery = query.trim();
    notifyListeners();
  }

  void clearSearch() {
    if (_searchQuery.isEmpty) return;

    _searchQuery = '';
    notifyListeners();
  }

  // ---------------------------------------------------------
  // FILTERS
  // ---------------------------------------------------------

  void setFilter(AlarmsFilter filter) {
    if (_selectedFilter == filter) return;

    _selectedFilter = filter;
    notifyListeners();
  }

  void resetFilter() {
    _selectedFilter = AlarmsFilter.all;
    _searchQuery = '';
    notifyListeners();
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

  // ---------------------------------------------------------
  // LOOKUP
  // ---------------------------------------------------------

  AlarmModel? getAlarmById(String alarmId) {
    return _findAlarm(alarmId);
  }

  List<AlarmModel> getAlarmsByStatus(AlarmStatus status) {
    return List.unmodifiable(
      _alarms.where((alarm) => alarm.status == status),
    );
  }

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
      ..sort(
            (a, b) => a.occurrence.compareTo(b.occurrence),
      );

    return upcoming.isEmpty ? null : upcoming.first.alarm;
  }

  DateTime? get nextAlarmTime =>
      nextUpcomingAlarm?.calculateNextOccurrence();

  // ---------------------------------------------------------
  // USER SWITCHING
  // ---------------------------------------------------------

  Future<void> switchUser(String newUserId) async {
    final normalized = newUserId.trim();

    if (normalized.isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }

    if (_userId == normalized) return;

    // Invalidates pending asynchronous requests.
    _generation++;

    _userId = normalized;
    _alarms.clear();
    _updatingAlarmIds.clear();

    _isInitialized = false;
    _isUpdating = false;
    _loadStatus = AlarmsLoadStatus.initial;
    _selectedFilter = AlarmsFilter.all;
    _searchQuery = '';
    _errorMessage = null;

    notifyListeners();

    await loadAlarms();
  }

  // ---------------------------------------------------------
  // ERROR HANDLING
  // ---------------------------------------------------------

  void clearError() {
    if (_errorMessage == null) return;

    _errorMessage = null;

    if (_loadStatus == AlarmsLoadStatus.error) {
      _loadStatus = _isInitialized
          ? AlarmsLoadStatus.loaded
          : AlarmsLoadStatus.initial;
    }

    notifyListeners();
  }

  void _setError(String message) {
    _errorMessage = message;
    _loadStatus = AlarmsLoadStatus.error;
  }

  bool _fail(String message) {
    _errorMessage = message;
    notifyListeners();
    return false;
  }

  // ---------------------------------------------------------
  // INTERNAL HELPERS
  // ---------------------------------------------------------

  AlarmModel? _findAlarm(String alarmId) {
    try {
      return _alarms.firstWhere(
            (alarm) => alarm.id == alarmId,
      );
    } catch (_) {
      return null;
    }
  }

  bool _belongsToCurrentUser(AlarmModel alarm) {
    return alarm.userId == _userId;
  }

  bool _isCurrentRequest(
      int generation,
      String requestedUserId,
      ) {
    return generation == _generation &&
        requestedUserId == _userId;
  }

  bool _shouldSchedule(AlarmModel alarm) {
    return !alarm.isDeleted &&
        (alarm.status == AlarmStatus.active ||
            alarm.status == AlarmStatus.snoozed) &&
        alarm.calculateNextOccurrence() != null;
  }

  int _compareAlarms(AlarmModel a, AlarmModel b) {
    // Active alarms appear first.
    if (a.isActive != b.isActive) {
      return a.isActive ? -1 : 1;
    }

    final aNext = a.calculateNextOccurrence();
    final bNext = b.calculateNextOccurrence();

    // Both alarms have no upcoming occurrence.
    if (aNext == null && bNext == null) {
      return 0;
    }

    // Alarms without upcoming occurrences appear last.
    if (aNext == null) return 1;
    if (bNext == null) return -1;

    // Sort by next scheduled occurrence.
    return aNext.compareTo(bNext);
  }

  void _sortAlarms() {
    _alarms.sort(_compareAlarms);
  }

  Future<bool> _performUpdate(
      String alarmId,
      Future<bool> Function() operation,
      ) async {
    if (_updatingAlarmIds.contains(alarmId)) {
      return _fail('This alarm is already being updated.');
    }

    _updatingAlarmIds.add(alarmId);
    _isUpdating = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await operation();

      if (result) {
        _errorMessage = null;
      }

      return result;
    } catch (error) {
      _errorMessage = 'Alarm operation failed: $error';
      return false;
    } finally {
      _updatingAlarmIds.remove(alarmId);
      _isUpdating = _updatingAlarmIds.isNotEmpty;
      notifyListeners();
    }
  }

  bool isAlarmUpdating(String alarmId) {
    return _updatingAlarmIds.contains(alarmId);
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }
}
