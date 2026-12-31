
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../data/database/app_database.dart';
import '../models/note_model.dart';
import '../providers/notes_provider.dart';

/// Local SQLite implementation of [NotesDataSource].
///
/// Complete NoteModel records are stored as JSON in an app-owned SQLite
/// table. This avoids requiring a Drift schema migration whenever optional
/// fields are added to the note model.
///
/// All data remains local. No network or AI API is used. The AppDatabase
/// instance is owned and closed by the application, not by this service.
class NotesService implements NotesDataSource {
  NotesService({required AppDatabase database}) : _database = database;

  final AppDatabase _database;

  static const String _tableName = 'kutty_note_records';
  static const String _userUpdatedIndex = 'idx_kutty_notes_user_updated';

  bool _isInitialized = false;
  Future<void>? _initializationFuture;

  // ---------------------------------------------------------------------------
  // INITIALIZATION
  // ---------------------------------------------------------------------------

  /// Creates the note storage table and index if they do not exist.
  ///
  /// Concurrent callers share the same initialization future. If initialization
  /// fails, a later call can retry it.
  Future<void> initialize() async {
    if (_isInitialized) return;

    final inFlight = _initializationFuture;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final future = _createStorage();
    _initializationFuture = future;

    try {
      await future;
      _isInitialized = true;
      _initializationFuture = null;
    } catch (_) {
      _initializationFuture = null;
      rethrow;
    }
  }

  Future<void> _createStorage() async {
    await _database.transaction(() async {
      await _database.customStatement('''
        CREATE TABLE IF NOT EXISTS $_tableName (
          user_id TEXT NOT NULL,
          note_id TEXT NOT NULL,
          payload TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          PRIMARY KEY (user_id, note_id)
        )
      ''');

      await _database.customStatement('''
        CREATE INDEX IF NOT EXISTS $_userUpdatedIndex
        ON $_tableName (user_id, updated_at)
      ''');
    });
  }

  Future<void> _ensureInitialized() async {
    if (!_isInitialized) await initialize();
  }

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  String _validateUserId(String userId) {
    final normalized = userId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'User ID cannot be empty.');
    }
    return normalized;
  }

  String _validateNoteId(String noteId) {
    final normalized = noteId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(noteId, 'noteId', 'Note ID cannot be empty.');
    }
    return normalized;
  }

  void _validateNote(NoteModel note) {
    if (!note.isValid) {
      throw ArgumentError('The supplied note is invalid.');
    }

    // The payload identity must exactly match the indexed SQL identity.
    if (note.id != note.id.trim()) {
      throw ArgumentError('Note ID must not contain surrounding whitespace.');
    }
    if (note.userId != note.userId.trim()) {
      throw ArgumentError(
        'Note user ID must not contain surrounding whitespace.',
      );
    }
  }

  void _ensureNoteBelongsToUser(NoteModel note, String userId) {
    if (note.userId != userId) {
      throw StateError(
        'Cannot access or modify a note belonging to another user.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // JSON SERIALIZATION
  // ---------------------------------------------------------------------------

  String _encodeNote(NoteModel note) {
    _validateNote(note);
    return jsonEncode(note.toJson());
  }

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

  String _toUtcIso(DateTime value) => value.toUtc().toIso8601String();

  // ---------------------------------------------------------------------------
  // READ
  // ---------------------------------------------------------------------------

  @override
  Future<List<NoteModel>> getNotes({required String userId}) async {
    final ownerId = _validateUserId(userId);
    await _ensureInitialized();

    final rows = await _database.customSelect(
      '''
      SELECT payload
      FROM $_tableName
      WHERE user_id = ?
      ORDER BY updated_at DESC, created_at DESC, note_id ASC
      ''',
      variables: [Variable<String>(ownerId)],
    ).get();

    final notes = <NoteModel>[];
    final seenIds = <String>{};

    for (final row in rows) {
      final payload = row.data['payload'];
      if (payload is! String) continue;

      try {
        final note = _decodeNote(payload);
        if (note.userId != ownerId || !seenIds.add(note.id)) {
          debugPrint(
            'NotesService: skipped a note with invalid ownership or ID.',
          );
          continue;
        }
        notes.add(note);
      } catch (_) {
        // Never print the payload or parser error: either may expose private
        // note content. The invalid row is skipped without affecting others.
        debugPrint('NotesService: skipped an invalid note record.');
      }
    }

    return List<NoteModel>.unmodifiable(notes);
  }

  // ---------------------------------------------------------------------------
  // INSERT
  // ---------------------------------------------------------------------------

  @override
  Future<void> insertNote(NoteModel note) async {
    _validateNote(note);
    await _ensureInitialized();

    final ownerId = _validateUserId(note.userId);
    final noteId = _validateNoteId(note.id);
    _ensureNoteBelongsToUser(note, ownerId);
    final payload = _encodeNote(note);

    await _database.transaction(() async {
      final existing = await _database.customSelect(
        '''
        SELECT note_id
        FROM $_tableName
        WHERE user_id = ? AND note_id = ?
        LIMIT 1
        ''',
        variables: [
          Variable<String>(ownerId),
          Variable<String>(noteId),
        ],
      ).getSingleOrNull();

      if (existing != null) {
        throw StateError('A note with this ID already exists for this user.');
      }

      await _database.customStatement(
        '''
        INSERT INTO $_tableName (
          user_id, note_id, payload, created_at, updated_at
        )
        VALUES (?, ?, ?, ?, ?)
        ''',
        [
          ownerId,
          noteId,
          payload,
          _toUtcIso(note.createdAt),
          _toUtcIso(note.updatedAt),
        ],
      );
    });
  }

  // ---------------------------------------------------------------------------
  // UPDATE
  // ---------------------------------------------------------------------------

  @override
  Future<void> updateNote(NoteModel note) async {
    _validateNote(note);
    await _ensureInitialized();

    final ownerId = _validateUserId(note.userId);
    final noteId = _validateNoteId(note.id);
    _ensureNoteBelongsToUser(note, ownerId);
    final payload = _encodeNote(note);

    await _database.transaction(() async {
      final existing = await _database.customSelect(
        '''
        SELECT note_id
        FROM $_tableName
        WHERE user_id = ? AND note_id = ?
        LIMIT 1
        ''',
        variables: [
          Variable<String>(ownerId),
          Variable<String>(noteId),
        ],
      ).getSingleOrNull();

      if (existing == null) {
        throw StateError('Cannot update a note that does not exist.');
      }

      await _database.customStatement(
        '''
        UPDATE $_tableName
        SET payload = ?, updated_at = ?
        WHERE user_id = ? AND note_id = ?
        ''',
        [
          payload,
          _toUtcIso(note.updatedAt),
          ownerId,
          noteId,
        ],
      );
    });
  }

  // ---------------------------------------------------------------------------
  // DELETE ONE NOTE
  // ---------------------------------------------------------------------------

  @override
  Future<void> deleteNote({
    required String userId,
    required String noteId,
  }) async {
    final ownerId = _validateUserId(userId);
    final id = _validateNoteId(noteId);
    await _ensureInitialized();

    await _database.customStatement(
      '''
      DELETE FROM $_tableName
      WHERE user_id = ? AND note_id = ?
      ''',
      [ownerId, id],
    );
  }

  // ---------------------------------------------------------------------------
  // DELETE NOTES BY STATUS
  // ---------------------------------------------------------------------------

  @override
  Future<void> deleteAllNotes({
    required String userId,
    required NoteStatus status,
  }) async {
    final ownerId = _validateUserId(userId);
    await _ensureInitialized();

    await _database.transaction(() async {
      final rows = await _database.customSelect(
        '''
        SELECT note_id, payload
        FROM $_tableName
        WHERE user_id = ?
        ''',
        variables: [Variable<String>(ownerId)],
      ).get();

      final idsToDelete = <String>[];

      for (final row in rows) {
        final id = row.data['note_id'];
        final payload = row.data['payload'];
        if (id is! String || payload is! String) continue;

        try {
          final note = _decodeNote(payload);
          if (note.userId == ownerId && note.status == status) {
            idsToDelete.add(id);
          }
        } catch (_) {
          // Retain records whose status cannot be safely established. Do not
          // log payloads or parser details because notes may contain secrets.
          debugPrint(
            'NotesService: retained an invalid record during status delete.',
          );
        }
      }

      for (final id in idsToDelete) {
        await _database.customStatement(
          '''
          DELETE FROM $_tableName
          WHERE user_id = ? AND note_id = ?
          ''',
          [ownerId, id],
        );
      }
    });
  }

  // ---------------------------------------------------------------------------
  // USER CLEANUP
  // ---------------------------------------------------------------------------

  /// Permanently deletes all notes for one local user.
  ///
  /// Call only during explicit account deletion. Logging out or switching
  /// users must not invoke this method.
  Future<void> deleteAllUserNotes({required String userId}) async {
    final ownerId = _validateUserId(userId);
    await _ensureInitialized();

    await _database.transaction(() async {
      await _database.customStatement(
        'DELETE FROM $_tableName WHERE user_id = ?',
        [ownerId],
      );
    });
  }

  // ---------------------------------------------------------------------------
  // STORAGE HELPERS
  // ---------------------------------------------------------------------------

  Future<int> getNoteCount({required String userId}) async {
    final ownerId = _validateUserId(userId);
    await _ensureInitialized();

    final result = await _database.customSelect(
      '''
      SELECT COUNT(*) AS total
      FROM $_tableName
      WHERE user_id = ?
      ''',
      variables: [Variable<String>(ownerId)],
    ).getSingle();

    final value = result.data['total'];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return 0;
  }

  Future<bool> noteExists({
    required String userId,
    required String noteId,
  }) async {
    final ownerId = _validateUserId(userId);
    final id = _validateNoteId(noteId);
    await _ensureInitialized();

    final result = await _database.customSelect(
      '''
      SELECT 1 AS found
      FROM $_tableName
      WHERE user_id = ? AND note_id = ?
      LIMIT 1
      ''',
      variables: [
        Variable<String>(ownerId),
        Variable<String>(id),
      ],
    ).getSingleOrNull();

    return result != null;
  }

  bool get isInitialized => _isInitialized;
}

