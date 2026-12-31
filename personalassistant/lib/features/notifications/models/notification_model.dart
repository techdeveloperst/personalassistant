
enum NotificationType {
  general,
  appNotification,
  message,
  call,
  reminder,
  alarm,
  system,
  security,
  assistant,
}

enum NotificationStatus {
  unread,
  read,
  archived,
  dismissed,
}

class NotificationModel {
  final String id;
  final String userId;

  final String title;
  final String content;

  final String packageName;
  final String appName;

  final NotificationType type;
  final NotificationStatus status;

  final DateTime receivedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  final String? notificationKey;
  final String? channelId;
  final String? category;

  final String? actionLabel;
  final String? actionId;

  final Map<String, dynamic> metadata;

  final bool isOngoing;
  final bool isClearable;
  final bool isImportant;

  const NotificationModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.content,
    required this.packageName,
    required this.appName,
    required this.type,
    required this.status,
    required this.receivedAt,
    required this.createdAt,
    required this.updatedAt,
    this.notificationKey,
    this.channelId,
    this.category,
    this.actionLabel,
    this.actionId,
    this.metadata = const {},
    this.isOngoing = false,
    this.isClearable = true,
    this.isImportant = false,
  });

  // ---------------------------------------------------------------------------
  // Basic getters
  // ---------------------------------------------------------------------------

  bool get isRead => status == NotificationStatus.read;

  bool get isUnread => status == NotificationStatus.unread;

  bool get isArchived => status == NotificationStatus.archived;

  bool get isDismissed => status == NotificationStatus.dismissed;

  bool get hasAction =>
      actionLabel != null &&
          actionLabel!.trim().isNotEmpty &&
          actionId != null &&
          actionId!.trim().isNotEmpty;

  bool get hasPackageName => packageName.trim().isNotEmpty;

  bool get hasContent =>
      title.trim().isNotEmpty || content.trim().isNotEmpty;

  bool get isValid =>
      id.trim().isNotEmpty &&
          userId.trim().isNotEmpty &&
          hasContent;

  String get displayTitle {
    return title.trim().isEmpty ? 'Notification' : title.trim();
  }

  String get displayContent {
    return content.trim().isEmpty
        ? 'No notification content'
        : content.trim();
  }

  String get displayAppName {
    return appName.trim().isEmpty ? 'Unknown application' : appName.trim();
  }

  String get displayPackageName {
    return packageName.trim().isEmpty ? 'Unknown package' : packageName;
  }

  // ---------------------------------------------------------------------------
  // Copy with
  // ---------------------------------------------------------------------------

  NotificationModel copyWith({
    String? id,
    String? userId,
    String? title,
    String? content,
    String? packageName,
    String? appName,
    NotificationType? type,
    NotificationStatus? status,
    DateTime? receivedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? notificationKey,
    String? channelId,
    String? category,
    String? actionLabel,
    String? actionId,
    Map<String, dynamic>? metadata,
    bool? isOngoing,
    bool? isClearable,
    bool? isImportant,
    bool clearNotificationKey = false,
    bool clearChannelId = false,
    bool clearCategory = false,
    bool clearActionLabel = false,
    bool clearActionId = false,
  }) {
    return NotificationModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      content: content ?? this.content,
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      type: type ?? this.type,
      status: status ?? this.status,
      receivedAt: receivedAt ?? this.receivedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      notificationKey: clearNotificationKey
          ? null
          : notificationKey ?? this.notificationKey,
      channelId: clearChannelId ? null : channelId ?? this.channelId,
      category: clearCategory ? null : category ?? this.category,
      actionLabel:
      clearActionLabel ? null : actionLabel ?? this.actionLabel,
      actionId: clearActionId ? null : actionId ?? this.actionId,
      metadata: metadata ?? this.metadata,
      isOngoing: isOngoing ?? this.isOngoing,
      isClearable: isClearable ?? this.isClearable,
      isImportant: isImportant ?? this.isImportant,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON serialization
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'title': title,
      'content': content,
      'packageName': packageName,
      'appName': appName,
      'type': type.name,
      'status': status.name,
      'receivedAt': receivedAt.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'notificationKey': notificationKey,
      'channelId': channelId,
      'category': category,
      'actionLabel': actionLabel,
      'actionId': actionId,
      'metadata': metadata,
      'isOngoing': isOngoing,
      'isClearable': isClearable,
      'isImportant': isImportant,
    };
  }

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: _readString(json['id']),
      userId: _readString(json['userId']),
      title: _readString(json['title']),
      content: _readString(json['content']),
      packageName: _readString(json['packageName']),
      appName: _readString(json['appName']),
      type: _parseType(json['type']),
      status: _parseStatus(json['status']),
      receivedAt: _parseDate(json['receivedAt']),
      createdAt: _parseDate(json['createdAt']),
      updatedAt: _parseDate(json['updatedAt']),
      notificationKey: _readNullableString(json['notificationKey']),
      channelId: _readNullableString(json['channelId']),
      category: _readNullableString(json['category']),
      actionLabel: _readNullableString(json['actionLabel']),
      actionId: _readNullableString(json['actionId']),
      metadata: _readMetadata(json['metadata']),
      isOngoing: _readBool(json['isOngoing']),
      isClearable: _readBool(json['isClearable'], defaultValue: true),
      isImportant: _readBool(json['isImportant']),
    );
  }

  // ---------------------------------------------------------------------------
  // Enum parsing
  // ---------------------------------------------------------------------------

  static NotificationType _parseType(dynamic value) {
    if (value is NotificationType) return value;

    final name = value?.toString();

    return NotificationType.values.firstWhere(
          (item) => item.name == name,
      orElse: () => NotificationType.general,
    );
  }

  static NotificationStatus _parseStatus(dynamic value) {
    if (value is NotificationStatus) return value;

    final name = value?.toString();

    return NotificationStatus.values.firstWhere(
          (item) => item.name == name,
      orElse: () => NotificationStatus.unread,
    );
  }

  // ---------------------------------------------------------------------------
  // Safe value parsing
  // ---------------------------------------------------------------------------

  static String _readString(dynamic value) {
    return value?.toString() ?? '';
  }

  static String? _readNullableString(dynamic value) {
    if (value == null) return null;

    final result = value.toString().trim();

    return result.isEmpty ? null : result;
  }

  static bool _readBool(
      dynamic value, {
        bool defaultValue = false,
      }) {
    if (value is bool) return value;

    if (value is num) return value != 0;

    if (value is String) {
      switch (value.toLowerCase().trim()) {
        case 'true':
        case '1':
        case 'yes':
          return true;
        case 'false':
        case '0':
        case 'no':
          return false;
      }
    }

    return defaultValue;
  }

  static DateTime _parseDate(dynamic value) {
    if (value is DateTime) return value;

    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }

    if (value is String) {
      final parsed = DateTime.tryParse(value);

      if (parsed != null) return parsed;
    }

    return DateTime.now();
  }

  static Map<String, dynamic> _readMetadata(dynamic value) {
    if (value is Map<String, dynamic>) {
      return Map<String, dynamic>.from(value);
    }

    if (value is Map) {
      return value.map(
            (key, item) => MapEntry(key.toString(), item),
      );
    }

    return {};
  }

  // ---------------------------------------------------------------------------
  // Convenience constructors for notification state
  // ---------------------------------------------------------------------------

  NotificationModel markAsRead() {
    return copyWith(
      status: NotificationStatus.read,
      updatedAt: DateTime.now(),
    );
  }

  NotificationModel markAsUnread() {
    return copyWith(
      status: NotificationStatus.unread,
      updatedAt: DateTime.now(),
    );
  }

  NotificationModel archive() {
    return copyWith(
      status: NotificationStatus.archived,
      updatedAt: DateTime.now(),
    );
  }

  NotificationModel dismiss() {
    return copyWith(
      status: NotificationStatus.dismissed,
      updatedAt: DateTime.now(),
    );
  }

  // ---------------------------------------------------------------------------
  // Equality
  // ---------------------------------------------------------------------------

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is NotificationModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'NotificationModel('
        'id: $id, '
        'userId: $userId, '
        'title: $title, '
        'type: ${type.name}, '
        'status: ${status.name}'
        ')';
  }
}
