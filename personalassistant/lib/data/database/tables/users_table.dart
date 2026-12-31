
import 'package:drift/drift.dart';

/// Stores locally registered user accounts for Kutty.
///
/// Authentication is completely local:
/// - No Firebase authentication.
/// - No Supabase authentication.
/// - No remote user database.
/// - No cloud password storage.
///
/// Security:
/// - Never store plaintext passwords.
/// - Store only secure password hashes.
/// - Use Argon2id through a vetted password-hashing implementation.
/// - Keep encryption keys in Android Keystore-backed secure storage.
/// - Never store encryption keys in this table.
///
/// User-specific records in other tables should reference [id].
@DataClassName('AppUser')
class UsersTable extends Table {
  /// Unique local database ID.
  IntColumn get id => integer().autoIncrement()();

  /// User's full name.
  TextColumn get fullName =>
      text().named('full_name')();

  /// Normalized full name for searching.
  TextColumn get normalizedFullName =>
      text().named('normalized_full_name')();

  /// Username entered during registration.
  TextColumn get username => text()();

  /// Lowercase, trimmed username used for login.
  TextColumn get normalizedUsername =>
      text().named('normalized_username')();

  /// Optional local profile email.
  ///
  /// This is not an email verification mechanism.
  TextColumn get email => text().nullable()();

  /// Normalized email for case-insensitive lookup.
  TextColumn get normalizedEmail =>
      text().named('normalized_email').nullable()();

  /// Secure password hash.
  ///
  /// Store an encoded Argon2id hash including its salt
  /// and parameters. Never store a plaintext password.
  TextColumn get passwordHash =>
      text().named('password_hash')();

  /// Optional secure recovery PIN hash.
  ///
  /// Hash separately and apply rate limiting.
  TextColumn get recoveryPinHash =>
      text().named('recovery_pin_hash').nullable()();

  /// Account status.
  ///
  /// Supported values:
  /// active, locked, disabled, pending_deletion.
  TextColumn get accountStatus => text()
      .named('account_status')
      .withDefault(const Constant('active'))();

  /// Whether the account is enabled.
  BoolColumn get isActive => boolean()
      .named('is_active')
      .withDefault(const Constant(true))();

  /// Whether the user must change their password.
  BoolColumn get mustChangePassword => boolean()
      .named('must_change_password')
      .withDefault(const Constant(false))();

  /// Consecutive failed login attempts.
  IntColumn get failedLoginAttempts => integer()
      .named('failed_login_attempts')
      .withDefault(const Constant(0))();

  /// Temporary account lock expiry.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lockedUntil =>
      integer().named('locked_until').nullable()();

  /// Last successful login timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lastLoginAt =>
      integer().named('last_login_at').nullable()();

  /// Last failed login timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lastFailedLoginAt =>
      integer().named('last_failed_login_at').nullable()();

  /// Last password change timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get passwordChangedAt =>
      integer().named('password_changed_at').nullable()();

  /// Number of successful logins.
  IntColumn get loginCount => integer()
      .named('login_count')
      .withDefault(const Constant(0))();

  /// Optional local profile image path.
  ///
  /// This must be a local file reference, not a remote URL.
  TextColumn get profileImagePath =>
      text().named('profile_image_path').nullable()();

  /// Optional profile description.
  TextColumn get bio => text().nullable()();

  /// Whether this is the first account registered
  /// on this local installation.
  ///
  /// This is informational, not a security role.
  BoolColumn get isFirstAccount => boolean()
      .named('is_first_account')
      .withDefault(const Constant(false))();

  /// Whether initial account setup is complete.
  BoolColumn get isSetupCompleted => boolean()
      .named('is_setup_completed')
      .withDefault(const Constant(false))();

  /// Whether the local privacy notice was accepted.
  ///
  /// This does not grant Android permissions or special access.
  BoolColumn get privacyNoticeAccepted => boolean()
      .named('privacy_notice_accepted')
      .withDefault(const Constant(false))();

  /// Privacy notice acceptance timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get privacyNoticeAcceptedAt =>
      integer().named('privacy_notice_accepted_at').nullable()();

  /// Last successful local account verification timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get lastVerifiedAt =>
      integer().named('last_verified_at').nullable()();

  /// Account creation timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get createdAt =>
      integer().named('created_at')();

  /// Last account update timestamp.
  ///
  /// UTC epoch milliseconds.
  IntColumn get updatedAt =>
      integer().named('updated_at')();

  /// Account deletion timestamp.
  ///
  /// UTC epoch milliseconds.
  ///
  /// The account deletion service must also remove associated
  /// records, files, preferences and encryption keys.
  IntColumn get deletedAt =>
      integer().named('deleted_at').nullable()();

  @override
  String get tableName => 'users';

  @override
  Set<Column> get primaryKey => {id};

  /// Prevent duplicate usernames and duplicate non-null emails.
  ///
  /// SQLite permits multiple NULL values in a unique constraint,
  /// so users without an email can still register.
  @override
  List<Set<Column>> get uniqueKeys => [
    {normalizedUsername},
    {normalizedEmail},
  ];

  /// Indexes for authentication and account lookup.
  ///
  /// Note: normalizedUsername and normalizedEmail are already
  /// indexed by their unique constraints. Avoid creating duplicate
  /// indexes for those columns.
  @override
  List<Set<Column>> get indexes => [
    {accountStatus, isActive},
    {createdAt},
  ];
}
