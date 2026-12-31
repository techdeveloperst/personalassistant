
import 'dart:convert';

/// Represents a locally registered Kutty user.
///
/// Security rules:
/// - Never store a plain-text password.
/// - Never store a plain-text recovery PIN.
/// - Store only password/PIN hashes and their salts.
/// - Password hashing and verification belong in AuthService.
/// - Encryption keys belong in Android Keystore, not this model.
///
/// userId:
/// - Use 0 for a new user before database insertion.
/// - The local database assigns the actual positive ID.
/// - Persisted users must always have userId > 0.
class UserModel {
  const UserModel({
    required this.userId,
    required this.fullName,
    required this.username,
    required this.passwordHash,
    required this.passwordSalt,
    required this.createdAt,
    required this.updatedAt,
    this.email,
    this.recoveryPinHash,
    this.recoveryPinSalt,
    this.isActive = true,
    this.isEmailVerified = false,
    this.failedLoginAttempts = 0,
    this.lockedUntil,
    this.lastLoginAt,
    this.lastPasswordChangedAt,
    this.lastRecoveryPinChangedAt,
    this.metadataJson,
  });

  // ---------------------------------------------------------------------------
  // Identity
  // ---------------------------------------------------------------------------

  /// Local database user ID.
  ///
  /// 0 means the user has not yet been inserted into the database.
  final int userId;

  /// User's full display name.
  final String fullName;

  /// Unique username.
  ///
  /// The repository should enforce uniqueness using a normalized value.
  final String username;

  /// Optional email address.
  final String? email;

  // ---------------------------------------------------------------------------
  // Authentication credentials
  // ---------------------------------------------------------------------------

  /// Encoded Argon2id password hash.
  ///
  /// Never store a plain-text password here.
  final String passwordHash;

  /// Password salt used when generating passwordHash.
  final String passwordSalt;

  /// Optional encoded recovery PIN hash.
  ///
  /// Never store the original PIN.
  final String? recoveryPinHash;

  /// Salt used when generating recoveryPinHash.
  final String? recoveryPinSalt;

  // ---------------------------------------------------------------------------
  // Account status
  // ---------------------------------------------------------------------------

  final bool isActive;

  /// This is local account metadata only.
  /// It does not imply that an email verification service exists.
  final bool isEmailVerified;

  /// Number of consecutive failed login attempts.
  final int failedLoginAttempts;

  /// Account lock expiry, if temporarily locked.
  final DateTime? lockedUntil;

  // ---------------------------------------------------------------------------
  // Timestamps
  // ---------------------------------------------------------------------------

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastLoginAt;
  final DateTime? lastPasswordChangedAt;
  final DateTime? lastRecoveryPinChangedAt;

  // ---------------------------------------------------------------------------
  // Optional metadata
  // ---------------------------------------------------------------------------

  /// Optional JSON metadata.
  ///
  /// Do not put passwords, PINs, tokens, encryption keys, or other secrets
  /// in this field.
  final String? metadataJson;

  // ---------------------------------------------------------------------------
  // Computed properties
  // ---------------------------------------------------------------------------

  bool get hasValidId => userId > 0;

  bool get hasEmail => email != null && email!.trim().isNotEmpty;

  bool get hasRecoveryPin =>
      recoveryPinHash != null &&
          recoveryPinHash!.isNotEmpty &&
          recoveryPinSalt != null &&
          recoveryPinSalt!.isNotEmpty;

  bool get isLocked {
    final expiry = lockedUntil;

    return expiry != null && expiry.isAfter(DateTime.now());
  }

  bool get isLoginAllowed => isActive && !isLocked;

  String get normalizedUsername => username.trim().toLowerCase();

  String? get normalizedEmail {
    final value = email?.trim().toLowerCase();

    if (value == null || value.isEmpty) {
      return null;
    }

    return value;
  }

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  /// Returns validation errors.
  ///
  /// Use this before inserting a newly registered user.
  /// For a new user, userId may be 0.
  List<String> validate({
    bool requirePersistedId = false,
  }) {
    final errors = <String>[];

    if (requirePersistedId && userId <= 0) {
      errors.add('A valid persisted user ID is required.');
    }

    if (userId < 0) {
      errors.add('User ID cannot be negative.');
    }

    if (fullName.trim().isEmpty) {
      errors.add('Full name is required.');
    }

    if (fullName.trim().length > 100) {
      errors.add('Full name cannot exceed 100 characters.');
    }

    final normalizedUser = normalizedUsername;

    if (normalizedUser.isEmpty) {
      errors.add('Username is required.');
    } else if (normalizedUser.length < 3) {
      errors.add('Username must contain at least 3 characters.');
    } else if (normalizedUser.length > 30) {
      errors.add('Username cannot exceed 30 characters.');
    } else if (!RegExp(r'^[a-z0-9._]+$').hasMatch(normalizedUser)) {
      errors.add(
        'Username can contain lowercase letters, numbers, dots and underscores only.',
      );
    }

    final normalizedMail = normalizedEmail;

    if (normalizedMail != null &&
        !RegExp(
          r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
        ).hasMatch(normalizedMail)) {
      errors.add('Enter a valid email address.');
    }

    if (passwordHash.trim().isEmpty) {
      errors.add('Password hash is required.');
    }

    if (passwordSalt.trim().isEmpty) {
      errors.add('Password salt is required.');
    }

    if (failedLoginAttempts < 0) {
      errors.add('Failed login attempts cannot be negative.');
    }

    final hasPinHash =
        recoveryPinHash != null && recoveryPinHash!.isNotEmpty;

    final hasPinSalt =
        recoveryPinSalt != null && recoveryPinSalt!.isNotEmpty;

    if (hasPinHash != hasPinSalt) {
      errors.add(
        'Recovery PIN hash and salt must either both exist or both be empty.',
      );
    }

    if (metadataJson != null && metadataJson!.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(metadataJson!);

        if (decoded is! Map<String, dynamic>) {
          errors.add('Metadata must be a JSON object.');
        }
      } catch (_) {
        errors.add('Metadata must contain valid JSON.');
      }
    }

    if (updatedAt.isBefore(createdAt)) {
      errors.add('Updated date cannot be earlier than created date.');
    }

    return errors;
  }

  bool get isValid => validate().isEmpty;

  // ---------------------------------------------------------------------------
  // Copy with
  // ---------------------------------------------------------------------------

  /// Creates a modified copy of this user.
  ///
  /// Use the clear flags to explicitly remove nullable values.
  UserModel copyWith({
    int? userId,
    String? fullName,
    String? username,
    String? email,
    bool clearEmail = false,
    String? passwordHash,
    String? passwordSalt,
    String? recoveryPinHash,
    bool clearRecoveryPin = false,
    String? recoveryPinSalt,
    bool? isActive,
    bool? isEmailVerified,
    int? failedLoginAttempts,
    DateTime? lockedUntil,
    bool clearLockedUntil = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastLoginAt,
    bool clearLastLoginAt = false,
    DateTime? lastPasswordChangedAt,
    bool clearLastPasswordChangedAt = false,
    DateTime? lastRecoveryPinChangedAt,
    bool clearLastRecoveryPinChangedAt = false,
    String? metadataJson,
    bool clearMetadataJson = false,
  }) {
    return UserModel(
      userId: userId ?? this.userId,
      fullName: fullName ?? this.fullName,
      username: username ?? this.username,
      email: clearEmail ? null : (email ?? this.email),
      passwordHash: passwordHash ?? this.passwordHash,
      passwordSalt: passwordSalt ?? this.passwordSalt,
      recoveryPinHash: clearRecoveryPin
          ? null
          : (recoveryPinHash ?? this.recoveryPinHash),
      recoveryPinSalt: clearRecoveryPin
          ? null
          : (recoveryPinSalt ?? this.recoveryPinSalt),
      isActive: isActive ?? this.isActive,
      isEmailVerified: isEmailVerified ?? this.isEmailVerified,
      failedLoginAttempts:
      failedLoginAttempts ?? this.failedLoginAttempts,
      lockedUntil: clearLockedUntil
          ? null
          : (lockedUntil ?? this.lockedUntil),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastLoginAt:
      clearLastLoginAt ? null : (lastLoginAt ?? this.lastLoginAt),
      lastPasswordChangedAt: clearLastPasswordChangedAt
          ? null
          : (lastPasswordChangedAt ?? this.lastPasswordChangedAt),
      lastRecoveryPinChangedAt: clearLastRecoveryPinChangedAt
          ? null
          : (lastRecoveryPinChangedAt ?? this.lastRecoveryPinChangedAt),
      metadataJson:
      clearMetadataJson ? null : (metadataJson ?? this.metadataJson),
    );
  }

  // ---------------------------------------------------------------------------
  // Database serialization
  // ---------------------------------------------------------------------------

  /// Converts the model into a database-compatible map.
  ///
  /// These keys are the proposed column names for the local users table.
  /// Keep them consistent with your actual database schema.
  ///
  /// When inserting a new user, userId = 0 becomes null so that SQLite
  /// can generate the ID when the column is INTEGER PRIMARY KEY AUTOINCREMENT.
  Map<String, dynamic> toMap({
    bool includeId = true,
  }) {
    return {
      if (includeId) 'user_id': userId == 0 ? null : userId,
      'full_name': fullName.trim(),
      'username': normalizedUsername,
      'email': normalizedEmail,
      'password_hash': passwordHash,
      'password_salt': passwordSalt,
      'recovery_pin_hash': recoveryPinHash,
      'recovery_pin_salt': recoveryPinSalt,
      'is_active': isActive ? 1 : 0,
      'is_email_verified': isEmailVerified ? 1 : 0,
      'failed_login_attempts': failedLoginAttempts,
      'locked_until': lockedUntil?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'last_login_at': lastLoginAt?.toIso8601String(),
      'last_password_changed_at':
      lastPasswordChangedAt?.toIso8601String(),
      'last_recovery_pin_changed_at':
      lastRecoveryPinChangedAt?.toIso8601String(),
      'metadata_json': metadataJson,
    };
  }

  /// Creates a UserModel from a database row.
  ///
  /// Supports SQLite bool values stored as 0/1 and bool values.
  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      userId: _readInt(map['user_id']),
      fullName: _readString(map['full_name']),
      username: _readString(map['username']),
      email: _readNullableString(map['email']),
      passwordHash: _readString(map['password_hash']),
      passwordSalt: _readString(map['password_salt']),
      recoveryPinHash: _readNullableString(
        map['recovery_pin_hash'],
      ),
      recoveryPinSalt: _readNullableString(
        map['recovery_pin_salt'],
      ),
      isActive: _readBool(map['is_active'], defaultValue: true),
      isEmailVerified: _readBool(
        map['is_email_verified'],
        defaultValue: false,
      ),
      failedLoginAttempts: _readInt(
        map['failed_login_attempts'],
      ),
      lockedUntil: _readNullableDateTime(map['locked_until']),
      createdAt: _readDateTime(map['created_at']),
      updatedAt: _readDateTime(map['updated_at']),
      lastLoginAt: _readNullableDateTime(map['last_login_at']),
      lastPasswordChangedAt: _readNullableDateTime(
        map['last_password_changed_at'],
      ),
      lastRecoveryPinChangedAt: _readNullableDateTime(
        map['last_recovery_pin_changed_at'],
      ),
      metadataJson: _readNullableString(map['metadata_json']),
    );
  }

  // ---------------------------------------------------------------------------
  // JSON serialization
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() => toMap();

  factory UserModel.fromJson(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'User JSON must be an object.',
      );
    }

    return UserModel.fromMap(decoded);
  }

  String toJsonString() => jsonEncode(toJson());

  // ---------------------------------------------------------------------------
  // Safe debug output
  // ---------------------------------------------------------------------------

  /// Do not expose password hashes, salts or recovery credentials in logs.
  @override
  String toString() {
    return 'UserModel('
        'userId: $userId, '
        'fullName: $fullName, '
        'username: $username, '
        'email: ${email == null ? "not set" : "set"}, '
        'isActive: $isActive, '
        'isLocked: $isLocked, '
        'hasRecoveryPin: $hasRecoveryPin'
        ')';
  }

  // ---------------------------------------------------------------------------
  // Parsing helpers
  // ---------------------------------------------------------------------------

  static String _readString(dynamic value) {
    return value?.toString() ?? '';
  }

  static String? _readNullableString(dynamic value) {
    if (value == null) return null;

    final result = value.toString().trim();

    return result.isEmpty ? null : result;
  }

  static int _readInt(dynamic value) {
    if (value == null) return 0;

    if (value is int) return value;

    if (value is num) return value.toInt();

    return int.tryParse(value.toString()) ?? 0;
  }

  static bool _readBool(
      dynamic value, {
        required bool defaultValue,
      }) {
    if (value == null) return defaultValue;

    if (value is bool) return value;

    if (value is num) return value != 0;

    final normalized = value.toString().trim().toLowerCase();

    if (normalized == 'true' || normalized == '1') {
      return true;
    }

    if (normalized == 'false' || normalized == '0') {
      return false;
    }

    return defaultValue;
  }

  static DateTime _readDateTime(dynamic value) {
    if (value is DateTime) return value;

    if (value == null) {
      throw const FormatException(
        'Required user timestamp is missing.',
      );
    }

    final parsed = DateTime.tryParse(value.toString());

    if (parsed == null) {
      throw FormatException(
        'Invalid user timestamp: $value',
      );
    }

    return parsed;
  }

  static DateTime? _readNullableDateTime(dynamic value) {
    if (value == null) return null;

    if (value is DateTime) return value;

    final normalized = value.toString().trim();

    if (normalized.isEmpty) return null;

    final parsed = DateTime.tryParse(normalized);

    if (parsed == null) {
      throw FormatException(
        'Invalid optional user timestamp: $value',
      );
    }

    return parsed;
  }
}
