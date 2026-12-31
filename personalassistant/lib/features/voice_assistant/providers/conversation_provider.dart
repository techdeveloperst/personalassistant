import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart' show Variable;

import '../../../data/database/app_database.dart';

import '../models/assistant_message.dart';

/// ============================================================================
/// CONVERSATION PROVIDER – KUTTY
/// ============================================================================
///
/// Manages the conversation between the user and Personal Assistant – Kutty.
///
/// RESPONSIBILITIES:
/// - Maintain the active conversation.
/// - Store messages in chronological order.
/// - Add user, assistant and system messages.
/// - Update messages as commands are processed.
/// - Load previous conversations.
/// - Search conversation messages.
/// - Delete messages and conversations.
/// - Maintain loading and error states.
/// - Keep conversations isolated by local user ID.
///
/// ARCHITECTURE:
///
/// VoiceAssistantProvider
///        |
///        v
/// ConversationProvider
///        |
///        v
/// ConversationDataSource
///        |
///        v
/// Local Conversation Repository
///        |
///        v
/// SQLite / Drift
///
/// IMPORTANT:
/// This provider does not execute commands, recognize speech or speak
/// responses. Those responsibilities belong to the voice assistant engines.
///
/// Conversations and messages are persisted in dedicated local SQLite
/// tables through DriftConversationDataSource. The existing command history
/// table is intentionally kept separate.
/// ============================================================================

// ============================================================================
// CONVERSATION LOAD STATUS
// ============================================================================

enum ConversationLoadStatus {
  initial,
  loading,
  loaded,
  refreshing,
  saving,
  error,
}

// ============================================================================
// CONVERSATION OPERATION STATUS
// ============================================================================

enum ConversationOperationStatus {
  success,
  invalidInput,
  notFound,
  unavailable,
  storageError,
  error,
}

// ============================================================================
// CONVERSATION OPERATION RESULT
// ============================================================================

class ConversationOperationResult<T> {
  const ConversationOperationResult({
    required this.status,
    this.data,
    this.message,
    this.error,
  });

  final ConversationOperationStatus status;

  final T? data;

  final String? message;

  final Object? error;

  bool get isSuccess =>
      status == ConversationOperationStatus.success;

  bool get isFailure => !isSuccess;

  factory ConversationOperationResult.success(
      T data, {
        String message = 'Success',
      }) {
    return ConversationOperationResult<T>(
      status: ConversationOperationStatus.success,
      data: data,
      message: message,
    );
  }

  factory ConversationOperationResult.failure(
      ConversationOperationStatus status,
      String message, {
        Object? error,
      }) {
    return ConversationOperationResult<T>(
      status: status,
      message: message,
      error: error,
    );
  }
}

// ============================================================================
// CONVERSATION SUMMARY
// ============================================================================

@immutable
class ConversationSummary {
  const ConversationSummary({
    required this.conversationId,
    required this.messageCount,
    required this.createdAt,
    required this.updatedAt,
    this.lastMessage,
  });

  final String conversationId;

  final int messageCount;

  final DateTime createdAt;

  final DateTime updatedAt;

  final String? lastMessage;
}

// ============================================================================
// LOCAL CONVERSATION STORAGE CONTRACT
// ============================================================================

/// Contract for local conversation persistence.
///
/// Implement this using a dedicated Drift conversation repository.
///
/// All operations receive userId to ensure local-user isolation.
///
/// The provider does not assume that the existing HistoryTable stores
/// AssistantMessage objects.
abstract interface class ConversationDataSource {
  /// Load all messages belonging to one conversation.
  Future<List<AssistantMessage>> getMessages({
    required int userId,
    required String conversationId,
  });

  /// Load the user's conversation summaries.
  Future<List<ConversationSummary>> getConversations({
    required int userId,
  });

  /// Save a new or updated message.
  Future<void> saveMessage({
    required int userId,
    required AssistantMessage message,
  });

  /// Delete one message.
  Future<void> deleteMessage({
    required int userId,
    required String messageId,
  });

  /// Delete an entire conversation.
  Future<void> deleteConversation({
    required int userId,
    required String conversationId,
  });

  /// Delete all conversations belonging to the user.
  Future<void> clearConversations({
    required int userId,
  });
}

// ============================================================================
// CONVERSATION PROVIDER
// ============================================================================

class ConversationProvider extends ChangeNotifier {
  ConversationProvider({
    required int userId,
    required AppDatabase database,
    int maximumMessages = 500,
  })  : _userId = userId,
        _dataSource = DriftConversationDataSource(database),
        _maximumMessages = maximumMessages {
    if (userId <= 0) {
      throw ArgumentError(
        'A valid persisted local user ID is required.',
      );
    }

    if (maximumMessages <= 0) {
      throw ArgumentError(
        'maximumMessages must be greater than zero.',
      );
    }
  }

  // ==========================================================================
  // DEPENDENCIES
  // ==========================================================================

  final int _userId;

  final ConversationDataSource? _dataSource;

  final int _maximumMessages;

  // ==========================================================================
  // INTERNAL STATE
  // ==========================================================================

  final List<AssistantMessage> _messages = [];

  final List<ConversationSummary> _conversations = [];

  String? _currentConversationId;

  ConversationLoadStatus _loadStatus =
      ConversationLoadStatus.initial;

  String? _errorMessage;

  Object? _lastError;

  bool _isDisposed = false;

  int _activeSaveOperations = 0;

  int _operationGeneration = 0;

  // ==========================================================================
  // PUBLIC GETTERS
  // ==========================================================================

  int get userId => _userId;

  List<AssistantMessage> get messages =>
      List.unmodifiable(_messages);

  List<ConversationSummary> get conversations =>
      List.unmodifiable(_conversations);

  String? get currentConversationId =>
      _currentConversationId;

  ConversationLoadStatus get loadStatus => _loadStatus;

  String? get errorMessage => _errorMessage;

  Object? get lastError => _lastError;

  bool get isLoading =>
      _loadStatus == ConversationLoadStatus.loading;

  bool get isRefreshing =>
      _loadStatus == ConversationLoadStatus.refreshing;

  bool get isSaving => _activeSaveOperations > 0;

  bool get hasError =>
      _loadStatus == ConversationLoadStatus.error ||
          _errorMessage != null;

  bool get hasMessages => _messages.isNotEmpty;

  bool get hasConversations => _conversations.isNotEmpty;

  bool get hasCurrentConversation =>
      _currentConversationId != null &&
          _currentConversationId!.trim().isNotEmpty;

  int get messageCount => _messages.length;

  int get userMessageCount => _messages
      .where((message) => message.isUserMessage)
      .length;

  int get assistantMessageCount => _messages
      .where((message) => message.isAssistantMessage)
      .length;

  int get systemMessageCount => _messages
      .where((message) => message.isSystemMessage)
      .length;

  AssistantMessage? get lastMessage =>
      _messages.isEmpty ? null : _messages.last;

  AssistantMessage? get lastUserMessage {
    for (final message in _messages.reversed) {
      if (message.isUserMessage) return message;
    }

    return null;
  }

  AssistantMessage? get lastAssistantMessage {
    for (final message in _messages.reversed) {
      if (message.isAssistantMessage) return message;
    }

    return null;
  }

  // ==========================================================================
  // INITIALIZATION
  // ==========================================================================

  /// Initializes the provider.
  ///
  /// Ensures the local conversation tables exist, then loads saved data.
  Future<ConversationOperationResult<void>> initialize({
    String? conversationId,
  }) async {
    if (_isDisposed) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.unavailable,
        'Conversation provider has been disposed.',
      );
    }

    try {
      await (_dataSource as DriftConversationDataSource).ensureSchema();
      return await loadConversationList(
        openConversationId: conversationId,
      );
    } catch (error) {
      _setError('Unable to initialize local conversation storage.', error);
      return ConversationOperationResult.failure(
        ConversationOperationStatus.storageError,
        'Unable to initialize local conversation storage.',
        error: error,
      );
    }
  }

  // ==========================================================================
  // CREATE CONVERSATION
  // ==========================================================================

  /// Starts a new conversation.
  ///
  /// The caller supplies the ID so this provider does not depend on a UUID
  /// package or a particular ID-generation strategy.
  Future<ConversationOperationResult<String>> createConversation({
    required String conversationId,
  }) async {
    if (_isDisposed) {
      return _unavailable<String>();
    }

    final id = conversationId.trim();

    if (id.isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Conversation ID cannot be empty.',
      );
    }

    _operationGeneration++;

    try {
      await (_dataSource as DriftConversationDataSource)
          .createConversation(userId: _userId, conversationId: id);
    } catch (error) {
      _setError('Unable to create conversation.', error);
      return ConversationOperationResult.failure(
        ConversationOperationStatus.storageError,
        'Unable to create conversation.',
        error: error,
      );
    }

    _messages.clear();
    _currentConversationId = id;
    _upsertCurrentConversationSummary();

    _clearError();

    _loadStatus = ConversationLoadStatus.loaded;

    _notify();

    return ConversationOperationResult.success(
      id,
      message: 'New conversation started.',
    );
  }

  /// Creates an ID for temporary in-memory conversations.
  ///
  /// For persistent conversations, generate IDs in the application layer
  /// and call createConversation(conversationId: ...).
  String _createLocalConversationId() {
    return 'conversation_${DateTime.now().microsecondsSinceEpoch}';
  }

  // ==========================================================================
  // LOAD CONVERSATION LIST
  // ==========================================================================

  Future<ConversationOperationResult<List<ConversationSummary>>>
  loadConversationList({
    String? openConversationId,
  }) async {
    if (_isDisposed) return _unavailable();

    if (_dataSource == null) return _unavailable();

    final generation = ++_operationGeneration;

    _loadStatus = ConversationLoadStatus.loading;
    _clearError();
    _notify();

    try {
      final records = await _dataSource.getConversations(
        userId: _userId,
      );

      if (!_isCurrentOperation(generation)) {
        return ConversationOperationResult.failure(
          ConversationOperationStatus.unavailable,
          'Conversation loading was superseded.',
        );
      }

      _conversations
        ..clear()
        ..addAll(records);

      _conversations.sort(
            (a, b) => b.updatedAt.compareTo(a.updatedAt),
      );

      _loadStatus = ConversationLoadStatus.loaded;

      final targetId = openConversationId ??
          _currentConversationId;

      if (targetId != null &&
          _conversations.any(
                (item) => item.conversationId == targetId,
          )) {
        await loadConversation(targetId);
      } else {
        _notify();
      }

      return ConversationOperationResult.success(
        List.unmodifiable(_conversations),
        message: 'Conversations loaded.',
      );
    } catch (error) {
      if (_isCurrentOperation(generation)) {
        _setError(
          'Unable to load conversations.',
          error,
        );
      }

      return ConversationOperationResult.failure(
        ConversationOperationStatus.storageError,
        'Unable to load conversations.',
        error: error,
      );
    }
  }

  // ==========================================================================
  // LOAD ONE CONVERSATION
  // ==========================================================================

  Future<ConversationOperationResult<List<AssistantMessage>>>
  loadConversation(String conversationId) async {
    if (_isDisposed) return _unavailable();

    final id = conversationId.trim();

    if (id.isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Conversation ID cannot be empty.',
      );
    }

    if (_dataSource == null) return _unavailable();

    final generation = ++_operationGeneration;

    _loadStatus = ConversationLoadStatus.loading;
    _clearError();
    _notify();

    try {
      final records = await _dataSource.getMessages(
        userId: _userId,
        conversationId: id,
      );

      if (!_isCurrentOperation(generation)) {
        return ConversationOperationResult.failure(
          ConversationOperationStatus.unavailable,
          'Conversation loading was superseded.',
        );
      }

      final validRecords = records
          .where(
            (message) =>
        message.conversationId == id &&
            message.userId == _userId,
      )
          .toList();

      validRecords.sort(
            (a, b) => a.createdAt.compareTo(b.createdAt),
      );

      _messages
        ..clear()
        ..addAll(validRecords);

      _currentConversationId = id;
      _upsertCurrentConversationSummary();

      _loadStatus = ConversationLoadStatus.loaded;

      _clearError();
      _notify();

      return ConversationOperationResult.success(
        messages,
        message: 'Conversation loaded.',
      );
    } catch (error) {
      if (_isCurrentOperation(generation)) {
        _setError(
          'Unable to load conversation.',
          error,
        );
      }

      return ConversationOperationResult.failure(
        ConversationOperationStatus.storageError,
        'Unable to load conversation.',
        error: error,
      );
    }
  }

  // ==========================================================================
  // ADD MESSAGE
  // ==========================================================================

  /// Adds a message to the current conversation.
  ///
  /// Message IDs must be generated by the caller.
  ///
  /// The message is associated with the current conversation and local user.
  Future<ConversationOperationResult<AssistantMessage>> addMessage(
      AssistantMessage message, {
        bool saveToStorage = true,
      }) async {
    if (_isDisposed) return _unavailable();

    final targetConversationId = _currentConversationId;
    if (targetConversationId == null || targetConversationId.trim().isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Start a conversation before adding messages.',
      );
    }

    final messageId = message.id.trim();
    if (messageId.isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message ID cannot be empty.',
      );
    }

    if (message.content.trim().isEmpty && !message.isSystemMessage) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message content cannot be empty.',
      );
    }

    if (message.userId != null && message.userId != _userId) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message belongs to a different local user.',
      );
    }

    if (message.conversationId != null &&
        message.conversationId != targetConversationId) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message belongs to a different conversation.',
      );
    }

    if (_messages.any((item) => item.id == messageId)) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'A message with this ID already exists.',
      );
    }

    if (message.id.length > 150 ||
        message.content.length > 20000 ||
        (message.confidence != null &&
            (message.confidence! < 0 || message.confidence! > 1))) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message fields exceed the supported limits or contain invalid confidence.',
      );
    }

    try {
      // Ensure metadata can be persisted as JSON by the local data source.
      // The model validator also rejects empty content, so validate the
      // supported empty-system-message case separately.
      if (message.content.trim().isNotEmpty) {
        final validationErrors = message.validate(
          requireConversationId: false,
          requireUserId: false,
        );
        if (validationErrors.isNotEmpty) {
          return ConversationOperationResult.failure(
            ConversationOperationStatus.invalidInput,
            validationErrors.first,
          );
        }
      } else {
        jsonEncode(message.metadata);
        jsonEncode(message.resultData);
      }
    } catch (error) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message metadata and result data must be JSON serializable.',
        error: error,
      );
    }

    final associatedMessage = message.copyWith(
      conversationId: targetConversationId,
      userId: _userId,
    );

    if (saveToStorage && _dataSource != null) {
      _beginSave();
      try {
        await _dataSource.saveMessage(
          userId: _userId,
          message: associatedMessage,
        );
      } catch (error) {
        if (!_isDisposed) {
          _setError('Unable to save message.', error);
        }
        return ConversationOperationResult.failure(
          ConversationOperationStatus.storageError,
          'Unable to save message.',
          error: error,
        );
      } finally {
        _endSave();
      }
    }

    if (_isDisposed) return _unavailable();

    // Never insert a late save into a different conversation's visible list.
    if (_currentConversationId == targetConversationId) {
      if (!_messages.any((item) => item.id == associatedMessage.id)) {
        _messages.add(associatedMessage);
        _messages.sort(
              (a, b) => a.createdAt.compareTo(b.createdAt),
        );
        _trimMessagesIfNeeded();
      }
      _upsertCurrentConversationSummary();

      _clearError();
      _loadStatus = ConversationLoadStatus.loaded;
      _notify();
    }

    return ConversationOperationResult.success(
      associatedMessage,
      message: 'Message added.',
    );
  }

  // ==========================================================================
  // ADD USER MESSAGE
  // ==========================================================================

  Future<ConversationOperationResult<AssistantMessage>>
  addUserMessage({
    required String messageId,
    required String content,
    AssistantMessageSource source = AssistantMessageSource.text,
    AssistantMessageType type = AssistantMessageType.text,
    String? recognitionLanguage,
    double? confidence,
    bool isVoiceInput = false,
    bool isFinalTranscript = true,
    Map<String, dynamic> metadata = const {},
  }) async {
    if (content.trim().isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'User message cannot be empty.',
      );
    }

    // Build the message with the fields supported by AssistantMessage.
    // The userText factory only accepts basic text-message arguments.
    final message = AssistantMessage(
      id: messageId,
      role: AssistantMessageRole.user,
      content: content,
      createdAt: DateTime.now(),
      conversationId: _currentConversationId,
      userId: _userId,
      source: source,
      type: type,
      status: AssistantMessageStatus.completed,
      recognitionLanguage: recognitionLanguage,
      confidence: confidence,
      isVoiceInput: isVoiceInput,
      isFinalTranscript: isFinalTranscript,
      metadata: metadata,
    );

    return addMessage(message);
  }

  // ==========================================================================
  // ADD ASSISTANT MESSAGE
  // ==========================================================================

  Future<ConversationOperationResult<AssistantMessage>>
  addAssistantMessage({
    required String messageId,
    required String content,
    AssistantMessageSource source = AssistantMessageSource.system,
    AssistantMessageType type = AssistantMessageType.text,
    bool isVoiceResponse = false,
    String? parentMessageId,
    Map<String, dynamic> metadata = const {},
  }) async {
    if (content.trim().isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Assistant message cannot be empty.',
      );
    }

    // Build the assistant message directly because assistantText only
    // supports the basic text response fields.
    final message = AssistantMessage(
      id: messageId,
      role: AssistantMessageRole.assistant,
      content: content,
      createdAt: DateTime.now(),
      conversationId: _currentConversationId,
      userId: _userId,
      source: source,
      type: type,
      status: AssistantMessageStatus.completed,
      isVoiceResponse: isVoiceResponse,
      parentMessageId: parentMessageId,
      metadata: metadata,
    );

    return addMessage(message);
  }

  // ==========================================================================
  // ADD SYSTEM MESSAGE
  // ==========================================================================

  Future<ConversationOperationResult<AssistantMessage>>
  addSystemMessage({
    required String messageId,
    required String content,
    AssistantMessageType type = AssistantMessageType.systemNotification,
    Map<String, dynamic> metadata = const {},
  }) async {
    if (content.trim().isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'System message cannot be empty.',
      );
    }

    final message = AssistantMessage(
      id: messageId,
      role: AssistantMessageRole.system,
      content: content,
      createdAt: DateTime.now(),
      conversationId: _currentConversationId,
      userId: _userId,
      source: AssistantMessageSource.system,
      type: type,
      metadata: metadata,
    );

    return addMessage(message);
  }

  // ==========================================================================
  // UPDATE MESSAGE
  // ==========================================================================

  Future<ConversationOperationResult<AssistantMessage>> updateMessage(
      String messageId,
      AssistantMessage Function(AssistantMessage current) update, {
        bool saveToStorage = true,
      }) async {
    if (_isDisposed) return _unavailable();

    final id = messageId.trim();
    if (id.isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message ID cannot be empty.',
      );
    }

    final targetConversationId = _currentConversationId;
    final index = _messages.indexWhere((message) => message.id == id);
    if (index == -1) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.notFound,
        'Message not found.',
      );
    }

    final current = _messages[index];
    AssistantMessage updated;
    try {
      updated = update(current);
    } catch (error) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.error,
        'Unable to update message.',
        error: error,
      );
    }

    if (updated.id != current.id ||
        updated.conversationId != current.conversationId ||
        updated.userId != current.userId) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message identity and ownership cannot be changed.',
      );
    }

    if (updated.content.trim().isEmpty && !updated.isSystemMessage) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message content cannot be empty.',
      );
    }

    if (saveToStorage && _dataSource != null) {
      _beginSave();
      try {
        await _dataSource.saveMessage(
          userId: _userId,
          message: updated,
        );
      } catch (error) {
        if (!_isDisposed) {
          _setError('Unable to save message update.', error);
        }
        return ConversationOperationResult.failure(
          ConversationOperationStatus.storageError,
          'Unable to save message update.',
          error: error,
        );
      } finally {
        _endSave();
      }
    }

    if (_isDisposed) return _unavailable();

    if (_currentConversationId == targetConversationId) {
      final latestIndex = _messages.indexWhere(
            (message) => message.id == id,
      );
      if (latestIndex != -1) {
        _messages[latestIndex] = updated;
        _upsertCurrentConversationSummary();
        _clearError();
        _notify();
      }
    }

    return ConversationOperationResult.success(
      updated,
      message: 'Message updated.',
    );
  }

  // ==========================================================================
  // MESSAGE STATUS
  // ==========================================================================

  Future<ConversationOperationResult<AssistantMessage>>
  setMessageProcessing(String messageId) {
    return updateMessage(
      messageId,
          (message) => message.copyWith(
        status: AssistantMessageStatus.processing,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<ConversationOperationResult<AssistantMessage>>
  setMessageCompleted(String messageId) {
    return updateMessage(
      messageId,
          (message) => message.copyWith(
        status: AssistantMessageStatus.completed,
        completedAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<ConversationOperationResult<AssistantMessage>>
  setMessageFailed(
      String messageId, {
        required String errorMessage,
        String? errorCode,
      }) {
    return updateMessage(
      messageId,
          (message) => message.copyWith(
        status: AssistantMessageStatus.failed,
        errorMessage: errorMessage,
        errorCode: errorCode,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<ConversationOperationResult<AssistantMessage>>
  setMessageCancelled(String messageId) {
    return updateMessage(
      messageId,
          (message) => message.copyWith(
        status: AssistantMessageStatus.cancelled,
        updatedAt: DateTime.now(),
      ),
    );
  }

  // ==========================================================================
  // MESSAGE SEARCH
  // ==========================================================================

  List<AssistantMessage> searchMessages(String query) {
    final searchText = query.trim().toLowerCase();

    if (searchText.isEmpty) {
      return messages;
    }

    return List.unmodifiable(
      _messages.where(
            (message) =>
            message.content.toLowerCase().contains(searchText),
      ),
    );
  }

  // ==========================================================================
  // MESSAGE FILTERS
  // ==========================================================================

  List<AssistantMessage> getMessagesByRole(
      AssistantMessageRole role,
      ) {
    return List.unmodifiable(
      _messages.where((message) => message.role == role),
    );
  }

  List<AssistantMessage> getMessagesByStatus(
      AssistantMessageStatus status,
      ) {
    return List.unmodifiable(
      _messages.where((message) => message.status == status),
    );
  }

  List<AssistantMessage> getPendingMessages() {
    return List.unmodifiable(
      _messages.where((message) => message.isPending),
    );
  }

  List<AssistantMessage> getFailedMessages() {
    return List.unmodifiable(
      _messages.where((message) => message.hasFailed),
    );
  }

  // ==========================================================================
  // GET MESSAGE
  // ==========================================================================

  AssistantMessage? getMessageById(String messageId) {
    for (final message in _messages) {
      if (message.id == messageId) {
        return message;
      }
    }

    return null;
  }

  // ==========================================================================
  // DELETE MESSAGE
  // ==========================================================================

  Future<ConversationOperationResult<void>> deleteMessage(
      String messageId,
      ) async {
    if (_isDisposed) return _unavailable();

    final id = messageId.trim();
    if (id.isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Message ID cannot be empty.',
      );
    }

    final index = _messages.indexWhere((message) => message.id == id);
    if (index == -1) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.notFound,
        'Message not found.',
      );
    }

    final targetConversationId = _messages[index].conversationId;

    if (_dataSource != null) {
      _beginSave();
      try {
        await _dataSource.deleteMessage(
          userId: _userId,
          messageId: id,
        );
      } catch (error) {
        if (!_isDisposed) {
          _setError('Unable to delete message.', error);
        }
        return ConversationOperationResult.failure(
          ConversationOperationStatus.storageError,
          'Unable to delete message.',
          error: error,
        );
      } finally {
        _endSave();
      }
    }

    if (_isDisposed) return _unavailable();

    if (_currentConversationId == targetConversationId) {
      _messages.removeWhere((message) => message.id == id);
      _upsertCurrentConversationSummary();
      _clearError();
      _notify();
    }

    return ConversationOperationResult.success(
      null,
      message: 'Message deleted.',
    );
  }

  // ==========================================================================
  // DELETE CONVERSATION
  // ==========================================================================

  Future<ConversationOperationResult<void>> deleteConversation(
      String conversationId,
      ) async {
    if (_isDisposed) return _unavailable();

    final id = conversationId.trim();

    if (id.isEmpty) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.invalidInput,
        'Conversation ID cannot be empty.',
      );
    }

    if (_dataSource != null) {
      try {
        await _dataSource.deleteConversation(
          userId: _userId,
          conversationId: id,
        );
      } catch (error) {
        _setError('Unable to delete conversation.', error);

        return ConversationOperationResult.failure(
          ConversationOperationStatus.storageError,
          'Unable to delete conversation.',
          error: error,
        );
      }
    }

    if (_isDisposed) return _unavailable();

    if (_currentConversationId == id) {
      _operationGeneration++;
      _messages.clear();
      _currentConversationId = null;
    }

    _conversations.removeWhere(
          (item) => item.conversationId == id,
    );

    _clearError();
    _notify();

    return ConversationOperationResult.success(
      null,
      message: 'Conversation deleted.',
    );
  }

  // ==========================================================================
  // CLEAR CURRENT CONVERSATION
  // ==========================================================================

  /// Removes all messages from the current conversation.
  ///
  /// This is intentionally different from deleting the conversation record.
  /// The persistence adapter must implement this through its own message
  /// deletion strategy if this operation is required for stored messages.
  Future<ConversationOperationResult<void>>
  clearCurrentConversation() async {
    if (_isDisposed) return _unavailable();

    if (!hasCurrentConversation) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.notFound,
        'There is no active conversation.',
      );
    }

    if (_dataSource == null) return _unavailable();

    try {
      await (_dataSource as DriftConversationDataSource).clearMessages(
        userId: _userId,
        conversationId: _currentConversationId!,
      );
    } catch (error) {
      _setError('Unable to clear conversation messages.', error);
      return ConversationOperationResult.failure(
        ConversationOperationStatus.storageError,
        'Unable to clear conversation messages.',
        error: error,
      );
    }

    _messages.clear();
    _upsertCurrentConversationSummary();

    _clearError();
    _notify();

    return ConversationOperationResult.success(
      null,
      message: 'Conversation messages cleared.',
    );
  }

  // ==========================================================================
  // CLEAR ALL CONVERSATIONS
  // ==========================================================================

  Future<ConversationOperationResult<void>>
  clearAllConversations() async {
    if (_isDisposed) return _unavailable();

    if (_dataSource != null) {
      try {
        await _dataSource.clearConversations(
          userId: _userId,
        );
      } catch (error) {
        _setError('Unable to clear conversations.', error);

        return ConversationOperationResult.failure(
          ConversationOperationStatus.storageError,
          'Unable to clear conversations.',
          error: error,
        );
      }
    }

    if (_isDisposed) return _unavailable();

    _operationGeneration++;
    _messages.clear();
    _conversations.clear();
    _currentConversationId = null;

    _clearError();
    _loadStatus = ConversationLoadStatus.loaded;

    _notify();

    return ConversationOperationResult.success(
      null,
      message: 'All conversations cleared.',
    );
  }

  // ==========================================================================
  // REFRESH
  // ==========================================================================

  Future<ConversationOperationResult<List<AssistantMessage>>>
  refreshCurrentConversation() async {
    if (_isDisposed) return _unavailable();

    if (!hasCurrentConversation) {
      return ConversationOperationResult.failure(
        ConversationOperationStatus.notFound,
        'There is no active conversation.',
      );
    }

    if (_dataSource == null) return _unavailable();

    _loadStatus = ConversationLoadStatus.refreshing;
    _notify();

    return loadConversation(_currentConversationId!);
  }

  // ==========================================================================
  // MESSAGE LIMIT
  // ==========================================================================

  /// Keeps the in-memory conversation list in sync with the active messages.
  ///
  /// A persistent ConversationDataSource should also derive/update its
  /// conversation summary when saveMessage is called. This local upsert keeps
  /// the UI responsive and makes in-memory mode behave consistently.
  void _upsertCurrentConversationSummary() {
    final id = _currentConversationId;
    if (id == null || id.trim().isEmpty) return;

    final now = DateTime.now();
    final existingIndex = _conversations.indexWhere(
          (item) => item.conversationId == id,
    );

    final createdAt = existingIndex >= 0
        ? _conversations[existingIndex].createdAt
        : (_messages.isNotEmpty
        ? _messages.first.createdAt
        : now);

    final summary = ConversationSummary(
      conversationId: id,
      messageCount: _messages.length,
      createdAt: createdAt,
      updatedAt: _messages.isNotEmpty
          ? _messages.last.updatedAt ?? _messages.last.createdAt
          : now,
      lastMessage: _messages.isNotEmpty
          ? _messages.last.content
          : null,
    );

    if (existingIndex >= 0) {
      _conversations[existingIndex] = summary;
    } else {
      _conversations.add(summary);
    }

    _conversations.sort(
          (a, b) => b.updatedAt.compareTo(a.updatedAt),
    );
  }

  void _trimMessagesIfNeeded() {
    if (_messages.length <= _maximumMessages) {
      return;
    }

    // Keep the newest messages in memory.
    //
    // This does not delete older persisted messages.
    _messages.removeRange(
      0,
      _messages.length - _maximumMessages,
    );
  }

  void _beginSave() {
    if (_isDisposed) return;
    _activeSaveOperations++;
    _notify();
  }

  void _endSave() {
    if (_activeSaveOperations > 0) {
      _activeSaveOperations--;
    }
    _notify();
  }

  // ==========================================================================
  // ERROR HANDLING
  // ==========================================================================

  void _setError(String message, Object error) {
    if (_isDisposed) return;

    _errorMessage = message;
    _lastError = error;
    _loadStatus = ConversationLoadStatus.error;

    _notify();
  }

  void _clearError() {
    _errorMessage = null;
    _lastError = null;
  }

  // ==========================================================================
  // INTERNAL HELPERS
  // ==========================================================================

  bool _isCurrentOperation(int generation) {
    return !_isDisposed &&
        generation == _operationGeneration;
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  ConversationOperationResult<T> _unavailable<T>() {
    return ConversationOperationResult.failure(
      ConversationOperationStatus.unavailable,
      'Conversation provider is unavailable.',
    );
  }

  // ==========================================================================
  // DISPOSE
  // ==========================================================================

  @override
  void dispose() {
    _isDisposed = true;
    _operationGeneration++;
    _activeSaveOperations = 0;

    _messages.clear();
    _conversations.clear();

    super.dispose();
  }
}



// ============================================================================
// DRIFT / SQLITE CONVERSATION DATA SOURCE
// ============================================================================

/// Local SQLite persistence for Kutty conversations.
///
/// The tables are created idempotently on initialization. This keeps the
/// conversation store separate from command_history and scopes every query
/// by the authenticated local users.id value.
class DriftConversationDataSource implements ConversationDataSource {
  DriftConversationDataSource(this.database);

  final AppDatabase database;

  bool _schemaReady = false;

  Future<void> ensureSchema() async {
    if (_schemaReady) return;

    await database.customStatement('''
      CREATE TABLE IF NOT EXISTS kutty_conversations (
        conversation_id TEXT NOT NULL,
        user_id INTEGER NOT NULL
          REFERENCES users(id) ON DELETE CASCADE,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (user_id, conversation_id)
      )
    ''');

    await database.customStatement('''
      CREATE TABLE IF NOT EXISTS kutty_conversation_messages (
        message_id TEXT NOT NULL,
        conversation_id TEXT NOT NULL,
        user_id INTEGER NOT NULL
          REFERENCES users(id) ON DELETE CASCADE,
        payload TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (user_id, message_id),
        FOREIGN KEY (user_id, conversation_id)
          REFERENCES kutty_conversations(user_id, conversation_id)
          ON DELETE CASCADE
      )
    ''');

    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS idx_kutty_conversations_user_updated
      ON kutty_conversations(user_id, updated_at DESC)
    ''');

    await database.customStatement('''
      CREATE INDEX IF NOT EXISTS idx_kutty_messages_user_conversation_created
      ON kutty_conversation_messages(user_id, conversation_id, created_at)
    ''');

    _schemaReady = true;
  }

  Future<void> createConversation({
    required int userId,
    required String conversationId,
  }) async {
    await ensureSchema();
    final now = DateTime.now().millisecondsSinceEpoch;
    await database.customStatement(
      '''
      INSERT OR IGNORE INTO kutty_conversations
        (conversation_id, user_id, created_at, updated_at)
      VALUES (?, ?, ?, ?)
      ''',
      [conversationId, userId, now, now],
    );
  }

  @override
  Future<List<AssistantMessage>> getMessages({
    required int userId,
    required String conversationId,
  }) async {
    await ensureSchema();
    final rows = await database.customSelect(
      '''
      SELECT payload
      FROM kutty_conversation_messages
      WHERE user_id = ? AND conversation_id = ?
      ORDER BY created_at ASC, message_id ASC
      ''',
      variables: [
        Variable<int>(userId),
        Variable<String>(conversationId),
      ],
    ).get();

    return rows.map((row) {
      return AssistantMessage.fromJsonString(
        row.read<String>('payload'),
      );
    }).toList(growable: false);
  }

  @override
  Future<List<ConversationSummary>> getConversations({
    required int userId,
  }) async {
    await ensureSchema();
    final rows = await database.customSelect(
      '''
      SELECT
        c.conversation_id,
        c.created_at,
        c.updated_at,
        COUNT(m.message_id) AS message_count,
        (
          SELECT json_extract(last_message.payload, '\$.content')
          FROM kutty_conversation_messages AS last_message
          WHERE last_message.user_id = c.user_id
            AND last_message.conversation_id = c.conversation_id
          ORDER BY last_message.created_at DESC, last_message.message_id DESC
          LIMIT 1
        ) AS last_message
      FROM kutty_conversations AS c
      LEFT JOIN kutty_conversation_messages AS m
        ON m.user_id = c.user_id
        AND m.conversation_id = c.conversation_id
      WHERE c.user_id = ?
      GROUP BY c.user_id, c.conversation_id
      ORDER BY c.updated_at DESC
      ''',
      variables: [Variable<int>(userId)],
    ).get();

    return rows.map((row) {
      return ConversationSummary(
        conversationId: row.read<String>('conversation_id'),
        messageCount: row.read<int>('message_count'),
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          row.read<int>('created_at'),
        ),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          row.read<int>('updated_at'),
        ),
        lastMessage: row.readNullable<String>('last_message'),
      );
    }).toList(growable: false);
  }

  @override
  Future<void> saveMessage({
    required int userId,
    required AssistantMessage message,
  }) async {
    await ensureSchema();
    final conversationId = message.conversationId;
    if (conversationId == null || conversationId.trim().isEmpty) {
      throw ArgumentError('A conversation ID is required to save a message.');
    }

    await createConversation(
      userId: userId,
      conversationId: conversationId,
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    final payload = jsonEncode(message.toJson());

    await database.customStatement(
      '''
      INSERT INTO kutty_conversation_messages
        (message_id, conversation_id, user_id, payload, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(user_id, message_id) DO UPDATE SET
        conversation_id = excluded.conversation_id,
        payload = excluded.payload,
        updated_at = excluded.updated_at
      ''',
      [
        message.id,
        conversationId,
        userId,
        payload,
        message.createdAt.millisecondsSinceEpoch,
        message.updatedAt?.millisecondsSinceEpoch ?? now,
      ],
    );

    await database.customStatement(
      '''
      UPDATE kutty_conversations
      SET updated_at = ?
      WHERE user_id = ? AND conversation_id = ?
      ''',
      [now, userId, conversationId],
    );
  }

  @override
  Future<void> deleteMessage({
    required int userId,
    required String messageId,
  }) async {
    await ensureSchema();
    await database.customStatement(
      '''
      DELETE FROM kutty_conversation_messages
      WHERE user_id = ? AND message_id = ?
      ''',
      [userId, messageId],
    );
  }

  @override
  Future<void> deleteConversation({
    required int userId,
    required String conversationId,
  }) async {
    await ensureSchema();
    await database.customStatement(
      '''
      DELETE FROM kutty_conversations
      WHERE user_id = ? AND conversation_id = ?
      ''',
      [userId, conversationId],
    );
  }

  @override
  Future<void> clearConversations({
    required int userId,
  }) async {
    await ensureSchema();
    await database.customStatement(
      'DELETE FROM kutty_conversations WHERE user_id = ?',
      [userId],
    );
  }

  Future<void> clearMessages({
    required int userId,
    required String conversationId,
  }) async {
    await ensureSchema();
    await database.customStatement(
      '''
      DELETE FROM kutty_conversation_messages
      WHERE user_id = ? AND conversation_id = ?
      ''',
      [userId, conversationId],
    );
    await database.customStatement(
      '''
      UPDATE kutty_conversations
      SET updated_at = ?
      WHERE user_id = ? AND conversation_id = ?
      ''',
      [
        DateTime.now().millisecondsSinceEpoch,
        userId,
        conversationId,
      ],
    );
  }
}
