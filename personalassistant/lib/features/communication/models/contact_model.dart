
import 'dart:convert';

/// Represents a contact discovered from the device or saved locally.
///
/// This model does not directly access Android contacts.
/// Contact permissions and device contact discovery are handled
/// by the native platform layer and communication services.
class ContactModel {
  const ContactModel({
    this.id = 0,
    required this.displayName,
    this.givenName,
    this.middleName,
    this.familyName,
    this.nickname,
    this.phoneNumbers = const [],
    this.emails = const [],
    this.photoUri,
    this.organization,
    this.jobTitle,
    this.notes,
    this.isFavorite = false,
    this.isDeviceContact = true,
    this.isBlocked = false,
    this.normalizedName,
    this.sourceAccount,
    this.deviceContactId,
    this.createdAt,
    this.updatedAt,
    this.metadataJson,
  });

  /// Local database ID. Zero means the record is not persisted yet.
  final int id;

  /// Name displayed in the UI and voice assistant responses.
  final String displayName;

  final String? givenName;
  final String? middleName;
  final String? familyName;
  final String? nickname;

  /// A contact can have multiple phone numbers and email addresses.
  final List<ContactPhoneNumber> phoneNumbers;
  final List<ContactEmail> emails;

  /// Local/device URI or reference to the contact's photo.
  final String? photoUri;

  final String? organization;
  final String? jobTitle;
  final String? notes;

  final bool isFavorite;
  final bool isDeviceContact;
  final bool isBlocked;

  /// Optional normalized name for local contact search.
  final String? normalizedName;

  /// Account/source from which the contact was imported.
  final String? sourceAccount;

  /// Android/iOS native contact identifier.
  final String? deviceContactId;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Optional JSON object for additional non-sensitive metadata.
  final String? metadataJson;

  bool get hasValidId => id > 0;

  bool get hasPhoneNumber => phoneNumbers.isNotEmpty;

  bool get hasEmail => emails.isNotEmpty;

  bool get hasPhoto => photoUri != null && photoUri!.trim().isNotEmpty;

  bool get hasDeviceContactId =>
      deviceContactId != null && deviceContactId!.trim().isNotEmpty;

  String get primaryPhoneNumber {
    if (phoneNumbers.isEmpty) return '';
    return phoneNumbers.first.number;
  }

  String get primaryEmail {
    if (emails.isEmpty) return '';
    return emails.first.address;
  }

  String get searchableName {
    return (normalizedName ?? displayName).trim().toLowerCase();
  }

  /// A short name for friendly assistant responses.
  String get firstDisplayName {
    final name = displayName.trim();

    if (name.isEmpty) return '';

    final parts = name.split(RegExp(r'\s+'));
    return parts.first;
  }

  /// Validate the contact before inserting or updating it.
  ///
  /// Set [requirePersistedId] to true when validating a database record.
  List<String> validate({
    bool requirePersistedId = false,
  }) {
    final errors = <String>[];

    if (requirePersistedId && id <= 0) {
      errors.add('Contact ID must be greater than zero.');
    }

    if (id < 0) {
      errors.add('Contact ID cannot be negative.');
    }

    if (displayName.trim().isEmpty) {
      errors.add('Contact name is required.');
    }

    if (displayName.trim().length > 200) {
      errors.add('Contact name cannot exceed 200 characters.');
    }

    if (phoneNumbers.length > 20) {
      errors.add('A contact cannot have more than 20 phone numbers.');
    }

    if (emails.length > 20) {
      errors.add('A contact cannot have more than 20 email addresses.');
    }

    for (var i = 0; i < phoneNumbers.length; i++) {
      errors.addAll(
        phoneNumbers[i].validate().map(
              (error) => 'Phone number ${i + 1}: $error',
        ),
      );
    }

    for (var i = 0; i < emails.length; i++) {
      errors.addAll(
        emails[i].validate().map(
              (error) => 'Email ${i + 1}: $error',
        ),
      );
    }

    if (photoUri != null && photoUri!.trim().isEmpty) {
      errors.add('Photo URI cannot be empty.');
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

    if (createdAt != null &&
        updatedAt != null &&
        updatedAt!.isBefore(createdAt!)) {
      errors.add('Updated date cannot be earlier than created date.');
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

  ContactModel copyWith({
    int? id,
    String? displayName,
    String? givenName,
    String? middleName,
    String? familyName,
    String? nickname,
    List<ContactPhoneNumber>? phoneNumbers,
    List<ContactEmail>? emails,
    String? photoUri,
    String? organization,
    String? jobTitle,
    String? notes,
    bool? isFavorite,
    bool? isDeviceContact,
    bool? isBlocked,
    String? normalizedName,
    String? sourceAccount,
    String? deviceContactId,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? metadataJson,
    bool clearGivenName = false,
    bool clearMiddleName = false,
    bool clearFamilyName = false,
    bool clearNickname = false,
    bool clearPhotoUri = false,
    bool clearOrganization = false,
    bool clearJobTitle = false,
    bool clearNotes = false,
    bool clearNormalizedName = false,
    bool clearSourceAccount = false,
    bool clearDeviceContactId = false,
    bool clearCreatedAt = false,
    bool clearUpdatedAt = false,
    bool clearMetadataJson = false,
  }) {
    return ContactModel(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      givenName: clearGivenName ? null : (givenName ?? this.givenName),
      middleName: clearMiddleName ? null : (middleName ?? this.middleName),
      familyName: clearFamilyName ? null : (familyName ?? this.familyName),
      nickname: clearNickname ? null : (nickname ?? this.nickname),
      phoneNumbers: phoneNumbers ?? this.phoneNumbers,
      emails: emails ?? this.emails,
      photoUri: clearPhotoUri ? null : (photoUri ?? this.photoUri),
      organization:
      clearOrganization ? null : (organization ?? this.organization),
      jobTitle: clearJobTitle ? null : (jobTitle ?? this.jobTitle),
      notes: clearNotes ? null : (notes ?? this.notes),
      isFavorite: isFavorite ?? this.isFavorite,
      isDeviceContact: isDeviceContact ?? this.isDeviceContact,
      isBlocked: isBlocked ?? this.isBlocked,
      normalizedName: clearNormalizedName
          ? null
          : (normalizedName ?? this.normalizedName),
      sourceAccount:
      clearSourceAccount ? null : (sourceAccount ?? this.sourceAccount),
      deviceContactId: clearDeviceContactId
          ? null
          : (deviceContactId ?? this.deviceContactId),
      createdAt: clearCreatedAt ? null : (createdAt ?? this.createdAt),
      updatedAt: clearUpdatedAt ? null : (updatedAt ?? this.updatedAt),
      metadataJson:
      clearMetadataJson ? null : (metadataJson ?? this.metadataJson),
    );
  }

  /// Converts the model to a database-friendly map.
  ///
  /// Nested phone numbers and emails are stored as JSON strings.
  /// Adapt column names to your actual Drift table before integration.
  Map<String, dynamic> toMap({
    bool includeId = true,
  }) {
    final map = <String, dynamic>{
      'display_name': displayName,
      'given_name': givenName,
      'middle_name': middleName,
      'family_name': familyName,
      'nickname': nickname,
      'phone_numbers_json': jsonEncode(
        phoneNumbers.map((item) => item.toMap()).toList(),
      ),
      'emails_json': jsonEncode(
        emails.map((item) => item.toMap()).toList(),
      ),
      'photo_uri': photoUri,
      'organization': organization,
      'job_title': jobTitle,
      'notes': notes,
      'is_favorite': isFavorite ? 1 : 0,
      'is_device_contact': isDeviceContact ? 1 : 0,
      'is_blocked': isBlocked ? 1 : 0,
      'normalized_name': normalizedName,
      'source_account': sourceAccount,
      'device_contact_id': deviceContactId,
      'created_at': createdAt?.millisecondsSinceEpoch,
      'updated_at': updatedAt?.millisecondsSinceEpoch,
      'metadata_json': metadataJson,
    };

    if (includeId) {
      map['id'] = id == 0 ? null : id;
    }

    return map;
  }

  factory ContactModel.fromMap(Map<String, dynamic> map) {
    return ContactModel(
      id: _readInt(map['id']) ?? 0,
      displayName: _readString(map['display_name']) ?? '',
      givenName: _readString(map['given_name']),
      middleName: _readString(map['middle_name']),
      familyName: _readString(map['family_name']),
      nickname: _readString(map['nickname']),
      phoneNumbers: _decodePhoneNumbers(map['phone_numbers_json']),
      emails: _decodeEmails(map['emails_json']),
      photoUri: _readString(map['photo_uri']),
      organization: _readString(map['organization']),
      jobTitle: _readString(map['job_title']),
      notes: _readString(map['notes']),
      isFavorite: _readBool(map['is_favorite']),
      isDeviceContact: _readBool(
        map['is_device_contact'],
        defaultValue: true,
      ),
      isBlocked: _readBool(map['is_blocked']),
      normalizedName: _readString(map['normalized_name']),
      sourceAccount: _readString(map['source_account']),
      deviceContactId: _readString(map['device_contact_id']),
      createdAt: _readDateTime(map['created_at']),
      updatedAt: _readDateTime(map['updated_at']),
      metadataJson: _readString(map['metadata_json']),
    );
  }

  Map<String, dynamic> toJson() => toMap();

  factory ContactModel.fromJson(Map<String, dynamic> json) {
    return ContactModel.fromMap(json);
  }

  static List<ContactPhoneNumber> _decodePhoneNumbers(dynamic value) {
    if (value == null) return const [];

    try {
      final decoded = value is String ? jsonDecode(value) : value;

      if (decoded is! List) return const [];

      return decoded
          .whereType<Map>()
          .map(
            (item) => ContactPhoneNumber.fromMap(
          Map<String, dynamic>.from(item),
        ),
      )
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static List<ContactEmail> _decodeEmails(dynamic value) {
    if (value == null) return const [];

    try {
      final decoded = value is String ? jsonDecode(value) : value;

      if (decoded is! List) return const [];

      return decoded
          .whereType<Map>()
          .map(
            (item) => ContactEmail.fromMap(
          Map<String, dynamic>.from(item),
        ),
      )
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

  @override
  String toString() {
    return 'ContactModel('
        'id: $id, '
        'displayName: $displayName, '
        'phoneNumbers: ${phoneNumbers.length}, '
        'emails: ${emails.length}, '
        'isFavorite: $isFavorite, '
        'isDeviceContact: $isDeviceContact, '
        'isBlocked: $isBlocked'
        ')';
  }
}

/// Represents one phone number belonging to a contact.
class ContactPhoneNumber {
  const ContactPhoneNumber({
    required this.number,
    this.label = 'Other',
    this.isPrimary = false,
    this.normalizedNumber,
  });

  final String number;
  final String label;
  final bool isPrimary;
  final String? normalizedNumber;

  bool get hasNumber => number.trim().isNotEmpty;

  List<String> validate() {
    final errors = <String>[];

    if (number.trim().isEmpty) {
      errors.add('Phone number cannot be empty.');
    }

    if (number.trim().length > 50) {
      errors.add('Phone number is too long.');
    }

    if (label.trim().isEmpty) {
      errors.add('Phone number label cannot be empty.');
    }

    return errors;
  }

  ContactPhoneNumber copyWith({
    String? number,
    String? label,
    bool? isPrimary,
    String? normalizedNumber,
  }) {
    return ContactPhoneNumber(
      number: number ?? this.number,
      label: label ?? this.label,
      isPrimary: isPrimary ?? this.isPrimary,
      normalizedNumber: normalizedNumber ?? this.normalizedNumber,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'number': number,
      'label': label,
      'is_primary': isPrimary,
      'normalized_number': normalizedNumber,
    };
  }

  factory ContactPhoneNumber.fromMap(Map<String, dynamic> map) {
    return ContactPhoneNumber(
      number: map['number']?.toString() ?? '',
      label: map['label']?.toString() ?? 'Other',
      isPrimary: _readBool(map['is_primary']),
      normalizedNumber: map['normalized_number']?.toString(),
    );
  }

  static bool _readBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;

    final normalized = value?.toString().toLowerCase();

    return normalized == 'true' || normalized == '1';
  }
}

/// Represents one email address belonging to a contact.
class ContactEmail {
  const ContactEmail({
    required this.address,
    this.label = 'Other',
    this.isPrimary = false,
  });

  final String address;
  final String label;
  final bool isPrimary;

  bool get hasAddress => address.trim().isNotEmpty;

  List<String> validate() {
    final errors = <String>[];

    if (address.trim().isEmpty) {
      errors.add('Email address cannot be empty.');
    } else {
      final emailPattern = RegExp(
        r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
      );

      if (!emailPattern.hasMatch(address.trim())) {
        errors.add('Email address is invalid.');
      }
    }

    if (label.trim().isEmpty) {
      errors.add('Email label cannot be empty.');
    }

    return errors;
  }

  ContactEmail copyWith({
    String? address,
    String? label,
    bool? isPrimary,
  }) {
    return ContactEmail(
      address: address ?? this.address,
      label: label ?? this.label,
      isPrimary: isPrimary ?? this.isPrimary,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'address': address,
      'label': label,
      'is_primary': isPrimary,
    };
  }

  factory ContactEmail.fromMap(Map<String, dynamic> map) {
    return ContactEmail(
      address: map['address']?.toString() ?? '',
      label: map['label']?.toString() ?? 'Other',
      isPrimary: _readBool(map['is_primary']),
    );
  }

  static bool _readBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;

    final normalized = value?.toString().toLowerCase();

    return normalized == 'true' || normalized == '1';
  }
}
