enum NoteStatus {
  active,
  archived,
  deleted,
}

enum NoteType {
  text,
  checklist,
  voice,
}

enum NotePriority {
  low,
  normal,
  high,
  urgent,
}

/// Local model used by Kutty's Organizer notes feature.
///
/// Existing field names, enum values, JSON keys and public method signatures
/// are retained so the current providers, screens and local storage flow keep
/// working.
class NoteModel {
  final String id;
  final String userId;
  final String title;
  final String content;
  final NoteType type;
  final NoteStatus status;
  final NotePriority priority;
  final String? category;
  final List<String> tags;
  final List<NoteChecklistItem> checklistItems;
  final bool isPinned;
  final bool isFavorite;
  final String? audioFilePath;
  final int? audioDurationSeconds;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? archivedAt;
  final DateTime? deletedAt;
  final DateTime? reminderAt;
  final Map<String, dynamic> metadata;

  const NoteModel({
    required this.id,
    required this.userId,
    this.title = '',
    this.content = '',
    this.type = NoteType.text,
    this.status = NoteStatus.active,
    this.priority = NotePriority.normal,
    this.category,
    this.tags = const [],
    this.checklistItems = const [],
    this.isPinned = false,
    this.isFavorite = false,
    this.audioFilePath,
    this.audioDurationSeconds,
    required this.createdAt,
    required this.updatedAt,
    this.archivedAt,
    this.deletedAt,
    this.reminderAt,
    this.metadata = const {},
  });

  // Basic getters
  bool get isActive => status == NoteStatus.active;
  bool get isArchived => status == NoteStatus.archived;
  bool get isDeleted => status == NoteStatus.deleted;
  bool get isTextNote => type == NoteType.text;
  bool get isChecklist => type == NoteType.checklist;
  bool get isVoiceNote => type == NoteType.voice;

  bool get isEmpty =>
      title.trim().isEmpty &&
          content.trim().isEmpty &&
          checklistItems.isEmpty &&
          !hasAudio;

  bool get hasTitle => title.trim().isNotEmpty;
  bool get hasContent => content.trim().isNotEmpty;
  bool get hasCategory => category != null && category!.trim().isNotEmpty;
  bool get hasTags => tags.isNotEmpty;
  bool get hasReminder => reminderAt != null;
  bool get hasAudio =>
      audioFilePath != null && audioFilePath!.trim().isNotEmpty;

  bool get isReminderDue {
    final reminder = reminderAt;
    return reminder != null && isActive && !reminder.isAfter(DateTime.now());
  }

  int get checklistTotalCount => checklistItems.length;
  int get checklistCompletedCount =>
      checklistItems.where((item) => item.isCompleted).length;
  int get checklistPendingCount =>
      checklistTotalCount - checklistCompletedCount;

  double get checklistProgress => checklistItems.isEmpty
      ? 0
      : checklistCompletedCount / checklistTotalCount;

  bool get isChecklistCompleted =>
      checklistItems.isNotEmpty &&
          checklistCompletedCount == checklistTotalCount;

  bool get hasUniqueChecklistIds {
    final ids = checklistItems.map((item) => item.id).toSet();
    return ids.length == checklistItems.length;
  }

  bool get categoryLengthIsValid =>
      category == null || category!.trim().length <= 80;

  bool get audioDurationIsValid =>
      audioDurationSeconds == null || audioDurationSeconds! >= 0;

  bool get isValid =>
      id.trim().isNotEmpty &&
          userId.trim().isNotEmpty &&
          title.trim().length <= 200 &&
          content.length <= 1000000 &&
          categoryLengthIsValid &&
          audioDurationIsValid &&
          checklistItems.every((item) => item.isValid) &&
          hasUniqueChecklistIds &&
          tags.every((tag) => tag.trim().isNotEmpty);

  // Display helpers
  String get displayTitle {
    final value = title.trim();
    if (value.isNotEmpty) return value;

    switch (type) {
      case NoteType.text:
        return 'Untitled note';
      case NoteType.checklist:
        return 'Untitled checklist';
      case NoteType.voice:
        return 'Voice note';
    }
  }

  String get displayContent {
    final value = content.trim();
    if (value.isNotEmpty) return value;

    if (isChecklist && checklistItems.isNotEmpty) {
      return checklistItems.map((item) => item.title).join(', ');
    }
    if (isVoiceNote) return 'Voice recording';
    return 'No content';
  }

  String get previewContent {
    final value = displayContent.replaceAll(RegExp(r'\s+'), ' ');
    return value.length > 120 ? '${value.substring(0, 117)}...' : value;
  }

  String get displayCategory =>
      hasCategory ? category!.trim() : 'Uncategorized';

  String get priorityLabel {
    switch (priority) {
      case NotePriority.low:
        return 'Low';
      case NotePriority.normal:
        return 'Normal';
      case NotePriority.high:
        return 'High';
      case NotePriority.urgent:
        return 'Urgent';
    }
  }

  String get typeLabel {
    switch (type) {
      case NoteType.text:
        return 'Text';
      case NoteType.checklist:
        return 'Checklist';
      case NoteType.voice:
        return 'Voice';
    }
  }

  String get statusLabel {
    switch (status) {
      case NoteStatus.active:
        return 'Active';
      case NoteStatus.archived:
        return 'Archived';
      case NoteStatus.deleted:
        return 'Deleted';
    }
  }

  // Checklist operations
  NoteModel addChecklistItem(NoteChecklistItem item) {
    if (!isChecklist) {
      throw StateError('Checklist items can only be added to checklist notes.');
    }
    if (!item.isValid) throw ArgumentError('Invalid checklist item.');
    if (checklistItems.any((existing) => existing.id == item.id)) {
      throw StateError('Checklist item already exists.');
    }

    return copyWith(
      checklistItems: [...checklistItems, item],
      updatedAt: DateTime.now(),
    );
  }

  NoteModel updateChecklistItem(NoteChecklistItem item) {
    if (!isChecklist) throw StateError('This note is not a checklist.');
    if (!item.isValid) throw ArgumentError('Invalid checklist item.');
    if (!checklistItems.any((existing) => existing.id == item.id)) {
      throw StateError('Checklist item was not found.');
    }

    return copyWith(
      checklistItems: checklistItems
          .map((existing) => existing.id == item.id ? item : existing)
          .toList(),
      updatedAt: DateTime.now(),
    );
  }

  NoteModel removeChecklistItem(String itemId) {
    if (!isChecklist) throw StateError('This note is not a checklist.');
    return copyWith(
      checklistItems: checklistItems
          .where((item) => item.id != itemId)
          .toList(),
      updatedAt: DateTime.now(),
    );
  }

  // Pin and favourite operations
  NoteModel pin() => copyWith(isPinned: true, updatedAt: DateTime.now());
  NoteModel unpin() => copyWith(isPinned: false, updatedAt: DateTime.now());
  NoteModel togglePin() =>
      copyWith(isPinned: !isPinned, updatedAt: DateTime.now());
  NoteModel favorite() =>
      copyWith(isFavorite: true, updatedAt: DateTime.now());
  NoteModel unfavorite() =>
      copyWith(isFavorite: false, updatedAt: DateTime.now());
  NoteModel toggleFavorite() =>
      copyWith(isFavorite: !isFavorite, updatedAt: DateTime.now());

  // State operations
  NoteModel archive() {
    final now = DateTime.now();
    return copyWith(
      status: NoteStatus.archived,
      archivedAt: now,
      updatedAt: now,
      clearDeletedAt: true,
    );
  }

  NoteModel restore() => copyWith(
    status: NoteStatus.active,
    updatedAt: DateTime.now(),
    clearArchivedAt: true,
    clearDeletedAt: true,
  );

  /// Soft delete; the note remains available to the trash screen.
  NoteModel moveToTrash() {
    final now = DateTime.now();
    return copyWith(
      status: NoteStatus.deleted,
      deletedAt: now,
      updatedAt: now,
    );
  }

  /// Restore a note from trash to the active notes list.
  NoteModel restoreFromTrash() => copyWith(
    status: NoteStatus.active,
    updatedAt: DateTime.now(),
    clearDeletedAt: true,
    clearArchivedAt: true,
  );

  // Copy with
  NoteModel copyWith({
    String? id,
    String? userId,
    String? title,
    String? content,
    NoteType? type,
    NoteStatus? status,
    NotePriority? priority,
    String? category,
    bool clearCategory = false,
    List<String>? tags,
    List<NoteChecklistItem>? checklistItems,
    bool? isPinned,
    bool? isFavorite,
    String? audioFilePath,
    bool clearAudioFilePath = false,
    int? audioDurationSeconds,
    bool clearAudioDuration = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? archivedAt,
    bool clearArchivedAt = false,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    DateTime? reminderAt,
    bool clearReminderAt = false,
    Map<String, dynamic>? metadata,
  }) {
    return NoteModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      content: content ?? this.content,
      type: type ?? this.type,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      category: clearCategory ? null : category ?? this.category,
      tags: tags ?? this.tags,
      checklistItems: checklistItems ?? this.checklistItems,
      isPinned: isPinned ?? this.isPinned,
      isFavorite: isFavorite ?? this.isFavorite,
      audioFilePath: clearAudioFilePath
          ? null
          : audioFilePath ?? this.audioFilePath,
      audioDurationSeconds: clearAudioDuration
          ? null
          : audioDurationSeconds ?? this.audioDurationSeconds,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      archivedAt: clearArchivedAt ? null : archivedAt ?? this.archivedAt,
      deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
      reminderAt: clearReminderAt ? null : reminderAt ?? this.reminderAt,
      metadata: metadata ?? this.metadata,
    );
  }

  // JSON serialization (keys retained for existing local data compatibility)
  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'title': title,
    'content': content,
    'type': type.name,
    'status': status.name,
    'priority': priority.name,
    'category': category,
    'tags': tags,
    'checklistItems': checklistItems.map((item) => item.toJson()).toList(),
    'isPinned': isPinned,
    'isFavorite': isFavorite,
    'audioFilePath': audioFilePath,
    'audioDurationSeconds': audioDurationSeconds,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'archivedAt': archivedAt?.toIso8601String(),
    'deletedAt': deletedAt?.toIso8601String(),
    'reminderAt': reminderAt?.toIso8601String(),
    'metadata': metadata,
  };

  factory NoteModel.fromJson(Map<String, dynamic> json) {
    return NoteModel(
      id: _stringValue(json['id']),
      userId: _stringValue(json['userId']),
      title: _stringValue(json['title']),
      content: _stringValue(json['content']),
      type: _enumValue(NoteType.values, json['type'], NoteType.text),
      status: _enumValue(NoteStatus.values, json['status'], NoteStatus.active),
      priority: _enumValue(
        NotePriority.values,
        json['priority'],
        NotePriority.normal,
      ),
      category: json['category'] is String ? json['category'] as String : null,
      tags: _stringList(json['tags']),
      checklistItems: _checklistList(json['checklistItems']),
      isPinned: _boolValue(json['isPinned'], false),
      isFavorite: _boolValue(json['isFavorite'], false),
      audioFilePath:
      json['audioFilePath'] is String ? json['audioFilePath'] as String : null,
      audioDurationSeconds: json['audioDurationSeconds'] == null
          ? null
          : _intValue(json['audioDurationSeconds'], 0),
      createdAt: _dateValue(json['createdAt']),
      updatedAt: _dateValue(json['updatedAt']),
      archivedAt: _nullableDateValue(json['archivedAt']),
      deletedAt: _nullableDateValue(json['deletedAt']),
      reminderAt: _nullableDateValue(json['reminderAt']),
      metadata: _mapValue(json['metadata']),
    );
  }

  static String _stringValue(dynamic value) => value is String ? value : '';

  static bool _boolValue(dynamic value, bool fallback) =>
      value is bool ? value : fallback;

  static int _intValue(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num && value.isFinite) return value.toInt();
    return fallback;
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) return <String>[];
    return value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList();
  }

  static List<NoteChecklistItem> _checklistList(dynamic value) {
    if (value is! List) return <NoteChecklistItem>[];
    return value
        .whereType<Map>()
        .map((item) => NoteChecklistItem.fromJson(
      Map<String, dynamic>.from(item),
    ))
        .where((item) => item.isValid)
        .toList();
  }

  static DateTime _dateValue(dynamic value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }

  static DateTime? _nullableDateValue(dynamic value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  static Map<String, dynamic> _mapValue(dynamic value) {
    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), item));
    }
    return <String, dynamic>{};
  }

  static T _enumValue<T extends Enum>(List<T> values, dynamic value, T fallback) {
    if (value is! String) return fallback;
    for (final item in values) {
      if (item.name == value) return item;
    }
    return fallback;
  }
}

/// A single item inside a checklist note.
class NoteChecklistItem {
  final String id;
  final String title;
  final bool isCompleted;
  final DateTime createdAt;
  final DateTime? completedAt;

  const NoteChecklistItem({
    required this.id,
    required this.title,
    this.isCompleted = false,
    required this.createdAt,
    this.completedAt,
  });

  bool get isValid => id.trim().isNotEmpty && title.trim().isNotEmpty;

  NoteChecklistItem copyWith({
    String? id,
    String? title,
    bool? isCompleted,
    DateTime? createdAt,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) {
    return NoteChecklistItem(
      id: id ?? this.id,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
      createdAt: createdAt ?? this.createdAt,
      completedAt: clearCompletedAt ? null : completedAt ?? this.completedAt,
    );
  }

  NoteChecklistItem toggleCompleted() {
    final completed = !isCompleted;
    return copyWith(
      isCompleted: completed,
      completedAt: completed ? DateTime.now() : null,
      clearCompletedAt: !completed,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'isCompleted': isCompleted,
    'createdAt': createdAt.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
  };

  factory NoteChecklistItem.fromJson(Map<String, dynamic> json) {
    return NoteChecklistItem(
      id: json['id'] is String ? json['id'] as String : '',
      title: json['title'] is String ? json['title'] as String : '',
      isCompleted: json['isCompleted'] is bool
          ? json['isCompleted'] as bool
          : false,
      createdAt: _parseDate(json['createdAt']),
      completedAt: _parseNullableDate(json['completedAt']),
    );
  }

  static DateTime _parseDate(dynamic value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }

  static DateTime? _parseNullableDate(dynamic value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}
