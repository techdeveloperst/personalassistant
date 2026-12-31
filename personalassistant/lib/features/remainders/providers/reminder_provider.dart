
import 'package:flutter/foundation.dart';

import '../models/reminder_model.dart';

/// Storage and notification-scheduling contract.
///
/// [RemindersService] implements this contract using the shared local Drift
/// database and the dedicated native reminder scheduler. Keep the provider
/// dependent on this interface to avoid a circular import and preserve the
/// screens' existing API.
abstract class ReminderDataSource {
  Future<List<ReminderModel>> getReminders({
    required String userId,
  });

  Future<void> insertReminder(ReminderModel reminder);

  Future<void> updateReminder(ReminderModel reminder);

  Future<void> deleteReminder({
    required String userId,
    required String reminderId,
  });

  Future<void> scheduleReminder(ReminderModel reminder);

  Future<void> cancelScheduledReminder({
    required String userId,
    required String reminderId,
  });
}

enum RemindersLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

enum RemindersFilter {
  all,
  active,
  upcoming,
  overdue,
  today,
  completed,
  snoozed,
  cancelled,
  expired,
  personal,
  work,
  study,
  health,
  shopping,
  finance,
  birthday,
  appointment,
  medication,
  other,
  lowPriority,
  normalPriority,
  highPriority,
  urgentPriority,
  repeating,
}

/// Local-first state manager for Kutty reminders.
///
/// Important behaviour:
/// - All reads and writes are scoped to the current local user.
/// - A reminder is persisted before scheduling is attempted.
/// - A scheduler failure does not discard the user's saved reminder.
/// - Scheduling failures are exposed through [warningMessage]; they are not
///   represented as successful Android notification scheduling.
/// - After successful scheduling, the provider refreshes the saved platform
///   notification ID from the service so later edits and deletes can cancel it.
/// - Concurrent changes to the same reminder are guarded.
/// - In-flight loads cannot overwrite state after a user switch.
class RemindersProvider extends ChangeNotifier {
  RemindersProvider({
    required this.dataSource,
    required String userId,
  }) : _userId = userId.trim() {
    if (_userId.isEmpty) {
      throw ArgumentError.value(
        userId,
        'userId',
        'User ID cannot be empty.',
      );
    }
  }

  final ReminderDataSource dataSource;

  String _userId;
  List<ReminderModel> _reminders = <ReminderModel>[];

  RemindersLoadStatus _loadStatus = RemindersLoadStatus.initial;
  RemindersFilter _selectedFilter = RemindersFilter.all;
  String _searchQuery = '';

  String? _errorMessage;
  String? _warningMessage;

  bool _isInitialized = false;
  bool _isDisposed = false;

  int _loadGeneration = 0;
  final Set<String> _updatingReminderIds = <String>{};

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  String get userId => _userId;

  RemindersLoadStatus get loadStatus => _loadStatus;

  RemindersFilter get selectedFilter => _selectedFilter;

  String get searchQuery => _searchQuery;

  String? get errorMessage => _errorMessage;

  String? get warningMessage => _warningMessage;

  bool get isInitialized => _isInitialized;

  bool get isLoading => _loadStatus == RemindersLoadStatus.loading;

  bool get isRefreshing => _loadStatus == RemindersLoadStatus.refreshing;

  bool get isUpdating => _updatingReminderIds.isNotEmpty;

  bool get hasError => _errorMessage != null;

  bool get hasWarning => _warningMessage != null;

  bool get hasReminders => _reminders.isNotEmpty;

  bool get hasActiveReminders => activeCount > 0;

  bool get hasUpcomingReminders => upcomingCount > 0;

  bool get hasOverdueReminders => overdueCount > 0;

  bool get hasCompletedReminders => completedCount > 0;

  bool get hasSnoozedReminders => snoozedCount > 0;

  bool get hasSearchQuery => _searchQuery.trim().isNotEmpty;

  List<ReminderModel> get reminders =>
      List<ReminderModel>.unmodifiable(_reminders);

  int get totalReminders => _reminders.length;

  int get activeCount => _count(ReminderStatus.active);

  int get completedCount => _count(ReminderStatus.completed);

  int get snoozedCount => _count(ReminderStatus.snoozed);

  int get cancelledCount => _count(ReminderStatus.cancelled);

  int get expiredCount => _count(ReminderStatus.expired);

  int get repeatingCount => _reminders
      .where((reminder) => !reminder.isDeleted && reminder.isRepeating)
      .length;

  int get overdueCount =>
      _reminders.where((reminder) => reminder.isOverdue).length;

  int get todayCount =>
      _reminders.where((reminder) => reminder.isDueToday).length;

  int get upcomingCount => _reminders.where(_isUpcoming).length;

  int _count(ReminderStatus status) {
    return _reminders
        .where((reminder) =>
    reminder.status == status && !reminder.isDeleted)
        .length;
  }

  bool isReminderUpdating(String reminderId) =>
      _updatingReminderIds.contains(reminderId) ||
          _updatingReminderIds.contains('__collection__');

  // ---------------------------------------------------------------------------
  // FILTERED REMINDERS
  // ---------------------------------------------------------------------------

  List<ReminderModel> get filteredReminders {
    Iterable<ReminderModel> result =
    _reminders.where((reminder) => !reminder.isDeleted);

    switch (_selectedFilter) {
      case RemindersFilter.all:
        break;
      case RemindersFilter.active:
        result = result.where((r) => r.status == ReminderStatus.active);
        break;
      case RemindersFilter.upcoming:
        result = result.where(_isUpcoming);
        break;
      case RemindersFilter.overdue:
        result = result.where((r) => r.isOverdue);
        break;
      case RemindersFilter.today:
        result = result.where((r) => r.isDueToday);
        break;
      case RemindersFilter.completed:
        result = result.where((r) => r.status == ReminderStatus.completed);
        break;
      case RemindersFilter.snoozed:
        result = result.where((r) => r.status == ReminderStatus.snoozed);
        break;
      case RemindersFilter.cancelled:
        result = result.where((r) => r.status == ReminderStatus.cancelled);
        break;
      case RemindersFilter.expired:
        result = result.where((r) => r.status == ReminderStatus.expired);
        break;
      case RemindersFilter.personal:
        result = result.where((r) => r.category == ReminderCategory.personal);
        break;
      case RemindersFilter.work:
        result = result.where((r) => r.category == ReminderCategory.work);
        break;
      case RemindersFilter.study:
        result = result.where((r) => r.category == ReminderCategory.study);
        break;
      case RemindersFilter.health:
        result = result.where((r) => r.category == ReminderCategory.health);
        break;
      case RemindersFilter.shopping:
        result = result.where((r) => r.category == ReminderCategory.shopping);
        break;
      case RemindersFilter.finance:
        result = result.where((r) => r.category == ReminderCategory.finance);
        break;
      case RemindersFilter.birthday:
        result = result.where((r) => r.category == ReminderCategory.birthday);
        break;
      case RemindersFilter.appointment:
        result =
            result.where((r) => r.category == ReminderCategory.appointment);
        break;
      case RemindersFilter.medication:
        result = result.where((r) => r.category == ReminderCategory.medication);
        break;
      case RemindersFilter.other:
        result = result.where((r) => r.category == ReminderCategory.other);
        break;
      case RemindersFilter.lowPriority:
        result = result.where((r) => r.priority == ReminderPriority.low);
        break;
      case RemindersFilter.normalPriority:
        result = result.where((r) => r.priority == ReminderPriority.normal);
        break;
      case RemindersFilter.highPriority:
        result = result.where((r) => r.priority == ReminderPriority.high);
        break;
      case RemindersFilter.urgentPriority:
        result = result.where((r) => r.priority == ReminderPriority.urgent);
        break;
      case RemindersFilter.repeating:
        result = result.where((r) => r.isRepeating);
        break;
    }

    final query = _searchQuery.trim().toLowerCase();
    if (query.isNotEmpty) {
      result = result.where((reminder) {
        return reminder.title.toLowerCase().contains(query) ||
            reminder.description.toLowerCase().contains(query) ||
            reminder.category.name.toLowerCase().contains(query) ||
            reminder.tags.any((tag) => tag.toLowerCase().contains(query)) ||
            (reminder.location?.toLowerCase().contains(query) ?? false);
      });
    }

    final sorted = result.toList()
      ..sort((a, b) {
        if (a.isOverdue != b.isOverdue) {
          return a.isOverdue ? -1 : 1;
        }

        final priorityComparison =
        b.priority.index.compareTo(a.priority.index);
        if (priorityComparison != 0) return priorityComparison;

        final aTime = _effectiveTime(a);
        final bTime = _effectiveTime(b);
        return aTime.compareTo(bTime);
      });

    return List<ReminderModel>.unmodifiable(sorted);
  }

  bool get hasFilteredReminders => filteredReminders.isNotEmpty;

  int get filteredRemindersCount => filteredReminders.length;

  bool _isUpcoming(ReminderModel reminder) {
    if (reminder.isDeleted ||
        reminder.status == ReminderStatus.completed ||
        reminder.status == ReminderStatus.cancelled ||
        reminder.status == ReminderStatus.expired) {
      return false;
    }

    final nextTime = _effectiveTime(reminder);
    return nextTime.isAfter(DateTime.now());
  }

  DateTime _effectiveTime(ReminderModel reminder) {
    if (reminder.isSnoozed && reminder.nextOccurrenceAt != null) {
      return reminder.nextOccurrenceAt!;
    }
    return reminder.nextOccurrenceAt ?? reminder.scheduledAt;
  }

  // ---------------------------------------------------------------------------
  // UPCOMING / NEXT REMINDER
  // ---------------------------------------------------------------------------

  ReminderModel? get nextUpcomingReminder {
    final candidates = _reminders.where(_isUpcoming).toList()
      ..sort((a, b) => _effectiveTime(a).compareTo(_effectiveTime(b)));

    return candidates.isEmpty ? null : candidates.first;
  }

  DateTime? get nextReminderTime {
    final reminder = nextUpcomingReminder;
    return reminder == null ? null : _effectiveTime(reminder);
  }

  // ---------------------------------------------------------------------------
  // INITIALIZATION / LOAD / REFRESH
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    if (_isInitialized && _loadStatus == RemindersLoadStatus.loaded) return;
    await loadReminders();
  }

  Future<void> loadReminders() async {
    final generation = ++_loadGeneration;
    _loadStatus = RemindersLoadStatus.loading;
    _errorMessage = null;
    _warningMessage = null;
    _notify();

    try {
      final loaded = await dataSource.getReminders(userId: _userId);
      if (!_isCurrentGeneration(generation)) return;

      _reminders = _sanitizeLoadedReminders(loaded);
      _isInitialized = true;
      _loadStatus = RemindersLoadStatus.loaded;
      _errorMessage = null;
      _notify();
    } catch (error) {
      if (!_isCurrentGeneration(generation)) return;
      _loadStatus = RemindersLoadStatus.error;
      _errorMessage = 'Unable to load reminders: ${_friendlyError(error)}';
      _notify();
    }
  }

  Future<void> refreshReminders() async {
    final generation = ++_loadGeneration;
    _loadStatus = RemindersLoadStatus.refreshing;
    _errorMessage = null;
    _warningMessage = null;
    _notify();

    try {
      final loaded = await dataSource.getReminders(userId: _userId);
      if (!_isCurrentGeneration(generation)) return;

      _reminders = _sanitizeLoadedReminders(loaded);
      _isInitialized = true;
      _loadStatus = RemindersLoadStatus.loaded;
      _errorMessage = null;
      _notify();
    } catch (error) {
      if (!_isCurrentGeneration(generation)) return;
      _loadStatus = _isInitialized
          ? RemindersLoadStatus.loaded
          : RemindersLoadStatus.error;
      _errorMessage = 'Unable to refresh reminders: ${_friendlyError(error)}';
      _notify();
    }
  }

  List<ReminderModel> _sanitizeLoadedReminders(
      List<ReminderModel> loaded,
      ) {
    final seenIds = <String>{};
    return loaded
        .where((reminder) =>
    reminder.userId == _userId &&
        reminder.isValid &&
        seenIds.add(reminder.id))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // ADD
  // ---------------------------------------------------------------------------

  Future<bool> addReminder(ReminderModel reminder) async {
    if (reminder.userId != _userId) {
      return _setError('Cannot add a reminder belonging to another user.');
    }
    if (!reminder.isValid) {
      return _setError('Please provide valid reminder details.');
    }
    if (_reminders.any((item) => item.id == reminder.id)) {
      return _setError('A reminder with this ID already exists.');
    }
    if (isUpdating) return false;

    final operationUserId = _userId;
    final operationGeneration = _loadGeneration;
    try {
      await dataSource.insertReminder(reminder);
      if (!_isCurrentGeneration(operationGeneration) ||
          operationUserId != _userId) {
        return false;
      }

      _reminders.add(reminder);
      _clearError();
      _notify();

      await _trySchedule(reminder, expectedUserId: operationUserId);
      return !_isDisposed && operationUserId == _userId;
    } catch (error) {
      if (!_isDisposed &&
          operationUserId == _userId &&
          operationGeneration == _loadGeneration) {
        _reminders.removeWhere((item) => item.id == reminder.id);
        return _setError(
          'Unable to create reminder: ${_friendlyError(error)}',
        );
      }
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // UPDATE
  // ---------------------------------------------------------------------------

  Future<bool> updateReminder(ReminderModel updatedReminder) async {
    if (updatedReminder.userId != _userId) {
      return _setError('Cannot update another user\'s reminder.');
    }
    if (!updatedReminder.isValid) {
      return _setError('Invalid reminder details. Please check the fields.');
    }

    final index =
    _reminders.indexWhere((item) => item.id == updatedReminder.id);
    if (index < 0) return _setError('Reminder not found.');

    final previousReminder = _reminders[index];
    if (previousReminder.userId != _userId) {
      return _setError('This reminder does not belong to the current user.');
    }

    final operationUserId = _userId;
    return _performReminderUpdate(updatedReminder.id, () async {
      await dataSource.updateReminder(updatedReminder);

      if (_isDisposed || operationUserId != _userId) return;

      final currentIndex =
      _reminders.indexWhere((item) => item.id == updatedReminder.id);
      if (currentIndex >= 0) {
        _reminders[currentIndex] = updatedReminder;
      }

      await _tryReschedule(
        previousReminder,
        updatedReminder,
        operationUserId: operationUserId,
      );
    });
  }

  Future<void> _tryReschedule(
      ReminderModel previous,
      ReminderModel updated, {
        required String operationUserId,
      }) async {
    // A null platform ID means there is no known scheduled platform
    // notification to cancel. This avoids claiming cancellation occurred.
    if (previous.platformNotificationId != null) {
      try {
        await dataSource.cancelScheduledReminder(
          userId: operationUserId,
          reminderId: previous.id,
        );
      } catch (error) {
        if (!_isDisposed && operationUserId == _userId) {
          _setWarning(
            'Reminder details were saved, but the previous notification '
                'could not be cancelled: ${_friendlyError(error)}',
          );
        }
      }
    }

    if (!_isDisposed &&
        operationUserId == _userId &&
        updated.notificationEnabled &&
        updated.isActive) {
      await _trySchedule(updated, expectedUserId: operationUserId);
    }
  }

  Future<void> _trySchedule(
      ReminderModel reminder, {
        required String expectedUserId,
      }) async {
    if (reminder.userId != expectedUserId ||
        !reminder.notificationEnabled ||
        !reminder.isActive) {
      return;
    }

    final generation = _loadGeneration;

    try {
      await dataSource.scheduleReminder(reminder);
    } catch (error) {
      if (!_isDisposed && expectedUserId == _userId) {
        _setWarning(
          'Reminder saved, but Android notification scheduling is not '
              'available: ${_friendlyError(error)}',
        );
      }
      return;
    }

    // RemindersService persists the native platform notification ID after
    // scheduling. Reload this user's records so the provider also holds that
    // ID; otherwise later edits/deletions could fail to cancel the native
    // notification because the in-memory model still contains a null ID.
    if (!_isCurrentGeneration(generation) || expectedUserId != _userId) {
      return;
    }

    try {
      final refreshed = await dataSource.getReminders(
        userId: expectedUserId,
      );

      if (!_isCurrentGeneration(generation) || expectedUserId != _userId) {
        return;
      }

      final latest = refreshed.where(
            (item) =>
        item.id == reminder.id &&
            item.userId == expectedUserId &&
            item.isValid &&
            !item.isDeleted,
      );

      if (latest.isNotEmpty) {
        final index = _reminders.indexWhere(
              (item) =>
          item.id == reminder.id && item.userId == expectedUserId,
        );

        if (index >= 0) {
          _reminders[index] = latest.first;
          _notify();
        }
      }
    } catch (error) {
      if (!_isDisposed && expectedUserId == _userId) {
        _setWarning(
          'Reminder was scheduled, but its latest notification details '
              'could not be refreshed: ${_friendlyError(error)}',
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // ENABLE / DISABLE
  // ---------------------------------------------------------------------------

  Future<bool> enableReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);
    if (reminder == null || reminder.isDeleted || reminder.isActive) {
      return false;
    }

    return updateReminder(
      reminder.copyWith(
        status: ReminderStatus.active,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<bool> disableReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);
    if (reminder == null || reminder.isDeleted || !reminder.isActive) {
      return false;
    }

    return updateReminder(
      reminder.copyWith(
        status: ReminderStatus.cancelled,
        updatedAt: DateTime.now(),
        clearNextOccurrenceAt: true,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // COMPLETE / CANCEL / REACTIVATE
  // ---------------------------------------------------------------------------

  Future<bool> completeReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);
    if (reminder == null ||
        reminder.isDeleted ||
        reminder.status == ReminderStatus.completed) {
      return false;
    }
    return updateReminder(reminder.complete());
  }

  Future<bool> cancelReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);
    if (reminder == null ||
        reminder.isDeleted ||
        reminder.status == ReminderStatus.cancelled) {
      return false;
    }
    return updateReminder(reminder.cancel());
  }

  Future<bool> reactivateReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);
    if (reminder == null ||
        reminder.isDeleted ||
        reminder.status == ReminderStatus.active) {
      return false;
    }
    return updateReminder(reminder.reactivate());
  }

  // ---------------------------------------------------------------------------
  // SNOOZE
  // ---------------------------------------------------------------------------

  Future<bool> snoozeReminder(
      String reminderId, {
        int? durationMinutes,
      }) async {
    final reminder = getReminderById(reminderId);
    if (reminder == null ||
        reminder.isDeleted ||
        !reminder.snoozeEnabled ||
        !reminder.canSnooze) {
      return false;
    }

    final duration = durationMinutes ?? reminder.snoozeDurationMinutes;
    if (duration < 1 || duration > 1440) {
      return _setError('Snooze duration must be between 1 and 1440 minutes.');
    }

    final now = DateTime.now();
    final snoozed = reminder.copyWith(
      status: ReminderStatus.snoozed,
      snoozeDurationMinutes: duration,
      currentSnoozeCount: reminder.currentSnoozeCount + 1,
      nextOccurrenceAt: now.add(Duration(minutes: duration)),
      updatedAt: now,
    );

    return updateReminder(snoozed);
  }

  // ---------------------------------------------------------------------------
  // TRIGGER / RECURRENCE
  // ---------------------------------------------------------------------------

  Future<bool> markReminderTriggered(String reminderId) async {
    final reminder = getReminderById(reminderId);
    if (reminder == null || reminder.isDeleted) return false;

    final now = DateTime.now();
    return updateReminder(
      reminder.copyWith(
        lastTriggeredAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<bool> updateNextOccurrence(String reminderId) async {
    final reminder = getReminderById(reminderId);
    if (reminder == null || reminder.isDeleted) return false;

    final nextOccurrence = reminder.calculateNextOccurrence();
    if (nextOccurrence == null) {
      if (reminder.isRepeating) {
        return completeReminder(reminderId);
      }
      return false;
    }

    return updateReminder(
      reminder.copyWith(
        status: ReminderStatus.active,
        nextOccurrenceAt: nextOccurrence,
        currentSnoozeCount: 0,
        updatedAt: DateTime.now(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // DELETE
  // ---------------------------------------------------------------------------

  Future<bool> deleteReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);
    if (reminder == null) return false;

    final operationUserId = _userId;
    return _performReminderUpdate(reminderId, () async {
      if (reminder.platformNotificationId != null) {
        try {
          await dataSource.cancelScheduledReminder(
            userId: operationUserId,
            reminderId: reminderId,
          );
        } catch (error) {
          if (!_isDisposed && operationUserId == _userId) {
            _setWarning(
              'Reminder will be deleted locally, but its platform notification '
                  'could not be cancelled: ${_friendlyError(error)}',
            );
          }
        }
      }

      await dataSource.deleteReminder(
        userId: operationUserId,
        reminderId: reminderId,
      );

      if (!_isDisposed && operationUserId == _userId) {
        _reminders.removeWhere(
              (item) => item.id == reminderId && item.userId == operationUserId,
        );
      }
    });
  }

  // ---------------------------------------------------------------------------
  // SEARCH / FILTER
  // ---------------------------------------------------------------------------

  void searchReminders(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _notify();
  }

  void clearSearch() {
    if (_searchQuery.isEmpty) return;
    _searchQuery = '';
    _notify();
  }

  void setFilter(RemindersFilter filter) {
    if (_selectedFilter == filter) return;
    _selectedFilter = filter;
    _notify();
  }

  void resetFilter() {
    if (_selectedFilter == RemindersFilter.all && _searchQuery.isEmpty) return;
    _selectedFilter = RemindersFilter.all;
    _searchQuery = '';
    _notify();
  }

  // ---------------------------------------------------------------------------
  // LOOKUPS
  // ---------------------------------------------------------------------------

  ReminderModel? getReminderById(String reminderId) {
    for (final reminder in _reminders) {
      if (reminder.id == reminderId && reminder.userId == _userId) {
        return reminder;
      }
    }
    return null;
  }

  List<ReminderModel> getRemindersByCategory(ReminderCategory category) {
    return List<ReminderModel>.unmodifiable(
      _reminders.where(
            (reminder) =>
        reminder.category == category &&
            !reminder.isDeleted &&
            reminder.userId == _userId,
      ),
    );
  }

  List<ReminderModel> getRemindersByStatus(ReminderStatus status) {
    return List<ReminderModel>.unmodifiable(
      _reminders.where(
            (reminder) =>
        reminder.status == status &&
            !reminder.isDeleted &&
            reminder.userId == _userId,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // USER SWITCH
  // ---------------------------------------------------------------------------

  Future<void> switchUser(String newUserId) async {
    final normalizedUserId = newUserId.trim();
    if (normalizedUserId.isEmpty) {
      throw ArgumentError.value(
        newUserId,
        'newUserId',
        'User ID cannot be empty.',
      );
    }
    if (_userId == normalizedUserId) return;

    _loadGeneration++;
    _userId = normalizedUserId;
    _reminders = <ReminderModel>[];
    _searchQuery = '';
    _selectedFilter = RemindersFilter.all;
    _isInitialized = false;
    _loadStatus = RemindersLoadStatus.initial;
    _errorMessage = null;
    _warningMessage = null;
    _updatingReminderIds.clear();
    _notify();

    await loadReminders();
  }

  // ---------------------------------------------------------------------------
  // ERROR / WARNING MANAGEMENT
  // ---------------------------------------------------------------------------

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    if (_loadStatus == RemindersLoadStatus.error) {
      _loadStatus = RemindersLoadStatus.initial;
    }
    _notify();
  }

  void clearWarning() {
    if (_warningMessage == null) return;
    _warningMessage = null;
    _notify();
  }

  bool _setError(String message) {
    if (_isDisposed) return false;
    _errorMessage = message;
    _notify();
    return false;
  }

  void _setWarning(String message) {
    if (_isDisposed) return;
    _warningMessage = message;
    _notify();
  }

  void _clearError() {
    _errorMessage = null;
  }

  String _friendlyError(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '').trim();
    return message.isEmpty ? 'Something went wrong. Please try again.' : message;
  }

  // ---------------------------------------------------------------------------
  // UPDATE GUARD
  // ---------------------------------------------------------------------------

  Future<bool> _performReminderUpdate(
      String reminderId,
      Future<void> Function() operation,
      ) async {
    if (_updatingReminderIds.contains(reminderId) ||
        _updatingReminderIds.contains('__collection__')) {
      return false;
    }

    final operationUserId = _userId;
    final operationGeneration = _loadGeneration;

    _updatingReminderIds.add(reminderId);
    _clearError();
    _notify();

    try {
      await operation();
      if (!_isCurrentGeneration(operationGeneration) ||
          operationUserId != _userId) {
        return false;
      }
      _clearError();
      _notify();
      return true;
    } catch (error) {
      if (!_isCurrentGeneration(operationGeneration) ||
          operationUserId != _userId) {
        return false;
      }
      return _setError('Unable to update reminder: ${_friendlyError(error)}');
    } finally {
      _updatingReminderIds.remove(reminderId);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // INTERNAL STATE
  // ---------------------------------------------------------------------------

  bool _isCurrentGeneration(int generation) =>
      !_isDisposed && generation == _loadGeneration;

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // RESET / DISPOSE
  // ---------------------------------------------------------------------------

  void reset() {
    _loadGeneration++;
    _reminders = <ReminderModel>[];
    _searchQuery = '';
    _selectedFilter = RemindersFilter.all;
    _errorMessage = null;
    _warningMessage = null;
    _isInitialized = false;
    _loadStatus = RemindersLoadStatus.initial;
    _updatingReminderIds.clear();
    _notify();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    _updatingReminderIds.clear();
    super.dispose();
  }
}


