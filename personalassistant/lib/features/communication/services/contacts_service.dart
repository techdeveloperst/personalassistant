import 'package:flutter/services.dart';

import '../models/contact_model.dart';

/// Permission state for accessing device contacts.
enum ContactsPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  unavailable,
}

/// Represents an error from the contacts service.
class ContactsServiceException implements Exception {
  const ContactsServiceException({
    required this.message,
    this.code,
    this.originalError,
  });

  final String message;
  final String? code;
  final Object? originalError;

  @override
  String toString() => message;
}

/// Result of loading contacts.
class ContactsLoadResult {
  const ContactsLoadResult({
    required this.contacts,
    required this.permissionStatus,
  });

  final List<ContactModel> contacts;
  final ContactsPermissionStatus permissionStatus;

  bool get hasContacts => contacts.isNotEmpty;
}

/// Contract for the native Android contacts implementation.
///
/// This makes the service testable without requiring a real Android device.
abstract class ContactsPlatform {
  Future<String?> checkPermission();

  Future<String?> requestPermission();

  Future<List<dynamic>> getContacts();

  Future<bool> isAvailable();
}

/// MethodChannel implementation for Android contacts.
class MethodChannelContactsPlatform implements ContactsPlatform {
  MethodChannelContactsPlatform({
    MethodChannel? channel,
  }) : _channel = channel ??
      const MethodChannel(
        'com.personalassistant.kutty/contacts',
      );

  final MethodChannel _channel;

  @override
  Future<String?> checkPermission() async {
    try {
      return await _channel.invokeMethod<String>('checkContactsPermission');
    } on MissingPluginException {
      return 'unavailable';
    } on PlatformException {
      return 'unavailable';
    } catch (_) {
      return 'unavailable';
    }
  }

  @override
  Future<String?> requestPermission() async {
    try {
      return await _channel.invokeMethod<String>('requestContactsPermission');
    } on MissingPluginException {
      return 'unavailable';
    } on PlatformException {
      return 'unavailable';
    } catch (_) {
      return 'unavailable';
    }
  }

  @override
  Future<List<dynamic>> getContacts() async {
    final result = await _channel.invokeMethod<List<dynamic>>(
      'getDeviceContacts',
    );

    return result ?? <dynamic>[];
  }

  @override
  Future<bool> isAvailable() async {
    try {
      return await _channel.invokeMethod<bool>(
        'isContactsAvailable',
      ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}

/// Main service for reading and searching device contacts.
///
/// Responsibilities:
/// - Android contact permission handling.
/// - Fetching contacts through MethodChannel.
/// - Mapping native contact records to ContactModel.
/// - Searching loaded contacts locally.
/// - Caching the most recently loaded contacts.
///
/// This service does not make calls or send messages.
class ContactsService {
  ContactsService({
    ContactsPlatform? platform,
  }) : _platform = platform ?? MethodChannelContactsPlatform();

  final ContactsPlatform _platform;

  List<ContactModel> _cachedContacts = [];

  ContactsPermissionStatus _permissionStatus =
      ContactsPermissionStatus.unavailable;

  bool _isLoading = false;

  List<ContactModel> get cachedContacts =>
      List.unmodifiable(_cachedContacts);

  ContactsPermissionStatus get permissionStatus => _permissionStatus;

  bool get isLoading => _isLoading;

  bool get hasContacts => _cachedContacts.isNotEmpty;

  /// Checks the current Android contacts permission.
  Future<ContactsPermissionStatus> checkPermission() async {
    try {
      final result = await _platform.checkPermission();

      _permissionStatus = _parsePermission(result);

      return _permissionStatus;
    } on MissingPluginException {
      _permissionStatus = ContactsPermissionStatus.unavailable;
      return _permissionStatus;
    } on PlatformException {
      _permissionStatus = ContactsPermissionStatus.unavailable;
      return _permissionStatus;
    } catch (_) {
      _permissionStatus = ContactsPermissionStatus.unavailable;
      return _permissionStatus;
    }
  }

  /// Requests Android contacts permission.
  ///
  /// This should be called in response to a user action.
  Future<ContactsPermissionStatus> requestPermission() async {
    try {
      final result = await _platform.requestPermission();

      _permissionStatus = _parsePermission(result);

      return _permissionStatus;
    } on MissingPluginException {
      _permissionStatus = ContactsPermissionStatus.unavailable;
      return _permissionStatus;
    } on PlatformException {
      _permissionStatus = ContactsPermissionStatus.unavailable;
      return _permissionStatus;
    } catch (_) {
      _permissionStatus = ContactsPermissionStatus.unavailable;
      return _permissionStatus;
    }
  }

  /// Loads all available device contacts.
  ///
  /// Permission is checked before reading contacts.
  Future<ContactsLoadResult> loadContacts({
    bool requestPermissionIfNeeded = false,
  }) async {
    if (_isLoading) {
      return ContactsLoadResult(
        contacts: cachedContacts,
        permissionStatus: _permissionStatus,
      );
    }

    _isLoading = true;

    try {
      var permission = await checkPermission();

      if (permission != ContactsPermissionStatus.granted &&
          requestPermissionIfNeeded) {
        permission = await requestPermission();
      }

      if (permission != ContactsPermissionStatus.granted) {
        _cachedContacts = [];

        return ContactsLoadResult(
          contacts: const [],
          permissionStatus: permission,
        );
      }

      final available = await _platform.isAvailable();

      if (!available) {
        throw const ContactsServiceException(
          message: 'Contacts are not available on this device.',
          code: 'CONTACTS_UNAVAILABLE',
        );
      }

      final rawContacts = await _platform.getContacts();

      final contacts = <ContactModel>[];

      for (final rawContact in rawContacts) {
        if (rawContact is! Map) continue;

        try {
          final contact = _mapNativeContact(rawContact);

          if (contact != null) {
            contacts.add(contact);
          }
        } catch (_) {
          // Ignore malformed individual contact records.
          // A single invalid record must not prevent loading other contacts.
        }
      }

      final uniqueContacts = <ContactModel>[];
      final seenKeys = <String>{};

      for (final contact in contacts) {
        final key = _contactDeduplicationKey(contact);
        if (seenKeys.add(key)) {
          uniqueContacts.add(contact);
        }
      }

      uniqueContacts.sort(
            (a, b) => a.firstDisplayName
            .toLowerCase()
            .compareTo(b.firstDisplayName.toLowerCase()),
      );

      _cachedContacts = uniqueContacts;

      return ContactsLoadResult(
        contacts: cachedContacts,
        permissionStatus: permission,
      );
    } on MissingPluginException catch (error) {
      throw ContactsServiceException(
        message: 'Android contacts integration is not connected yet.',
        code: 'CONTACTS_PLUGIN_MISSING',
        originalError: error,
      );
    } on PlatformException catch (error) {
      throw ContactsServiceException(
        message: error.message ?? 'Unable to read device contacts.',
        code: error.code,
        originalError: error,
      );
    } finally {
      _isLoading = false;
    }
  }

  /// Searches contacts by name, phone number or email.
  ///
  /// Search is performed locally on the already loaded contacts.
  /// No internet connection is required.
  List<ContactModel> searchContacts(String query) {
    final normalizedQuery = query.trim().toLowerCase();

    if (normalizedQuery.isEmpty) {
      return cachedContacts;
    }

    return _cachedContacts.where((contact) {
      final name = contact.firstDisplayName.toLowerCase();

      final phone =
      (contact.primaryPhoneNumber ?? '').toLowerCase();

      final email = (contact.primaryEmail ?? '').toLowerCase();

      if (name.contains(normalizedQuery) ||
          phone.contains(normalizedQuery) ||
          email.contains(normalizedQuery)) {
        return true;
      }

      return false;
    }).toList();
  }

  /// Returns all cached contacts.
  List<ContactModel> getAllContacts() {
    return cachedContacts;
  }

  /// Finds a contact by its displayed name.
  ///
  /// If multiple contacts have the same name, the first matching
  /// contact is returned.
  ContactModel? findByName(String name) {
    final query = name.trim().toLowerCase();

    if (query.isEmpty) return null;

    for (final contact in _cachedContacts) {
      if (contact.firstDisplayName.trim().toLowerCase() == query) {
        return contact;
      }
    }

    return null;
  }

  /// Finds a contact by phone number.
  ///
  /// Formatting characters such as spaces, hyphens and brackets
  /// are ignored during comparison.
  ContactModel? findByPhoneNumber(String phoneNumber) {
    final query = _normalizePhone(phoneNumber);

    if (query.isEmpty) return null;

    for (final contact in _cachedContacts) {
      final phone = contact.primaryPhoneNumber;

      if (phone == null) continue;

      if (_normalizePhone(phone) == query) {
        return contact;
      }
    }

    return null;
  }

  /// Finds a contact by email address.
  ContactModel? findByEmail(String email) {
    final query = email.trim().toLowerCase();

    if (query.isEmpty) return null;

    for (final contact in _cachedContacts) {
      if ((contact.primaryEmail ?? '').trim().toLowerCase() == query) {
        return contact;
      }
    }

    return null;
  }

  /// Clears cached contact information from memory.
  void clearCache() {
    _cachedContacts = [];
  }

  /// Converts a native Android contact map into ContactModel.
  ///
  /// Expected Android map structure:
  ///
  /// {
  ///   "displayName": "Example Person",
  ///   "phoneNumbers": [
  ///     {
  ///       "number": "+911234567890",
  ///       "isPrimary": true,
  ///       "label": "mobile"
  ///     }
  ///   ],
  ///   "emails": [
  ///     {
  ///       "address": "example@email.com",
  ///       "isPrimary": true,
  ///       "label": "work"
  ///     }
  ///   ]
  /// }
  ContactModel? _mapNativeContact(Map<dynamic, dynamic> raw) {
    final displayName = _readString(
      raw['displayName'] ?? raw['name'],
    ).trim();

    final phoneNumbers = _mapPhoneNumbers(
      raw['phoneNumbers'],
    );

    final emails = _mapEmails(
      raw['emails'],
    );

    if (displayName.isEmpty &&
        phoneNumbers.isEmpty &&
        emails.isEmpty) {
      return null;
    }

    return ContactModel(
      displayName: displayName.isEmpty
          ? _fallbackDisplayName(phoneNumbers, emails)
          : displayName,
      phoneNumbers: phoneNumbers,
      emails: emails,
      isDeviceContact: true,
    );
  }

  List<ContactPhoneNumber> _mapPhoneNumbers(dynamic value) {
    if (value is! List) return [];

    final result = <ContactPhoneNumber>[];

    for (final item in value) {
      if (item is! Map) continue;

      final number = _readString(item['number']).trim();

      if (number.isEmpty) continue;

      result.add(
        ContactPhoneNumber(
          number: number,
          isPrimary: _readBool(item['isPrimary']),
          label: _readString(item['label']).trim(),
        ),
      );
    }

    return result;
  }

  List<ContactEmail> _mapEmails(dynamic value) {
    if (value is! List) return [];

    final result = <ContactEmail>[];

    for (final item in value) {
      if (item is! Map) continue;

      final address = _readString(item['address']).trim();

      if (address.isEmpty) continue;

      result.add(
        ContactEmail(
          address: address,
          isPrimary: _readBool(item['isPrimary']),
          label: _readString(item['label']).trim(),
        ),
      );
    }

    return result;
  }

  String _contactDeduplicationKey(ContactModel contact) {
    final name = contact.firstDisplayName.trim().toLowerCase();
    final phones = contact.phoneNumbers
        .map((item) => _normalizePhone(item.number))
        .where((item) => item.isNotEmpty)
        .toList()
      ..sort();
    final emails = contact.emails
        .map((item) => item.address.trim().toLowerCase())
        .where((item) => item.isNotEmpty)
        .toList()
      ..sort();

    return '$name|${phones.join(',')}|${emails.join(',')}';
  }

  String _fallbackDisplayName(
      List<ContactPhoneNumber> phones,
      List<ContactEmail> emails,
      ) {
    if (phones.isNotEmpty) {
      return phones.first.number;
    }

    if (emails.isNotEmpty) {
      return emails.first.address;
    }

    return 'Unknown contact';
  }

  String _readString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  bool _readBool(dynamic value) {
    if (value is bool) return value;

    if (value is num) {
      return value != 0;
    }

    if (value is String) {
      return value.toLowerCase() == 'true' || value == '1';
    }

    return false;
  }

  String _normalizePhone(String value) {
    return value.replaceAll(RegExp(r'[^0-9]'), '');
  }

  ContactsPermissionStatus _parsePermission(String? value) {
    final normalized = value
        ?.trim()
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(' ', '_');

    switch (normalized) {
      case 'granted':
        return ContactsPermissionStatus.granted;

      case 'denied':
        return ContactsPermissionStatus.denied;

      case 'permanently_denied':
      case 'permanentlydenied':
      case 'permanent_denial':
        return ContactsPermissionStatus.permanentlyDenied;

      case 'restricted':
        return ContactsPermissionStatus.restricted;

      case 'unavailable':
      default:
        return ContactsPermissionStatus.unavailable;
    }
  }
}
