import 'package:flutter/foundation.dart';

import '../models/notification_model.dart';

enum NotificationLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

enum NotificationFilter {
  all,
  unread,
  read,
  archived,
  dismissed,
}

abstract class NotificationDataSource {
  Future<List<NotificationModel>> getNotifications({
    required String userId,
  });

  Future<void> insertNotification(NotificationModel notification);

  Future<void> updateNotification(NotificationModel notification);

  Future<void> deleteNotification({
    required String userId,
    required String notificationId,
  });

  Future<void> clearNotifications({
    required String userId,
    required NotificationFilter filter,
  });
}

class NotificationProvider extends ChangeNotifier {
  final NotificationDataSource dataSource;

  NotificationProvider({
    required this.dataSource,
    required String userId,
  }) : _userId = userId.trim();

  // ---------------------------------------------------------------------------
  // STATE
  // ---------------------------------------------------------------------------

  String _userId;
  List<NotificationModel> _notifications = <NotificationModel>[];

  NotificationLoadStatus _loadStatus = NotificationLoadStatus.initial;
  NotificationFilter _selectedFilter = NotificationFilter.all;
  String _searchQuery = '';

  bool _isDisposed = false;
  bool _isInitialized = false;
  bool _isUpdating = false;

  String? _errorMessage;

  // Generation counters prevent an old async operation from overwriting state
  // after the active user changes or a newer load starts.
  int _userGeneration = 0;
  int _loadGeneration = 0;

  // ---------------------------------------------------------------------------
  // GETTERS
  // ---------------------------------------------------------------------------

  String get userId => _userId;

  List<NotificationModel> get notifications =>
      List<NotificationModel>.unmodifiable(_notifications);

  NotificationLoadStatus get loadStatus => _loadStatus;

  NotificationFilter get selectedFilter => _selectedFilter;

  String get searchQuery => _searchQuery;

  String? get errorMessage => _errorMessage;

  bool get isInitialized => _isInitialized;

  bool get isLoading => _loadStatus == NotificationLoadStatus.loading;

  bool get isRefreshing => _loadStatus == NotificationLoadStatus.refreshing;

  bool get isUpdating => _isUpdating;

  bool get hasError => _errorMessage != null;

  bool get hasNotifications => _notifications.isNotEmpty;

  bool get hasFilteredNotifications => filteredNotifications.isNotEmpty;

  int get totalNotifications => _notifications.length;

  int get unreadCount => _notifications
      .where((item) => item.status == NotificationStatus.unread)
      .length;

  int get readCount => _notifications
      .where((item) => item.status == NotificationStatus.read)
      .length;

  int get archivedCount => _notifications
      .where((item) => item.status == NotificationStatus.archived)
      .length;

  int get dismissedCount => _notifications
      .where((item) => item.status == NotificationStatus.dismissed)
      .length;

  int get activeNotificationCount => _notifications
      .where(
        (item) =>
    item.status == NotificationStatus.unread ||
        item.status == NotificationStatus.read,
  )
      .length;

  bool get hasUnreadNotifications => unreadCount > 0;

  bool get hasReadAllNotifications => unreadCount == 0;

  // ---------------------------------------------------------------------------
  // FILTERED NOTIFICATIONS
  // ---------------------------------------------------------------------------

  List<NotificationModel> get filteredNotifications {
    Iterable<NotificationModel> result = _notifications;

    switch (_selectedFilter) {
      case NotificationFilter.all:
        result = result.where(
              (item) =>
          item.status == NotificationStatus.unread ||
              item.status == NotificationStatus.read,
        );
        break;
      case NotificationFilter.unread:
        result = result.where(
              (item) => item.status == NotificationStatus.unread,
        );
        break;
      case NotificationFilter.read:
        result = result.where(
              (item) => item.status == NotificationStatus.read,
        );
        break;
      case NotificationFilter.archived:
        result = result.where(
              (item) => item.status == NotificationStatus.archived,
        );
        break;
      case NotificationFilter.dismissed:
        result = result.where(
              (item) => item.status == NotificationStatus.dismissed,
        );
        break;
    }

    final query = _searchQuery.toLowerCase().trim();
    if (query.isNotEmpty) {
      result = result.where((item) {
        return item.title.toLowerCase().contains(query) ||
            item.content.toLowerCase().contains(query) ||
            item.appName.toLowerCase().contains(query) ||
            item.packageName.toLowerCase().contains(query);
      });
    }

    final list = result.toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));

    return List<NotificationModel>.unmodifiable(list);
  }

  // ---------------------------------------------------------------------------
  // INITIALIZATION
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    if (_isDisposed || _isInitialized) return;
    await loadNotifications();
  }

  // ---------------------------------------------------------------------------
  // LOAD NOTIFICATIONS
  // ---------------------------------------------------------------------------

  Future<void> loadNotifications() async {
    if (_isDisposed) return;

    final activeUserId = _userId;
    final userGeneration = _userGeneration;
    if (activeUserId.isEmpty) {
      _setError('No active user account was provided.');
      return;
    }

    final loadGeneration = ++_loadGeneration;
    _loadStatus = NotificationLoadStatus.loading;
    _errorMessage = null;
    _notify();

    try {
      final result = await dataSource.getNotifications(userId: activeUserId);

      if (!_isCurrentLoad(
        loadGeneration: loadGeneration,
        userGeneration: userGeneration,
        userId: activeUserId,
      )) {
        return;
      }

      _notifications = _validatedForUser(result, activeUserId);
      _sortNotifications();
      _isInitialized = true;
      _errorMessage = null;
      _loadStatus = NotificationLoadStatus.loaded;
      _notify();
    } catch (error) {
      if (!_isCurrentLoad(
        loadGeneration: loadGeneration,
        userGeneration: userGeneration,
        userId: activeUserId,
      )) {
        return;
      }
      _setError('Unable to load notifications: $error');
    }
  }

  // ---------------------------------------------------------------------------
  // REFRESH
  // ---------------------------------------------------------------------------

  Future<void> refreshNotifications() async {
    if (_isDisposed || _isUpdating) return;

    final activeUserId = _userId;
    final userGeneration = _userGeneration;
    if (activeUserId.isEmpty) {
      _setError('No active user account was provided.');
      return;
    }

    final loadGeneration = ++_loadGeneration;
    _loadStatus = NotificationLoadStatus.refreshing;
    _errorMessage = null;
    _notify();

    try {
      final result = await dataSource.getNotifications(userId: activeUserId);

      if (!_isCurrentLoad(
        loadGeneration: loadGeneration,
        userGeneration: userGeneration,
        userId: activeUserId,
      )) {
        return;
      }

      _notifications = _validatedForUser(result, activeUserId);
      _sortNotifications();
      _isInitialized = true;
      _errorMessage = null;
      _loadStatus = NotificationLoadStatus.loaded;
      _notify();
    } catch (error) {
      if (!_isCurrentLoad(
        loadGeneration: loadGeneration,
        userGeneration: userGeneration,
        userId: activeUserId,
      )) {
        return;
      }
      _setError('Unable to refresh notifications: $error');
    }
  }

  // ---------------------------------------------------------------------------
  // ADD NOTIFICATION
  // ---------------------------------------------------------------------------

  Future<bool> addNotification(NotificationModel notification) async {
    if (_isDisposed || _isUpdating) return false;

    if (!notification.isValid) {
      _setError('Invalid notification data.');
      return false;
    }

    final activeUserId = _userId;
    if (notification.userId.trim() != activeUserId) {
      _setError('This notification does not belong to the active user.');
      return false;
    }

    final generation = _startUpdate();
    if (generation == null) return false;

    try {
      await dataSource.insertNotification(notification);

      if (!_isCurrentUser(generation, activeUserId)) return false;

      final index = _notifications.indexWhere(
            (item) => item.id == notification.id,
      );
      if (index == -1) {
        _notifications.add(notification);
      } else {
        _notifications[index] = notification;
      }

      _sortNotifications();
      return true;
    } catch (error) {
      if (_isCurrentUser(generation, activeUserId)) {
        _setError('Unable to save notification: $error');
      }
      return false;
    } finally {
      _finishUpdate(generation);
    }
  }

  // ---------------------------------------------------------------------------
  // READ / UNREAD OPERATIONS
  // ---------------------------------------------------------------------------

  Future<bool> markAsRead(String notificationId) {
    return _updateStatus(notificationId, NotificationStatus.read);
  }

  Future<bool> markAsUnread(String notificationId) {
    return _updateStatus(notificationId, NotificationStatus.unread);
  }

  Future<bool> markAllAsRead() async {
    if (_isDisposed || _isUpdating) return false;

    final activeUserId = _userId;
    final unreadItems = _notifications
        .where(
          (item) =>
      item.userId == activeUserId &&
          item.status == NotificationStatus.unread,
    )
        .toList();

    if (unreadItems.isEmpty) return true;

    final generation = _startUpdate();
    if (generation == null) return false;

    try {
      final updatedItems = unreadItems.map((item) => item.markAsRead()).toList();

      for (final item in updatedItems) {
        await dataSource.updateNotification(item);
        if (!_isCurrentUser(generation, activeUserId)) return false;
      }

      if (!_isCurrentUser(generation, activeUserId)) return false;

      for (final updated in updatedItems) {
        final index = _notifications.indexWhere(
              (item) => item.id == updated.id && item.userId == activeUserId,
        );
        if (index != -1) {
          _notifications[index] = updated;
        }
      }

      _sortNotifications();
      return true;
    } catch (error) {
      if (_isCurrentUser(generation, activeUserId)) {
        await _reloadAfterFailedUpdate(activeUserId, generation);
        if (_isCurrentUser(generation, activeUserId)) {
          _setError('Unable to mark all notifications as read: $error');
        }
      }
      return false;
    } finally {
      _finishUpdate(generation);
    }
  }

  Future<bool> _updateStatus(
      String notificationId,
      NotificationStatus status,
      ) async {
    if (_isDisposed || _isUpdating) return false;

    final activeUserId = _userId;
    final normalizedId = notificationId.trim();
    if (normalizedId.isEmpty) {
      _setError('Notification ID cannot be empty.');
      return false;
    }

    final index = _notifications.indexWhere(
          (item) => item.id == normalizedId && item.userId == activeUserId,
    );

    if (index == -1) {
      _setError('Notification not found.');
      return false;
    }

    final updated = _notifications[index].copyWith(
      status: status,
      updatedAt: DateTime.now(),
    );

    final generation = _startUpdate();
    if (generation == null) return false;

    try {
      await dataSource.updateNotification(updated);
      if (!_isCurrentUser(generation, activeUserId)) return false;

      final currentIndex = _notifications.indexWhere(
            (item) => item.id == normalizedId && item.userId == activeUserId,
      );
      if (currentIndex != -1) {
        _notifications[currentIndex] = updated;
        _sortNotifications();
      }
      return true;
    } catch (error) {
      if (_isCurrentUser(generation, activeUserId)) {
        _setError('Unable to update notification: $error');
      }
      return false;
    } finally {
      _finishUpdate(generation);
    }
  }

  // ---------------------------------------------------------------------------
  // ARCHIVE / DISMISS
  // ---------------------------------------------------------------------------

  Future<bool> archiveNotification(String notificationId) {
    return _updateStatus(notificationId, NotificationStatus.archived);
  }

  Future<bool> dismissNotification(String notificationId) {
    return _updateStatus(notificationId, NotificationStatus.dismissed);
  }

  // ---------------------------------------------------------------------------
  // DELETE INDIVIDUAL NOTIFICATION
  // ---------------------------------------------------------------------------

  Future<bool> deleteNotification(String notificationId) async {
    if (_isDisposed || _isUpdating) return false;

    final activeUserId = _userId;
    final normalizedId = notificationId.trim();
    final exists = _notifications.any(
          (item) => item.id == normalizedId && item.userId == activeUserId,
    );

    if (!exists) {
      _setError('Notification not found.');
      return false;
    }

    final generation = _startUpdate();
    if (generation == null) return false;

    try {
      await dataSource.deleteNotification(
        userId: activeUserId,
        notificationId: normalizedId,
      );

      if (!_isCurrentUser(generation, activeUserId)) return false;

      _notifications.removeWhere(
            (item) => item.id == normalizedId && item.userId == activeUserId,
      );
      return true;
    } catch (error) {
      if (_isCurrentUser(generation, activeUserId)) {
        _setError('Unable to delete notification: $error');
      }
      return false;
    } finally {
      _finishUpdate(generation);
    }
  }

  // ---------------------------------------------------------------------------
  // CLEAR NOTIFICATIONS
  // --------------------------------------------------------------------------------------

  Future<bool> clearNotifications({
    NotificationFilter filter = NotificationFilter.all,
  }) async {
    if (_isDisposed || _isUpdating) return false;

    final activeUserId = _userId;
    final generation = _startUpdate();
    if (generation == null) return false;

    try {
      await dataSource.clearNotifications(
        userId: activeUserId,
        filter: filter,
      );

      if (!_isCurrentUser(generation, activeUserId)) return false;

      _notifications.removeWhere((item) {
        if (item.userId != activeUserId) return false;

        switch (filter) {
          case NotificationFilter.all:
            return item.status == NotificationStatus.unread ||
                item.status == NotificationStatus.read;
          case NotificationFilter.unread:
            return item.status == NotificationStatus.unread;
          case NotificationFilter.read:
            return item.status == NotificationStatus.read;
          case NotificationFilter.archived:
            return item.status == NotificationStatus.archived;
          case NotificationFilter.dismissed:
            return item.status == NotificationStatus.dismissed;
        }
      });
      return true;
    } catch (error) {
      if (_isCurrentUser(generation, activeUserId)) {
        _setError('Unable to clear notifications: $error');
      }
      return false;
    } finally {
      _finishUpdate(generation);
    }
  }

  // ---------------------------------------------------------------------------
  // SEARCH AND FILTERS
  // ---------------------------------------------------------------------------

  void setFilter(NotificationFilter filter) {
    if (_isDisposed || _selectedFilter == filter) return;
    _selectedFilter = filter;
    _notify();
  }

  void searchNotifications(String query) {
    if (_isDisposed) return;
    final normalized = query.trim();
    if (_searchQuery == normalized) return;
    _searchQuery = normalized;
    _notify();
  }

  void clearSearch() {
    if (_isDisposed || _searchQuery.isEmpty) return;
    _searchQuery = '';
    _notify();
  }

  void resetFilter() {
    if (_isDisposed) return;
    _selectedFilter = NotificationFilter.all;
    _searchQuery = '';
    _notify();
  }

  // ---------------------------------------------------------------------------
  // LOOKUP
  // ---------------------------------------------------------------------------

  NotificationModel? getNotificationById(String id) {
    for (final item in _notifications) {
      if (item.id == id && item.userId == _userId) {
        return item;
      }
    }
    return null;
  }

  List<NotificationModel> getNotificationsByType(NotificationType type) {
    return List<NotificationModel>.unmodifiable(
      _notifications.where(
            (item) => item.type == type && item.userId == _userId,
      ),
    );
  }

  List<NotificationModel> getNotificationsByPackage(String packageName) {
    final normalizedPackage = packageName.trim().toLowerCase();
    if (normalizedPackage.isEmpty) {
      return const <NotificationModel>[];
    }

    return List<NotificationModel>.unmodifiable(
      _notifications.where(
            (item) =>
        item.packageName.trim().toLowerCase() == normalizedPackage &&
            item.userId == _userId,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // USER SWITCHING
  // ---------------------------------------------------------------------------

  Future<void> switchUser(String newUserId) async {
    if (_isDisposed) return;

    final normalizedId = newUserId.trim();
    if (normalizedId.isEmpty || _userId == normalizedId) return;

    _userGeneration++;
    _loadGeneration++;

    _userId = normalizedId;
    _notifications = <NotificationModel>[];
    _isInitialized = false;
    _isUpdating = false;
    _errorMessage = null;
    _searchQuery = '';
    _selectedFilter = NotificationFilter.all;
    _loadStatus = NotificationLoadStatus.initial;

    _notify();
    await loadNotifications();
  }

  // ---------------------------------------------------------------------------
  // ERROR HANDLING
  // ---------------------------------------------------------------------------

  void clearError() {
    if (_isDisposed || _errorMessage == null) return;
    _errorMessage = null;
    if (_loadStatus == NotificationLoadStatus.error) {
      _loadStatus = _isInitialized
          ? NotificationLoadStatus.loaded
          : NotificationLoadStatus.initial;
    }
    _notify();
  }

  void _setError(String message) {
    if (_isDisposed) return;
    _errorMessage = message;
    _loadStatus = NotificationLoadStatus.error;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // INTERNAL HELPERS
  // ---------------------------------------------------------------------------

  List<NotificationModel> _validatedForUser(
      List<NotificationModel> source,
      String userId,
      ) {
    final uniqueById = <String, NotificationModel>{};
    for (final item in source) {
      if (!item.isValid || item.userId != userId || item.id.trim().isEmpty) {
        continue;
      }
      uniqueById[item.id] = item;
    }
    return uniqueById.values.toList();
  }

  void _sortNotifications() {
    _notifications.sort(
          (a, b) => b.receivedAt.compareTo(a.receivedAt),
    );
  }

  int? _startUpdate() {
    if (_isDisposed || _isUpdating) return null;
    _isUpdating = true;
    _errorMessage = null;
    final generation = _userGeneration;
    _notify();
    return generation;
  }

  void _finishUpdate(int generation) {
    if (_isDisposed || generation != _userGeneration) return;
    _isUpdating = false;
    _notify();
  }

  bool _isCurrentUser(int generation, String userId) {
    return !_isDisposed &&
        generation == _userGeneration &&
        userId == _userId;
  }

  bool _isCurrentLoad({
    required int loadGeneration,
    required int userGeneration,
    required String userId,
  }) {
    return !_isDisposed &&
        loadGeneration == _loadGeneration &&
        userGeneration == _userGeneration &&
        userId == _userId;
  }

  Future<void> _reloadAfterFailedUpdate(
      String userId,
      int generation,
      ) async {
    try {
      final result = await dataSource.getNotifications(userId: userId);
      if (!_isCurrentUser(generation, userId)) return;
      _notifications = _validatedForUser(result, userId);
      _sortNotifications();
    } catch (_) {
      // Preserve the original operation error.
    }
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // DISPOSE
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _isDisposed = true;
    _userGeneration++;
    _loadGeneration++;
    super.dispose();
  }
}
