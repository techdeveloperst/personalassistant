import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../data/database/app_database.dart';
import '../models/assistant_message.dart';
import '../providers/conversation_provider.dart';

/// Local SQLite/Drift persistence for Kutty conversations.
///
/// The conversation tables are created as SQLite tables at runtime because
/// they are not currently registered as Drift Table classes in AppDatabase.
/// All records remain on the device. No cloud service or AI API is used.
///
/// IMPORTANT:
/// - The local user must already exist in the `users` table.
/// - Every read, update and delete is scoped to that local user.
/// - Messages are stored as JSON so the complete AssistantMessage model,
///   including voice, command, confirmation and result metadata, is retained.
/// - AppDatabase is shared by the application and is never closed here.
class ConversationService implements ConversationDataSource {
  ConversationService({required this._database});

  final AppDatabase _database;

  bool _isInitialized = false;
  bool _isDisposed = false;
  Future<void>? _initializationFuture;

  // ---------------------------------------------------------------------------
  // INITIALIZATION
  // ---------------------------------------------------------------------------

  /// Safe to call repeatedly and concurrently.
  Future<void> initialize() async {
    _checkNotDisposed();

    if (_isInitialized) return;

    final pending = _initializationFuture;
    if (pending != null) {
      await pending;
      return;
    }

    final operation = _createTables();
    _initializationFuture = operation;

    try {
      await operation;
      _isInitialized = true;
    } finally {
      if (identical(_initializationFuture, operation)) {
        _initializationFuture = null;
      }
    }
  }

  Future<void> _createTables() async {
    // This is connection-specific. AppDatabase also enables foreign keys
    // in its beforeOpen migration hook.
    await _database.customStatement('PRAGMA foreign_keys = ON;');
    await _database.customStatement('PRAGMA busy_timeout = 5000;');

    await _database.customStatement('''
      CREATE TABLE IF NOT EXISTS conversations (
        id TEXT NOT NULL PRIMARY KEY,
        user_id INTEGER NOT NULL,
        title TEXT NOT NULL DEFAULT 'New conversation',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        last_message_preview TEXT,
        message_count INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (user_id)
          REFERENCES users(id)
          ON DELETE CASCADE
      );
    ''');

    await _database.customStatement('''
      CREATE TABLE IF NOT EXISTS conversation_messages (
        id TEXT NOT NULL PRIMARY KEY,
        conversation_id TEXT NOT NULL,
        user_id INTEGER NOT NULL,
        role TEXT NOT NULL,
        message_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        FOREIGN KEY (user_id)
          REFERENCES users(id)
          ON DELETE CASCADE,
        FOREIGN KEY (conversation_id)
          REFERENCES conversations(id)
          ON DELETE CASCADE
      );
    ''');

    await _database.customStatement('''
      CREATE INDEX IF NOT EXISTS idx_conversations_user_updated
      ON conversations(user_id, updated_at DESC);
    ''');

    await _database.customStatement('''
      CREATE INDEX IF NOT EXISTS
      idx_conversation_messages_conversation_created
      ON conversation_messages(conversation_id, created_at ASC);
    ''');

    await _database.customStatement('''
      CREATE INDEX IF NOT EXISTS idx_conversation_messages_user
      ON conversation_messages(user_id, created_at DESC);
    ''');

    await _database.customStatement('''
      CREATE INDEX IF NOT EXISTS idx_conversation_messages_role
      ON conversation_messages(conversation_id, role, created_at);
    ''');
  }

  Future<void> _ensureInitialized() async {
    _checkNotDisposed();
    if (!_isInitialized) {
      await initialize();
    }
    _checkNotDisposed();
  }

  void _checkNotDisposed() {
    if (_isDisposed) {
      throw StateError('ConversationService has been disposed.');
    }
  }

  // ---------------------------------------------------------------------------
  // USER VALIDATION
  // ---------------------------------------------------------------------------

  Future<void> _validateUser(int userId) async {
    if (userId <= 0) {
      throw ArgumentError.value(
        userId,
        'userId',
        'User ID must be greater than zero.',
      );
    }

    final row = await _database.customSelect(
      'SELECT id FROM users WHERE id = ? LIMIT 1;',
      variables: [Variable<int>(userId)],
    ).getSingleOrNull();

    if (row == null) {
      throw StateError('The local user account does not exist.');
    }
  }

  // ---------------------------------------------------------------------------
  // CREATE CONVERSATION
  // ---------------------------------------------------------------------------

  /// Creates an empty conversation. Repeating the same call for the same
  /// owner is harmless. An ID owned by another user is never reused.
  Future<void> createConversation({
    required int userId,
    required String conversationId,
    String title = 'New conversation',
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final id = conversationId.trim();
    if (id.isEmpty) {
      throw ArgumentError('Conversation ID cannot be empty.');
    }

    final now = DateTime.now().millisecondsSinceEpoch;

    await _database.transaction(() async {
      final existing = await _database.customSelect(
        'SELECT user_id FROM conversations WHERE id = ? LIMIT 1;',
        variables: [Variable<String>(id)],
      ).getSingleOrNull();

      if (existing != null) {
        if (_readInt(existing.data['user_id']) != userId) {
          throw StateError('Conversation does not belong to this user.');
        }
        return;
      }

      await _database.customStatement(
        '''
        INSERT INTO conversations (
          id, user_id, title, created_at, updated_at,
          last_message_preview, message_count
        )
        VALUES (?, ?, ?, ?, ?, NULL, 0);
        ''',
        [
          Variable<String>(id),
          Variable<int>(userId),
          Variable<String>(_safeTitle(title)),
          Variable<int>(now),
          Variable<int>(now),
        ],
      );
    });
  }

  // ---------------------------------------------------------------------------
  // LOAD MESSAGES
  // ---------------------------------------------------------------------------

  @override
  Future<List<AssistantMessage>> getMessages({
    required int userId,
    required String conversationId,
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final id = conversationId.trim();
    if (id.isEmpty) return const [];

    final owner = await _database.customSelect(
      '''
      SELECT id FROM conversations
      WHERE id = ? AND user_id = ?
      LIMIT 1;
      ''',
      variables: [
        Variable<String>(id),
        Variable<int>(userId),
      ],
    ).getSingleOrNull();

    if (owner == null) return const [];

    final rows = await _database.customSelect(
      '''
      SELECT message_json
      FROM conversation_messages
      WHERE conversation_id = ? AND user_id = ?
      ORDER BY created_at ASC, rowid ASC;
      ''',
      variables: [
        Variable<String>(id),
        Variable<int>(userId),
      ],
    ).get();

    final messages = <AssistantMessage>[];

    for (final row in rows) {
      try {
        final raw = row.data['message_json'];
        if (raw is! String) continue;

        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;

        final message = AssistantMessage.fromJson(
          Map<String, dynamic>.from(decoded),
        );

        // Treat the indexed columns as authoritative ownership boundaries.
        if (message.userId != userId ||
            message.conversationId != id) {
          continue;
        }

        messages.add(message);
      } catch (_) {
        // One damaged row must not prevent the remaining history from loading.
        continue;
      }
    }

    return List.unmodifiable(messages);
  }

  // ---------------------------------------------------------------------------
  // LOAD CONVERSATION LIST
  // ---------------------------------------------------------------------------

  @override
  Future<List<ConversationSummary>> getConversations({
    required int userId,
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final rows = await _database.customSelect(
      '''
      SELECT
        id,
        message_count,
        created_at,
        updated_at,
        last_message_preview
      FROM conversations
      WHERE user_id = ?
      ORDER BY updated_at DESC, created_at DESC;
      ''',
      variables: [Variable<int>(userId)],
    ).get();

    return List<ConversationSummary>.unmodifiable(
      rows.map((row) {
        final data = row.data;
        final preview = data['last_message_preview'];

        return ConversationSummary(
          conversationId: data['id'].toString(),
          messageCount: _readInt(data['message_count']),
          createdAt: _readDate(data['created_at']),
          updatedAt: _readDate(data['updated_at']),
          lastMessage: preview is String ? preview : null,
        );
      }),
    );
  }

  // ---------------------------------------------------------------------------
  // SAVE / UPDATE MESSAGE
  // ---------------------------------------------------------------------------

  @override
  Future<void> saveMessage({
    required int userId,
    required AssistantMessage message,
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final messageId = message.id.trim();
    final conversationId = message.conversationId?.trim();

    if (messageId.isEmpty) {
      throw ArgumentError('Message ID cannot be empty.');
    }
    if (conversationId == null || conversationId.isEmpty) {
      throw ArgumentError('Message must have a conversation ID.');
    }
    if (message.userId != userId) {
      throw StateError(
        'Message does not belong to the authenticated local user.',
      );
    }

    final validationErrors = message.validate(
      requireConversationId: true,
      requireUserId: true,
    );
    if (validationErrors.isNotEmpty) {
      throw ArgumentError(validationErrors.join(' '));
    }

    // Encode before opening a transaction so serialization errors cannot
    // leave a partially modified database.
    final encodedMessage = jsonEncode(message.toJson());
    final createdAt = message.createdAt.millisecondsSinceEpoch;
    final now = DateTime.now().millisecondsSinceEpoch;

    await _database.transaction(() async {
      // The provider's current ConversationDataSource contract does not
      // expose createConversation(). Create it on first message so the
      // provider and persistent storage remain compatible.
      final conversation = await _database.customSelect(
        '''
        SELECT id, user_id
        FROM conversations
        WHERE id = ?
        LIMIT 1;
        ''',
        variables: [Variable<String>(conversationId)],
      ).getSingleOrNull();

      if (conversation == null) {
        await _database.customStatement(
          '''
          INSERT INTO conversations (
            id, user_id, title, created_at, updated_at,
            last_message_preview, message_count
          )
          VALUES (?, ?, 'New conversation', ?, ?, NULL, 0);
          ''',
          [
            Variable<String>(conversationId),
            Variable<int>(userId),
            Variable<int>(createdAt),
            Variable<int>(now),
          ],
        );
      } else if (_readInt(conversation.data['user_id']) != userId) {
        throw StateError('Conversation does not belong to this user.');
      }

      // Prevent a message ID from being moved across users or conversations.
      final existingMessage = await _database.customSelect(
        '''
        SELECT user_id, conversation_id
        FROM conversation_messages
        WHERE id = ?
        LIMIT 1;
        ''',
        variables: [Variable<String>(messageId)],
      ).getSingleOrNull();

      if (existingMessage != null) {
        final existingUserId =
        _readInt(existingMessage.data['user_id']);
        final existingConversationId =
        existingMessage.data['conversation_id']?.toString();

        if (existingUserId != userId ||
            existingConversationId != conversationId) {
          throw StateError(
            'Message ID is already used by another record.',
          );
        }
      }

      await _database.customStatement(
        '''
        INSERT INTO conversation_messages (
          id, conversation_id, user_id, role, message_json,
          created_at, updated_at
        )
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          role = excluded.role,
          message_json = excluded.message_json,
          updated_at = excluded.updated_at
        WHERE conversation_messages.user_id = excluded.user_id
          AND conversation_messages.conversation_id =
              excluded.conversation_id;
        ''',
        [
          Variable<String>(messageId),
          Variable<String>(conversationId),
          Variable<int>(userId),
          Variable<String>(message.role.name),
          Variable<String>(encodedMessage),
          Variable<int>(createdAt),
          Variable<int>(now),
        ],
      );

      await _refreshConversationSummary(
        userId: userId,
        conversationId: conversationId,
      );
    });
  }

  /// Explicit alias retained for callers that use updateMessage().
  Future<void> updateMessage({
    required int userId,
    required AssistantMessage message,
  }) {
    return saveMessage(userId: userId, message: message);
  }

  // ---------------------------------------------------------------------------
  // DELETE MESSAGE
  // ---------------------------------------------------------------------------

  @override
  Future<void> deleteMessage({
    required int userId,
    required String messageId,
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final id = messageId.trim();
    if (id.isEmpty) {
      throw ArgumentError('Message ID cannot be empty.');
    }

    await _database.transaction(() async {
      final row = await _database.customSelect(
        '''
        SELECT conversation_id
        FROM conversation_messages
        WHERE id = ? AND user_id = ?
        LIMIT 1;
        ''',
        variables: [
          Variable<String>(id),
          Variable<int>(userId),
        ],
      ).getSingleOrNull();

      if (row == null) return;

      final conversationId = row.data['conversation_id'].toString();

      await _database.customStatement(
        'DELETE FROM conversation_messages WHERE id = ? AND user_id = ?;',
        [
          Variable<String>(id),
          Variable<int>(userId),
        ],
      );

      await _refreshConversationSummary(
        userId: userId,
        conversationId: conversationId,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // DELETE CONVERSATION
  // ---------------------------------------------------------------------------

  @override
  Future<void> deleteConversation({
    required int userId,
    required String conversationId,
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final id = conversationId.trim();
    if (id.isEmpty) {
      throw ArgumentError('Conversation ID cannot be empty.');
    }

    await _database.customStatement(
      '''
      DELETE FROM conversations
      WHERE id = ? AND user_id = ?;
      ''',
      [
        Variable<String>(id),
        Variable<int>(userId),
      ],
    );
    // conversation_messages are removed by ON DELETE CASCADE.
  }

  // ---------------------------------------------------------------------------
  // CLEAR ALL CONVERSATIONS FOR ONE USER
  // ---------------------------------------------------------------------------

  @override
  Future<void> clearConversations({required int userId}) async {
    await _ensureInitialized();
    await _validateUser(userId);

    await _database.customStatement(
      'DELETE FROM conversations WHERE user_id = ?;',
      [Variable<int>(userId)],
    );
    // Child messages are removed by ON DELETE CASCADE.
  }

  // ---------------------------------------------------------------------------
  // CLEAR MESSAGES, KEEP THE CONVERSATION
  // ---------------------------------------------------------------------------

  Future<void> clearMessages({
    required int userId,
    required String conversationId,
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final id = conversationId.trim();
    if (id.isEmpty) {
      throw ArgumentError('Conversation ID cannot be empty.');
    }

    await _database.transaction(() async {
      final conversation = await _database.customSelect(
        '''
        SELECT id FROM conversations
        WHERE id = ? AND user_id = ?
        LIMIT 1;
        ''',
        variables: [
          Variable<String>(id),
          Variable<int>(userId),
        ],
      ).getSingleOrNull();

      if (conversation == null) {
        throw StateError('Conversation not found for this user.');
      }

      await _database.customStatement(
        '''
        DELETE FROM conversation_messages
        WHERE conversation_id = ? AND user_id = ?;
        ''',
        [
          Variable<String>(id),
          Variable<int>(userId),
        ],
      );

      final now = DateTime.now().millisecondsSinceEpoch;
      await _database.customStatement(
        '''
        UPDATE conversations
        SET title = 'New conversation',
            last_message_preview = NULL,
            message_count = 0,
            updated_at = ?
        WHERE id = ? AND user_id = ?;
        ''',
        [
          Variable<int>(now),
          Variable<String>(id),
          Variable<int>(userId),
        ],
      );
    });
  }

  // ---------------------------------------------------------------------------
  // SEARCH MESSAGES
  // ---------------------------------------------------------------------------

  Future<List<AssistantMessage>> searchMessages({
    required int userId,
    required String query,
    String? conversationId,
    int limit = 100,
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final searchText = query.trim();
    if (searchText.isEmpty) return const [];
    if (limit <= 0) {
      throw ArgumentError('Search limit must be greater than zero.');
    }

    final scopedConversationId = conversationId?.trim();
    if (scopedConversationId != null &&
        scopedConversationId.isEmpty) {
      return const [];
    }

    // Build the optional conversation filter into the SQL instead of
    // binding String? values. Drift Variable<T> requires a non-null T.
    final String searchSql;
    final List<Variable> searchVariables;

    if (scopedConversationId == null) {
      searchSql = '''
        SELECT message_json
        FROM conversation_messages
        WHERE user_id = ?
          AND message_json LIKE ? ESCAPE '!'
        ORDER BY created_at DESC, rowid DESC
        LIMIT ?;
      ''';
      searchVariables = [
        Variable<int>(userId),
        Variable<String>('%${_escapeLike(searchText)}%'),
        Variable<int>(limit),
      ];
    } else {
      searchSql = '''
        SELECT message_json
        FROM conversation_messages
        WHERE user_id = ?
          AND message_json LIKE ? ESCAPE '!'
          AND conversation_id = ?
        ORDER BY created_at DESC, rowid DESC
        LIMIT ?;
      ''';
      searchVariables = [
        Variable<int>(userId),
        Variable<String>('%${_escapeLike(searchText)}%'),
        Variable<String>(scopedConversationId),
        Variable<int>(limit),
      ];
    }

    final rows = await _database.customSelect(
      searchSql,
      variables: searchVariables,
    ).get();

    final results = <AssistantMessage>[];

    for (final row in rows) {
      try {
        final decoded = jsonDecode(row.data['message_json'].toString());
        if (decoded is! Map) continue;

        final message = AssistantMessage.fromJson(
          Map<String, dynamic>.from(decoded),
        );

        if (message.userId == userId &&
            (scopedConversationId == null ||
                message.conversationId == scopedConversationId)) {
          results.add(message);
        }
      } catch (_) {
        continue;
      }
    }

    return List.unmodifiable(results);
  }

  // ---------------------------------------------------------------------------
  // GET ONE MESSAGE
  // ---------------------------------------------------------------------------

  Future<AssistantMessage?> getMessageById({
    required int userId,
    required String messageId,
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final id = messageId.trim();
    if (id.isEmpty) return null;

    final row = await _database.customSelect(
      '''
      SELECT message_json
      FROM conversation_messages
      WHERE id = ? AND user_id = ?
      LIMIT 1;
      ''',
      variables: [
        Variable<String>(id),
        Variable<int>(userId),
      ],
    ).getSingleOrNull();

    if (row == null) return null;

    try {
      final decoded = jsonDecode(row.data['message_json'].toString());
      if (decoded is! Map) return null;

      final message = AssistantMessage.fromJson(
        Map<String, dynamic>.from(decoded),
      );

      return message.userId == userId ? message : null;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // UPDATE CONVERSATION TITLE
  // ---------------------------------------------------------------------------

  Future<void> updateConversationTitle({
    required int userId,
    required String conversationId,
    required String title,
  }) async {
    await _ensureInitialized();
    await _validateUser(userId);

    final id = conversationId.trim();
    if (id.isEmpty) {
      throw ArgumentError('Conversation ID cannot be empty.');
    }

    await _database.customStatement(
      '''
      UPDATE conversations
      SET title = ?, updated_at = ?
      WHERE id = ? AND user_id = ?;
      ''',
      [
        Variable<String>(_safeTitle(title)),
        Variable<int>(DateTime.now().millisecondsSinceEpoch),
        Variable<String>(id),
        Variable<int>(userId),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // CONVERSATION SUMMARY MAINTENANCE
  // ---------------------------------------------------------------------------

  Future<void> _refreshConversationSummary({
    required int userId,
    required String conversationId,
  }) async {
    final countRow = await _database.customSelect(
      '''
      SELECT COUNT(*) AS total
      FROM conversation_messages
      WHERE conversation_id = ? AND user_id = ?;
      ''',
      variables: [
        Variable<String>(conversationId),
        Variable<int>(userId),
      ],
    ).getSingle();

    final latestRow = await _database.customSelect(
      '''
      SELECT message_json
      FROM conversation_messages
      WHERE conversation_id = ? AND user_id = ?
      ORDER BY created_at DESC, rowid DESC
      LIMIT 1;
      ''',
      variables: [
        Variable<String>(conversationId),
        Variable<int>(userId),
      ],
    ).getSingleOrNull();

    final firstUserRow = await _database.customSelect(
      '''
      SELECT message_json
      FROM conversation_messages
      WHERE conversation_id = ? AND user_id = ? AND role = 'user'
      ORDER BY created_at ASC, rowid ASC
      LIMIT 1;
      ''',
      variables: [
        Variable<String>(conversationId),
        Variable<int>(userId),
      ],
    ).getSingleOrNull();

    String? preview;
    if (latestRow != null) {
      final latest = _decodeMessage(latestRow.data['message_json']);
      if (latest != null) {
        preview = _preview(latest.content);
      }
    }

    String? firstUserTitle;
    if (firstUserRow != null) {
      final firstUser = _decodeMessage(firstUserRow.data['message_json']);
      if (firstUser != null) {
        firstUserTitle = _safeTitle(firstUser.content);
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;

    await _database.customStatement(
      '''
      UPDATE conversations
      SET
        title = CASE
          WHEN title = 'New conversation' AND ? <> '' THEN ?
          ELSE title
        END,
        last_message_preview = NULLIF(?, ''),
        message_count = ?,
        updated_at = ?
      WHERE id = ? AND user_id = ?;
      ''',
      [
        Variable<String>(firstUserTitle ?? ''),
        Variable<String>(firstUserTitle ?? ''),
        Variable<String>(preview ?? ''),
        Variable<int>(_readInt(countRow.data['total'])),
        Variable<int>(now),
        Variable<String>(conversationId),
        Variable<int>(userId),
      ],
    );
  }

  AssistantMessage? _decodeMessage(dynamic raw) {
    if (raw is! String) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return AssistantMessage.fromJson(
        Map<String, dynamic>.from(decoded),
      );
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // TEXT / SQL HELPERS
  // ---------------------------------------------------------------------------

  String _safeTitle(String value) {
    final cleaned = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return 'New conversation';

    const maximumLength = 48;
    if (cleaned.length <= maximumLength) return cleaned;

    return '${cleaned.substring(0, maximumLength).trimRight()}...';
  }

  String _preview(String value) {
    final cleaned = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    const maximumLength = 120;
    if (cleaned.length <= maximumLength) return cleaned;

    return '${cleaned.substring(0, maximumLength).trimRight()}...';
  }

  /// Escapes SQLite LIKE wildcards. `!` is used as the SQL ESCAPE character.
  String _escapeLike(String value) {
    return value
        .replaceAll('!', '!!')
        .replaceAll('%', '!%')
        .replaceAll('_', '!_');
  }

  int _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  DateTime _readDate(dynamic value) {
    if (value is DateTime) return value;
    return DateTime.fromMillisecondsSinceEpoch(_readInt(value));
  }

  // ---------------------------------------------------------------------------
  // DISPOSE
  // ---------------------------------------------------------------------------

  /// Marks this service unavailable. The shared AppDatabase is not closed.
  void dispose() {
    _isDisposed = true;
  }
}
