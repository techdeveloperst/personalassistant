import 'dart:convert';

/// Local note models used by Kutty's Organizer module.
///
/// Notes are stored locally. This model deliberately contains no cloud/AI
/// dependencies and keeps the existing NoteModel API compatible with the
/// NotesProvider, NotesService, AddNoteScreen and NoteCard implementations.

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

class NoteModel {
  final String id;
  final String userId;

  final String title;
  final String content;

  final NoteType type;
  final NoteStatus status;
  final NotePriority priority;

  /// Optional category and tags.
  final String? category;
  final List<String> tags;

  /// Checklist items, used when [type] is [NoteType.checklist].
  final List<NoteChecklistItem> checklistItems;

  /// Pin and favourite options.
  final bool isPinned;
  final bool isFavorite;

  /// Privacy controls.
  ///
  /// Sensitive notes should not be exposed in previews, voice suggestions,
  /// command history, or lock-screen content.
  final bool isSensitive;

  /// Whether Kutty may read this note aloud.
  ///
  /// This is a user preference only; it does not bypass Android permissions,
  /// device-lock restrictions, or other privacy safeguards.
  final bool allowReadAloud;

  /// Optional display colour, stored as a hex string (for example #7657E8).
  final String? colorHex;

  /// Optional voice-note information.
  final String? audioFilePath;
  final int? audioDurationSeconds;

  /// Reminder state.
  final DateTime? reminderAt;
  final bool isReminderCompleted;

  /// Whether the note/checklist has been manually marked completed.
  final bool isCompleted;

  /// Origin of the note: manual, voice, quick_action, imported, etc.
  final String source;

  /// Timestamps.
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? archivedAt;
  final DateTime? deletedAt;

  /// Optional additional local metadata.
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
    this.isSensitive = false,
    this.allowReadAloud = true,
    this.colorHex,
    this.audioFilePath,
    this.audioDurationSeconds,
    this.reminderAt,
    this.isReminderCompleted = false,
    this.isCompleted = false,
    this.source = 'manual',
    required this.createdAt,
    required this.updatedAt,
    this.archivedAt,
    this.deletedAt,
    this.metadata = const {},
  });

  // ---------------------------------------------------------------------------
  // BASIC GETTERS
  // ---------------------------------------------------------------------------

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
    return reminder != null &&
        !isReminderCompleted &&
        !reminder.isAfter(DateTime.now()) &&
        isActive &&
        !isDeleted;
  }

  int get checklistTotalCount => checklistItems.length;

  int get checklistCompletedCount =>
      checklistItems.where((item) => item.isCompleted).length;

  int get checklistPendingCount =>
      checklistTotalCount - checklistCompletedCount;

  double get checklistProgress {
    if (checklistItems.isEmpty) return 0;
    return checklistCompletedCount / checklistTotalCount;
  }

  bool get isChecklistCompleted =>
      checklistItems.isNotEmpty &&
          checklistCompletedCount == checklistTotalCount;

  bool get hasValidColor {
    final value = colorHex?.trim();
    if (value == null || value.isEmpty) return true;
    return RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$')
        .hasMatch(value);
  }

  bool get isValid {
    return id.trim().isNotEmpty &&
        userId.trim().isNotEmpty &&
        title.trim().length <= 200 &&
        content.length <= 1000000 &&
        categoryLengthIsValid &&
        audioDurationIsValid &&
        hasValidColor &&
        source.trim().isNotEmpty &&
        checklistItems.every((item) => item.isValid) &&
        _hasUniqueChecklistIds &&
        tags.every((tag) => tag.trim().isNotEmpty);
  }

  bool get _hasUniqueChecklistIds {
    final ids = checklistItems.map((item) => item.id).toSet();
    return ids.length == checklistItems.length;
  }

  bool get categoryLengthIsValid =>
      category == null || category!.trim().length <= 80;

  bool get audioDurationIsValid =>
      audioDurationSeconds == null || audioDurationSeconds! >= 0;

  // ---------------------------------------------------------------------------
  // DISPLAY HELPERS
  // ---------------------------------------------------------------------------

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
    if (isSensitive) return 'Sensitive note';

    final value = content.trim();
    if (value.isNotEmpty) return value;

    if (isChecklist && checklistItems.isNotEmpty) {
      return checklistItems.map((item) => item.title).join(', ');
    }

    if (isVoiceNote) return 'Voice recording';
    return 'No content';
  }

  String get previewContent {
    if (isSensitive) return 'Sensitive note — preview hidden';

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

  // ---------------------------------------------------------------------------
  // CHECKLIST OPERATIONS
  // ---------------------------------------------------------------------------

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

    final exists = checklistItems.any((existing) => existing.id == item.id);
    if (!exists) throw StateError('Checklist item was not found.');

    return copyWith(
      checklistItems: checklistItems
          .map((existing) => existing.id == item.id ? item : existing)
          .toList(),
      updatedAt: DateTime.now(),
    );
  }

  NoteModel removeChecklistItem(String itemId) {
    return copyWith(
      checklistItems:
      checklistItems.where((item) => item.id != itemId).toList(),
      updatedAt: DateTime.now(),
    );
  }

  NoteModel toggleChecklistItem(String itemId) {
    final index = checklistItems.indexWhere((item) => item.id == itemId);
    if (index < 0) throw StateError('Checklist item was not found.');

    final updated = List<NoteChecklistItem>.from(checklistItems);
    updated[index] = updated[index].toggleCompleted();

    return copyWith(
      checklistItems: updated,
      updatedAt: DateTime.now(),
      isCompleted: updated.isNotEmpty &&
          updated.every((item) => item.isCompleted),
    );
  }

  // ---------------------------------------------------------------------------
  // STATE OPERATIONS
  // ---------------------------------------------------------------------------

  NoteModel pin() => copyWith(isPinned: true, updatedAt: DateTime.now());
  NoteModel unpin() => copyWith(isPinned: false, updatedAt: DateTime.now());
  NoteModel togglePin() =>
      copyWith(isPinned: !isPinned, updatedAt: DateTime.now());

  NoteModel favorite() => copyWith(isFavorite: true, updatedAt: DateTime.now());
  NoteModel unfavorite() =>
      copyWith(isFavorite: false, updatedAt: DateTime.now());
  NoteModel toggleFavorite() =>
      copyWith(isFavorite: !isFavorite, updatedAt: DateTime.now());

  NoteModel markCompleted() =>
      copyWith(isCompleted: true, updatedAt: DateTime.now());
  NoteModel markIncomplete() =>
      copyWith(isCompleted: false, updatedAt: DateTime.now());
  NoteModel toggleCompleted() =>
      copyWith(isCompleted: !isCompleted, updatedAt: DateTime.now());

  NoteModel completeReminder() => copyWith(
    isReminderCompleted: true,
    updatedAt: DateTime.now(),
  );

  NoteModel resetReminder() => copyWith(
    isReminderCompleted: false,
    updatedAt: DateTime.now(),
  );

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

  /// Soft delete. The note remains available for the trash screen.
  NoteModel moveToTrash() {
    final now = DateTime.now();
    return copyWith(
      status: NoteStatus.deleted,
      deletedAt: now,
      updatedAt: now,
    );
  }

  /// Restore a note from the trash.
  NoteModel restoreFromTrash() => copyWith(
    status: NoteStatus.active,
    updatedAt: DateTime.now(),
    clearDeletedAt: true,
    clearArchivedAt: true,
  );

  // ---------------------------------------------------------------------------
  // COPY WITH
  // ---------------------------------------------------------------------------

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
    bool? isSensitive,
    bool? allowReadAloud,
    String? colorHex,
    bool clearColorHex = false,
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
    bool? isReminderCompleted,
    bool? isCompleted,
    String? source,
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
      category: clearCategory ? null : (category ?? this.category),
      tags: tags ?? this.tags,
      checklistItems: checklistItems ?? this.checklistItems,
      isPinned: isPinned ?? this.isPinned,
      isFavorite: isFavorite ?? this.isFavorite,
      isSensitive: isSensitive ?? this.isSensitive,
      allowReadAloud: allowReadAloud ?? this.allowReadAloud,
      colorHex: clearColorHex ? null : (colorHex ?? this.colorHex),
      audioFilePath: clearAudioFilePath
          ? null
          : (audioFilePath ?? this.audioFilePath),
      audioDurationSeconds: clearAudioDuration
          ? null
          : (audioDurationSeconds ?? this.audioDurationSeconds),
      reminderAt: clearReminderAt ? null : (reminderAt ?? this.reminderAt),
      isReminderCompleted: isReminderCompleted ?? this.isReminderCompleted,
      isCompleted: isCompleted ?? this.isCompleted,
      source: source ?? this.source,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      archivedAt:
      clearArchivedAt ? null : (archivedAt ?? this.archivedAt),
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      metadata: metadata ?? this.metadata,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON SERIALIZATION
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'title': title,
    'content': content,
    'type': type.name,
    'status': status.name,
    'priority': priority.name,
    'category': category,
    'tags': List<String>.from(tags),
    'checklistItems': checklistItems.map((item) => item.toJson()).toList(),
    'isPinned': isPinned,
    'isFavorite': isFavorite,
    'isSensitive': isSensitive,
    'allowReadAloud': allowReadAloud,
    'colorHex': colorHex,
    'audioFilePath': audioFilePath,
    'audioDurationSeconds': audioDurationSeconds,
    'reminderAt': reminderAt?.toIso8601String(),
    'isReminderCompleted': isReminderCompleted,
    'isCompleted': isCompleted,
    'source': source,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'archivedAt': archivedAt?.toIso8601String(),
    'deletedAt': deletedAt?.toIso8601String(),
    'metadata': Map<String, dynamic>.from(metadata),
  };

  factory NoteModel.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();

    return NoteModel(
      id: _stringValue(_read(json, 'id', 'note_id')),
      userId: _stringValue(_read(json, 'userId', 'user_id')),
      title: _stringValue(json['title']),
      content: _stringValue(json['content']),
      type: _enumValue(NoteType.values, json['type'], NoteType.text),
      status: _enumValue(NoteStatus.values, json['status'], NoteStatus.active),
      priority: _enumValue(
        NotePriority.values,
        json['priority'],
        NotePriority.normal,
      ),
      category: _nullableString(json['category']),
      tags: _stringList(_read(json, 'tags', 'tagsJson', 'tags_json')),
      checklistItems: _checklistList(
        _read(json, 'checklistItems', 'checklist_items'),
      ),
      isPinned: _boolValue(_read(json, 'isPinned', 'is_pinned'), false),
      isFavorite: _boolValue(
        _read(json, 'isFavorite', 'isFavourite', 'is_favourite'),
        false,
      ),
      isSensitive: _boolValue(
        _read(json, 'isSensitive', 'is_sensitive'),
        false,
      ),
      allowReadAloud: _boolValue(
        _read(json, 'allowReadAloud', 'allow_read_aloud'),
        true,
      ),
      colorHex: _nullableString(_read(json, 'colorHex', 'color_hex')),
      audioFilePath: _nullableString(
        _read(json, 'audioFilePath', 'audio_file_path'),
      ),
      audioDurationSeconds: _nullableInt(
        _read(json, 'audioDurationSeconds', 'audio_duration_seconds'),
      ),
      reminderAt: _dateOrNull(_read(json, 'reminderAt', 'reminder_at')),
      isReminderCompleted: _boolValue(
        _read(json, 'isReminderCompleted', 'is_reminder_completed'),
        false,
      ),
      isCompleted: _boolValue(
        _read(json, 'isCompleted', 'is_completed'),
        false,
      ),
      source: _stringValue(json['source']).trim().isEmpty
          ? 'manual'
          : _stringValue(json['source']),
      createdAt: _dateValue(
        _read(json, 'createdAt', 'created_at'),
        fallback: now,
      ),
      updatedAt: _dateValue(
        _read(json, 'updatedAt', 'updated_at'),
        fallback: now,
      ),
      archivedAt: _dateOrNull(_read(json, 'archivedAt', 'archived_at')),
      deletedAt: _dateOrNull(_read(json, 'deletedAt', 'deleted_at')),
      metadata: _mapValue(json['metadata']),
    );
  }

  static dynamic _read(Map<String, dynamic> json, String key,
      [String? second, String? third]) {
    if (json.containsKey(key)) return json[key];
    if (second != null && json.containsKey(second)) return json[second];
    if (third != null && json.containsKey(third)) return json[third];
    return null;
  }

  static String _stringValue(dynamic value) =>
      value is String ? value : '';

  static String? _nullableString(dynamic value) {
    if (value is! String || value.trim().isEmpty) return null;
    return value;
  }

  static bool _boolValue(dynamic value, bool fallback) =>
      value is bool ? value : fallback;

  static int? _nullableInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static List<String> _stringList(dynamic value) {
    dynamic decoded = value;
    if (value is String) {
      try {
        decoded = _decodeJson(value);
      } catch (_) {
        decoded = value.split(',');
      }
    }
    if (decoded is! List) return [];

    final result = <String>[];
    final seen = <String>{};
    for (final item in decoded) {
      if (item is! String) continue;
      final cleaned = item.trim();
      if (cleaned.isNotEmpty && seen.add(cleaned)) result.add(cleaned);
    }
    return result;
  }

  static List<NoteChecklistItem> _checklistList(dynamic value) {
    dynamic decoded = value;
    if (value is String) {
      try {
        decoded = _decodeJson(value);
      } catch (_) {
        return [];
      }
    }
    if (decoded is! List) return [];

    final items = <NoteChecklistItem>[];
    final ids = <String>{};
    for (final item in decoded) {
      if (item is! Map) continue;
      try {
        final parsed = NoteChecklistItem.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (parsed.isValid && ids.add(parsed.id)) items.add(parsed);
      } catch (_) {
        // Ignore one malformed item rather than losing the whole note.
      }
    }
    return items;
  }

  static dynamic _decodeJson(String value) {
    // Kept dependency-free so the model can be used in pure Dart tests.
    // JSON decoding is implemented below through the standard converter.
    return _jsonDecode(value);
  }

  static DateTime _dateValue(dynamic value, {required DateTime fallback}) =>
      _dateOrNull(value) ?? fallback;

  static DateTime? _dateOrNull(dynamic value) {
    if (value is DateTime) return value;
    if (value is num) {
      // Support both seconds and milliseconds epoch values.
      final raw = value.toInt();
      final milliseconds = raw.abs() < 100000000000 ? raw * 1000 : raw;
      try {
        return DateTime.fromMillisecondsSinceEpoch(milliseconds);
      } catch (_) {
        return null;
      }
    }
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
      final numeric = int.tryParse(value);
      if (numeric != null) return _dateOrNull(numeric);
    }
    return null;
  }

  static Map<String, dynamic> _mapValue(dynamic value) {
    dynamic decoded = value;
    if (value is String) {
      try {
        decoded = _decodeJson(value);
      } catch (_) {
        return {};
      }
    }
    if (decoded is Map<String, dynamic>) {
      return Map<String, dynamic>.from(decoded);
    }
    if (decoded is Map) {
      return decoded.map((key, item) => MapEntry(key.toString(), item));
    }
    return {};
  }

  static T _enumValue<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    if (value is! String) return fallback;
    final normalized = value.trim().split('.').last.toLowerCase();
    for (final item in values) {
      if (item.name.toLowerCase() == normalized) return item;
    }
    return fallback;
  }
}

// =============================================================================
// CHECKLIST ITEM MODEL
// =============================================================================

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

  bool get isValid =>
      id.trim().isNotEmpty && title.trim().isNotEmpty && title.trim().length <= 500;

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
      completedAt:
      clearCompletedAt ? null : (completedAt ?? this.completedAt),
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
    final now = DateTime.now();
    return NoteChecklistItem(
      id: json['id'] is String ? json['id'] as String : '',
      title: json['title'] is String ? json['title'] as String : '',
      isCompleted: json['isCompleted'] is bool
          ? json['isCompleted'] as bool
          : (json['is_completed'] is bool
          ? json['is_completed'] as bool
          : false),
      createdAt: _parseDate(json['createdAt'] ?? json['created_at']) ?? now,
      completedAt: _parseDate(
        json['completedAt'] ?? json['completed_at'],
      ),
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value is DateTime) return value;
    if (value is num) {
      final raw = value.toInt();
      return DateTime.fromMillisecondsSinceEpoch(
        raw.abs() < 100000000000 ? raw * 1000 : raw,
      );
    }
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}

// Standard-library JSON decoder kept in a top-level helper.
dynamic _jsonDecode(String value) {
  return _NoteJsonDecoder.decode(value);
}

// A tiny bridge avoids adding package dependencies to this model file.
class _NoteJsonDecoder {
  static dynamic decode(String value) {
    return jsonDecode(value);
  }
}
