
import 'dart:convert';

/// Supported messaging channels.
enum MessageChannel {
  sms,
  whatsapp,
  email,
  other,
}

/// Message execution status.
enum MessageStatus {
  draft,
  awaitingConfirmation,
  confirmed,
  scheduled,
  sending,
  sent,
  delivered,
  failed,
  cancelled,
  unknown,
}

/// Who initiated the message.
enum MessageSource {
  manual,
  voiceAssistant,
  routine,
  system,
}

/// Represents a message created or managed by Kutty.
///
/// This model stores message information and execution state.
/// It does not send SMS, WhatsApp, or email directly.
///
/// Actual sending is handled by the communication service and
/// native Android platform integrations.
class MessageModel {
  const MessageModel({
    this.id = 0,
    required this.recipientName,
    required this.recipientAddress,
    required this.content,
    this.channel = MessageChannel.sms,
    this.status = MessageStatus.draft,
    this.source = MessageSource.manual,
    this.contactId,
    this.recipientPhoneNumber,
    this.subject,
    this.attachmentPaths = const [],
    this.requiresConfirmation = true,
    this.isConfirmed = false,
    this.confirmedAt,
    this.scheduledAt,
    this.createdAt,
    this.updatedAt,
    this.sentAt,
    this.deliveredAt,
    this.failedAt,
    this.failureReason,
    this.externalMessageId,
    this.deviceMessageId,
    this.routineId,
    this.commandId,
    this.metadataJson,
  });

  /// Local database ID. Zero means not persisted.
  final int id;

  /// Display name of the recipient.
  final String recipientName;

  /// Recipient address:
  /// - SMS: phone number
  /// - WhatsApp: phone number
  /// - Email: email address
  final String recipientAddress;

  /// Actual message body.
  final String content;

  final MessageChannel channel;
  final MessageStatus status;
  final MessageSource source;

  /// Local contact database ID, if selected from contacts.
  final int? contactId;

  /// Optional normalized phone number.
  final String? recipientPhoneNumber;

  /// Optional email subject.
  final String? subject;

  /// Local attachment paths. Never use these as remote URLs.
  final List<String> attachmentPaths;

  /// Whether the user must confirm before sending.
  final bool requiresConfirmation;

  /// Whether the user has confirmed the message.
  final bool isConfirmed;

  final DateTime? confirmedAt;
  final DateTime? scheduledAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? sentAt;
  final DateTime? deliveredAt;
  final DateTime? failedAt;

  final String? failureReason;

  /// ID returned by the external messaging provider, if available.
  final String? externalMessageId;

  /// Native Android SMS/message record ID, if available.
  final String? deviceMessageId;

  /// Optional routine that created the message.
  final int? routineId;

  /// Optional voice command or command history reference.
  final int? commandId;

  /// Additional non-sensitive metadata as a JSON object.
  final String? metadataJson;

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  bool get hasValidId => id > 0;

  bool get hasRecipient =>
      recipientAddress.trim().isNotEmpty;

  bool get hasContent => content.trim().isNotEmpty;

  bool get hasSubject =>
      subject != null && subject!.trim().isNotEmpty;

  bool get hasAttachments => attachmentPaths.isNotEmpty;

  bool get isSms => channel == MessageChannel.sms;

  bool get isWhatsApp => channel == MessageChannel.whatsapp;

  bool get isEmail => channel == MessageChannel.email;

  bool get isPending =>
      status == MessageStatus.draft ||
          status == MessageStatus.awaitingConfirmation ||
          status == MessageStatus.confirmed ||
          status == MessageStatus.scheduled;

  bool get isTerminal =>
      status == MessageStatus.sent ||
          status == MessageStatus.delivered ||
          status == MessageStatus.failed ||
          status == MessageStatus.cancelled;

  bool get canSend =>
      hasRecipient &&
          hasContent &&
          !isTerminal &&
          status != MessageStatus.sending &&
          (!requiresConfirmation || isConfirmed);

  bool get needsConfirmation =>
      requiresConfirmation &&
          !isConfirmed &&
          status != MessageStatus.sent &&
          status != MessageStatus.delivered;

  bool get isScheduled =>
      status == MessageStatus.scheduled &&
          scheduledAt != null;

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  List<String> validate({
    bool requirePersistedId = false,
  }) {
    final errors = <String>[];

    if (requirePersistedId && id <= 0) {
      errors.add('Message ID must be greater than zero.');
    }

    if (id < 0) {
      errors.add('Message ID cannot be negative.');
    }

    if (recipientName.trim().isEmpty) {
      errors.add('Recipient name is required.');
    }

    if (recipientName.trim().length > 200) {
      errors.add('Recipient name cannot exceed 200 characters.');
    }

    if (recipientAddress.trim().isEmpty) {
      errors.add('Recipient address is required.');
    }

    if (recipientAddress.trim().length > 320) {
      errors.add('Recipient address is too long.');
    }

    if (content.trim().isEmpty) {
      errors.add('Message content cannot be empty.');
    }

    if (content.length > 10000) {
      errors.add('Message content cannot exceed 10000 characters.');
    }

    if (channel == MessageChannel.email && !hasValidEmail) {
      errors.add('A valid email recipient address is required.');
    }

    if (channel == MessageChannel.sms ||
        channel == MessageChannel.whatsapp) {
      if (!hasValidPhoneNumber) {
        errors.add('A valid phone number is required.');
      }
    }

    if (channel == MessageChannel.email && !hasSubject) {
      errors.add('Email subject is required.');
    }

    if (contactId != null && contactId! <= 0) {
      errors.add('Contact ID must be greater than zero.');
    }

    if (routineId != null && routineId! <= 0) {
      errors.add('Routine ID must be greater than zero.');
    }

    if (commandId != null && commandId! <= 0) {
      errors.add('Command ID must be greater than zero.');
    }

    if (requiresConfirmation &&
        isConfirmed &&
        confirmedAt == null) {
      errors.add('Confirmation timestamp is required.');
    }

    if (status == MessageStatus.scheduled &&
        scheduledAt == null) {
      errors.add('Scheduled time is required.');
    }

    if (status == MessageStatus.sent && sentAt == null) {
      errors.add('Sent timestamp is required.');
    }

    if (status == MessageStatus.delivered &&
        deliveredAt == null) {
      errors.add('Delivery timestamp is required.');
    }

    if (status == MessageStatus.failed) {
      if (failedAt == null) {
        errors.add('Failure timestamp is required.');
      }

      if (failureReason == null ||
          failureReason!.trim().isEmpty) {
        errors.add('Failure reason is required.');
      }
    }

    if (status == MessageStatus.sending &&
        requiresConfirmation &&
        !isConfirmed) {
      errors.add('Message must be confirmed before sending.');
    }

    if (attachmentPaths.length > 10) {
      errors.add('A message cannot have more than 10 attachments.');
    }

    for (final path in attachmentPaths) {
      if (path.trim().isEmpty) {
        errors.add('Attachment paths cannot be empty.');
        break;
      }
    }

    if (createdAt != null &&
        updatedAt != null &&
        updatedAt!.isBefore(createdAt!)) {
      errors.add('Updated time cannot be earlier than created time.');
    }

    if (metadataJson != null) {
      try {
        final decoded = jsonDecode(metadataJson!);

        if (decoded is! Map<String, dynamic>) {
          errors.add('Metadata must be a JSON object.');
        }
      } catch (_) {
        errors.add('Metadata must contain valid JSON.');
      }
    }

    return errors;
  }

  void validateOrThrow({
    bool requirePersistedId = false,
  }) {
    final errors = validate(
      requirePersistedId: requirePersistedId,
    );

    if (errors.isNotEmpty) {
      throw FormatException(errors.join('\n'));
    }
  }

  bool get hasValidEmail {
    if (channel != MessageChannel.email) return true;

    final pattern = RegExp(
      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
    );

    return pattern.hasMatch(recipientAddress.trim());
  }

  bool get hasValidPhoneNumber {
    if (channel != MessageChannel.sms &&
        channel != MessageChannel.whatsapp) {
      return true;
    }

    final normalized = recipientPhoneNumber ?? recipientAddress;
    final digits = normalized.replaceAll(RegExp(r'\D'), '');

    return digits.length >= 7 && digits.length <= 15;
  }

  // ---------------------------------------------------------------------------
  // Copy
  // ---------------------------------------------------------------------------

  MessageModel copyWith({
    int? id,
    String? recipientName,
    String? recipientAddress,
    String? content,
    MessageChannel? channel,
    MessageStatus? status,
    MessageSource? source,
    int? contactId,
    String? recipientPhoneNumber,
    String? subject,
    List<String>? attachmentPaths,
    bool? requiresConfirmation,
    bool? isConfirmed,
    DateTime? confirmedAt,
    DateTime? scheduledAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? sentAt,
    DateTime? deliveredAt,
    DateTime? failedAt,
    String? failureReason,
    String? externalMessageId,
    String? deviceMessageId,
    int? routineId,
    int? commandId,
    String? metadataJson,
    bool clearContactId = false,
    bool clearRecipientPhoneNumber = false,
    bool clearSubject = false,
    bool clearConfirmedAt = false,
    bool clearScheduledAt = false,
    bool clearCreatedAt = false,
    bool clearUpdatedAt = false,
    bool clearSentAt = false,
    bool clearDeliveredAt = false,
    bool clearFailedAt = false,
    bool clearFailureReason = false,
    bool clearExternalMessageId = false,
    bool clearDeviceMessageId = false,
    bool clearRoutineId = false,
    bool clearCommandId = false,
    bool clearMetadataJson = false,
  }) {
    return MessageModel(
      id: id ?? this.id,
      recipientName: recipientName ?? this.recipientName,
      recipientAddress: recipientAddress ?? this.recipientAddress,
      content: content ?? this.content,
      channel: channel ?? this.channel,
      status: status ?? this.status,
      source: source ?? this.source,
      contactId: clearContactId ? null : (contactId ?? this.contactId),
      recipientPhoneNumber: clearRecipientPhoneNumber
          ? null
          : (recipientPhoneNumber ?? this.recipientPhoneNumber),
      subject: clearSubject ? null : (subject ?? this.subject),
      attachmentPaths: attachmentPaths ?? this.attachmentPaths,
      requiresConfirmation:
      requiresConfirmation ?? this.requiresConfirmation,
      isConfirmed: isConfirmed ?? this.isConfirmed,
      confirmedAt:
      clearConfirmedAt ? null : (confirmedAt ?? this.confirmedAt),
      scheduledAt:
      clearScheduledAt ? null : (scheduledAt ?? this.scheduledAt),
      createdAt: clearCreatedAt ? null : (createdAt ?? this.createdAt),
      updatedAt: clearUpdatedAt ? null : (updatedAt ?? this.updatedAt),
      sentAt: clearSentAt ? null : (sentAt ?? this.sentAt),
      deliveredAt:
      clearDeliveredAt ? null : (deliveredAt ?? this.deliveredAt),
      failedAt: clearFailedAt ? null : (failedAt ?? this.failedAt),
      failureReason:
      clearFailureReason ? null : (failureReason ?? this.failureReason),
      externalMessageId: clearExternalMessageId
          ? null
          : (externalMessageId ?? this.externalMessageId),
      deviceMessageId: clearDeviceMessageId
          ? null
          : (deviceMessageId ?? this.deviceMessageId),
      routineId: clearRoutineId ? null : (routineId ?? this.routineId),
      commandId: clearCommandId ? null : (commandId ?? this.commandId),
      metadataJson:
      clearMetadataJson ? null : (metadataJson ?? this.metadataJson),
    );
  }

  // ---------------------------------------------------------------------------
  // Database serialization
  // ---------------------------------------------------------------------------

  /// Proposed map format. Align these keys with the actual Drift table
  /// before connecting this model to database operations.
  Map<String, dynamic> toMap({
    bool includeId = true,
  }) {
    final map = <String, dynamic>{
      'recipient_name': recipientName,
      'recipient_address': recipientAddress,
      'content': content,
      'channel': channel.name,
      'status': status.name,
      'source': source.name,
      'contact_id': contactId,
      'recipient_phone_number': recipientPhoneNumber,
      'subject': subject,
      'attachment_paths_json': jsonEncode(attachmentPaths),
      'requires_confirmation': requiresConfirmation ? 1 : 0,
      'is_confirmed': isConfirmed ? 1 : 0,
      'confirmed_at': confirmedAt?.millisecondsSinceEpoch,
      'scheduled_at': scheduledAt?.millisecondsSinceEpoch,
      'created_at': createdAt?.millisecondsSinceEpoch,
      'updated_at': updatedAt?.millisecondsSinceEpoch,
      'sent_at': sentAt?.millisecondsSinceEpoch,
      'delivered_at': deliveredAt?.millisecondsSinceEpoch,
      'failed_at': failedAt?.millisecondsSinceEpoch,
      'failure_reason': failureReason,
      'external_message_id': externalMessageId,
      'device_message_id': deviceMessageId,
      'routine_id': routineId,
      'command_id': commandId,
      'metadata_json': metadataJson,
    };

    if (includeId) {
      map['id'] = id == 0 ? null : id;
    }

    return map;
  }

  factory MessageModel.fromMap(Map<String, dynamic> map) {
    return MessageModel(
      id: _readInt(map['id']) ?? 0,
      recipientName: _readString(map['recipient_name']) ?? '',
      recipientAddress: _readString(map['recipient_address']) ?? '',
      content: _readString(map['content']) ?? '',
      channel: _enumValue(
        MessageChannel.values,
        map['channel'],
        MessageChannel.sms,
      ),
      status: _enumValue(
        MessageStatus.values,
        map['status'],
        MessageStatus.unknown,
      ),
      source: _enumValue(
        MessageSource.values,
        map['source'],
        MessageSource.manual,
      ),
      contactId: _readInt(map['contact_id']),
      recipientPhoneNumber:
      _readString(map['recipient_phone_number']),
      subject: _readString(map['subject']),
      attachmentPaths: _decodeStringList(
        map['attachment_paths_json'],
      ),
      requiresConfirmation: _readBool(
        map['requires_confirmation'],
        defaultValue: true,
      ),
      isConfirmed: _readBool(map['is_confirmed']),
      confirmedAt: _readDateTime(map['confirmed_at']),
      scheduledAt: _readDateTime(map['scheduled_at']),
      createdAt: _readDateTime(map['created_at']),
      updatedAt: _readDateTime(map['updated_at']),
      sentAt: _readDateTime(map['sent_at']),
      deliveredAt: _readDateTime(map['delivered_at']),
      failedAt: _readDateTime(map['failed_at']),
      failureReason: _readString(map['failure_reason']),
      externalMessageId: _readString(map['external_message_id']),
      deviceMessageId: _readString(map['device_message_id']),
      routineId: _readInt(map['routine_id']),
      commandId: _readInt(map['command_id']),
      metadataJson: _readString(map['metadata_json']),
    );
  }

  Map<String, dynamic> toJson() => toMap();

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel.fromMap(json);
  }

  // ---------------------------------------------------------------------------
  // Private serialization helpers
  // ---------------------------------------------------------------------------

  static List<String> _decodeStringList(dynamic value) {
    if (value == null) return const [];

    try {
      final decoded = value is String ? jsonDecode(value) : value;

      if (decoded is! List) return const [];

      return decoded
          .whereType<String>()
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static String? _readString(dynamic value) {
    if (value == null) return null;
    return value.toString();
  }

  static int? _readInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();

    return int.tryParse(value.toString());
  }

  static bool _readBool(
      dynamic value, {
        bool defaultValue = false,
      }) {
    if (value == null) return defaultValue;
    if (value is bool) return value;
    if (value is num) return value != 0;

    final normalized = value.toString().toLowerCase();

    return normalized == 'true' || normalized == '1';
  }

  static DateTime? _readDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;

    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }

    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }

    return DateTime.tryParse(value.toString());
  }

  static T _enumValue<T extends Enum>(
      List<T> values,
      dynamic value,
      T fallback,
      ) {
    if (value == null) return fallback;

    for (final item in values) {
      if (item.name == value.toString()) {
        return item;
      }
    }

    return fallback;
  }

  @override
  String toString() {
    return 'MessageModel('
        'id: $id, '
        'recipientName: $recipientName, '
        'channel: ${channel.name}, '
        'status: ${status.name}, '
        'source: ${source.name}, '
        'isConfirmed: $isConfirmed'
        ')';
  }
}
