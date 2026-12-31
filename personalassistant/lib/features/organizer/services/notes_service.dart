import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../data/database/app_database.dart';
import '../models/note_model.dart';
import '../providers/notes_provider.dart';

/// Local SQLite implementation of NotesDataSource.
///
/// Complete NoteModel records are stored as JSON in the registered Drift
/// NotesTable because the model contains fields beyond the normalized legacy
/// notes schema. All operations are scoped by both user ID and note ID.
class NotesService implements NotesDataSource {
  NotesService({required AppDatabase database}) : _database = database;

  final AppDatabase _database;

  bool _isInitialized = false;
  Future<void>? _initializationFuture;

  /// Ensures the registered Drift table is available.
  ///
  /// Table creation and indexing are owned by AppDatabase migrations.
  /// This service deliberately does not create a second/raw table definition.
  Future<void> initialize() async {
    if (_isInitialized) return;

    final pending = _initializationFuture;
    if (pending != null) {
      await pending;
      return;
    }

    final future = _verifyTable();
    _initializationFuture = future;
    try {
      await future;
      _isInitialized = true;
    } catch (_) {
      _initializationFuture = null;
      rethrow;
    }
  }

  Future<void> _verifyTable() async {
    await (_database.select(_database.notesTable)..limit(1)).get();
  }

  Future<void> _ensureInitialized() async {
    if (!_isInitialized) await initialize();
  }

  String _validateUserId(String userId) {
    final value = userId.trim();
    if (value.isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }
    return value;
  }

  void _validateNote(NoteModel note) {
    if (!note.isValid) {
      throw ArgumentError('The supplied note is invalid.');
    }
    if (note.id.trim().isEmpty) {
      throw ArgumentError('Note ID cannot be empty.');
    }
    if (note.userId.trim().isEmpty) {
      throw ArgumentError('Note user ID cannot be empty.');
    }
  }

  void _ensureNoteBelongsToUser(NoteModel note, String userId) {
    if (note.userId.trim() != userId) {
      throw StateError(
        'Cannot access or modify a note belonging to another user.',
      );
    }
  }

  String _encodeNote(NoteModel note) => jsonEncode(note.toJson());

  NoteModel _decodeNote(String payload) {
    final decoded = jsonDecode(payload);
    if (decoded is! Map) {
      throw const FormatException('Invalid note record format.');
    }

    final note = NoteModel.fromJson(Map<String, dynamic>.from(decoded));
    if (!note.isValid) {
      throw const FormatException('Stored note data failed validation.');
    }
    return note;
  }

  @override
  Future<List<NoteModel>> getNotes({required String userId}) async {
    final ownerId = _validateUserId(userId);
    await _ensureInitialized();

    final rows = await (_database.select(_database.notesTable)
      ..where((row) => row.userId.equals(ownerId))
      ..orderBy([(row) => OrderingTerm.desc(row.updatedAt)]))
        .get();

    final notes = <NoteModel>[];
    for (final row in rows) {
      try {
        final note = _decodeNote(row.payload);
        if (note.userId.trim() != ownerId || note.id.trim() != row.noteId) {
          debugPrint(
            'NotesService: ignored a note with mismatched stored ownership or ID.',
          );
          continue;
        }
        notes.add(note);
      } catch (error) {
        debugPrint('NotesService: skipped an invalid note record: $error');
      }
    }
    return List<NoteModel>.unmodifiable(notes);
  }

  @override
  Future<void> insertNote(NoteModel note) async {
    _validateNote(note);
    final ownerId = _validateUserId(note.userId);
    _ensureNoteBelongsToUser(note, ownerId);
    final noteId = note.id.trim();
    await _ensureInitialized();

    await _database.transaction(() async {
      final existing = await (_database.select(_database.notesTable)
        ..where((row) =>
        row.userId.equals(ownerId) & row.noteId.equals(noteId))
        ..limit(1))
          .getSingleOrNull();

      if (existing != null) {
        throw StateError('A note with this ID already exists for this user.');
      }

      await _database.into(_database.notesTable).insert(
        NotesTableCompanion.insert(
          userId: ownerId,
          noteId: noteId,
          payload: _encodeNote(note),
          createdAt: note.createdAt.toUtc().toIso8601String(),
          updatedAt: note.updatedAt.toUtc().toIso8601String(),
        ),
      );
    });
  }

  @override
  Future<void> updateNote(NoteModel note) async {
    _validateNote(note);
    final ownerId = _validateUserId(note.userId);
    _ensureNoteBelongsToUser(note, ownerId);
    final noteId = note.id.trim();
    await _ensureInitialized();

    await _database.transaction(() async {
      final existing = await (_database.select(_database.notesTable)
        ..where((row) =>
        row.userId.equals(ownerId) & row.noteId.equals(noteId))
        ..limit(1))
          .getSingleOrNull();

      if (existing == null) {
        throw StateError('Cannot update a note that does not exist.');
      }

      final changed = await (_database.update(_database.notesTable)
        ..where((row) =>
        row.userId.equals(ownerId) & row.noteId.equals(noteId)))
          .write(
        NotesTableCompanion(
          payload: Value(_encodeNote(note)),
          updatedAt: Value(note.updatedAt.toUtc().toIso8601String()),
        ),
      );

      if (changed == 0) {
        throw StateError('Note was not updated.');
      }
    });
  }

  @override
  Future<void> deleteNote({
    required String userId,
    required String noteId,
  }) async {
    final ownerId = _validateUserId(userId);
    final id = noteId.trim();
    if (id.isEmpty) throw ArgumentError('Note ID cannot be empty.');

    await _ensureInitialized();
    await (_database.delete(_database.notesTable)
      ..where((row) => row.userId.equals(ownerId) & row.noteId.equals(id)))
        .go();
  }

  @override
  Future<void> deleteAllNotes({
    required String userId,
    required NoteStatus status,
  }) async {
    final ownerId = _validateUserId(userId);
    await _ensureInitialized();

    await _database.transaction(() async {
      final rows = await (_database.select(_database.notesTable)
        ..where((row) => row.userId.equals(ownerId)))
          .get();

      final idsToDelete = <String>[];
      for (final row in rows) {
        try {
          final note = _decodeNote(row.payload);
          if (note.userId.trim() == ownerId &&
              note.id.trim() == row.noteId &&
              note.status == status) {
            idsToDelete.add(row.noteId);
          }
        } catch (error) {
          debugPrint(
            'NotesService: skipped invalid record during status deletion: $error',
          );
        }
      }

      if (idsToDelete.isNotEmpty) {
        await (_database.delete(_database.notesTable)
          ..where((row) =>
          row.userId.equals(ownerId) & row.noteId.isIn(idsToDelete)))
            .go();
      }
    });
  }

  /// Permanently removes all notes belonging to one local user.
  /// Call only during account deletion; logout must not call this.
  Future<void> deleteAllUserNotes({required String userId}) async {
    final ownerId = _validateUserId(userId);
    await _ensureInitialized();
    await (_database.delete(_database.notesTable)
      ..where((row) => row.userId.equals(ownerId)))
        .go();
  }

  Future<int> getNoteCount({required String userId}) async {
    final ownerId = _validateUserId(userId);
    await _ensureInitialized();

    final query = _database.selectOnly(_database.notesTable)
      ..addColumns([_database.notesTable.noteId.count()])
      ..where(_database.notesTable.userId.equals(ownerId));

    final row = await query.getSingle();
    return row.read(_database.notesTable.noteId.count()) ?? 0;
  }

  Future<bool> noteExists({
    required String userId,
    required String noteId,
  }) async {
    final ownerId = _validateUserId(userId);
    final id = noteId.trim();
    if (id.isEmpty) return false;

    await _ensureInitialized();
    final row = await (_database.select(_database.notesTable)
      ..where((note) =>
      note.userId.equals(ownerId) & note.noteId.equals(id))
      ..limit(1))
        .getSingleOrNull();
    return row != null;
  }
}
