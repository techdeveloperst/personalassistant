
import 'package:flutter/foundation.dart';

import '../models/note_model.dart';

/// Notes storage contract.
///
/// Implement this interface using the existing local database service.
/// All operations must be scoped to the currently authenticated local user.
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

/// Overall notes loading state.
enum NotesLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  error,
}

/// Notes list filters.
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

/// Manages the notes feature for one local user.
class NotesProvider extends ChangeNotifier {
  NotesProvider({
    required NotesDataSource dataSource,
    required String userId,
  })  : _dataSource = dataSource,
        _userId = userId.trim() {
    if (_userId.isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }
  }

  final NotesDataSource _dataSource;

  String _userId;

  List<NoteModel> _notes = [];

  NotesLoadStatus _loadStatus = NotesLoadStatus.initial;

  NotesFilter _selectedFilter = NotesFilter.all;

  String _searchQuery = '';

  String? _errorMessage;

  bool _isInitialized = false;

  final Set<String> _updatingNoteIds = {};

  int _loadGeneration = 0;

  bool _isDisposed = false;

  // ------------------------------------------------------------
  // GETTERS
  // ------------------------------------------------------------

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

  List<NoteModel> get notes => List.unmodifiable(_notes);

  int get totalNotes => _notes.length;

  int get activeCount =>
      _notes.where((note) => note.status == NoteStatus.active).length;

  int get archivedCount =>
      _notes.where((note) => note.status == NoteStatus.archived).length;

  int get deletedCount =>
      _notes.where((note) => note.status == NoteStatus.deleted).length;

  int get pinnedCount =>
      _notes.where((note) => note.isPinned && !note.isDeleted).length;

  int get favoriteCount =>
      _notes.where((note) => note.isFavorite && !note.isDeleted).length;

  int get checklistCount =>
      _notes.where((note) => note.type == NoteType.checklist).length;

  int get textNoteCount =>
      _notes.where((note) => note.type == NoteType.text).length;

  int get voiceNoteCount =>
      _notes.where((note) => note.type == NoteType.voice).length;

  int get urgentPriorityCount => _notes
      .where((note) => note.priority == NotePriority.urgent)
      .length;

  int get highPriorityCount => _notes
      .where((note) => note.priority == NotePriority.high)
      .length;

  bool get hasNotes => _notes.isNotEmpty;

  bool get hasActiveNotes => activeCount > 0;

  bool get hasArchivedNotes => archivedCount > 0;

  bool get hasDeletedNotes => deletedCount > 0;

  bool get hasPinnedNotes => pinnedCount > 0;

  bool get hasFavoriteNotes => favoriteCount > 0;

  bool get hasSearchQuery => _searchQuery.trim().isNotEmpty;

  // ------------------------------------------------------------
  // FILTERED NOTES
  // ------------------------------------------------------------

  List<NoteModel> get filteredNotes {
    Iterable<NoteModel> result = _notes;

    switch (_selectedFilter) {
      case NotesFilter.all:
        result = result.where(
              (note) => note.status == NoteStatus.active,
        );
        break;

      case NotesFilter.active:
        result = result.where(
              (note) => note.status == NoteStatus.active,
        );
        break;

      case NotesFilter.pinned:
        result = result.where(
              (note) => note.status == NoteStatus.active && note.isPinned,
        );
        break;

      case NotesFilter.favorites:
        result = result.where(
              (note) => note.status == NoteStatus.active && note.isFavorite,
        );
        break;

      case NotesFilter.archived:
        result = result.where(
              (note) => note.status == NoteStatus.archived,
        );
        break;

      case NotesFilter.trash:
        result = result.where(
              (note) => note.status == NoteStatus.deleted,
        );
        break;

      case NotesFilter.text:
        result = result.where(
              (note) =>
          note.status == NoteStatus.active &&
              note.type == NoteType.text,
        );
        break;

      case NotesFilter.checklist:
        result = result.where(
              (note) =>
          note.status == NoteStatus.active &&
              note.type == NoteType.checklist,
        );
        break;

      case NotesFilter.voice:
        result = result.where(
              (note) =>
          note.status == NoteStatus.active &&
              note.type == NoteType.voice,
        );
        break;

      case NotesFilter.lowPriority:
        result = result.where(
              (note) =>
          note.status == NoteStatus.active &&
              note.priority == NotePriority.low,
        );
        break;

      case NotesFilter.normalPriority:
        result = result.where(
              (note) =>
          note.status == NoteStatus.active &&
              note.priority == NotePriority.normal,
        );
        break;

      case NotesFilter.highPriority:
        result = result.where(
              (note) =>
          note.status == NoteStatus.active &&
              note.priority == NotePriority.high,
        );
        break;

      case NotesFilter.urgentPriority:
        result = result.where(
              (note) =>
          note.status == NoteStatus.active &&
              note.priority == NotePriority.urgent,
        );
        break;
    }

    final query = _searchQuery.trim().toLowerCase();

    if (query.isNotEmpty) {
      result = result.where((note) {
        final title = note.title.toLowerCase();
        final content = note.content.toLowerCase();
        final category = (note.category ?? '').toLowerCase();

        final tags = note.tags.any(
              (tag) => tag.toLowerCase().contains(query),
        );

        return title.contains(query) ||
            content.contains(query) ||
            category.contains(query) ||
            tags;
      });
    }

    final sorted = result.toList();

    sorted.sort((a, b) {
      // Pinned notes appear first.
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }

      // Recently updated notes appear first.
      return b.updatedAt.compareTo(a.updatedAt);
    });

    return List.unmodifiable(sorted);
  }

  bool get hasFilteredNotes => filteredNotes.isNotEmpty;

  int get filteredNotesCount => filteredNotes.length;

  // ------------------------------------------------------------
  // INITIALIZATION
  // ------------------------------------------------------------

  Future<void> initialize() async {
    if (_isInitialized && _loadStatus == NotesLoadStatus.loaded) {
      return;
    }

    await loadNotes();
  }

  // ------------------------------------------------------------
  // LOAD NOTES
  // ------------------------------------------------------------

  Future<void> loadNotes() async {
    final generation = ++_loadGeneration;

    _loadStatus = NotesLoadStatus.loading;
    _errorMessage = null;
    _notify();

    try {
      final loadedNotes = await _dataSource.getNotes(
        userId: _userId,
      );

      if (!_isCurrentGeneration(generation)) return;

      _notes = loadedNotes
          .where((note) => note.userId == _userId)
          .toList();

      _isInitialized = true;
      _loadStatus = NotesLoadStatus.loaded;
      _errorMessage = null;

      _notify();
    } catch (e) {
      if (!_isCurrentGeneration(generation)) return;

      _loadStatus = NotesLoadStatus.error;
      _errorMessage = 'Unable to load notes: $e';

      _notify();
    }
  }

  // ------------------------------------------------------------
  // REFRESH NOTES
  // ------------------------------------------------------------

  Future<void> refreshNotes() async {
    final generation = ++_loadGeneration;

    _loadStatus = NotesLoadStatus.refreshing;
    _errorMessage = null;
    _notify();

    try {
      final loadedNotes = await _dataSource.getNotes(
        userId: _userId,
      );

      if (!_isCurrentGeneration(generation)) return;

      _notes = loadedNotes
          .where((note) => note.userId == _userId)
          .toList();

      _isInitialized = true;
      _loadStatus = NotesLoadStatus.loaded;

      _notify();
    } catch (e) {
      if (!_isCurrentGeneration(generation)) return;

      _loadStatus = NotesLoadStatus.loaded;
      _errorMessage = 'Unable to refresh notes: $e';

      _notify();
    }
  }

  // ------------------------------------------------------------
  // ADD NOTE
  // ------------------------------------------------------------

  Future<bool> addNote(NoteModel note) async {
    if (note.userId != _userId) {
      return _setError('Cannot add a note belonging to another user.');
    }

    if (!note.isValid) {
      return _setError('Please provide valid note details.');
    }

    if (_notes.any((existing) => existing.id == note.id)) {
      return _setError('A note with this ID already exists.');
    }

    try {
      await _dataSource.insertNote(note);

      _notes.add(note);
      _clearError();
      _notify();

      return true;
    } catch (e) {
      return _setError('Unable to create note: $e');
    }
  }

  // ------------------------------------------------------------
  // UPDATE NOTE
  // ------------------------------------------------------------

  Future<bool> updateNote(NoteModel updatedNote) async {
    if (updatedNote.userId != _userId) {
      return _setError('Cannot update another user\'s note.');
    }

    if (!updatedNote.isValid) {
      return _setError('Invalid note details.');
    }

    final index = _notes.indexWhere(
          (note) => note.id == updatedNote.id,
    );

    if (index == -1) {
      return _setError('Note not found.');
    }

    return _performNoteUpdate(
      updatedNote.id,
          () async {
        await _dataSource.updateNote(updatedNote);

        final currentIndex = _notes.indexWhere(
              (note) => note.id == updatedNote.id,
        );

        if (currentIndex != -1) {
          _notes[currentIndex] = updatedNote;
        }
      },
    );
  }

  // ------------------------------------------------------------
  // PIN / UNPIN
  // ------------------------------------------------------------

  Future<bool> togglePin(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || note.isDeleted) return false;

    final updatedNote = note.copyWith(
      isPinned: !note.isPinned,
      updatedAt: DateTime.now(),
    );

    return updateNote(updatedNote);
  }

  Future<bool> pinNote(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || note.isPinned || note.isDeleted) {
      return false;
    }

    return updateNote(
      note.copyWith(
        isPinned: true,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<bool> unpinNote(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || !note.isPinned) return false;

    return updateNote(
      note.copyWith(
        isPinned: false,
        updatedAt: DateTime.now(),
      ),
    );
  }

  // ------------------------------------------------------------
  // FAVORITE / UNFAVORITE
  // ------------------------------------------------------------

  Future<bool> toggleFavorite(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || note.isDeleted) return false;

    return updateNote(
      note.copyWith(
        isFavorite: !note.isFavorite,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<bool> favoriteNote(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || note.isFavorite || note.isDeleted) {
      return false;
    }

    return updateNote(
      note.copyWith(
        isFavorite: true,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<bool> unfavoriteNote(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || !note.isFavorite) return false;

    return updateNote(
      note.copyWith(
        isFavorite: false,
        updatedAt: DateTime.now(),
      ),
    );
  }

  // ------------------------------------------------------------
  // ARCHIVE / RESTORE
  // ------------------------------------------------------------

  Future<bool> archiveNote(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || note.status != NoteStatus.active) {
      return false;
    }

    return updateNote(
      note.archive(),
    );
  }

  Future<bool> restoreArchivedNote(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || note.status != NoteStatus.archived) {
      return false;
    }

    return updateNote(
      note.restore(),
    );
  }

  // ------------------------------------------------------------
  // TRASH / RESTORE
  // ------------------------------------------------------------

  Future<bool> moveToTrash(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || note.isDeleted) return false;

    return updateNote(
      note.moveToTrash(),
    );
  }

  Future<bool> restoreFromTrash(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || !note.isDeleted) return false;

    return updateNote(
      note.restoreFromTrash(),
    );
  }

  // ------------------------------------------------------------
  // PERMANENT DELETE
  // ------------------------------------------------------------

  Future<bool> permanentlyDeleteNote(String noteId) async {
    final note = getNoteById(noteId);

    if (note == null || !note.isDeleted) {
      return _setError('Only notes in trash can be permanently deleted.');
    }

    return _performNoteUpdate(
      noteId,
          () async {
        await _dataSource.deleteNote(
          userId: _userId,
          noteId: noteId,
        );

        _notes.removeWhere((item) => item.id == noteId);
      },
    );
  }

  // ------------------------------------------------------------
  // CLEAR TRASH
  // ------------------------------------------------------------

  Future<bool> emptyTrash() async {
    return _performCollectionUpdate(() async {
      await _dataSource.deleteAllNotes(
        userId: _userId,
        status: NoteStatus.deleted,
      );

      _notes.removeWhere(
            (note) => note.status == NoteStatus.deleted,
      );
    });
  }

  // ------------------------------------------------------------
  // SEARCH
  // ------------------------------------------------------------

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

  // ------------------------------------------------------------
  // FILTER
  // ------------------------------------------------------------

  void setFilter(NotesFilter filter) {
    if (_selectedFilter == filter) return;

    _selectedFilter = filter;
    _notify();
  }

  void resetFilter() {
    _selectedFilter = NotesFilter.all;
    _searchQuery = '';
    _notify();
  }

  // ------------------------------------------------------------
  // GET NOTE
  // ------------------------------------------------------------

  NoteModel? getNoteById(String noteId) {
    for (final note in _notes) {
      if (note.id == noteId && note.userId == _userId) {
        return note;
      }
    }

    return null;
  }

  List<NoteModel> getNotesByType(NoteType type) {
    return List.unmodifiable(
      _notes.where(
            (note) =>
        note.userId == _userId &&
            note.type == type &&
            note.status == NoteStatus.active,
      ),
    );
  }

  List<NoteModel> getNotesByPriority(NotePriority priority) {
    return List.unmodifiable(
      _notes.where(
            (note) =>
        note.userId == _userId &&
            note.priority == priority &&
            note.status == NoteStatus.active,
      ),
    );
  }

  List<NoteModel> getNotesByCategory(String category) {
    final normalizedCategory = category.trim().toLowerCase();

    return List.unmodifiable(
      _notes.where(
            (note) =>
        note.userId == _userId &&
            note.status == NoteStatus.active &&
            (note.category ?? '').trim().toLowerCase() ==
                normalizedCategory,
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

    // Invalidate pending load/refresh operations.
    _loadGeneration++;

    _userId = normalizedUserId;
    _notes = [];
    _updatingNoteIds.clear();

    _searchQuery = '';
    _selectedFilter = NotesFilter.all;

    _isInitialized = false;
    _loadStatus = NotesLoadStatus.initial;
    _errorMessage = null;

    _notify();

    await loadNotes();
  }

  // ------------------------------------------------------------
  // ERROR MANAGEMENT
  // ------------------------------------------------------------

  void clearError() {
    if (_errorMessage == null) return;

    _errorMessage = null;

    if (_loadStatus == NotesLoadStatus.error) {
      _loadStatus = NotesLoadStatus.initial;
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
  // UPDATE HELPERS
  // ------------------------------------------------------------

  Future<bool> _performNoteUpdate(
      String noteId,
      Future<void> Function() operation,
      ) async {
    if (_updatingNoteIds.contains(noteId)) {
      return false;
    }

    _updatingNoteIds.add(noteId);
    _clearError();
    _notify();

    try {
      await operation();

      _clearError();
      _notify();

      return true;
    } catch (e) {
      _setError('Unable to update note: $e');
      return false;
    } finally {
      _updatingNoteIds.remove(noteId);
      _notify();
    }
  }

  Future<bool> _performCollectionUpdate(
      Future<void> Function() operation,
      ) async {
    if (isUpdating) return false;

    _updatingNoteIds.add('__collection__');
    _clearError();
    _notify();

    try {
      await operation();

      _clearError();
      _notify();

      return true;
    } catch (e) {
      _setError('Unable to update notes: $e');
      return false;
    } finally {
      _updatingNoteIds.remove('__collection__');
      _notify();
    }
  }

  bool isNoteUpdating(String noteId) {
    return _updatingNoteIds.contains(noteId) ||
        _updatingNoteIds.contains('__collection__');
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

    _notes = [];
    _searchQuery = '';
    _selectedFilter = NotesFilter.all;
    _errorMessage = null;

    _isInitialized = false;
    _loadStatus = NotesLoadStatus.initial;

    _updatingNoteIds.clear();

    _notify();
  }

  // ------------------------------------------------------------
  // DISPOSE
  // ------------------------------------------------------------

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    _updatingNoteIds.clear();

    super.dispose();
  }
}
