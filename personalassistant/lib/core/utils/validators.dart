
/// Validation utilities for Personal Assistant – Kutty.
///
/// Responsibilities:
/// - Local account registration and login validation.
/// - Name, username, email and password validation.
/// - Password confirmation and recovery PIN validation.
/// - Phone number and contact validation.
/// - Assistant name and wake phrase validation.
/// - Notes, reminders, alarms and custom command validation.
///
/// This file contains only validation logic. It does not access the
/// database, secure storage, Android permissions or network.

abstract final class Validators {
  // ---------------------------------------------------------------------------
  // Validation limits
  // ---------------------------------------------------------------------------

  static const int minNameLength = 2;
  static const int maxNameLength = 60;

  static const int minUsernameLength = 3;
  static const int maxUsernameLength = 30;

  static const int minPasswordLength = 8;
  static const int maxPasswordLength = 128;

  static const int recoveryPinLength = 6;

  static const int minAssistantNameLength = 2;
  static const int maxAssistantNameLength = 30;

  static const int minWakePhraseLength = 3;
  static const int maxWakePhraseLength = 60;

  static const int maxNoteTitleLength = 100;
  static const int maxNoteContentLength = 10000;

  static const int maxCommandNameLength = 60;
  static const int maxCommandPhraseLength = 100;

  static const int maxCategoryLength = 40;

  // ---------------------------------------------------------------------------
  // Common validation helpers
  // ---------------------------------------------------------------------------

  static String? required(
      String? value, {
        String fieldName = 'This field',
      }) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName is required.';
    }

    return null;
  }

  static String? minLength(
      String? value,
      int minimum, {
        String fieldName = 'This field',
      }) {
    if (value == null || value.trim().length < minimum) {
      return '$fieldName must contain at least $minimum characters.';
    }

    return null;
  }

  static String? maxLength(
      String? value,
      int maximum, {
        String fieldName = 'This field',
      }) {
    if (value != null && value.trim().length > maximum) {
      return '$fieldName cannot exceed $maximum characters.';
    }

    return null;
  }

  static String? validateLength(
      String? value, {
        required int minimum,
        required int maximum,
        required String fieldName,
      }) {
    final requiredError = required(
      value,
      fieldName: fieldName,
    );

    if (requiredError != null) return requiredError;

    final text = value!.trim();

    if (text.length < minimum) {
      return '$fieldName must contain at least $minimum characters.';
    }

    if (text.length > maximum) {
      return '$fieldName cannot exceed $maximum characters.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Full name validation
  // ---------------------------------------------------------------------------

  static String? fullName(String? value) {
    final requiredError = required(
      value,
      fieldName: 'Full name',
    );

    if (requiredError != null) return requiredError;

    final name = value!.trim();

    if (name.length < minNameLength) {
      return 'Full name must contain at least $minNameLength characters.';
    }

    if (name.length > maxNameLength) {
      return 'Full name cannot exceed $maxNameLength characters.';
    }

    // Allow letters from different languages, spaces, apostrophes and hyphens.
    final validName = RegExp(
      r"^[\p{L}\p{M}]+(?:[ '\-][\p{L}\p{M}]+)*$",
      unicode: true,
    );

    if (!validName.hasMatch(name)) {
      return 'Enter a valid name.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Username validation
  // ---------------------------------------------------------------------------

  static String? username(String? value) {
    final requiredError = required(
      value,
      fieldName: 'Username',
    );

    if (requiredError != null) return requiredError;

    final name = value!.trim();

    if (name.length < minUsernameLength) {
      return 'Username must contain at least $minUsernameLength characters.';
    }

    if (name.length > maxUsernameLength) {
      return 'Username cannot exceed $maxUsernameLength characters.';
    }

    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(name)) {
      return 'Use only letters, numbers and underscores.';
    }

    if (RegExp(r'^[0-9_]+$').hasMatch(name)) {
      return 'Username must contain at least one letter.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Email validation
  // ---------------------------------------------------------------------------

  static String? email(
      String? value, {
        bool requiredField = false,
      }) {
    if (value == null || value.trim().isEmpty) {
      return requiredField ? 'Email address is required.' : null;
    }

    final address = value.trim();

    if (address.length > 254) {
      return 'Email address is too long.';
    }

    final emailPattern = RegExp(
      r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@"
      r"[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?"
      r"(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$",
    );

    if (!emailPattern.hasMatch(address)) {
      return 'Enter a valid email address.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Password validation
  // ---------------------------------------------------------------------------

  static String? password(String? value) {
    final requiredError = required(
      value,
      fieldName: 'Password',
    );

    if (requiredError != null) return requiredError;

    final passwordValue = value!;

    if (passwordValue.length < minPasswordLength) {
      return 'Password must contain at least $minPasswordLength characters.';
    }

    if (passwordValue.length > maxPasswordLength) {
      return 'Password cannot exceed $maxPasswordLength characters.';
    }

    if (passwordValue.contains(RegExp(r'\s'))) {
      return 'Password cannot contain spaces.';
    }

    if (!RegExp(r'[A-Z]').hasMatch(passwordValue)) {
      return 'Include at least one uppercase letter.';
    }

    if (!RegExp(r'[a-z]').hasMatch(passwordValue)) {
      return 'Include at least one lowercase letter.';
    }

    if (!RegExp(r'[0-9]').hasMatch(passwordValue)) {
      return 'Include at least one number.';
    }

    if (!RegExp(r'[^a-zA-Z0-9]').hasMatch(passwordValue)) {
      return 'Include at least one special character.';
    }

    return null;
  }

  static String? confirmPassword(
      String? value, {
        required String originalPassword,
      }) {
    final requiredError = required(
      value,
      fieldName: 'Confirm password',
    );

    if (requiredError != null) return requiredError;

    if (value != originalPassword) {
      return 'Passwords do not match.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Login validation
  // ---------------------------------------------------------------------------

  static String? loginIdentifier(String? value) {
    return required(
      value,
      fieldName: 'Username or email',
    );
  }

  static String? loginPassword(String? value) {
    return required(
      value,
      fieldName: 'Password',
    );
  }

  // ---------------------------------------------------------------------------
  // Recovery PIN validation
  // ---------------------------------------------------------------------------

  static String? recoveryPin(
      String? value, {
        bool requiredField = false,
      }) {
    if (value == null || value.trim().isEmpty) {
      return requiredField ? 'Recovery PIN is required.' : null;
    }

    final pin = value.trim();

    if (pin.length != recoveryPinLength) {
      return 'Recovery PIN must contain exactly $recoveryPinLength digits.';
    }

    if (!RegExp(r'^[0-9]+$').hasMatch(pin)) {
      return 'Recovery PIN must contain only numbers.';
    }

    if (RegExp(r'^(\d)\1+$').hasMatch(pin)) {
      return 'Choose a less predictable recovery PIN.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Phone number validation
  // ---------------------------------------------------------------------------

  static String? phoneNumber(
      String? value, {
        bool requiredField = false,
      }) {
    if (value == null || value.trim().isEmpty) {
      return requiredField ? 'Phone number is required.' : null;
    }

    final phone = value.trim();

    // Accept an optional country code and common phone separators.
    final normalized = phone.replaceAll(
      RegExp(r'[\s()\-]'),
      '',
    );

    if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(normalized)) {
      return 'Enter a valid phone number.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Assistant personalisation
  // ---------------------------------------------------------------------------

  static String? assistantName(String? value) {
    return validateLength(
      value,
      minimum: minAssistantNameLength,
      maximum: maxAssistantNameLength,
      fieldName: 'Assistant name',
    );
  }

  static String? wakePhrase(String? value) {
    final error = validateLength(
      value,
      minimum: minWakePhraseLength,
      maximum: maxWakePhraseLength,
      fieldName: 'Wake phrase',
    );

    if (error != null) return error;

    final phrase = value!.trim();

    if (!RegExp(r'^[\p{L}\p{M}\p{N} ]+$', unicode: true)
        .hasMatch(phrase)) {
      return 'Wake phrase can contain letters, numbers and spaces only.';
    }

    if (phrase.split(RegExp(r'\s+')).length > 8) {
      return 'Wake phrase cannot contain more than 8 words.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Notes validation
  // ---------------------------------------------------------------------------

  static String? noteTitle(String? value) {
    return validateLength(
      value,
      minimum: 1,
      maximum: maxNoteTitleLength,
      fieldName: 'Note title',
    );
  }

  static String? noteContent(
      String? value, {
        bool requiredField = true,
      }) {
    if (value == null || value.trim().isEmpty) {
      return requiredField ? 'Note content is required.' : null;
    }

    if (value.trim().length > maxNoteContentLength) {
      return 'Note content cannot exceed $maxNoteContentLength characters.';
    }

    return null;
  }

  static String? category(
      String? value, {
        bool requiredField = false,
      }) {
    if (value == null || value.trim().isEmpty) {
      return requiredField ? 'Category is required.' : null;
    }

    if (value.trim().length > maxCategoryLength) {
      return 'Category cannot exceed $maxCategoryLength characters.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Reminder and alarm validation
  // ---------------------------------------------------------------------------

  static String? reminderTitle(String? value) {
    return validateLength(
      value,
      minimum: 1,
      maximum: 100,
      fieldName: 'Reminder title',
    );
  }

  static String? alarmLabel(
      String? value, {
        bool requiredField = false,
      }) {
    if (value == null || value.trim().isEmpty) {
      return requiredField ? 'Alarm label is required.' : null;
    }

    if (value.trim().length > 60) {
      return 'Alarm label cannot exceed 60 characters.';
    }

    return null;
  }

  static String? time(String? value) {
    final requiredError = required(
      value,
      fieldName: 'Time',
    );

    if (requiredError != null) return requiredError;

    final input = value!.trim();

    final twentyFourHour = RegExp(
      r'^([01]?\d|2[0-3]):([0-5]\d)$',
    );

    final twelveHour = RegExp(
      r'^(0?[1-9]|1[0-2]):([0-5]\d)\s?(AM|PM)$',
      caseSensitive: false,
    );

    if (!twentyFourHour.hasMatch(input) &&
        !twelveHour.hasMatch(input)) {
      return 'Enter a valid time, such as 06:30 or 06:30 PM.';
    }

    return null;
  }

  static String? futureDateTime(
      DateTime? value, {
        String fieldName = 'Date and time',
      }) {
    if (value == null) {
      return '$fieldName is required.';
    }

    if (!value.isAfter(DateTime.now())) {
      return '$fieldName must be in the future.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Custom command validation
  // ---------------------------------------------------------------------------

  static String? commandName(String? value) {
    return validateLength(
      value,
      minimum: 2,
      maximum: maxCommandNameLength,
      fieldName: 'Command name',
    );
  }

  static String? commandPhrase(String? value) {
    return validateLength(
      value,
      minimum: 2,
      maximum: maxCommandPhraseLength,
      fieldName: 'Command phrase',
    );
  }

  static String? actionId(String? value) {
    final requiredError = required(
      value,
      fieldName: 'Action',
    );

    if (requiredError != null) return requiredError;

    if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]*$')
        .hasMatch(value!.trim())) {
      return 'Select a valid supported action.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Search validation
  // ---------------------------------------------------------------------------

  static String? searchQuery(
      String? value, {
        bool requiredField = false,
      }) {
    if (value == null || value.trim().isEmpty) {
      return requiredField ? 'Enter something to search.' : null;
    }

    if (value.trim().length > 200) {
      return 'Search text cannot exceed 200 characters.';
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // General helpers
  // ---------------------------------------------------------------------------

  static bool isValidEmail(String? value) {
    return email(value, requiredField: true) == null;
  }

  static bool isValidUsername(String? value) {
    return username(value) == null;
  }

  static bool isValidPassword(String? value) {
    return password(value) == null;
  }

  static bool isValidPhoneNumber(String? value) {
    return phoneNumber(value, requiredField: true) == null;
  }

  static bool isValidTime(String? value) {
    return time(value) == null;
  }

  static String normalizeUsername(String value) {
    return value.trim().toLowerCase();
  }

  static String normalizeEmail(String value) {
    return value.trim().toLowerCase();
  }

  static String normalizePhoneNumber(String value) {
    return value.replaceAll(
      RegExp(r'[\s()\-]'),
      '',
    );
  }

  static String normalizePhrase(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
  }
}
