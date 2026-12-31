import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../database/app_database.dart';
import '../../features/notes/models/note_model.dart';

/// Result statuses for local note operations.
enum NotesRepositoryStatus {
  success,
  invalidInput,
  notAuthenticated,
  noteNotFound,
  error,
}

/// Result returned by [NotesRepository].
class NotesRepositoryResult<T> {
  const NotesRepositoryResult({
    required this.status,
    this.data,
    this.message,
  });

  final NotesRepositoryStatus status;
  final T? data;
  final String? message;

  bool get isSuccess => status == NotesRepositoryStatus.success;
  bool get isFailure => !isSuccess;

  factory NotesRepositoryResult.success(
      T data, {
        String? message,
      }) {
    return NotesRepositoryResult<T>(
      status: NotesRepositoryStatus.success,
      data: data,
      message: message ?? 'Operation completed successfully.',
    );
  }

  factory NotesRepositoryResult.failure(
      NotesRepositoryStatus status,
      String message,
      ) {
    return NotesRepositoryResult<T>(
      status: status,
      message: message,
    );
  }
}

/// Repository facade for Kutty's chosen local notes implementation.
///
/// Complete [NoteModel] records are stored as JSON in the registered Drift
/// `kutty_note_records` table. The old integer-ID `notes` table is retained
/// unchanged as a legacy table and is not used for new Organizer operations.
///
/// The current user ID is a String because the selected NoteModel and
/// NotesDataSource contract use String IDs. All reads and writes are scoped
/// to that user. The AppDatabase remains owned by the application.
///
/// Notes are local-only: no network or AI API is used.
class NotesRepository {
  NotesRepository({
    required AppDatabase database,
    required String? Function() currentUserId,
  })  : _database = database,
        _currentUserId = currentUserId;

  final AppDatabase _database;
  final String? Function() _currentUserId;

  static const int maximumTitleLength = 200;
  static const int maximumContentLength = 1000000;
  static const int maximumCategoryLength = 80;
  static const int maximumTagLength = 80;
  static const int maximumTags = 50;

  static int _idSequence = 0;

  String? get userId {
    final value = _currentUserId()?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  String? get _authenticatedUserId => userId;

  // ---------------------------------------------------------------------------
  // NOTESDATASOURCE CONTRACT
  // ---------------------------------------------------------------------------

  Future<List<NoteModel>> getNotesForUser({required String userId}) async {
    final ownerId = _validateUserId(userId);
    final currentId = _authenticatedUserId;
    if (currentId == null || currentId != ownerId) {
      throw StateError('Cannot read notes for a different or unauthenticated user.');
    }
    return _readNotes(ownerId);
  }

  Future<void> insertNote(NoteModel note) async {
    _validateNote(note);
    _ensureCurrentUser(note.userId);
    await _insertNote(note);
  }

  Future<void> persistUpdatedNote(NoteModel note) async {
    _validateNote(note);
    _ensureCurrentUser(note.userId);
    await _updateNote(note);
  }

  Future<void> deleteNote({
    required String userId,
    required String noteId,
  }) async {
    final ownerId = _validateUserId(userId);
    _ensureCurrentUser(ownerId);
    final existing = await getNoteById(noteId);
    if (existing == null) {
      throw StateError('Note not found.');
    }
    // This contract is a permanent delete. Normal UI deletion should use
    // moveToTrash(), preserving the note for the Trash screen.
    await _deleteNote(ownerId, _validateNoteId(noteId));
  }

  Future<void> deleteAllNotes({
    required String userId,
    required NoteStatus status,
  }) async {
    final ownerId = _validateUserId(userId);
    _ensureCurrentUser(ownerId);
    await _deleteNotesByStatus(ownerId, status);
  }

  // ---------------------------------------------------------------------------
  // CREATE / READ
  // ---------------------------------------------------------------------------

  Future<NotesRepositoryResult<NoteModel>> createNote({
    String? id,
    required String title,
    String content = '',
    NoteType type = NoteType.text,
    NotePriority priority = NotePriority.normal,
    String? category,
    List<String> tags = const <String>[],
    List<NoteChecklistItem> checklistItems = const <NoteChecklistItem>[],
    bool isPinned = false,
    bool isFavorite = false,
    bool isSensitive = false,
    bool allowReadAloud = true,
    String? colorHex,
    String? audioFilePath,
    int? audioDurationSeconds,
    DateTime? reminderAt,
    bool isReminderCompleted = false,
    bool isCompleted = false,
    String source = 'manual',
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    final ownerId = _authenticatedUserId;
    if (ownerId == null) {
      return _failure(NotesRepositoryStatus.notAuthenticated, 'Please sign in before creating a note.');
    }

    final cleanTitle = title.trim();
    final cleanContent = content;
    final cleanCategory = _cleanOptional(category);
    final cleanTags = _normaliseTags(tags);
    final cleanSource = source.trim().isEmpty ? 'manual' : source.trim();

    final validation = _validateFields(
      title: cleanTitle,
      content: cleanContent,
      category: cleanCategory,
      tags: cleanTags,
      colorHex: colorHex,
      source: cleanSource,
      audioDurationSeconds: audioDurationSeconds,
      type: type,
      checklistItems: checklistItems,
      reminderAt: reminderAt,
    );
    if (validation != null) {
      return _failure(NotesRepositoryStatus.invalidInput, validation);
    }

    final now = DateTime.now();
    final note = NoteModel(
      id: id == null || id.trim().isEmpty ? _newNoteId() : _validateNoteId(id),
      userId: ownerId,
      title: cleanTitle,
      content: cleanContent,
      type: type,
      priority: priority,
      category: cleanCategory,
      tags: cleanTags,
      checklistItems: List<NoteChecklistItem>.unmodifiable(checklistItems),
      isPinned: isPinned,
      isFavorite: isFavorite,
      isSensitive: isSensitive,
      allowReadAloud: isSensitive ? false : allowReadAloud,
      colorHex: colorHex,
      audioFilePath: audioFilePath,
      audioDurationSeconds: audioDurationSeconds,
      reminderAt: reminderAt,
      isReminderCompleted: isReminderCompleted,
      isCompleted: isCompleted,
      source: cleanSource,
      createdAt: now,
      updatedAt: now,
      metadata: Map<String, dynamic>.unmodifiable(metadata),
    );

    try {
      _validateNote(note);
      await _insertNote(note);
      return NotesRepositoryResult.success(note, message: 'Note created successfully.');
    } on ArgumentError catch (error) {
      return _failure(NotesRepositoryStatus.invalidInput, error.message.toString());
    } catch (_) {
      return _failure(NotesRepositoryStatus.error, 'Unable to create the note.');
    }
  }

  Future<NoteModel?> getNoteById(String noteId, {bool includeDeleted = true}) async {
    final ownerId = _authenticatedUserId;
    if (ownerId == null) return null;
    final id = _safeNoteId(noteId);
    if (id == null) return null;

    try {
      final notes = await _readNotes(ownerId);
      for (final note in notes) {
        if (note.id == id && (includeDeleted || !note.isDeleted)) return note;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<List<NoteModel>> getNotes({
    NoteStatus? status,
    bool includeArchived = true,
    bool includeDeleted = false,
    bool includeCompleted = true,
    bool includeSensitive = true,
    bool pinnedFirst = true,
  }) async {
    final ownerId = _authenticatedUserId;
    if (ownerId == null) return const <NoteModel>[];

    try {
      final notes = await _readNotes(ownerId);
      final filtered = notes.where((note) {
        if (status != null && note.status != status) return false;
        if (status == null && !includeDeleted && note.isDeleted) return false;
        if (!includeArchived && note.isArchived) return false;
        if (!includeCompleted && note.isCompleted) return false;
        if (!includeSensitive && note.isSensitive) return false;
        return true;
      }).toList();

      filtered.sort((a, b) {
        if (pinnedFirst && a.isPinned != b.isPinned) {
          return a.isPinned ? -1 : 1;
        }
        return b.updatedAt.compareTo(a.updatedAt);
      });
      return List<NoteModel>.unmodifiable(filtered);
    } catch (_) {
      return const <NoteModel>[];
    }
  }

  Future<List<NoteModel>> getActiveNotes({
    bool includeCompleted = true,
    bool includeSensitive = true,
  }) {
    return getNotes(
      status: NoteStatus.active,
      includeCompleted: includeCompleted,
      includeSensitive: includeSensitive,
    );
  }

  Future<List<NoteModel>> getArchivedNotes({bool includeSensitive = true}) {
    return getNotes(status: NoteStatus.archived, includeSensitive: includeSensitive);
  }

  Future<List<NoteModel>> getDeletedNotes({bool includeSensitive = true}) {
    return getNotes(status: NoteStatus.deleted, includeSensitive: includeSensitive);
  }

  Future<List<NoteModel>> getPinnedNotes() async {
    final notes = await getNotes(includeArchived: false);
    return List<NoteModel>.unmodifiable(notes.where((note) => note.isPinned));
  }

  Future<List<NoteModel>> getFavouriteNotes() async {
    final notes = await getNotes(includeArchived: false);
    return List<NoteModel>.unmodifiable(notes.where((note) => note.isFavorite));
  }

  Future<List<NoteModel>> getFavoriteNotes() => getFavouriteNotes();

  Future<List<NoteModel>> getCompletedNotes() async {
    final notes = await getNotes(includeArchived: true);
    return List<NoteModel>.unmodifiable(notes.where((note) => note.isCompleted));
  }

  // ---------------------------------------------------------------------------
  // UPDATE
  // ---------------------------------------------------------------------------

  Future<NotesRepositoryResult<NoteModel>> updateNoteDetails({
    required String noteId,
    String? title,
    String? content,
    NoteType? type,
    NotePriority? priority,
    String? category,
    bool clearCategory = false,
    List<String>? tags,
    List<NoteChecklistItem>? checklistItems,
    String? colorHex,
    bool clearColor = false,
    String? audioFilePath,
    bool clearAudioFile = false,
    int? audioDurationSeconds,
    bool clearAudioDuration = false,
    DateTime? reminderAt,
    bool clearReminder = false,
    bool? isSensitive,
    bool? allowReadAloud,
    bool? isCompleted,
    Map<String, dynamic>? metadata,
  }) async {
    final existing = await getNoteById(noteId, includeDeleted: false);
    if (existing == null) {
      return _failure(NotesRepositoryStatus.noteNotFound, 'Note not found.');
    }

    final sensitive = isSensitive ?? existing.isSensitive;
    final updated = existing.copyWith(
      title: title?.trim(),
      content: content,
      type: type,
      priority: priority,
      category: category,
      clearCategory: clearCategory,
      tags: tags == null ? null : _normaliseTags(tags),
      checklistItems: checklistItems,
      colorHex: colorHex,
      clearColorHex: clearColor,
      audioFilePath: audioFilePath,
      clearAudioFilePath: clearAudioFile,
      audioDurationSeconds: audioDurationSeconds,
      clearAudioDuration: clearAudioDuration,
      reminderAt: reminderAt,
      clearReminderAt: clearReminder,
      isSensitive: sensitive,
      allowReadAloud: sensitive ? false : allowReadAloud,
      isCompleted: isCompleted,
      metadata: metadata,
      updatedAt: DateTime.now(),
    );

    final validation = _validateNoteResult(updated);
    if (validation != null) return _failure(NotesRepositoryStatus.invalidInput, validation);
    return _saveUpdated(updated);
  }

  /// Compatibility-friendly update entry point using the new String note ID.
  Future<NotesRepositoryResult<NoteModel>> updateNote({
    required String noteId,
    required String title,
    required String content,
    String? category,
    List<String>? tags,
    bool? isSensitive,
    bool? allowReadAloud,
    String? colorHex,
    DateTime? reminderAt,
    bool clearReminder = false,
  }) {
    return updateNoteDetails(
      noteId: noteId,
      title: title,
      content: content,
      category: category,
      tags: tags,
      isSensitive: isSensitive,
      allowReadAloud: allowReadAloud,
      colorHex: colorHex,
      reminderAt: reminderAt,
      clearReminder: clearReminder,
    );
  }

  Future<NotesRepositoryResult<NoteModel>> _saveUpdated(NoteModel note) async {
    try {
      _validateNote(note);
      _ensureCurrentUser(note.userId);
      await _updateNote(note);
      return NotesRepositoryResult.success(note, message: 'Note updated successfully.');
    } on ArgumentError catch (error) {
      return _failure(NotesRepositoryStatus.invalidInput, error.message.toString());
    } catch (_) {
      return _failure(NotesRepositoryStatus.error, 'Unable to update the note.');
    }
  }

  // ---------------------------------------------------------------------------
  // STATUS / FLAGS
  // ---------------------------------------------------------------------------

  Future<NotesRepositoryResult<NoteModel>> setPinned({
    required String noteId,
    required bool pinned,
  }) => _update(noteId, (note) => note.copyWith(isPinned: pinned, updatedAt: DateTime.now()));

  Future<NotesRepositoryResult<NoteModel>> togglePin(String noteId) =>
      _update(noteId, (note) => note.copyWith(isPinned: !note.isPinned, updatedAt: DateTime.now()));

  Future<NotesRepositoryResult<NoteModel>> setFavourite({
    required String noteId,
    required bool favourite,
  }) => setFavorite(noteId: noteId, favorite: favourite);

  Future<NotesRepositoryResult<NoteModel>> setFavorite({
    required String noteId,
    required bool favorite,
  }) => _update(noteId, (note) => note.copyWith(isFavorite: favorite, updatedAt: DateTime.now()));

  Future<NotesRepositoryResult<NoteModel>> toggleFavorite(String noteId) =>
      _update(noteId, (note) => note.copyWith(isFavorite: !note.isFavorite, updatedAt: DateTime.now()));

  Future<NotesRepositoryResult<NoteModel>> setArchived({
    required String noteId,
    required bool archived,
  }) => _update(noteId, (note) => archived ? note.archive() : note.restore());

  Future<NotesRepositoryResult<NoteModel>> archiveNote(String noteId) =>
      setArchived(noteId: noteId, archived: true);

  Future<NotesRepositoryResult<NoteModel>> restoreNote(String noteId) =>
      setArchived(noteId: noteId, archived: false);

  Future<NotesRepositoryResult<NoteModel>> setCompleted({
    required String noteId,
    required bool completed,
  }) => _update(noteId, (note) => note.copyWith(isCompleted: completed, updatedAt: DateTime.now()));

  Future<NotesRepositoryResult<NoteModel>> setSensitive({
    required String noteId,
    required bool sensitive,
  }) => _update(noteId, (note) => note.copyWith(
    isSensitive: sensitive,
    allowReadAloud: sensitive ? false : note.allowReadAloud,
    updatedAt: DateTime.now(),
  ));

  Future<NotesRepositoryResult<NoteModel>> setAllowReadAloud({
    required String noteId,
    required bool allowed,
  }) async {
    final note = await getNoteById(noteId, includeDeleted: false);
    if (note == null) return _failure(NotesRepositoryStatus.noteNotFound, 'Note not found.');
    if (note.isSensitive && allowed) {
      return _failure(NotesRepositoryStatus.invalidInput, 'Read aloud is disabled for sensitive notes.');
    }
    return _update(noteId, (value) => value.copyWith(allowReadAloud: allowed, updatedAt: DateTime.now()));
  }

  Future<NotesRepositoryResult<NoteModel>> moveToTrash(String noteId) =>
      _update(noteId, (note) => note.moveToTrash());

  Future<NotesRepositoryResult<NoteModel>> restoreFromTrash(String noteId) =>
      _update(noteId, (note) => note.restoreFromTrash());

  Future<NotesRepositoryResult<NoteModel>> restoreArchivedNote(String noteId) =>
      _update(noteId, (note) => note.restore());

  Future<NotesRepositoryResult<NoteModel>> _update(
      String noteId,
      NoteModel Function(NoteModel note) transform,
      ) async {
    final note = await getNoteById(noteId, includeDeleted: false);
    if (note == null) return _failure(NotesRepositoryStatus.noteNotFound, 'Note not found.');
    final updated = transform(note);
    final validation = _validateNoteResult(updated);
    if (validation != null) return _failure(NotesRepositoryStatus.invalidInput, validation);
    return _saveUpdated(updated);
  }

  // ---------------------------------------------------------------------------
  // CHECKLIST
  // ---------------------------------------------------------------------------

  Future<NotesRepositoryResult<NoteModel>> addChecklistItem({
    required String noteId,
    required NoteChecklistItem item,
  }) => _update(noteId, (note) => note.addChecklistItem(item));

  Future<NotesRepositoryResult<NoteModel>> updateChecklistItem({
    required String noteId,
    required NoteChecklistItem item,
  }) => _update(noteId, (note) => note.updateChecklistItem(item));

  Future<NotesRepositoryResult<NoteModel>> removeChecklistItem({
    required String noteId,
    required String itemId,
  }) => _update(noteId, (note) => note.removeChecklistItem(itemId));

  Future<NotesRepositoryResult<NoteModel>> toggleChecklistItem({
    required String noteId,
    required String itemId,
  }) => _update(noteId, (note) => note.toggleChecklistItem(itemId));

  // ---------------------------------------------------------------------------
  // REMINDERS
  // ---------------------------------------------------------------------------

  Future<NotesRepositoryResult<NoteModel>> setReminderDate({
    required String noteId,
    required DateTime reminderAt,
  }) async {
    if (!reminderAt.isAfter(DateTime.now())) {
      return _failure(NotesRepositoryStatus.invalidInput, 'Reminder date must be in the future.');
    }
    return _update(noteId, (note) => note.copyWith(
      reminderAt: reminderAt,
      clearReminderAt: false,
      isReminderCompleted: false,
      updatedAt: DateTime.now(),
    ));
  }

  Future<NotesRepositoryResult<NoteModel>> clearReminder(String noteId) =>
      _update(noteId, (note) => note.copyWith(
        clearReminderAt: true,
        isReminderCompleted: false,
        updatedAt: DateTime.now(),
      ));

  Future<NotesRepositoryResult<NoteModel>> completeReminder(String noteId) =>
      _update(noteId, (note) => note.completeReminder());

  Future<List<NoteModel>> getDueReminders({DateTime? at}) async {
    final now = at ?? DateTime.now();
    final notes = await getNotes(status: NoteStatus.active);
    return List<NoteModel>.unmodifiable(notes.where((note) =>
    note.reminderAt != null &&
        !note.isReminderCompleted &&
        !note.reminderAt!.isAfter(now)));
  }

  // ---------------------------------------------------------------------------
  // SEARCH / FILTER / CATEGORY / TAG
  // ---------------------------------------------------------------------------

  Future<List<NoteModel>> searchNotes(
      String searchQuery, {
        bool includeArchived = false,
        bool includeSensitive = false,
        bool includeDeleted = false,
      }) async {
    final query = searchQuery.trim().toLowerCase();
    final notes = await getNotes(
      includeArchived: includeArchived,
      includeDeleted: includeDeleted,
      includeSensitive: includeSensitive,
    );
    if (query.isEmpty) return notes;

    return List<NoteModel>.unmodifiable(notes.where((note) {
      if (note.isSensitive && !includeSensitive) return false;
      final searchable = <String>[
        note.title,
        note.content,
        note.category ?? '',
        ...note.tags,
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }));
  }

  Future<List<NoteModel>> getNotesByCategory(
      String category, {
        bool includeArchived = false,
        bool includeSensitive = true,
      }) async {
    final value = category.trim().toLowerCase();
    if (value.isEmpty) return const <NoteModel>[];
    final notes = await getNotes(
      includeArchived: includeArchived,
      includeSensitive: includeSensitive,
    );
    return List<NoteModel>.unmodifiable(notes.where(
          (note) => (note.category ?? '').trim().toLowerCase() == value,
    ));
  }

  Future<List<NoteModel>> getNotesByTag(
      String tag, {
        bool includeArchived = false,
        bool includeSensitive = true,
      }) async {
    final value = tag.trim().toLowerCase();
    if (value.isEmpty) return const <NoteModel>[];
    final notes = await getNotes(
      includeArchived: includeArchived,
      includeSensitive: includeSensitive,
    );
    return List<NoteModel>.unmodifiable(notes.where(
          (note) => note.tags.any((item) => item.toLowerCase() == value),
    ));
  }

  Future<NotesRepositoryResult<NoteModel>> updateTags({
    required String noteId,
    required List<String> tags,
  }) async {
    final clean = _normaliseTags(tags);
    if (clean.length > maximumTags || clean.any((tag) => tag.length > maximumTagLength)) {
      return _failure(NotesRepositoryStatus.invalidInput, 'The supplied tags exceed the allowed limits.');
    }
    return _update(noteId, (note) => note.copyWith(tags: clean, updatedAt: DateTime.now()));
  }

  Future<List<String>> getCategories() async {
    final notes = await getNotes(includeArchived: true, includeSensitive: true);
    final categories = notes
        .where((note) => note.hasCategory)
        .map((note) => note.category!.trim())
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return List<String>.unmodifiable(categories);
  }

  Future<List<String>> getAllTags() async {
    final notes = await getNotes(includeArchived: true, includeSensitive: true);
    final tags = notes.expand((note) => note.tags).toSet().toList()..sort();
    return List<String>.unmodifiable(tags);
  }

  // ---------------------------------------------------------------------------
  // DELETE / COUNTS / ACCOUNT CLEANUP
  // ---------------------------------------------------------------------------

  Future<NotesRepositoryResult<void>> permanentlyDeleteNote(String noteId) async {
    final ownerId = _authenticatedUserId;
    if (ownerId == null) return _failure(NotesRepositoryStatus.notAuthenticated, 'Please sign in first.');
    final note = await getNoteById(noteId);
    if (note == null) return _failure(NotesRepositoryStatus.noteNotFound, 'Note not found.');
    try {
      await _deleteNote(ownerId, note.id);
      return NotesRepositoryResult.success(null, message: 'Note permanently deleted.');
    } catch (_) {
      return _failure(NotesRepositoryStatus.error, 'Unable to delete the note.');
    }
  }

  Future<NotesRepositoryResult<void>> permanentlyDeleteAll({
    required NoteStatus status,
  }) async {
    final ownerId = _authenticatedUserId;
    if (ownerId == null) return _failure(NotesRepositoryStatus.notAuthenticated, 'Please sign in first.');
    try {
      await _deleteNotesByStatus(ownerId, status);
      return NotesRepositoryResult.success(null, message: 'Notes deleted successfully.');
    } catch (_) {
      return _failure(NotesRepositoryStatus.error, 'Unable to delete notes.');
    }
  }

  Future<NotesRepositoryResult<void>> deleteAllUserNotes() async {
    final ownerId = _authenticatedUserId;
    if (ownerId == null) return _failure(NotesRepositoryStatus.notAuthenticated, 'Please sign in first.');
    try {
      await _deleteAllUserNotes(ownerId);
      return NotesRepositoryResult.success(null, message: 'User notes deleted.');
    } catch (_) {
      return _failure(NotesRepositoryStatus.error, 'Unable to delete user notes.');
    }
  }

  Future<int> getNoteCount({
    NoteStatus? status,
    bool includeSensitive = true,
  }) async {
    final notes = await getNotes(
      status: status,
      includeDeleted: status == NoteStatus.deleted,
      includeArchived: status == NoteStatus.archived || status == null,
      includeSensitive: includeSensitive,
    );
    return notes.length;
  }

  Future<int> getPinnedNoteCount() async => (await getPinnedNotes()).length;
  Future<int> getFavouriteNoteCount() async => (await getFavouriteNotes()).length;
  Future<int> getFavoriteNoteCount() => getFavouriteNoteCount();

  Future<int> getStoredNoteCount() async {
    final ownerId = _authenticatedUserId;
    if (ownerId == null) return 0;
    try {
      return await _getStoredNoteCount(ownerId);
    } catch (_) {
      return 0;
    }
  }


  // ---------------------------------------------------------------------------
  // DRIFT STORAGE
  // ---------------------------------------------------------------------------

  String _encodeNote(NoteModel note) => jsonEncode(note.toJson());

  NoteModel _decodeNote(String payload) {
    final value = jsonDecode(payload);
    if (value is! Map) throw const FormatException('Invalid note payload.');
    final note = NoteModel.fromJson(Map<String, dynamic>.from(value));
    if (!note.isValid) throw const FormatException('Stored note is invalid.');
    return note;
  }

  String _utc(DateTime value) => value.toUtc().toIso8601String();

  Future<List<NoteModel>> _readNotes(String ownerId) async {
    final rows = await (_database.select(_database.notesTable)
      ..where((row) => row.userId.equals(ownerId))
      ..orderBy([
            (row) => OrderingTerm.desc(row.updatedAt),
            (row) => OrderingTerm.desc(row.createdAt),
            (row) => OrderingTerm.asc(row.noteId),
      ]))
        .get();
    final result = <NoteModel>[];
    final seen = <String>{};
    for (final row in rows) {
      try {
        final note = _decodeNote(row.payload);
        if (note.userId == ownerId && seen.add(note.id)) result.add(note);
      } catch (error) {
        // Do not log note contents; malformed rows remain available for repair.
        debugPrint('NotesRepository: skipped invalid stored note: $error');
      }
    }
    return List<NoteModel>.unmodifiable(result);
  }

  Future<void> _insertNote(NoteModel note) async {
    _validateNote(note);
    await _database.into(_database.notesTable).insert(
      NotesTableCompanion.insert(
        userId: note.userId,
        noteId: note.id,
        payload: _encodeNote(note),
        createdAt: _utc(note.createdAt),
        updatedAt: _utc(note.updatedAt),
      ),
    );
  }

  Future<void> _updateNote(NoteModel note) async {
    _validateNote(note);
    final changed = await (_database.update(_database.notesTable)
      ..where((row) => row.userId.equals(note.userId) & row.noteId.equals(note.id)))
        .write(NotesTableCompanion(
      payload: Value(_encodeNote(note)),
      updatedAt: Value(_utc(note.updatedAt)),
    ));
    if (changed == 0) throw StateError('Cannot update a note that does not exist.');
  }

  Future<void> _deleteNote(String ownerId, String noteId) async {
    await (_database.delete(_database.notesTable)
      ..where((row) => row.userId.equals(ownerId) & row.noteId.equals(noteId)))
        .go();
  }

  Future<void> _deleteNotesByStatus(String ownerId, NoteStatus status) async {
    await _database.transaction(() async {
      final notes = await _readNotes(ownerId);
      for (final note in notes.where((item) => item.status == status)) {
        await _deleteNote(ownerId, note.id);
      }
    });
  }

  Future<void> _deleteAllUserNotes(String ownerId) async {
    await (_database.delete(_database.notesTable)
      ..where((row) => row.userId.equals(ownerId)))
        .go();
  }

  Future<int> _getStoredNoteCount(String ownerId) async {
    final countExpression = _database.notesTable.noteId.count();
    final query = _database.selectOnly(_database.notesTable)
      ..addColumns([countExpression])
      ..where(_database.notesTable.userId.equals(ownerId));
    final row = await query.getSingle();
    return row.read(countExpression) ?? 0;
  }

  // ---------------------------------------------------------------------------
  // VALIDATION / HELPERS
  // ---------------------------------------------------------------------------

  NotesRepositoryResult<T> _failure<T>(NotesRepositoryStatus status, String message) =>
      NotesRepositoryResult<T>.failure(status, message);

  String _validateUserId(String value) {
    final id = value.trim();
    if (id.isEmpty) throw ArgumentError.value(value, 'userId', 'User ID is required.');
    return id;
  }

  String _validateNoteId(String value) {
    final id = value.trim();
    if (id.isEmpty) throw ArgumentError.value(value, 'noteId', 'Note ID is required.');
    return id;
  }

  String? _safeNoteId(String value) {
    final id = value.trim();
    return id.isEmpty ? null : id;
  }

  void _ensureCurrentUser(String ownerId) {
    final current = _authenticatedUserId;
    if (current == null || current != ownerId) {
      throw StateError('The note does not belong to the currently signed-in user.');
    }
  }

  void _validateNote(NoteModel note) {
    _ensureCurrentUser(note.userId);
    final error = _validateNoteResult(note);
    if (error != null) throw ArgumentError(error);
  }

  String? _validateNoteResult(NoteModel note) {
    if (note.userId.trim().isEmpty || note.id.trim().isEmpty) {
      return 'Note identity is invalid.';
    }
    if (note.userId != note.userId.trim() || note.id != note.id.trim()) {
      return 'Note ID and user ID must not contain surrounding whitespace.';
    }
    if (!note.isValid) return 'The supplied note is invalid.';
    return _validateFields(
      title: note.title,
      content: note.content,
      category: note.category,
      tags: note.tags,
      colorHex: note.colorHex,
      source: note.source,
      audioDurationSeconds: note.audioDurationSeconds,
      type: note.type,
      checklistItems: note.checklistItems,
      reminderAt: note.reminderAt,
    );
  }

  String? _validateFields({
    required String title,
    required String content,
    required String? category,
    required List<String> tags,
    required String? colorHex,
    required String source,
    required int? audioDurationSeconds,
    required NoteType type,
    required List<NoteChecklistItem> checklistItems,
    required DateTime? reminderAt,
  }) {
    if (title.length > maximumTitleLength) return 'Note title cannot exceed $maximumTitleLength characters.';
    if (content.length > maximumContentLength) return 'Note content is too long.';
    if ((category ?? '').trim().length > maximumCategoryLength) return 'Category is too long.';
    if (tags.length > maximumTags) return 'A note can have at most $maximumTags tags.';
    if (tags.any((tag) => tag.trim().isEmpty || tag.trim().length > maximumTagLength)) {
      return 'One or more tags are invalid.';
    }
    if (colorHex != null &&
        colorHex.trim().isNotEmpty &&
        !RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(colorHex.trim())) {
      return 'Note colour must be a valid 6- or 8-digit hex colour.';
    }
    if (source.trim().isEmpty) return 'Note source is required.';
    if (audioDurationSeconds != null && audioDurationSeconds < 0) return 'Audio duration cannot be negative.';
    if (type == NoteType.checklist && checklistItems.any((item) => !item.isValid)) {
      return 'One or more checklist items are invalid.';
    }
    return null;
  }

  List<String> _normaliseTags(List<String> tags) {
    final result = <String>[];
    final seen = <String>{};
    for (final raw in tags) {
      final value = raw.trim();
      final key = value.toLowerCase();
      if (value.isNotEmpty && seen.add(key)) result.add(value);
    }
    return List<String>.unmodifiable(result);
  }

  String? _cleanOptional(String? value) {
    final clean = value?.trim();
    return clean == null || clean.isEmpty ? null : clean;
  }

  String _newNoteId() {
    _idSequence = (_idSequence + 1) % 1000000;
    return 'note_${DateTime.now().microsecondsSinceEpoch}_$_idSequence';
  }
}
