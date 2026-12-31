import 'package:drift/drift.dart';

/// Centralized, versioned migrations for Kutty's local database.
abstract final class DatabaseMigrations {
  /// v2 added Organizer alarms; v3 registers the JSON note store;
  /// v4 creates Tasks and aligns command_history.user_id with users.id;
  /// v5 adds persistent conversations and conversation messages;
  /// v6 changes default speech locales from generic 'en' to 'en-IN'.
  static const int schemaVersion = 6;

  static MigrationStrategy strategy(GeneratedDatabase database) {
    return MigrationStrategy(
      onCreate: (migrator) async {
        await migrator.createAll();
        await _createNoteIndex(database);
        await _createConversationTables(database);
      },
      onUpgrade: (migrator, from, to) async {
        await _upgrade(database: database, from: from, to: to);
      },
      beforeOpen: (details) async {
        await _configure(database);
        if (details.wasCreated || details.hadUpgrade) {
          await _verifyForeignKeys(database);
        }
      },
    );
  }

  static Future<void> _upgrade({
    required GeneratedDatabase database,
    required int from,
    required int to,
  }) async {
    if (from > to) {
      throw StateError('Database downgrade is not supported ($from -> $to).');
    }
    if (to > schemaVersion) {
      throw StateError(
        'Database target version $to is newer than supported version $schemaVersion.',
      );
    }

    // v1 -> v2: create Organizer alarm storage if it does not already exist.
    if (from < 2 && to >= 2) {
      await database.customStatement('''
        CREATE TABLE IF NOT EXISTS organizer_alarms (
          id TEXT NOT NULL PRIMARY KEY,
          user_id TEXT NOT NULL,
          payload TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      await database.customStatement(
        'CREATE INDEX IF NOT EXISTS idx_organizer_alarms_user '
            'ON organizer_alarms(user_id)',
      );
      await database.customStatement(
        'CREATE INDEX IF NOT EXISTS organizer_alarms_user_id_updated_at '
            'ON organizer_alarms(user_id, updated_at)',
      );
    }

    // v2 -> v3: register the existing JSON note store without copying,
    // renaming, or deleting its records.
    if (from < 3 && to >= 3) {
      await database.customStatement('''
        CREATE TABLE IF NOT EXISTS kutty_note_records (
          user_id TEXT NOT NULL,
          note_id TEXT NOT NULL,
          payload TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          PRIMARY KEY (user_id, note_id)
        )
      ''');
      await _createNoteIndex(database);
    }

    // v3 -> v4: add Tasks and ensure command_history uses the same INTEGER
    // user ID type as users.id. Helpers are idempotent so partially-created
    // tables/indexes do not cause duplicate-object errors.
    if (from < 4 && to >= 4) {
      await _createTasksTable(database);
      await _ensureCommandHistoryTable(database);
    }

    // v4 -> v5: add local conversation storage without touching command_history.
    if (from < 5 && to >= 5) {
      await _createConversationTables(database);
    }

    // v5 -> v6: use the India-specific English locale for speech.
    // Preserve every explicitly selected non-'en' locale and leave the
    // assistant interface language (language_code) unchanged.
    if (from < 6 && to >= 6) {
      await database.customStatement('''
        UPDATE assistant_settings
        SET speech_recognition_language = 'en-IN'
        WHERE speech_recognition_language = 'en'
      ''');
      await database.customStatement('''
        UPDATE assistant_settings
        SET text_to_speech_language = 'en-IN'
        WHERE text_to_speech_language = 'en'
      ''');
    }
  }

  static Future<void> _createConversationTables(GeneratedDatabase database) async {
    await database.customStatement("""
      CREATE TABLE IF NOT EXISTS conversations (
        id TEXT NOT NULL PRIMARY KEY,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        title TEXT NOT NULL DEFAULT 'New conversation',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    """);
    await database.customStatement("""
      CREATE TABLE IF NOT EXISTS conversation_messages (
        id TEXT NOT NULL PRIMARY KEY,
        conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        role TEXT NOT NULL,
        content TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        payload TEXT NOT NULL
      )
    """);
    await database.customStatement(
      'CREATE INDEX IF NOT EXISTS idx_conversations_user_updated '
          'ON conversations(user_id, updated_at)',
    );
    await database.customStatement(
      'CREATE INDEX IF NOT EXISTS idx_conversation_messages_conversation_created '
          'ON conversation_messages(user_id, conversation_id, created_at)',
    );
  }

  static Future<void> _createTasksTable(GeneratedDatabase database) async {
    await database.customStatement('''
      CREATE TABLE IF NOT EXISTS tasks (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL
          REFERENCES users(id) ON DELETE CASCADE,
        title TEXT NOT NULL,
        description TEXT NULL,
        priority TEXT NOT NULL DEFAULT 'medium',
        status TEXT NOT NULL DEFAULT 'pending',
        due_at INTEGER NULL,
        completed_at INTEGER NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER NULL
      )
    ''');

    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS tasks_user_id_status
      ON tasks(user_id, status)
    ''');
    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS tasks_user_id_due_at
      ON tasks(user_id, due_at)
    ''');
    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS tasks_user_id_deleted_at
      ON tasks(user_id, deleted_at)
    ''');
  }

  static Future<void> _ensureCommandHistoryTable(
      GeneratedDatabase database,
      ) async {
    final tableRows = await database.customSelect(
      "SELECT name FROM sqlite_master "
          "WHERE type = 'table' AND name = 'command_history' LIMIT 1",
    ).get();

    // HistoryTable was added to the current Drift schema. Some v3 installs
    // may not yet have the table, so create it directly when it is absent.
    if (tableRows.isEmpty) {
      await _createCommandHistoryTable(database);
      return;
    }

    final columns = await database
        .customSelect("PRAGMA table_info('command_history')")
        .get();

    String? userIdType;
    for (final column in columns) {
      if (column.read<String>('name') == 'user_id') {
        userIdType = column.read<String>('type').toUpperCase();
        break;
      }
    }

    if (userIdType == null) {
      throw StateError(
        'command_history exists but has no user_id column. '
            'The history migration cannot safely continue.',
      );
    }

    final foreignKeys = await database
        .customSelect("PRAGMA foreign_key_list('command_history')")
        .get();

    final hasCorrectUserForeignKey = foreignKeys.any((row) {
      return row.read<String>('table') == 'users' &&
          row.read<String>('from') == 'user_id' &&
          row.read<String>('to') == 'id' &&
          row.read<String>('on_delete').toUpperCase() == 'CASCADE';
    });

    if (userIdType != 'INTEGER' || !hasCorrectUserForeignKey) {
      await _rebuildCommandHistoryTable(database);
    } else {
      await _createCommandHistoryIndexes(database);
    }
  }

  static Future<void> _createCommandHistoryTable(
      GeneratedDatabase database,
      ) async {
    await database.customStatement('''
      CREATE TABLE IF NOT EXISTS command_history (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL
          REFERENCES users(id) ON DELETE CASCADE,
        event_type TEXT NOT NULL DEFAULT 'text_command',
        command_text TEXT NULL,
        normalized_command_text TEXT NULL,
        assistant_response TEXT NULL,
        action_id TEXT NULL,
        custom_command_id INTEGER NULL,
        status TEXT NOT NULL DEFAULT 'received',
        input_source TEXT NOT NULL DEFAULT 'voice',
        confirmation_required INTEGER NOT NULL DEFAULT 0,
        confirmation_granted INTEGER NOT NULL DEFAULT 0,
        was_offline INTEGER NOT NULL DEFAULT 0,
        error_code TEXT NULL,
        error_message TEXT NULL,
        execution_duration_ms INTEGER NULL,
        category TEXT NOT NULL DEFAULT 'general',
        is_favourite INTEGER NOT NULL DEFAULT 0,
        is_sensitive INTEGER NOT NULL DEFAULT 0,
        is_hidden INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER NULL
      )
    ''');
    await _createCommandHistoryIndexes(database);
  }

  static Future<void> _rebuildCommandHistoryTable(
      GeneratedDatabase database,
      ) async {
    // Do not silently discard records whose old text user_id cannot be
    // mapped to an existing integer users.id. Stop and preserve the old table
    // so the data can be inspected and repaired.
    final invalidRows = await database.customSelect('''
      SELECT COUNT(*) AS invalid_count
      FROM command_history AS h
      WHERE h.user_id IS NULL
         OR TRIM(CAST(h.user_id AS TEXT)) = ''
         OR TRIM(CAST(h.user_id AS TEXT)) GLOB '*[^0-9]*'
         OR NOT EXISTS (
           SELECT 1
           FROM users AS u
           WHERE u.id = CAST(TRIM(CAST(h.user_id AS TEXT)) AS INTEGER)
         )
    ''').getSingle();

    final invalidCount = invalidRows.read<int>('invalid_count');
    if (invalidCount > 0) {
      throw StateError(
        'Cannot migrate command_history: $invalidCount record(s) have a '
            'user_id that does not match an existing numeric users.id. '
            'The old history table has been left unchanged. Repair or export '
            'those records before retrying the database migration.',
      );
    }

    await database.customStatement(
      'DROP TABLE IF EXISTS command_history_v4_new',
    );

    await database.customStatement('''
      CREATE TABLE command_history_v4_new (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL
          REFERENCES users(id) ON DELETE CASCADE,
        event_type TEXT NOT NULL DEFAULT 'text_command',
        command_text TEXT NULL,
        normalized_command_text TEXT NULL,
        assistant_response TEXT NULL,
        action_id TEXT NULL,
        custom_command_id INTEGER NULL,
        status TEXT NOT NULL DEFAULT 'received',
        input_source TEXT NOT NULL DEFAULT 'voice',
        confirmation_required INTEGER NOT NULL DEFAULT 0,
        confirmation_granted INTEGER NOT NULL DEFAULT 0,
        was_offline INTEGER NOT NULL DEFAULT 0,
        error_code TEXT NULL,
        error_message TEXT NULL,
        execution_duration_ms INTEGER NULL,
        category TEXT NOT NULL DEFAULT 'general',
        is_favourite INTEGER NOT NULL DEFAULT 0,
        is_sensitive INTEGER NOT NULL DEFAULT 0,
        is_hidden INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER NULL
      )
    ''');

    await database.customStatement('''
      INSERT INTO command_history_v4_new (
        id,
        user_id,
        event_type,
        command_text,
        normalized_command_text,
        assistant_response,
        action_id,
        custom_command_id,
        status,
        input_source,
        confirmation_required,
        confirmation_granted,
        was_offline,
        error_code,
        error_message,
        execution_duration_ms,
        category,
        is_favourite,
        is_sensitive,
        is_hidden,
        created_at,
        updated_at,
        deleted_at
      )
      SELECT
        id,
        CAST(TRIM(CAST(user_id AS TEXT)) AS INTEGER),
        event_type,
        command_text,
        normalized_command_text,
        assistant_response,
        action_id,
        custom_command_id,
        status,
        input_source,
        confirmation_required,
        confirmation_granted,
        was_offline,
        error_code,
        error_message,
        execution_duration_ms,
        category,
        is_favourite,
        is_sensitive,
        is_hidden,
        created_at,
        updated_at,
        deleted_at
      FROM command_history
    ''');

    await database.customStatement('DROP TABLE command_history');
    await database.customStatement(
      'ALTER TABLE command_history_v4_new RENAME TO command_history',
    );

    await _createCommandHistoryIndexes(database);
  }

  static Future<void> _createCommandHistoryIndexes(
      GeneratedDatabase database,
      ) async {
    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS command_history_user_id_created_at
      ON command_history(user_id, created_at)
    ''');
    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS command_history_user_id_event_type_created_at
      ON command_history(user_id, event_type, created_at)
    ''');
    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS command_history_user_id_status_created_at
      ON command_history(user_id, status, created_at)
    ''');
    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS command_history_user_id_category_created_at
      ON command_history(user_id, category, created_at)
    ''');
    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS command_history_user_id_is_favourite
      ON command_history(user_id, is_favourite)
    ''');
  }

  static Future<void> _createNoteIndex(GeneratedDatabase database) async {
    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS idx_kutty_notes_user_updated
      ON kutty_note_records(user_id, updated_at)
    ''');
  }

  static Future<void> _configure(GeneratedDatabase database) async {
    await database.customStatement('PRAGMA foreign_keys = ON;');
    await database.customStatement('PRAGMA busy_timeout = 5000;');
  }

  static Future<void> _verifyForeignKeys(GeneratedDatabase database) async {
    final enabled =
    await database.customSelect('PRAGMA foreign_keys;').getSingle();
    if (enabled.read<int>('foreign_keys') != 1) {
      throw StateError(
        'SQLite foreign-key enforcement could not be enabled.',
      );
    }

    final violations =
    await database.customSelect('PRAGMA foreign_key_check;').get();
    if (violations.isNotEmpty) {
      throw StateError(
        'Database foreign-key validation failed. '
            'Inspect local relationships.',
      );
    }
  }
}
