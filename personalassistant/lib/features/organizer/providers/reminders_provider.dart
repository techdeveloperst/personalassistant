import 'package:flutter/foundation.dart';

import '../models/reminder_model.dart';

/// Storage and notification scheduling contract.
///
/// Implement this interface using the existing local database
/// and notification service.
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

/// Reminder loading states.
enum RemindersLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

/// Reminder list filters.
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

/// Manages reminders for the currently authenticated local user.
class RemindersProvider extends ChangeNotifier {
  RemindersProvider({
    required this.dataSource,
    required String userId,
  }) : _userId = userId.trim() {
    if (_userId.isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }
  }

  final ReminderDataSource dataSource;

  String _userId;

  List<ReminderModel> _reminders = [];

  RemindersLoadStatus _loadStatus = RemindersLoadStatus.initial;

  RemindersFilter _selectedFilter = RemindersFilter.all;

  String _searchQuery = '';

  String? _errorMessage;

  bool _isInitialized = false;

  final Set<String> _updatingReminderIds = {};

  int _loadGeneration = 0;

  bool _isDisposed = false;

  // ------------------------------------------------------------
  // GETTERS
  // ------------------------------------------------------------

  String get userId => _userId;

  RemindersLoadStatus get loadStatus => _loadStatus;

  RemindersFilter get selectedFilter => _selectedFilter;

  String get searchQuery => _searchQuery;

  String? get errorMessage => _errorMessage;

  bool get isInitialized => _isInitialized;

  bool get isLoading => _loadStatus == RemindersLoadStatus.loading;

  bool get isRefreshing => _loadStatus == RemindersLoadStatus.refreshing;

  bool get isUpdating => _updatingReminderIds.isNotEmpty;

  bool get hasError => _errorMessage != null;

  List<ReminderModel> get reminders => List.unmodifiable(_reminders);

  int get totalReminders => _reminders.length;

  int get activeCount => _count(ReminderStatus.active);

  int get completedCount => _count(ReminderStatus.completed);

  int get snoozedCount => _count(ReminderStatus.snoozed);

  int get cancelledCount => _count(ReminderStatus.cancelled);

  int get expiredCount => _count(ReminderStatus.expired);

  int get repeatingCount =>
      _reminders.where((reminder) => reminder.isRepeating).length;

  int get overdueCount =>
      _reminders.where((reminder) => reminder.isOverdue).length;

  int get todayCount =>
      _reminders.where((reminder) => reminder.isDueToday).length;

  int get upcomingCount => _reminders.where(_isUpcoming).length;

  bool get hasReminders => _reminders.isNotEmpty;

  bool get hasActiveReminders => activeCount > 0;

  bool get hasUpcomingReminders => upcomingCount > 0;

  bool get hasOverdueReminders => overdueCount > 0;

  bool get hasCompletedReminders => completedCount > 0;

  bool get hasSnoozedReminders => snoozedCount > 0;

  bool get hasSearchQuery => _searchQuery.trim().isNotEmpty;

  int _count(ReminderStatus status) {
    return _reminders.where((reminder) {
      return reminder.status == status && !reminder.isDeleted;
    }).length;
  }

  /// Returns true when a reminder is active and its next occurrence
  /// is strictly in the future. Deleted and inactive reminders are excluded.
  bool _isUpcoming(ReminderModel reminder) {
    if (reminder.isDeleted || !reminder.isActive) {
      return false;
    }

    final nextTime =
        reminder.nextOccurrenceAt ?? reminder.scheduledAt;

    return nextTime.isAfter(DateTime.now());
  }

  // ------------------------------------------------------------
  // FILTERED REMINDERS
  // ------------------------------------------------------------

  List<ReminderModel> get filteredReminders {
    Iterable<ReminderModel> result = _reminders.where(
          (reminder) => !reminder.isDeleted,
    );

    switch (_selectedFilter) {
      case RemindersFilter.all:
        break;

      case RemindersFilter.active:
        result = result.where(
              (reminder) => reminder.status == ReminderStatus.active,
        );
        break;

      case RemindersFilter.upcoming:
        result = result.where(_isUpcoming);
        break;

      case RemindersFilter.overdue:
        result = result.where(
              (reminder) => reminder.isOverdue,
        );
        break;

      case RemindersFilter.today:
        result = result.where(
              (reminder) => reminder.isDueToday,
        );
        break;

      case RemindersFilter.completed:
        result = result.where(
              (reminder) => reminder.status == ReminderStatus.completed,
        );
        break;

      case RemindersFilter.snoozed:
        result = result.where(
              (reminder) => reminder.status == ReminderStatus.snoozed,
        );
        break;

      case RemindersFilter.cancelled:
        result = result.where(
              (reminder) => reminder.status == ReminderStatus.cancelled,
        );
        break;

      case RemindersFilter.expired:
        result = result.where(
              (reminder) => reminder.status == ReminderStatus.expired,
        );
        break;

      case RemindersFilter.personal:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.personal,
        );
        break;

      case RemindersFilter.work:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.work,
        );
        break;

      case RemindersFilter.study:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.study,
        );
        break;

      case RemindersFilter.health:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.health,
        );
        break;

      case RemindersFilter.shopping:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.shopping,
        );
        break;

      case RemindersFilter.finance:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.finance,
        );
        break;

      case RemindersFilter.birthday:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.birthday,
        );
        break;

      case RemindersFilter.appointment:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.appointment,
        );
        break;

      case RemindersFilter.medication:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.medication,
        );
        break;

      case RemindersFilter.other:
        result = result.where(
              (reminder) => reminder.category == ReminderCategory.other,
        );
        break;

      case RemindersFilter.lowPriority:
        result = result.where(
              (reminder) => reminder.priority == ReminderPriority.low,
        );
        break;

      case RemindersFilter.normalPriority:
        result = result.where(
              (reminder) => reminder.priority == ReminderPriority.normal,
        );
        break;

      case RemindersFilter.highPriority:
        result = result.where(
              (reminder) => reminder.priority == ReminderPriority.high,
        );
        break;

      case RemindersFilter.urgentPriority:
        result = result.where(
              (reminder) => reminder.priority == ReminderPriority.urgent,
        );
        break;

      case RemindersFilter.repeating:
        result = result.where(
              (reminder) => reminder.isRepeating,
        );
        break;
    }

    final query = _searchQuery.trim().toLowerCase();

    if (query.isNotEmpty) {
      result = result.where((reminder) {
        final title = reminder.title.toLowerCase();
        final description = reminder.description.toLowerCase();
        final category = reminder.category.name.toLowerCase();
        final tags = reminder.tags.any(
              (tag) => tag.toLowerCase().contains(query),
        );

        return title.contains(query) ||
            description.contains(query) ||
            category.contains(query) ||
            tags;
      });
    }

    final sorted = result.toList();

    sorted.sort((a, b) {
      // Overdue reminders first.
      if (a.isOverdue != b.isOverdue) {
        return a.isOverdue ? -1 : 1;
      }

      // Urgent reminders before lower priorities.
      final priorityComparison =
      b.priority.index.compareTo(a.priority.index);

      if (priorityComparison != 0) {
        return priorityComparison;
      }

      // Earlier scheduled reminders first.
      final aTime = a.nextOccurrenceAt ?? a.scheduledAt;
      final bTime = b.nextOccurrenceAt ?? b.scheduledAt;

      return aTime.compareTo(bTime);
    });

    return List.unmodifiable(sorted);
  }

  bool get hasFilteredReminders => filteredReminders.isNotEmpty;

  int get filteredRemindersCount => filteredReminders.length;

  // ------------------------------------------------------------
  // UPCOMING / NEXT REMINDER
  // ------------------------------------------------------------

  ReminderModel? get nextUpcomingReminder {
    final candidates = _reminders.where((reminder) {
      if (reminder.isDeleted || !reminder.isActive) {
        return false;
      }

      final nextTime =
          reminder.nextOccurrenceAt ?? reminder.scheduledAt;

      return nextTime.isAfter(DateTime.now());
    }).toList();

    if (candidates.isEmpty) return null;

    candidates.sort((a, b) {
      final aTime = a.nextOccurrenceAt ?? a.scheduledAt;
      final bTime = b.nextOccurrenceAt ?? b.scheduledAt;

      return aTime.compareTo(bTime);
    });

    return candidates.first;
  }

  DateTime? get nextReminderTime {
    final reminder = nextUpcomingReminder;

    return reminder?.nextOccurrenceAt ?? reminder?.scheduledAt;
  }

  // ------------------------------------------------------------
  // INITIALIZATION
  // ------------------------------------------------------------

  Future<void> initialize() async {
    if (_isInitialized && _loadStatus == RemindersLoadStatus.loaded) {
      return;
    }

    await loadReminders();
  }

  // ------------------------------------------------------------
  // LOAD REMINDERS
  // ------------------------------------------------------------

  Future<void> loadReminders() async {
    final generation = ++_loadGeneration;

    _loadStatus = RemindersLoadStatus.loading;
    _errorMessage = null;
    _notify();

    try {
      final loaded = await dataSource.getReminders(
        userId: _userId,
      );

      if (!_isCurrentGeneration(generation)) return;

      _reminders = loaded
          .where((reminder) => reminder.userId == _userId)
          .toList();

      _isInitialized = true;
      _loadStatus = RemindersLoadStatus.loaded;
      _errorMessage = null;

      _notify();
    } catch (e) {
      if (!_isCurrentGeneration(generation)) return;

      _loadStatus = RemindersLoadStatus.error;
      _errorMessage = 'Unable to load reminders: $e';

      _notify();
    }
  }

  // ------------------------------------------------------------
  // REFRESH REMINDERS
  // ------------------------------------------------------------

  Future<void> refreshReminders() async {
    final generation = ++_loadGeneration;

    _loadStatus = RemindersLoadStatus.refreshing;
    _errorMessage = null;
    _notify();

    try {
      final loaded = await dataSource.getReminders(
        userId: _userId,
      );

      if (!_isCurrentGeneration(generation)) return;

      _reminders = loaded
          .where((reminder) => reminder.userId == _userId)
          .toList();

      _isInitialized = true;
      _loadStatus = RemindersLoadStatus.loaded;

      _notify();
    } catch (e) {
      if (!_isCurrentGeneration(generation)) return;

      _loadStatus = RemindersLoadStatus.loaded;
      _errorMessage = 'Unable to refresh reminders: $e';

      _notify();
    }
  }

  // ------------------------------------------------------------
  // ADD REMINDER
  // ------------------------------------------------------------

  Future<bool> addReminder(ReminderModel reminder) async {
    if (reminder.userId != _userId) {
      return _setError(
        'Cannot add a reminder belonging to another user.',
      );
    }

    if (!reminder.isValid) {
      return _setError('Please provide valid reminder details.');
    }

    if (_reminders.any((item) => item.id == reminder.id)) {
      return _setError('A reminder with this ID already exists.');
    }

    try {
      await dataSource.insertReminder(reminder);

      _reminders.add(reminder);

      // Schedule only after the reminder is persisted.
      if (reminder.notificationEnabled && reminder.isActive) {
        try {
          await dataSource.scheduleReminder(reminder);
        } catch (e) {
          // Roll back the saved reminder if scheduling fails.
          await dataSource.deleteReminder(
            userId: _userId,
            reminderId: reminder.id,
          );

          _reminders.removeWhere(
                (item) => item.id == reminder.id,
          );

          return _setError(
            'Reminder could not be scheduled. Please try again: $e',
          );
        }
      }

      _clearError();
      _notify();

      return true;
    } catch (e) {
      _reminders.removeWhere(
            (item) => item.id == reminder.id,
      );

      return _setError('Unable to create reminder: $e');
    }
  }

  // ------------------------------------------------------------
  // UPDATE REMINDER
  // ------------------------------------------------------------

  Future<bool> updateReminder(ReminderModel updatedReminder) async {
    if (updatedReminder.userId != _userId) {
      return _setError(
        'Cannot update another user\'s reminder.',
      );
    }

    if (!updatedReminder.isValid) {
      return _setError('Invalid reminder details.');
    }

    final index = _reminders.indexWhere(
          (item) => item.id == updatedReminder.id,
    );

    if (index == -1) {
      return _setError('Reminder not found.');
    }

    final previousReminder = _reminders[index];

    return _performReminderUpdate(
      updatedReminder.id,
          () async {
        await dataSource.updateReminder(updatedReminder);

        _reminders[index] = updatedReminder;

        await _rescheduleReminder(
          previousReminder,
          updatedReminder,
        );
      },
    );
  }

  // ------------------------------------------------------------
  // RESCHEDULE HELPER
  // ------------------------------------------------------------

  Future<void> _rescheduleReminder(
      ReminderModel previous,
      ReminderModel updated,
      ) async {
    await dataSource.cancelScheduledReminder(
      userId: _userId,
      reminderId: previous.id,
    );

    if (updated.notificationEnabled && updated.isActive) {
      await dataSource.scheduleReminder(updated);
    }
  }

  // ------------------------------------------------------------
  // ENABLE / DISABLE
  // ------------------------------------------------------------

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
      ),
    );
  }

  // ------------------------------------------------------------
  // COMPLETE
  // ------------------------------------------------------------

  Future<bool> completeReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);

    if (reminder == null || reminder.isDeleted) return false;

    if (reminder.status == ReminderStatus.completed) {
      return false;
    }

    return updateReminder(
      reminder.complete(),
    );
  }

  // ------------------------------------------------------------
  // CANCEL
  // ------------------------------------------------------------

  Future<bool> cancelReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);

    if (reminder == null || reminder.isDeleted) return false;

    if (reminder.status == ReminderStatus.cancelled) {
      return false;
    }

    return updateReminder(
      reminder.cancel(),
    );
  }

  // ------------------------------------------------------------
  // REACTIVATE
  // ------------------------------------------------------------

  Future<bool> reactivateReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);

    if (reminder == null || reminder.isDeleted) return false;

    if (reminder.status == ReminderStatus.active) {
      return false;
    }

    final updated = reminder.copyWith(
      status: ReminderStatus.active,
      currentSnoozeCount: 0,
      completedAt: null,
      updatedAt: DateTime.now(),
    );

    return updateReminder(updated);
  }

  // ------------------------------------------------------------
  // SNOOZE
  // ------------------------------------------------------------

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

    final duration =
        durationMinutes ?? reminder.snoozeDurationMinutes;

    if (duration <= 0) {
      return _setError('Snooze duration must be greater than zero.');
    }

    final snoozed = reminder.copyWith(
      status: ReminderStatus.snoozed,
      currentSnoozeCount: reminder.currentSnoozeCount + 1,
      nextOccurrenceAt: DateTime.now().add(
        Duration(minutes: duration),
      ),
      updatedAt: DateTime.now(),
    );

    return updateReminder(snoozed);
  }

  // ------------------------------------------------------------
  // MARK AS TRIGGERED
  // ------------------------------------------------------------

  Future<bool> markReminderTriggered(String reminderId) async {
    final reminder = getReminderById(reminderId);

    if (reminder == null || reminder.isDeleted) return false;

    return updateReminder(
      reminder.copyWith(
        lastTriggeredAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
  }

  // ------------------------------------------------------------
  // REPEAT / NEXT OCCURRENCE
  // ------------------------------------------------------------

  Future<bool> updateNextOccurrence(String reminderId) async {
    final reminder = getReminderById(reminderId);

    if (reminder == null || reminder.isDeleted) return false;

    final nextOccurrence = reminder.calculateNextOccurrence();

    if (nextOccurrence == null) {
      return completeReminder(reminderId);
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

  // ------------------------------------------------------------
  // DELETE
  // ------------------------------------------------------------

  Future<bool> deleteReminder(String reminderId) async {
    final reminder = getReminderById(reminderId);

    if (reminder == null) return false;

    return _performReminderUpdate(
      reminderId,
          () async {
        await dataSource.cancelScheduledReminder(
          userId: _userId,
          reminderId: reminderId,
        );

        await dataSource.deleteReminder(
          userId: _userId,
          reminderId: reminderId,
        );

        _reminders.removeWhere(
              (item) => item.id == reminderId,
        );
      },
    );
  }

  // ------------------------------------------------------------
  // SEARCH
  // ------------------------------------------------------------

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

  // ------------------------------------------------------------
  // FILTER
  // ------------------------------------------------------------

  void setFilter(RemindersFilter filter) {
    if (_selectedFilter == filter) return;

    _selectedFilter = filter;
    _notify();
  }

  void resetFilter() {
    _selectedFilter = RemindersFilter.all;
    _searchQuery = '';
    _notify();
  }

  // ------------------------------------------------------------
  // GET REMINDER BY ID
  // ------------------------------------------------------------

  ReminderModel? getReminderById(String reminderId) {
    for (final reminder in _reminders) {
      if (reminder.id == reminderId &&
          reminder.userId == _userId) {
        return reminder;
      }
    }

    return null;
  }

  // ------------------------------------------------------------
  // GET REMINDERS BY CATEGORY
  // ------------------------------------------------------------

  List<ReminderModel> getRemindersByCategory(
      ReminderCategory category,
      ) {
    return List.unmodifiable(
      _reminders.where(
            (reminder) =>
        reminder.category == category &&
            !reminder.isDeleted,
      ),
    );
  }

  // ------------------------------------------------------------
  // GET REMINDERS BY STATUS
  // ------------------------------------------------------------

  List<ReminderModel> getRemindersByStatus(
      ReminderStatus status,
      ) {
    return List.unmodifiable(
      _reminders.where(
            (reminder) =>
        reminder.status == status &&
            !reminder.isDeleted,
      ),
    );
  }

  // ------------------------------------------------------------
  // USER SWITCH
  // ------------------------------------------------------------

  Future<void> switchUser(String newUserId) async {
    final normalizedUserId = newUserId.trim();

    if (normalizedUserId.isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }

    if (_userId == normalizedUserId) return;

    _loadGeneration++;

    _userId = normalizedUserId;
    _reminders = [];

    _searchQuery = '';
    _selectedFilter = RemindersFilter.all;

    _isInitialized = false;
    _loadStatus = RemindersLoadStatus.initial;
    _errorMessage = null;

    _updatingReminderIds.clear();

    _notify();

    await loadReminders();
  }

  // ------------------------------------------------------------
  // ERROR MANAGEMENT
  // ------------------------------------------------------------

  void clearError() {
    if (_errorMessage == null) return;

    _errorMessage = null;

    if (_loadStatus == RemindersLoadStatus.error) {
      _loadStatus = RemindersLoadStatus.initial;
    }

    _notify();
  }

  bool _setError(String message) {
    _errorMessage = message;
    _notify();
    return false;
  }

  void _clearError() {
    _errorMessage = null;
  }

  // ------------------------------------------------------------
  // UPDATE HELPER
  // ------------------------------------------------------------

  Future<bool> _performReminderUpdate(
      String reminderId,
      Future<void> Function() operation,
      ) async {
    if (_updatingReminderIds.contains(reminderId)) {
      return false;
    }

    _updatingReminderIds.add(reminderId);

    _clearError();
    _notify();

    try {
      await operation();

      _clearError();
      _notify();

      return true;
    } catch (e) {
      _setError('Unable to update reminder: $e');
      return false;
    } finally {
      _updatingReminderIds.remove(reminderId);
      _notify();
    }
  }

  bool isReminderUpdating(String reminderId) {
    return _updatingReminderIds.contains(reminderId);
  }

  // ------------------------------------------------------------
  // INTERNAL HELPERS
  // ------------------------------------------------------------

  bool _isCurrentGeneration(int generation) {
    return !_isDisposed && generation == _loadGeneration;
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  // ------------------------------------------------------------
  // RESET
  // ------------------------------------------------------------

  void reset() {
    _loadGeneration++;

    _reminders = [];

    _searchQuery = '';
    _selectedFilter = RemindersFilter.all;

    _errorMessage = null;
    _isInitialized = false;

    _loadStatus = RemindersLoadStatus.initial;

    _updatingReminderIds.clear();

    _notify();
  }

  // ------------------------------------------------------------
  // DISPOSE
  // ------------------------------------------------------------

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    _updatingReminderIds.clear();

    super.dispose();
  }
}
