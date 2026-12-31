import 'dart:collection';

import '../models/notification_model.dart';
import '../providers/notifications_provider.dart';

/// Notification service for Kutty.
///
/// Implements [NotificationDataSource] used by [NotificationProvider].
///
/// This implementation uses user-scoped in-memory storage. It preserves the
/// existing NotificationDataSource contract and can be replaced with Drift
/// later without changing the provider interface.
class NotificationService implements NotificationDataSource {
  NotificationService._internal();

  static final NotificationService instance = NotificationService._internal();

  /// userId -> notificationId -> NotificationModel
  final Map<String, LinkedHashMap<String, NotificationModel>> _storage = {};

  // ---------------------------------------------------------------------------
  // STORAGE HELPERS
  // ---------------------------------------------------------------------------

  String _normalizeUserId(String userId) {
    final normalized = userId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }
    return normalized;
  }

  String _normalizeNotificationId(String notificationId) {
    final normalized = notificationId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError('Notification ID cannot be empty.');
    }
    return normalized;
  }

  LinkedHashMap<String, NotificationModel> _userStorage(String userId) {
    final normalizedUserId = _normalizeUserId(userId);
    return _storage.putIfAbsent(
      normalizedUserId,
          () => LinkedHashMap<String, NotificationModel>(),
    );
  }

  void _validateNotification(NotificationModel notification) {
    if (!notification.isValid) {
      throw ArgumentError('Invalid notification data.');
    }

    _normalizeNotificationId(notification.id);
    _normalizeUserId(notification.userId);
  }

  void _ensureNotificationBelongsToUser(
      NotificationModel notification,
      String userId,
      ) {
    final expectedUserId = _normalizeUserId(userId);
    final notificationUserId = _normalizeUserId(notification.userId);

    if (notificationUserId != expectedUserId) {
      throw ArgumentError(
        'Notification does not belong to the requested user.',
      );
    }
  }

  List<NotificationModel> _sortedNotifications(
      Iterable<NotificationModel> notifications,
      ) {
    final result = notifications.toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    return List<NotificationModel>.unmodifiable(result);
  }

  // ---------------------------------------------------------------------------
  // GET NOTIFICATIONS
  // ---------------------------------------------------------------------------

  @override
  Future<List<NotificationModel>> getNotifications({
    required String userId,
  }) async {
    return _sortedNotifications(_userStorage(userId).values);
  }

  // ---------------------------------------------------------------------------
  // INSERT NOTIFICATION
  // ---------------------------------------------------------------------------

  @override
  Future<void> insertNotification(NotificationModel notification) async {
    _validateNotification(notification);

    final collection = _userStorage(notification.userId);
    final id = _normalizeNotificationId(notification.id);

    if (collection.containsKey(id)) {
      throw StateError('Notification with ID $id already exists.');
    }

    collection[id] = notification;
  }

  // ---------------------------------------------------------------------------
  // UPDATE NOTIFICATION
  // ---------------------------------------------------------------------------

  @override
  Future<void> updateNotification(NotificationModel notification) async {
    _validateNotification(notification);

    final collection = _userStorage(notification.userId);
    final id = _normalizeNotificationId(notification.id);

    if (!collection.containsKey(id)) {
      throw StateError('Notification with ID $id was not found.');
    }

    collection[id] = notification;
  }

  // ---------------------------------------------------------------------------
  // DELETE NOTIFICATION
  // ---------------------------------------------------------------------------

  @override
  Future<void> deleteNotification({
    required String userId,
    required String notificationId,
  }) async {
    final collection = _userStorage(userId);
    final id = _normalizeNotificationId(notificationId);
    collection.remove(id);
  }

  // ---------------------------------------------------------------------------
  // CLEAR NOTIFICATIONS
  // ---------------------------------------------------------------------------

  @override
  Future<void> clearNotifications({
    required String userId,
    required NotificationFilter filter,
  }) async {
    final collection = _userStorage(userId);

    // "all" retains the existing behavior: clear active read/unread
    // notifications, without implicitly deleting archived or dismissed ones.
    final idsToRemove = collection.values
        .where((notification) {
      switch (filter) {
        case NotificationFilter.all:
          return notification.isUnread || notification.isRead;
        case NotificationFilter.unread:
          return notification.isUnread;
        case NotificationFilter.read:
          return notification.isRead;
        case NotificationFilter.archived:
          return notification.isArchived;
        case NotificationFilter.dismissed:
          return notification.isDismissed;
      }
    })
        .map((notification) => notification.id)
        .toList(growable: false);

    for (final id in idsToRemove) {
      collection.remove(id);
    }
  }

  // ---------------------------------------------------------------------------
  // CHECK NOTIFICATION EXISTS
  // ---------------------------------------------------------------------------

  Future<bool> notificationExists({
    required String userId,
    required String notificationId,
  }) async {
    final id = _normalizeNotificationId(notificationId);
    return _userStorage(userId).containsKey(id);
  }

  // ---------------------------------------------------------------------------
  // GET NOTIFICATION BY ID
  // ---------------------------------------------------------------------------

  Future<NotificationModel?> getNotificationById({
    required String userId,
    required String notificationId,
  }) async {
    final id = _normalizeNotificationId(notificationId);
    return _userStorage(userId)[id];
  }

  // ---------------------------------------------------------------------------
  // GET NOTIFICATIONS BY PACKAGE
  // ---------------------------------------------------------------------------

  Future<List<NotificationModel>> getNotificationsByPackage({
    required String userId,
    required String packageName,
  }) async {
    final normalizedPackage = packageName.trim().toLowerCase();
    if (normalizedPackage.isEmpty) {
      return const <NotificationModel>[];
    }

    final notifications = _userStorage(userId).values.where(
          (notification) =>
      notification.packageName.trim().toLowerCase() == normalizedPackage,
    );

    return _sortedNotifications(notifications);
  }

  // ---------------------------------------------------------------------------
  // GET NOTIFICATIONS BY TYPE
  // ---------------------------------------------------------------------------

  Future<List<NotificationModel>> getNotificationsByType({
    required String userId,
    required NotificationType type,
  }) async {
    final notifications = _userStorage(userId)
        .values
        .where((notification) => notification.type == type);

    return _sortedNotifications(notifications);
  }

  // ---------------------------------------------------------------------------
  // UNREAD COUNT
  // ---------------------------------------------------------------------------

  Future<int> getUnreadCount({
    required String userId,
  }) async {
    return _userStorage(userId)
        .values
        .where((notification) => notification.isUnread)
        .length;
  }

  // ---------------------------------------------------------------------------
  // MARK ALL AS READ
  // ---------------------------------------------------------------------------

  Future<void> markAllAsRead({
    required String userId,
  }) async {
    final collection = _userStorage(userId);
    final notifications = collection.values.toList(growable: false);

    for (final notification in notifications) {
      if (notification.isUnread) {
        collection[notification.id] = notification.markAsRead();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // DELETE USER NOTIFICATIONS
  // ---------------------------------------------------------------------------

  Future<void> deleteUserNotifications({
    required String userId,
  }) async {
    final normalizedUserId = _normalizeUserId(userId);
    _storage.remove(normalizedUserId);
  }

  // ---------------------------------------------------------------------------
  // CLEAR ALL (TESTING)
  // ---------------------------------------------------------------------------

  Future<void> clearAllForTesting() async {
    _storage.clear();
  }

  // ---------------------------------------------------------------------------
  // NOTIFICATION COUNT
  // ---------------------------------------------------------------------------

  Future<int> getNotificationCount({
    required String userId,
  }) async {
    return _userStorage(userId).length;
  }
}
