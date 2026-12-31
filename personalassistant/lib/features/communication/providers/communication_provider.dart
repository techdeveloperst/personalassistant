
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/contact_model.dart';
import '../models/message_model.dart';

/// Overall communication feature status.
enum CommunicationStatus {
  initial,
  loading,
  ready,
  error,
}

/// Contact loading status.
enum ContactLoadingStatus {
  idle,
  loading,
  loaded,
  permissionDenied,
  error,
}

/// Message operation status.
enum MessageOperationStatus {
  idle,
  preparing,
  awaitingConfirmation,
  confirmed,
  sending,
  success,
  failed,
  cancelled,
}

/// Result of a communication operation.
class CommunicationResult<T> {
  const CommunicationResult({
    required this.success,
    this.data,
    this.message,
    this.error,
  });

  final bool success;
  final T? data;
  final String? message;
  final Object? error;

  factory CommunicationResult.success(
      T? data, {
        String? message,
      }) {
    return CommunicationResult<T>(
      success: true,
      data: data,
      message: message,
    );
  }

  factory CommunicationResult.failure(
      String message, {
        Object? error,
      }) {
    return CommunicationResult<T>(
      success: false,
      message: message,
      error: error,
    );
  }
}

/// Contact permission state returned by the service.
enum ContactPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  unavailable,
}

/// Contract implemented by the communication service.
///
/// The service is responsible for:
/// - Local database operations.
/// - Native Android contact access.
/// - Contact permissions.
/// - Message sending integrations.
/// - Message history persistence.
/// - App-access and permission checks.
///
/// Keep platform-specific implementation outside this provider.
abstract class CommunicationService {
  // ---------------------------------------------------------------------------
  // Contacts
  // ---------------------------------------------------------------------------

  Future<ContactPermissionStatus> checkContactPermission();

  Future<ContactPermissionStatus> requestContactPermission();

  Future<List<ContactModel>> loadContacts();

  Future<ContactModel?> getContactById(int contactId);

  // ---------------------------------------------------------------------------
  // Message persistence
  // ---------------------------------------------------------------------------

  Future<List<MessageModel>> loadMessages();

  Future<MessageModel> saveMessage(MessageModel message);

  Future<MessageModel?> getMessageById(int messageId);

  Future<void> deleteMessage(int messageId);

  Future<void> deleteAllMessages();

  // ---------------------------------------------------------------------------
  // Message execution
  // ---------------------------------------------------------------------------

  /// Checks whether the requested channel can be used.
  ///
  /// The implementation must check the user's app-access rules,
  /// Android permissions and relevant platform availability.
  Future<CommunicationResult<void>> checkMessageAvailability(
      MessageModel message,
      );

  /// Executes the actual sending operation.
  ///
  /// The service must independently enforce confirmation and permission
  /// requirements. Do not trust the provider as the only security boundary.
  Future<CommunicationResult<MessageModel>> sendMessage(
      MessageModel message,
      );

  /// Opens the supported messaging application or compose screen.
  Future<CommunicationResult<void>> openMessagingApp(
      MessageModel message,
      );
}

/// Central state provider for Kutty communication features.
class CommunicationProvider extends ChangeNotifier {
  CommunicationProvider({
    required CommunicationService communicationService,
  }) : _communicationService = communicationService;

  final CommunicationService _communicationService;

  // ---------------------------------------------------------------------------
  // Internal state
  // ---------------------------------------------------------------------------

  CommunicationStatus _status = CommunicationStatus.initial;

  ContactLoadingStatus _contactStatus = ContactLoadingStatus.idle;

  MessageOperationStatus _messageOperationStatus =
      MessageOperationStatus.idle;

  List<ContactModel> _contacts = [];

  List<MessageModel> _messages = [];

  ContactModel? _selectedContact;

  MessageModel? _activeMessage;

  String _contactSearchQuery = '';

  String _messageSearchQuery = '';

  MessageChannel? _selectedChannel;

  String? _errorMessage;

  String? _contactError;

  String? _messageError;

  ContactPermissionStatus? _contactPermissionStatus;

  bool _isLoading = false;

  bool _isSending = false;

  bool _disposed = false;

  int _operationGeneration = 0;

  // ---------------------------------------------------------------------------
  // Public getters
  // ---------------------------------------------------------------------------

  CommunicationStatus get status => _status;

  ContactLoadingStatus get contactStatus => _contactStatus;

  MessageOperationStatus get messageOperationStatus =>
      _messageOperationStatus;

  List<ContactModel> get contacts =>
      List.unmodifiable(_contacts);

  List<MessageModel> get messages =>
      List.unmodifiable(_messages);

  ContactModel? get selectedContact => _selectedContact;

  MessageModel? get activeMessage => _activeMessage;

  String get contactSearchQuery => _contactSearchQuery;

  String get messageSearchQuery => _messageSearchQuery;

  MessageChannel? get selectedChannel => _selectedChannel;

  String? get errorMessage => _errorMessage;

  String? get contactError => _contactError;

  String? get messageError => _messageError;

  ContactPermissionStatus? get contactPermissionStatus =>
      _contactPermissionStatus;

  bool get isLoading => _isLoading;

  bool get isSending => _isSending;

  bool get hasContacts => _contacts.isNotEmpty;

  bool get hasMessages => _messages.isNotEmpty;

  bool get hasSelectedContact => _selectedContact != null;

  bool get hasActiveMessage => _activeMessage != null;

  bool get hasContactPermission =>
      _contactPermissionStatus == ContactPermissionStatus.granted;

  // ---------------------------------------------------------------------------
  // Filtered contacts
  // ---------------------------------------------------------------------------

  List<ContactModel> get filteredContacts {
    final query = _contactSearchQuery.trim().toLowerCase();

    final result = _contacts.where((contact) {
      if (query.isEmpty) return true;

      final nameMatches =
      contact.displayName.toLowerCase().contains(query);

      final nicknameMatches =
      (contact.nickname ?? '').toLowerCase().contains(query);

      final phoneMatches = contact.phoneNumbers.any(
            (phone) => phone.number.toLowerCase().contains(query),
      );

      final emailMatches = contact.emails.any(
            (email) => email.address.toLowerCase().contains(query),
      );

      return nameMatches ||
          nicknameMatches ||
          phoneMatches ||
          emailMatches;
    }).toList();

    result.sort((a, b) {
      final favoriteComparison =
      b.isFavorite.toString().compareTo(a.isFavorite.toString());

      if (favoriteComparison != 0) {
        return favoriteComparison;
      }

      return a.displayName.toLowerCase().compareTo(
        b.displayName.toLowerCase(),
      );
    });

    return List.unmodifiable(result);
  }

  List<ContactModel> get favoriteContacts {
    return List.unmodifiable(
      _contacts.where((contact) => contact.isFavorite),
    );
  }

  // ---------------------------------------------------------------------------
  // Filtered messages
  // ---------------------------------------------------------------------------

  List<MessageModel> get filteredMessages {
    final query = _messageSearchQuery.trim().toLowerCase();

    final result = _messages.where((message) {
      final channelMatches = _selectedChannel == null ||
          message.channel == _selectedChannel;

      if (!channelMatches) return false;

      if (query.isEmpty) return true;

      return message.recipientName.toLowerCase().contains(query) ||
          message.recipientAddress.toLowerCase().contains(query) ||
          message.content.toLowerCase().contains(query);
    }).toList();

    result.sort((a, b) {
      final aDate = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

      return bDate.compareTo(aDate);
    });

    return List.unmodifiable(result);
  }

  // ---------------------------------------------------------------------------
  // Message counts
  // ---------------------------------------------------------------------------

  int get totalMessages => _messages.length;

  int get sentMessages => _messages.where((message) {
    return message.status == MessageStatus.sent ||
        message.status == MessageStatus.delivered;
  }).length;

  int get failedMessages => _messages.where((message) {
    return message.status == MessageStatus.failed;
  }).length;

  int get pendingMessages => _messages.where((message) {
    return message.isPending;
  }).length;

  int get scheduledMessages => _messages.where((message) {
    return message.status == MessageStatus.scheduled;
  }).length;

  // ---------------------------------------------------------------------------
  // Initialization
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    if (_disposed || _isLoading) return;

    _setLoading(true);
    _clearErrors();

    final generation = ++_operationGeneration;

    try {
      final permission =
      await _communicationService.checkContactPermission();

      if (!_isCurrent(generation)) return;

      _contactPermissionStatus = permission;

      if (permission == ContactPermissionStatus.granted) {
        await _loadContactsInternal(generation);
      } else {
        _contactStatus = ContactLoadingStatus.permissionDenied;
      }

      if (!_isCurrent(generation)) return;

      final loadedMessages =
      await _communicationService.loadMessages();

      if (!_isCurrent(generation)) return;

      _messages = _sanitizeMessages(loadedMessages);

      _status = CommunicationStatus.ready;
    } catch (error) {
      if (!_isCurrent(generation)) return;

      _status = CommunicationStatus.error;
      _errorMessage = 'Unable to initialize communication features.';
      debugPrint('Communication initialization error: $error');
    } finally {
      if (_isCurrent(generation)) {
        _setLoading(false);
        _notify();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Contact permissions
  // ---------------------------------------------------------------------------

  Future<ContactPermissionStatus> requestContactPermission() async {
    if (_disposed) return ContactPermissionStatus.unavailable;

    try {
      final result =
      await _communicationService.requestContactPermission();

      if (_disposed) return ContactPermissionStatus.unavailable;

      _contactPermissionStatus = result;

      if (result == ContactPermissionStatus.granted) {
        await loadContacts();
      } else {
        _contactStatus = ContactLoadingStatus.permissionDenied;
        _contactError = 'Contact permission was not granted.';
      }

      _notify();

      return result;
    } catch (error) {
      _contactStatus = ContactLoadingStatus.error;
      _contactError = 'Unable to request contact permission.';

      debugPrint('Contact permission error: $error');

      _notify();

      return ContactPermissionStatus.unavailable;
    }
  }

  // ---------------------------------------------------------------------------
  // Contact loading
  // ---------------------------------------------------------------------------

  Future<void> loadContacts() async {
    if (_disposed || _contactStatus == ContactLoadingStatus.loading) return;

    _contactStatus = ContactLoadingStatus.loading;
    _contactError = null;

    final generation = ++_operationGeneration;

    _notify();

    try {
      final permission =
      await _communicationService.checkContactPermission();

      if (!_isCurrent(generation)) return;

      _contactPermissionStatus = permission;

      if (permission != ContactPermissionStatus.granted) {
        _contacts = [];
        _contactStatus = ContactLoadingStatus.permissionDenied;
        _contactError = 'Allow contact access to view your contacts.';
        return;
      }

      await _loadContactsInternal(generation);
    } catch (error) {
      if (!_isCurrent(generation)) return;

      _contactStatus = ContactLoadingStatus.error;
      _contactError = 'Unable to load contacts.';

      debugPrint('Contact loading error: $error');
    } finally {
      if (_isCurrent(generation)) {
        _notify();
      }
    }
  }

  Future<void> _loadContactsInternal(int generation) async {
    final loadedContacts =
    await _communicationService.loadContacts();

    if (!_isCurrent(generation)) return;

    _contacts = _sanitizeContacts(loadedContacts);

    _contactStatus = ContactLoadingStatus.loaded;
    _contactError = null;

    if (_selectedContact != null) {
      _selectedContact = _contacts.cast<ContactModel?>().firstWhere(
            (contact) => contact?.id == _selectedContact!.id,
        orElse: () => null,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Contact search
  // ---------------------------------------------------------------------------

  void searchContacts(String query) {
    if (_disposed) return;
    _contactSearchQuery = query;
    _notify();
  }

  void clearContactSearch() {
    if (_disposed) return;
    _contactSearchQuery = '';
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Contact selection
  // ---------------------------------------------------------------------------

  void selectContact(ContactModel? contact) {
    if (_disposed) return;
    if (contact != null && contact.isBlocked) {
      _contactError =
      'This contact is blocked from assistant communication.';
      _notify();
      return;
    }

    _selectedContact = contact;
    _contactError = null;

    _notify();
  }

  Future<bool> selectContactById(int contactId) async {
    if (_disposed || contactId <= 0) return false;
    try {
      final contact =
      await _communicationService.getContactById(contactId);

      if (_disposed) return false;

      if (contact == null || contact.isBlocked) {
        _contactError = 'Contact is unavailable.';
        _notify();
        return false;
      }

      _selectedContact = contact;
      _contactError = null;

      _notify();

      return true;
    } catch (error) {
      _contactError = 'Unable to select this contact.';
      debugPrint('Contact selection error: $error');

      _notify();

      return false;
    }
  }

  void clearSelectedContact() {
    if (_disposed) return;
    _selectedContact = null;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Message search and filters
  // ---------------------------------------------------------------------------

  void searchMessages(String query) {
    if (_disposed) return;
    _messageSearchQuery = query;
    _notify();
  }

  void clearMessageSearch() {
    if (_disposed) return;
    _messageSearchQuery = '';
    _notify();
  }

  void filterMessagesByChannel(MessageChannel? channel) {
    if (_disposed) return;
    _selectedChannel = channel;
    _notify();
  }

  void clearMessageFilters() {
    if (_disposed) return;
    _messageSearchQuery = '';
    _selectedChannel = null;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Create message draft
  // ---------------------------------------------------------------------------

  Future<CommunicationResult<MessageModel>> createMessageDraft({
    required String content,
    MessageChannel channel = MessageChannel.sms,
    String? subject,
    List<String> attachmentPaths = const [],
    MessageSource source = MessageSource.manual,
    bool requiresConfirmation = true,
  }) async {
    if (_disposed) {
      return CommunicationResult.failure('Communication provider is no longer available.');
    }
    _messageError = null;

    final contact = _selectedContact;

    if (contact == null) {
      return _messageFailure('Please select a recipient.');
    }

    if (contact.isBlocked) {
      return _messageFailure(
        'This contact is blocked from assistant communication.',
      );
    }

    if (content.trim().isEmpty) {
      return _messageFailure('Message content cannot be empty.');
    }

    final phoneNumber = _getPhoneNumber(contact);

    if ((channel == MessageChannel.sms ||
        channel == MessageChannel.whatsapp) &&
        phoneNumber == null) {
      return _messageFailure(
        'The selected contact does not have a phone number.',
      );
    }

    final emailAddress = _getEmailAddress(contact);

    if (channel == MessageChannel.email && emailAddress == null) {
      return _messageFailure(
        'The selected contact does not have an email address.',
      );
    }

    final message = MessageModel(
      recipientName: contact.displayName,
      recipientAddress: channel == MessageChannel.email
          ? emailAddress!
          : phoneNumber ?? '',
      recipientPhoneNumber: phoneNumber,
      contactId: contact.id > 0 ? contact.id : null,
      content: content.trim(),
      subject: subject,
      attachmentPaths: List.unmodifiable(attachmentPaths),
      channel: channel,
      source: source,
      status: requiresConfirmation
          ? MessageStatus.awaitingConfirmation
          : MessageStatus.draft,
      requiresConfirmation: requiresConfirmation,
      isConfirmed: false,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final validationErrors = message.validate();

    if (validationErrors.isNotEmpty) {
      return _messageFailure(validationErrors.first);
    }

    _activeMessage = message;

    _messageOperationStatus = requiresConfirmation
        ? MessageOperationStatus.awaitingConfirmation
        : MessageOperationStatus.preparing;

    _notify();

    try {
      final savedMessage =
      await _communicationService.saveMessage(message);

      if (_disposed) {
        return CommunicationResult.failure('Communication provider is no longer available.');
      }

      _activeMessage = savedMessage;

      _upsertMessage(savedMessage);

      _notify();

      return CommunicationResult.success(
        savedMessage,
        message: 'Message draft created successfully.',
      );
    } catch (error) {
      _messageOperationStatus = MessageOperationStatus.failed;
      _messageError = 'Unable to save the message draft.';

      debugPrint('Message draft error: $error');

      _notify();

      return CommunicationResult.failure(
        _messageError!,
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Select active message
  // ---------------------------------------------------------------------------

  void selectMessage(MessageModel? message) {
    if (_disposed) return;
    _activeMessage = message;
    _messageError = null;

    _messageOperationStatus = message == null
        ? MessageOperationStatus.idle
        : _statusFromMessage(message);

    _notify();
  }

  Future<bool> selectMessageById(int messageId) async {
    if (_disposed || messageId <= 0) return false;
    try {
      final message =
      await _communicationService.getMessageById(messageId);

      if (_disposed) return false;

      if (message == null) {
        _messageError = 'Message not found.';
        _notify();
        return false;
      }

      selectMessage(message);
      return true;
    } catch (error) {
      _messageError = 'Unable to load message.';
      debugPrint('Message selection error: $error');

      _notify();

      return false;
    }
  }

  void clearActiveMessage() {
    if (_disposed) return;
    _activeMessage = null;
    _messageOperationStatus = MessageOperationStatus.idle;
    _messageError = null;

    _notify();
  }

  // ---------------------------------------------------------------------------
  // Message confirmation
  // ---------------------------------------------------------------------------

  Future<CommunicationResult<MessageModel>> confirmMessage(
      int messageId,
      ) async {
    if (_disposed) return CommunicationResult.failure('Communication provider is no longer available.');
    if (_isSending) return _messageFailure('A message is currently being sent.');
    final message = _findMessage(messageId);

    if (message == null) {
      return _messageFailure('Message not found.');
    }

    if (message.status == MessageStatus.sent ||
        message.status == MessageStatus.delivered ||
        message.status == MessageStatus.cancelled ||
        message.status == MessageStatus.sending) {
      return _messageFailure(
        'This message can no longer be confirmed.',
      );
    }

    if (message.status == MessageStatus.failed) {
      return _messageFailure(
        'Create a new draft before retrying this message.',
      );
    }

    final confirmedMessage = message.copyWith(
      isConfirmed: true,
      status: MessageStatus.confirmed,
      confirmedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    try {
      final saved =
      await _communicationService.saveMessage(confirmedMessage);

      if (_disposed) {
        return CommunicationResult.failure('Communication provider is no longer available.');
      }

      _activeMessage = saved;
      _upsertMessage(saved);

      _messageOperationStatus = MessageOperationStatus.confirmed;
      _messageError = null;

      _notify();

      return CommunicationResult.success(
        saved,
        message: 'Message confirmed.',
      );
    } catch (error) {
      debugPrint('Message confirmation error: $error');

      return _messageFailure('Unable to confirm the message.');
    }
  }

  // ---------------------------------------------------------------------------
  // Cancel message
  // ---------------------------------------------------------------------------

  Future<CommunicationResult<MessageModel>> cancelMessage(
      int messageId,
      ) async {
    if (_disposed) return CommunicationResult.failure('Communication provider is no longer available.');
    if (_isSending) return _messageFailure('Cannot cancel while a message is being sent.');
    final message = _findMessage(messageId);

    if (message == null) {
      return _messageFailure('Message not found.');
    }

    if (message.status == MessageStatus.sent ||
        message.status == MessageStatus.delivered ||
        message.status == MessageStatus.sending) {
      return _messageFailure(
        'This message cannot be cancelled now.',
      );
    }

    final cancelledMessage = message.copyWith(
      status: MessageStatus.cancelled,
      updatedAt: DateTime.now(),
    );

    try {
      final saved =
      await _communicationService.saveMessage(cancelledMessage);

      if (_disposed) {
        return CommunicationResult.failure('Communication provider is no longer available.');
      }

      _activeMessage = saved;
      _upsertMessage(saved);

      _messageOperationStatus = MessageOperationStatus.cancelled;

      _notify();

      return CommunicationResult.success(
        saved,
        message: 'Message cancelled.',
      );
    } catch (error) {
      debugPrint('Message cancellation error: $error');

      return _messageFailure('Unable to cancel this message.');
    }
  }

  // ---------------------------------------------------------------------------
  // Send message
  // ---------------------------------------------------------------------------

  Future<CommunicationResult<MessageModel>> sendMessage(
      int messageId,
      ) async {
    if (_disposed) return CommunicationResult.failure('Communication provider is no longer available.');
    if (_isSending) {
      return _messageFailure(
        'Another message is currently being processed.',
      );
    }

    final message = _findMessage(messageId);

    if (message == null) {
      return _messageFailure('Message not found.');
    }

    if (message.status == MessageStatus.sent ||
        message.status == MessageStatus.delivered) {
      return _messageFailure('This message has already been sent.');
    }

    if (message.status == MessageStatus.failed) {
      return _messageFailure(
        'Create a new draft before retrying this message.',
      );
    }

    if (message.status == MessageStatus.cancelled) {
      return _messageFailure('This message was cancelled.');
    }

    if (message.status == MessageStatus.sending) {
      return _messageFailure(
        'This message is already being processed.',
      );
    }

    if (message.requiresConfirmation && !message.isConfirmed) {
      _activeMessage = message;

      _messageOperationStatus =
          MessageOperationStatus.awaitingConfirmation;

      _messageError = 'Please confirm the message before sending.';

      _notify();

      return CommunicationResult.failure(_messageError!);
    }

    final validationErrors = message.validate();

    if (validationErrors.isNotEmpty) {
      return _messageFailure(validationErrors.first);
    }

    _isSending = true;
    _messageOperationStatus = MessageOperationStatus.preparing;
    _messageError = null;

    _notify();

    try {
      // First check platform availability and permissions.
      final availability =
      await _communicationService.checkMessageAvailability(message);

      if (_disposed) {
        return CommunicationResult.failure('Communication provider is no longer available.');
      }

      if (!availability.success) {
        _messageOperationStatus = MessageOperationStatus.failed;
        _messageError =
            availability.message ?? 'Messaging is unavailable.';

        return CommunicationResult.failure(
          _messageError!,
          error: availability.error,
        );
      }

      // Re-check the current message state before execution.
      final latestMessage = _findMessage(messageId);

      if (latestMessage == null ||
          latestMessage.status == MessageStatus.cancelled ||
          (latestMessage.requiresConfirmation &&
              !latestMessage.isConfirmed)) {
        _messageOperationStatus = MessageOperationStatus.cancelled;

        return CommunicationResult.failure(
          'Message state changed before sending.',
        );
      }

      final sendingMessage = latestMessage.copyWith(
        status: MessageStatus.sending,
        updatedAt: DateTime.now(),
      );

      final persistedSendingMessage =
      await _communicationService.saveMessage(sendingMessage);

      if (_disposed) {
        return CommunicationResult.failure('Communication provider is no longer available.');
      }

      _activeMessage = persistedSendingMessage;
      _upsertMessage(persistedSendingMessage);

      _messageOperationStatus = MessageOperationStatus.sending;
      _notify();

      // The service must enforce all checks again before execution.
      final result =
      await _communicationService.sendMessage(persistedSendingMessage);

      if (_disposed) {
        return CommunicationResult.failure('Communication provider is no longer available.');
      }

      if (!result.success || result.data == null) {
        final failedMessage = persistedSendingMessage.copyWith(
          status: MessageStatus.failed,
          failedAt: DateTime.now(),
          failureReason: result.message ?? 'Message sending failed.',
          updatedAt: DateTime.now(),
        );

        final savedFailure =
        await _communicationService.saveMessage(failedMessage);

        _activeMessage = savedFailure;
        _upsertMessage(savedFailure);

        _messageOperationStatus = MessageOperationStatus.failed;
        _messageError =
            result.message ?? 'Unable to send the message.';

        return CommunicationResult.failure(
          _messageError!,
          error: result.error,
        );
      }

      final sentMessage = result.data!;

      if (sentMessage.status != MessageStatus.sent &&
          sentMessage.status != MessageStatus.delivered) {
        throw StateError(
          'Messaging service returned an invalid success status.',
        );
      }

      _activeMessage = sentMessage;
      _upsertMessage(sentMessage);

      _messageOperationStatus = MessageOperationStatus.success;
      _messageError = null;

      return CommunicationResult.success(
        sentMessage,
        message: 'Message sending completed.',
      );
    } catch (error) {
      debugPrint('Message sending error: $error');

      _messageOperationStatus = MessageOperationStatus.failed;
      _messageError = 'An error occurred while sending the message.';

      // Best-effort persistence of failure state.
      final latest = _findMessage(messageId);

      if (latest != null &&
          latest.status != MessageStatus.sent &&
          latest.status != MessageStatus.delivered) {
        final failed = latest.copyWith(
          status: MessageStatus.failed,
          failedAt: DateTime.now(),
          failureReason: _messageError,
          updatedAt: DateTime.now(),
        );

        try {
          final saved =
          await _communicationService.saveMessage(failed);

          _activeMessage = saved;
          _upsertMessage(saved);
        } catch (persistenceError) {
          debugPrint(
            'Unable to persist message failure: $persistenceError',
          );
        }
      }

      return CommunicationResult.failure(
        _messageError!,
        error: error,
      );
    } finally {
      _isSending = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Open messaging application
  // ---------------------------------------------------------------------------

  Future<CommunicationResult<void>> openMessagingApp(
      int messageId,
      ) async {
    if (_disposed) return CommunicationResult.failure('Communication provider is no longer available.');
    final message = _findMessage(messageId);

    if (message == null) {
      return CommunicationResult.failure('Message not found.');
    }

    if (message.status == MessageStatus.cancelled) {
      return CommunicationResult.failure('This message was cancelled.');
    }

    if (message.requiresConfirmation && !message.isConfirmed) {
      return CommunicationResult.failure(
        'Please confirm the message before opening the composer.',
      );
    }

    try {
      return await _communicationService.openMessagingApp(message);
    } catch (error) {
      debugPrint('Open messaging app error: $error');

      return CommunicationResult.failure(
        'Unable to open the messaging application.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Message history
  // ---------------------------------------------------------------------------

  Future<void> loadMessages() async {
    if (_disposed) return;
    _messageError = null;

    try {
      final loadedMessages =
      await _communicationService.loadMessages();

      if (_disposed) return;

      _messages = _sanitizeMessages(loadedMessages);

      if (_activeMessage != null) {
        _activeMessage = _findMessage(_activeMessage!.id);
      }

      _notify();
    } catch (error) {
      _messageError = 'Unable to load message history.';
      debugPrint('Message history error: $error');

      _notify();
    }
  }

  Future<CommunicationResult<void>> deleteMessage(
      int messageId,
      ) async {
    if (_disposed) return CommunicationResult.failure('Communication provider is no longer available.');
    final message = _findMessage(messageId);

    if (message == null) {
      return CommunicationResult.failure('Message not found.');
    }

    if (message.status == MessageStatus.sending) {
      return CommunicationResult.failure(
        'Cannot delete a message while it is being processed.',
      );
    }

    try {
      await _communicationService.deleteMessage(messageId);

      if (_disposed) return CommunicationResult.failure('Communication provider is no longer available.');

      _messages.removeWhere((item) => item.id == messageId);

      if (_activeMessage?.id == messageId) {
        _activeMessage = null;
        _messageOperationStatus = MessageOperationStatus.idle;
      }

      _notify();

      return CommunicationResult.success(
        null,
        message: 'Message removed from local history.',
      );
    } catch (error) {
      debugPrint('Delete message error: $error');

      return CommunicationResult.failure(
        'Unable to delete message.',
        error: error,
      );
    }
  }

  Future<CommunicationResult<void>> clearMessageHistory() async {
    if (_disposed) return CommunicationResult.failure('Communication provider is no longer available.');
    if (_isSending) {
      return CommunicationResult.failure(
        'Cannot clear history while a message is being processed.',
      );
    }

    try {
      await _communicationService.deleteAllMessages();

      if (_disposed) return CommunicationResult.failure('Communication provider is no longer available.');

      _messages = [];
      _activeMessage = null;

      _messageOperationStatus = MessageOperationStatus.idle;
      _messageError = null;

      _notify();

      return CommunicationResult.success(
        null,
        message: 'Local message history cleared.',
      );
    } catch (error) {
      debugPrint('Clear message history error: $error');

      return CommunicationResult.failure(
        'Unable to clear message history.',
        error: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  String? _getPhoneNumber(ContactModel contact) {
    if (contact.phoneNumbers.isEmpty) return null;

    final primary = contact.phoneNumbers.where(
          (number) => number.isPrimary,
    );

    final selected = primary.isNotEmpty
        ? primary.first
        : contact.phoneNumbers.first;

    if (!selected.hasNumber) return null;

    return selected.number.trim();
  }

  String? _getEmailAddress(ContactModel contact) {
    if (contact.emails.isEmpty) return null;

    final primary = contact.emails.where(
          (email) => email.isPrimary,
    );

    final selected = primary.isNotEmpty
        ? primary.first
        : contact.emails.first;

    if (!selected.hasAddress) return null;

    return selected.address.trim();
  }

  MessageModel? _findMessage(int messageId) {
    for (final message in _messages) {
      if (message.id == messageId) return message;
    }

    if (_activeMessage?.id == messageId) {
      return _activeMessage;
    }

    return null;
  }

  void _upsertMessage(MessageModel message) {
    final index = _messages.indexWhere(
          (item) => item.id == message.id,
    );

    if (index == -1) {
      _messages.add(message);
    } else {
      _messages[index] = message;
    }
  }

  List<ContactModel> _sanitizeContacts(
      List<ContactModel> contacts,
      ) {
    final unique = <String, ContactModel>{};

    for (final contact in contacts) {
      final key = contact.id > 0
          ? 'id:${contact.id}'
          : 'device:${contact.deviceContactId ?? contact.displayName}';

      unique[key] = contact;
    }

    return unique.values.toList();
  }

  List<MessageModel> _sanitizeMessages(
      List<MessageModel> messages,
      ) {
    final unique = <int, MessageModel>{};

    for (final message in messages) {
      if (message.id > 0) {
        unique[message.id] = message;
      }
    }

    return unique.values.toList();
  }

  MessageOperationStatus _statusFromMessage(
      MessageModel message,
      ) {
    switch (message.status) {
      case MessageStatus.draft:
        return MessageOperationStatus.idle;

      case MessageStatus.awaitingConfirmation:
        return MessageOperationStatus.awaitingConfirmation;

      case MessageStatus.confirmed:
        return MessageOperationStatus.confirmed;

      case MessageStatus.scheduled:
        return MessageOperationStatus.idle;

      case MessageStatus.sending:
        return MessageOperationStatus.sending;

      case MessageStatus.sent:
      case MessageStatus.delivered:
        return MessageOperationStatus.success;

      case MessageStatus.failed:
        return MessageOperationStatus.failed;

      case MessageStatus.cancelled:
        return MessageOperationStatus.cancelled;

      case MessageStatus.unknown:
        return MessageOperationStatus.idle;
    }
  }

  CommunicationResult<MessageModel> _messageFailure(
      String message, {
        Object? error,
      }) {
    if (_disposed) {
      return CommunicationResult.failure(message, error: error);
    }
    _messageError = message;
    _notify();

    return CommunicationResult.failure(
      message,
      error: error,
    );
  }

  void _clearErrors() {
    _errorMessage = null;
    _contactError = null;
    _messageError = null;
  }

  bool _isCurrent(int generation) {
    return !_disposed && generation == _operationGeneration;
  }

  void _setLoading(bool value) {
    if (_disposed) return;
    _isLoading = value;

    if (value) {
      _status = CommunicationStatus.loading;
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _operationGeneration++;
    super.dispose();
  }
}
