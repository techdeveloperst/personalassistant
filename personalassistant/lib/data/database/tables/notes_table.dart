import 'package:drift/drift.dart';

/// Complete Organizer note records. The JSON payload preserves every
/// NoteModel field, including checklist, voice, privacy, reminder and metadata.
@DataClassName('StoredNoteRecord')
class NotesTable extends Table {
  TextColumn get userId => text().named('user_id')();
  TextColumn get noteId => text().named('note_id')();
  TextColumn get payload => text()();
  TextColumn get createdAt => text().named('created_at')();
  TextColumn get updatedAt => text().named('updated_at')();

  @override
  String get tableName => 'kutty_note_records';

  @override
  Set<Column<Object>> get primaryKey => {userId, noteId};
}
