import 'package:flutter/foundation.dart';

import '../models/note_model.dart';

/// Local storage contract used by [NotesProvider].
///
/// The concrete NotesService stores NoteModel JSON in the local Drift
/// database. Keep this interface independent from Drift so the provider
/// remains easy to test.
abstract class NotesDataSource {
  Future<List<NoteModel>> getNotes({
    required String userId,
  });

  Future<void> insertNote(NoteModel note);

  Future<void> updateNote(NoteModel note);

  Future<void> deleteNote({
    required String userId,
    required String noteId,
  });

  Future<void> deleteAllNotes({
    required String userId,
    required NoteStatus status,
  });
}

enum NotesLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

enum NotesFilter {
  all,
  active,
  pinned,
  favorites,
  archived,
  trash,
  text,
  checklist,
  voice,
  lowPriority,
  normalPriority,
  highPriority,
  urgentPriority,
}

/// State manager for one locally authenticated Kutty user.
///
/// Design rules:
/// - Every read and write is scoped to [_userId].
/// - The provider never accesses the network or an AI API.
/// - Storage operations complete before in-memory state is changed.
/// - A failed write leaves the previous in-memory note unchanged.
/// - Concurrent updates to the same note are rejected.
/// - Old loads cannot overwrite data after a user switch or newer load.
class NotesProvider extends ChangeNotifier {
  NotesProvider({
    required NotesDataSource dataSource,
    required String userId,
  })  : _dataSource = dataSource,
        _userId = userId.trim() {
    if (_userId.isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'User ID cannot be empty.');
    }
  }

  final NotesDataSource _dataSource;

  String _userId;
  List<NoteModel> _notes = <NoteModel>[];

  NotesLoadStatus _loadStatus = NotesLoadStatus.initial;
  NotesFilter _selectedFilter = NotesFilter.all;
  String _searchQuery = '';
  String? _errorMessage;

  bool _isInitialized = false;
  bool _isDisposed = false;

  int _loadGeneration = 0;
  final Set<String> _updatingNoteIds = <String>{};

  // ---------------------------------------------------------------------------
  // STATE / GETTERS
  // ---------------------------------------------------------------------------

  String get userId => _userId;
  NotesLoadStatus get loadStatus => _loadStatus;
  NotesFilter get selectedFilter => _selectedFilter;
  String get searchQuery => _searchQuery;
  String? get errorMessage => _errorMessage;

  bool get isInitialized => _isInitialized;
  bool get isLoading => _loadStatus == NotesLoadStatus.loading;
  bool get isRefreshing => _loadStatus == NotesLoadStatus.refreshing;
  bool get isUpdating => _updatingNoteIds.isNotEmpty;
  bool get hasError => _errorMessage != null;
  bool get hasNotes => _notes.isNotEmpty;
  bool get hasActiveNotes => activeCount > 0;
  bool get hasArchivedNotes => archivedCount > 0;
  bool get hasDeletedNotes => deletedCount > 0;
  bool get hasPinnedNotes => pinnedCount > 0;
  bool get hasFavoriteNotes => favoriteCount > 0;
  bool get hasSearchQuery => _searchQuery.trim().isNotEmpty;

  List<NoteModel> get notes => List<NoteModel>.unmodifiable(_notes);

  int get totalNotes => _notes.length;
  int get activeCount =>
      _notes.where((note) => note.status == NoteStatus.active).length;
  int get archivedCount =>
      _notes.where((note) => note.status == NoteStatus.archived).length;
  int get deletedCount =>
      _notes.where((note) => note.status == NoteStatus.deleted).length;
  int get pinnedCount => _notes
      .where((note) => note.isPinned && note.status != NoteStatus.deleted)
      .length;
  int get favoriteCount => _notes
      .where((note) => note.isFavorite && note.status != NoteStatus.deleted)
      .length;
  int get checklistCount =>
      _notes.where((note) => note.type == NoteType.checklist).length;
  int get textNoteCount =>
      _notes.where((note) => note.type == NoteType.text).length;
  int get voiceNoteCount =>
      _notes.where((note) => note.type == NoteType.voice).length;
  int get urgentPriorityCount =>
      _notes.where((note) => note.priority == NotePriority.urgent).length;
  int get highPriorityCount =>
      _notes.where((note) => note.priority == NotePriority.high).length;

  int get dueReminderCount =>
      _notes.where((note) => note.isReminderDue && !note.isSensitive).length;

  List<NoteModel> get dueReminderNotes => List<NoteModel>.unmodifiable(
    _notes.where((note) => note.isReminderDue),
  );

  List<NoteModel> get upcomingReminderNotes {
    final now = DateTime.now();
    final result = _notes.where((note) {
      final reminder = note.reminderAt;
      return note.isActive &&
          reminder != null &&
          reminder.isAfter(now) &&
          !note.isReminderCompleted;
    }).toList()
      ..sort((a, b) => a.reminderAt!.compareTo(b.reminderAt!));
    return List<NoteModel>.unmodifiable(result);
  }

  bool isNoteUpdating(String noteId) =>
      _updatingNoteIds.contains(noteId) ||
          _updatingNoteIds.contains('__collection__');

  // ---------------------------------------------------------------------------
  // FILTERING / SEARCH
  // ---------------------------------------------------------------------------

  List<NoteModel> get filteredNotes {
    Iterable<NoteModel> result = _notes;

    switch (_selectedFilter) {
      case NotesFilter.all:
      case NotesFilter.active:
        result = result.where((n) => n.status == NoteStatus.active);
        break;
      case NotesFilter.pinned:
        result = result.where(
              (n) => n.status == NoteStatus.active && n.isPinned,
        );
        break;
      case NotesFilter.favorites:
        result = result.where(
              (n) => n.status == NoteStatus.active && n.isFavorite,
        );
        break;
      case NotesFilter.archived:
        result = result.where((n) => n.status == NoteStatus.archived);
        break;
      case NotesFilter.trash:
        result = result.where((n) => n.status == NoteStatus.deleted);
        break;
      case NotesFilter.text:
        result = result.where(
              (n) => n.status == NoteStatus.active && n.type == NoteType.text,
        );
        break;
      case NotesFilter.checklist:
        result = result.where(
              (n) => n.status == NoteStatus.active && n.type == NoteType.checklist,
        );
        break;
      case NotesFilter.voice:
        result = result.where(
              (n) => n.status == NoteStatus.active && n.type == NoteType.voice,
        );
        break;
      case NotesFilter.lowPriority:
        result = result.where(
              (n) =>
          n.status == NoteStatus.active && n.priority == NotePriority.low,
        );
        break;
      case NotesFilter.normalPriority:
        result = result.where(
              (n) =>
          n.status == NoteStatus.active && n.priority == NotePriority.normal,
        );
        break;
      case NotesFilter.highPriority:
        result = result.where(
              (n) =>
          n.status == NoteStatus.active && n.priority == NotePriority.high,
        );
        break;
      case NotesFilter.urgentPriority:
        result = result.where(
              (n) =>
          n.status == NoteStatus.active && n.priority == NotePriority.urgent,
        );
        break;
    }

    final query = _searchQuery.trim().toLowerCase();
    if (query.isNotEmpty) {
      result = result.where((note) {
        // Sensitive note bodies are intentionally excluded from search.
        final titleMatches = note.title.toLowerCase().contains(query);
        final categoryMatches =
        (note.category ?? '').toLowerCase().contains(query);
        final tagMatches =
        note.tags.any((tag) => tag.toLowerCase().contains(query));

        if (note.isSensitive) {
          return titleMatches || categoryMatches || tagMatches;
        }

        final contentMatches = note.content.toLowerCase().contains(query);
        final checklistMatches = note.checklistItems.any(
              (item) => item.title.toLowerCase().contains(query),
        );

        return titleMatches ||
            contentMatches ||
            categoryMatches ||
            tagMatches ||
            checklistMatches;
      });
    }

    final sorted = result.toList();
    sorted.sort((a, b) {
      // Pin ordering applies within each selected filter.
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      final reminderA = a.reminderAt;
      final reminderB = b.reminderAt;
      if (reminderA != null && reminderB != null) {
        final reminderOrder = reminderA.compareTo(reminderB);
        if (reminderOrder != 0 &&
            a.isReminderDue != b.isReminderDue) {
          return a.isReminderDue ? -1 : 1;
        }
      }
      return b.updatedAt.compareTo(a.updatedAt);
    });

    return List<NoteModel>.unmodifiable(sorted);
  }

  bool get hasFilteredNotes => filteredNotes.isNotEmpty;
  int get filteredNotesCount => filteredNotes.length;

  // ---------------------------------------------------------------------------
  // INITIALIZE / LOAD / REFRESH
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    if (_isInitialized && _loadStatus == NotesLoadStatus.loaded) return;
    await loadNotes();
  }

  Future<void> loadNotes() async {
    final generation = ++_loadGeneration;
    _loadStatus = NotesLoadStatus.loading;
    _errorMessage = null;
    _notify();

    try {
      final loaded = await _dataSource.getNotes(userId: _userId);
      if (!_isCurrentGeneration(generation)) return;

      _notes = _sanitizeLoadedNotes(loaded);
      _isInitialized = true;
      _loadStatus = NotesLoadStatus.loaded;
      _errorMessage = null;
      _notify();
    } catch (error) {
      if (!_isCurrentGeneration(generation)) return;
      _loadStatus = NotesLoadStatus.error;
      _errorMessage = 'Unable to load notes: ${_friendlyError(error)}';
      _notify();
    }
  }

  Future<void> refreshNotes() async {
    final generation = ++_loadGeneration;
    _loadStatus = NotesLoadStatus.refreshing;
    _errorMessage = null;
    _notify();

    try {
      final loaded = await _dataSource.getNotes(userId: _userId);
      if (!_isCurrentGeneration(generation)) return;

      _notes = _sanitizeLoadedNotes(loaded);
      _isInitialized = true;
      _loadStatus = NotesLoadStatus.loaded;
      _errorMessage = null;
      _notify();
    } catch (error) {
      if (!_isCurrentGeneration(generation)) return;
      // Keep the already loaded list visible if refresh fails.
      _loadStatus = _isInitialized
          ? NotesLoadStatus.loaded
          : NotesLoadStatus.error;
      _errorMessage = 'Unable to refresh notes: ${_friendlyError(error)}';
      _notify();
    }
  }

  List<NoteModel> _sanitizeLoadedNotes(List<NoteModel> loaded) {
    final seen = <String>{};
    return loaded
        .where((note) =>
    note.userId == _userId && note.isValid && seen.add(note.id))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // CREATE / UPDATE
  // ---------------------------------------------------------------------------

  Future<bool> addNote(NoteModel note) async {
    if (_isDisposed) return false;
    if (note.userId != _userId) {
      return _setError('Cannot add a note belonging to another user.');
    }
    if (!note.isValid) {
      return _setError('Please provide valid note details.');
    }
    if (_notes.any((existing) => existing.id == note.id)) {
      return _setError('A note with this ID already exists.');
    }
    if (_updatingNoteIds.contains(note.id) ||
        _updatingNoteIds.contains('__collection__')) {
      return false;
    }

    final operationUserId = _userId;
    final operationGeneration = _loadGeneration;
    _updatingNoteIds.add(note.id);
    _clearError();
    _notify();

    try {
      await _dataSource.insertNote(note);
      if (!_isCurrentGeneration(operationGeneration) ||
          operationUserId != _userId) {
        return false;
      }
      if (_notes.any((existing) => existing.id == note.id)) return false;
      _notes.add(note);
      _clearError();
      _notify();
      return true;
    } catch (error) {
      if (_isCurrentGeneration(operationGeneration) &&
          operationUserId == _userId) {
        return _setError('Unable to create note: ${_friendlyError(error)}');
      }
      return false;
    } finally {
      _updatingNoteIds.remove(note.id);
      _notify();
    }
  }

  Future<bool> updateNote(NoteModel updatedNote) async {
    if (updatedNote.userId != _userId) {
      return _setError('Cannot update another user\'s note.');
    }
    if (!updatedNote.isValid) {
      return _setError('Invalid note details. Please check the note fields.');
    }

    final index = _notes.indexWhere((note) => note.id == updatedNote.id);
    if (index < 0) return _setError('Note not found.');

    final current = _notes[index];
    if (current.userId != updatedNote.userId) {
      return _setError('This note does not belong to the current user.');
    }

    return _performNoteUpdate(updatedNote.id, () async {
      await _dataSource.updateNote(updatedNote);
      if (_isDisposed || updatedNote.userId != _userId) return;
      final currentIndex =
      _notes.indexWhere((note) => note.id == updatedNote.id);
      if (currentIndex >= 0) _notes[currentIndex] = updatedNote;
    });
  }

  // ---------------------------------------------------------------------------
  // PIN / FAVOURITE
  // ---------------------------------------------------------------------------

  Future<bool> togglePin(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || note.isDeleted) return false;
    return updateNote(note.copyWith(
      isPinned: !note.isPinned,
      updatedAt: DateTime.now(),
    ));
  }

  Future<bool> pinNote(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || note.isPinned || note.isDeleted) return false;
    return updateNote(note.copyWith(isPinned: true, updatedAt: DateTime.now()));
  }

  Future<bool> unpinNote(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || !note.isPinned) return false;
    return updateNote(note.copyWith(isPinned: false, updatedAt: DateTime.now()));
  }

  Future<bool> toggleFavorite(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || note.isDeleted) return false;
    return updateNote(note.copyWith(
      isFavorite: !note.isFavorite,
      updatedAt: DateTime.now(),
    ));
  }

  Future<bool> favoriteNote(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || note.isFavorite || note.isDeleted) return false;
    return updateNote(
      note.copyWith(isFavorite: true, updatedAt: DateTime.now()),
    );
  }

  Future<bool> unfavoriteNote(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || !note.isFavorite) return false;
    return updateNote(
      note.copyWith(isFavorite: false, updatedAt: DateTime.now()),
    );
  }

  // ---------------------------------------------------------------------------
  // ARCHIVE / RESTORE / TRASH
  // ---------------------------------------------------------------------------

  Future<bool> archiveNote(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || note.status != NoteStatus.active) return false;
    return updateNote(note.archive());
  }

  Future<bool> restoreArchivedNote(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || note.status != NoteStatus.archived) return false;
    return updateNote(note.restore());
  }

  Future<bool> moveToTrash(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || note.isDeleted) return false;
    return updateNote(note.moveToTrash());
  }

  Future<bool> restoreFromTrash(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || !note.isDeleted) return false;
    return updateNote(note.restoreFromTrash());
  }

  Future<bool> permanentlyDeleteNote(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || !note.isDeleted) {
      return _setError('Only notes in trash can be permanently deleted.');
    }

    final operationUserId = _userId;
    return _performNoteUpdate(noteId, () async {
      await _dataSource.deleteNote(
        userId: operationUserId,
        noteId: noteId,
      );
      if (!_isDisposed && operationUserId == _userId) {
        _notes.removeWhere(
              (item) => item.id == noteId && item.userId == operationUserId,
        );
      }
    });
  }

  Future<bool> emptyTrash() async {
    final operationUserId = _userId;
    return _performCollectionUpdate(() async {
      await _dataSource.deleteAllNotes(
        userId: operationUserId,
        status: NoteStatus.deleted,
      );
      if (!_isDisposed && operationUserId == _userId) {
        _notes.removeWhere(
              (note) =>
          note.userId == operationUserId &&
              note.status == NoteStatus.deleted,
        );
      }
    });
  }

  // ---------------------------------------------------------------------------
  // CHECKLIST OPERATIONS
  // ---------------------------------------------------------------------------

  Future<bool> addChecklistItem(String noteId, NoteChecklistItem item) async {
    final note = getNoteById(noteId);
    if (note == null || !note.isChecklist || note.isDeleted) return false;
    try {
      return await updateNote(note.addChecklistItem(item));
    } catch (error) {
      return _setError(_friendlyError(error));
    }
  }

  Future<bool> updateChecklistItem(
      String noteId,
      NoteChecklistItem item,
      ) async {
    final note = getNoteById(noteId);
    if (note == null || !note.isChecklist || note.isDeleted) return false;
    try {
      return await updateNote(note.updateChecklistItem(item));
    } catch (error) {
      return _setError(_friendlyError(error));
    }
  }

  Future<bool> removeChecklistItem(String noteId, String itemId) async {
    final note = getNoteById(noteId);
    if (note == null || !note.isChecklist || note.isDeleted) return false;
    return updateNote(note.removeChecklistItem(itemId));
  }

  Future<bool> toggleChecklistItem(String noteId, String itemId) async {
    final note = getNoteById(noteId);
    if (note == null || !note.isChecklist || note.isDeleted) return false;
    try {
      return await updateNote(note.toggleChecklistItem(itemId));
    } catch (error) {
      return _setError(_friendlyError(error));
    }
  }

  // ---------------------------------------------------------------------------
  // REMINDER / COMPLETION / PRIVACY HELPERS
  // ---------------------------------------------------------------------------

  Future<bool> setReminder(String noteId, DateTime reminderAt) async {
    final note = getNoteById(noteId);
    if (note == null || note.isDeleted) return false;
    return updateNote(note.copyWith(
      reminderAt: reminderAt,
      clearReminderAt: false,
      isReminderCompleted: false,
      updatedAt: DateTime.now(),
    ));
  }

  Future<bool> clearReminder(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null) return false;
    return updateNote(note.copyWith(
      clearReminderAt: true,
      isReminderCompleted: false,
      updatedAt: DateTime.now(),
    ));
  }

  Future<bool> completeReminder(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || !note.hasReminder) return false;
    return updateNote(note.copyWith(
      isReminderCompleted: true,
      updatedAt: DateTime.now(),
    ));
  }

  Future<bool> toggleCompleted(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null || note.isDeleted) return false;
    return updateNote(note.copyWith(
      isCompleted: !note.isCompleted,
      updatedAt: DateTime.now(),
    ));
  }

  Future<bool> setSensitive(String noteId, bool sensitive) async {
    final note = getNoteById(noteId);
    if (note == null || note.isDeleted) return false;
    return updateNote(note.copyWith(
      isSensitive: sensitive,
      // A sensitive note is never automatically read aloud.
      allowReadAloud: sensitive ? false : note.allowReadAloud,
      updatedAt: DateTime.now(),
    ));
  }

  Future<bool> setAllowReadAloud(String noteId, bool allowed) async {
    final note = getNoteById(noteId);
    if (note == null || note.isDeleted) return false;
    if (note.isSensitive && allowed) {
      return _setError('Read-aloud is disabled for sensitive notes.');
    }
    return updateNote(note.copyWith(
      allowReadAloud: allowed,
      updatedAt: DateTime.now(),
    ));
  }

  // ---------------------------------------------------------------------------
  // SEARCH / FILTER
  // ---------------------------------------------------------------------------

  void searchNotes(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _notify();
  }

  void clearSearch() {
    if (_searchQuery.isEmpty) return;
    _searchQuery = '';
    _notify();
  }

  void setFilter(NotesFilter filter) {
    if (_selectedFilter == filter) return;
    _selectedFilter = filter;
    _notify();
  }

  void resetFilter() {
    if (_selectedFilter == NotesFilter.all && _searchQuery.isEmpty) return;
    _selectedFilter = NotesFilter.all;
    _searchQuery = '';
    _notify();
  }

  // ---------------------------------------------------------------------------
  // LOOKUPS
  // ---------------------------------------------------------------------------

  NoteModel? getNoteById(String noteId) {
    for (final note in _notes) {
      if (note.id == noteId && note.userId == _userId) return note;
    }
    return null;
  }

  List<NoteModel> getNotesByType(NoteType type) =>
      List<NoteModel>.unmodifiable(_notes.where(
            (note) =>
        note.userId == _userId &&
            note.type == type &&
            note.status == NoteStatus.active,
      ));

  List<NoteModel> getNotesByPriority(NotePriority priority) =>
      List<NoteModel>.unmodifiable(_notes.where(
            (note) =>
        note.userId == _userId &&
            note.priority == priority &&
            note.status == NoteStatus.active,
      ));

  List<NoteModel> getNotesByCategory(String category) {
    final normalized = category.trim().toLowerCase();
    return List<NoteModel>.unmodifiable(_notes.where(
          (note) =>
      note.userId == _userId &&
          note.status == NoteStatus.active &&
          (note.category ?? '').trim().toLowerCase() == normalized,
    ));
  }

  List<String> get categories {
    final values = _notes
        .where((n) => n.status == NoteStatus.active && n.hasCategory)
        .map((n) => n.category!.trim())
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return List<String>.unmodifiable(values);
  }

  List<String> get allTags {
    final values = _notes
        .where((n) => n.status == NoteStatus.active)
        .expand((n) => n.tags)
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return List<String>.unmodifiable(values);
  }

  // ---------------------------------------------------------------------------
  // USER SCOPE
  // ---------------------------------------------------------------------------

  Future<void> switchUser(String newUserId) async {
    final normalized = newUserId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(newUserId, 'newUserId', 'User ID is required.');
    }
    if (normalized == _userId) return;

    // Invalidate in-flight operations before changing identity.
    _loadGeneration++;
    _userId = normalized;
    _notes = <NoteModel>[];
    _updatingNoteIds.clear();
    _searchQuery = '';
    _selectedFilter = NotesFilter.all;
    _isInitialized = false;
    _loadStatus = NotesLoadStatus.initial;
    _errorMessage = null;
    _notify();

    await loadNotes();
  }

  // ---------------------------------------------------------------------------
  // ERROR / INTERNAL HELPERS
  // ---------------------------------------------------------------------------

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    if (_loadStatus == NotesLoadStatus.error) {
      _loadStatus = NotesLoadStatus.initial;
    }
    _notify();
  }

  bool _setError(String message) {
    if (_isDisposed) return false;
    _errorMessage = message;
    _notify();
    return false;
  }

  void _clearError() => _errorMessage = null;

  Future<bool> _performNoteUpdate(
      String noteId,
      Future<void> Function() operation,
      ) async {
    if (_updatingNoteIds.contains(noteId) ||
        _updatingNoteIds.contains('__collection__')) {
      return false;
    }

    final operationUserId = _userId;
    final operationGeneration = _loadGeneration;

    _updatingNoteIds.add(noteId);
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
      return _setError('Unable to update note: ${_friendlyError(error)}');
    } finally {
      _updatingNoteIds.remove(noteId);
      _notify();
    }
  }

  Future<bool> _performCollectionUpdate(
      Future<void> Function() operation,
      ) async {
    if (isUpdating) return false;

    final operationUserId = _userId;
    final operationGeneration = _loadGeneration;

    _updatingNoteIds.add('__collection__');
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
      return _setError('Unable to update notes: ${_friendlyError(error)}');
    } finally {
      _updatingNoteIds.remove('__collection__');
      _notify();
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '').trim();
    if (message.isEmpty) return 'Something went wrong. Please try again.';
    return message;
  }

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
    _notes = <NoteModel>[];
    _searchQuery = '';
    _selectedFilter = NotesFilter.all;
    _errorMessage = null;
    _isInitialized = false;
    _loadStatus = NotesLoadStatus.initial;
    _updatingNoteIds.clear();
    _notify();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    _updatingNoteIds.clear();
    super.dispose();
  }
}
