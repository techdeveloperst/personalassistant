import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Password hashing contract.
///
/// Implement this using Argon2id in a separate security service.
/// Never replace it with plain-text password comparison.
abstract interface class PasswordHashService {
  Future<String> hashPassword(String password);

  Future<bool> verifyPassword({
    required String password,
    required String passwordHash,
  });

  Future<String> hashRecoveryPin(String pin);

  Future<bool> verifyRecoveryPin({
    required String pin,
    required String pinHash,
  });
}

/// Authentication result statuses.
enum AuthStatus {
  success,
  invalidCredentials,
  accountLocked,
  accountInactive,
  usernameAlreadyExists,
  emailAlreadyExists,
  invalidInput,
  passwordMismatch,
  userNotFound,
  passwordIncorrect,
  recoveryPinIncorrect,
  accountDeleted,
  error,
}

/// Result returned by authentication operations.
class AuthResult {
  const AuthResult({
    required this.status,
    this.user,
    this.message,
    this.lockedUntil,
  });

  final AuthStatus status;
  final AppUser? user;
  final String? message;
  final DateTime? lockedUntil;

  bool get isSuccess =>
      status == AuthStatus.success ||
          status == AuthStatus.accountDeleted;

  bool get isFailure => !isSuccess;

  factory AuthResult.success(AppUser user) {
    return AuthResult(
      status: AuthStatus.success,
      user: user,
      message: 'Login successful.',
    );
  }

  factory AuthResult.failure(
      AuthStatus status,
      String message, {
        DateTime? lockedUntil,
      }) {
    return AuthResult(
      status: status,
      message: message,
      lockedUntil: lockedUntil,
    );
  }
}

/// Registration result.
class RegistrationResult {
  const RegistrationResult({
    required this.status,
    this.user,
    this.message,
  });

  final AuthStatus status;
  final AppUser? user;
  final String? message;

  bool get isSuccess => status == AuthStatus.success;
}

/// Local authentication repository for Kutty.
///
/// Responsibilities:
/// - Register local users.
/// - Authenticate users.
/// - Maintain the current in-memory user session.
/// - Change passwords.
/// - Verify recovery PINs.
/// - Delete local accounts after verification.
///
/// No remote authentication is used.
class AuthRepository {
  AuthRepository({
    required this._database,
    required this._passwordHashService,
    this.beforeAccountDeletion,
  });

  final AppDatabase _database;
  final PasswordHashService _passwordHashService;

  /// Optional cleanup hook.
  ///
  /// Use this to stop user-specific background services,
  /// cancel scheduled tasks and clean up user-owned files
  /// before deleting the account.
  final Future<void> Function(int userId)?
  beforeAccountDeletion;

  // ==========================================================
  // AUTHENTICATION CONFIGURATION
  // ==========================================================

  static const int maximumFailedAttempts = 5;

  static const Duration lockoutDuration =
  Duration(minutes: 15);

  static const int minimumPasswordLength = 8;

  // ==========================================================
  // SESSION
  // ==========================================================

  int? _currentUserId;

  /// Current authenticated local user ID.
  int? get currentUserId => _currentUserId;

  /// Whether a local user is currently authenticated.
  bool get isAuthenticated => _currentUserId != null;

  /// Verifies that [userId] is the currently authenticated local account.
  ///
  /// This is an identity/ownership check only; it does not grant access
  /// to Android permissions or another user's records.
  bool isCurrentUser(int userId) {
    return userId > 0 && _currentUserId == userId;
  }

  /// Retrieve the currently authenticated user.
  ///
  /// Returns null if no user is logged in or the account
  /// is no longer available.
  Future<AppUser?> getCurrentUser() async {
    final userId = _currentUserId;

    if (userId == null) {
      return null;
    }

    try {
      final user = await (_database.select(
        _database.usersTable,
      )..where((table) {
        return table.id.equals(userId);
      })).getSingleOrNull();

      if (user == null ||
          !user.isActive ||
          user.accountStatus != 'active' ||
          user.deletedAt != null) {
        _currentUserId = null;
        return null;
      }

      return user;
    } catch (_) {
      // Do not keep an authenticated session when its owner cannot
      // be verified against the local users table.
      _currentUserId = null;
      return null;
    }
  }

  // ==========================================================
  // REGISTRATION
  // ==========================================================

  Future<RegistrationResult> register({
    required String fullName,
    required String username,
    required String password,
    required String confirmPassword,
    String? email,
    String? recoveryPin,
  }) async {
    try {
      final cleanName = fullName.trim();
      final cleanUsername = username.trim();
      final normalizedUsername =
      _normalizeUsername(cleanUsername);

      final normalizedEmail = email == null ||
          email.trim().isEmpty
          ? null
          : _normalizeEmail(email);

      // ------------------------------------------------------
      // VALIDATION
      // ------------------------------------------------------

      if (cleanName.isEmpty ||
          cleanUsername.isEmpty ||
          password.isEmpty) {
        return const RegistrationResult(
          status: AuthStatus.invalidInput,
          message: 'Please complete all required fields.',
        );
      }

      if (password.length < minimumPasswordLength) {
        return const RegistrationResult(
          status: AuthStatus.invalidInput,
          message: 'Password must contain at least 8 characters.',
        );
      }

      if (password != confirmPassword) {
        return const RegistrationResult(
          status: AuthStatus.passwordMismatch,
          message: 'Passwords do not match.',
        );
      }

      if (normalizedUsername.isEmpty) {
        return const RegistrationResult(
          status: AuthStatus.invalidInput,
          message: 'Please enter a valid username.',
        );
      }

      if (normalizedEmail != null &&
          !_isValidEmail(normalizedEmail)) {
        return const RegistrationResult(
          status: AuthStatus.invalidInput,
          message: 'Please enter a valid email address.',
        );
      }

      if (recoveryPin != null &&
          recoveryPin.isNotEmpty &&
          !_isValidRecoveryPin(recoveryPin)) {
        return const RegistrationResult(
          status: AuthStatus.invalidInput,
          message: 'Recovery PIN must contain 6 digits.',
        );
      }

      // ------------------------------------------------------
      // HASH PASSWORD BEFORE STORAGE
      // ------------------------------------------------------

      final passwordHash =
      await _passwordHashService.hashPassword(password);

      final recoveryPinHash =
      recoveryPin == null || recoveryPin.isEmpty
          ? null
          : await _passwordHashService
          .hashRecoveryPin(recoveryPin);

      final now = DateTime.now();

      // ------------------------------------------------------
      // CREATE ACCOUNT TRANSACTIONALLY
      // ------------------------------------------------------

      final user = await _database.transaction(() async {
        final existingUsername = await (_database.select(
          _database.usersTable,
        )..where((table) {
          return table.normalizedUsername.equals(
            normalizedUsername,
          );
        })).getSingleOrNull();

        if (existingUsername != null) {
          throw const _AuthOperationException(
            AuthStatus.usernameAlreadyExists,
            'This username is already registered.',
          );
        }

        if (normalizedEmail != null) {
          final existingEmail = await (_database.select(
            _database.usersTable,
          )..where((table) {
            return table.normalizedEmail.equals(
              normalizedEmail,
            );
          })).getSingleOrNull();

          if (existingEmail != null) {
            throw const _AuthOperationException(
              AuthStatus.emailAlreadyExists,
              'This email is already registered.',
            );
          }
        }

        final existingUsers =
        await _database.select(_database.usersTable).get();

        final isFirstAccount = existingUsers.isEmpty;

        final companion = UsersTableCompanion.insert(
          fullName: cleanName,
          normalizedFullName: cleanName.toLowerCase(),
          username: cleanUsername,
          normalizedUsername: normalizedUsername,
          passwordHash: passwordHash,
          email: Value(normalizedEmail),
          normalizedEmail: Value(normalizedEmail),
          recoveryPinHash: Value(recoveryPinHash),
          isFirstAccount: Value(isFirstAccount),
          createdAt: now.millisecondsSinceEpoch,
          updatedAt: now.millisecondsSinceEpoch,
        );

        final userId = await _database
            .into(_database.usersTable)
            .insert(companion);

        return (_database.select(_database.usersTable)
          ..where((table) {
            return table.id.equals(userId);
          }))
            .getSingle();
      });

      // Registration also starts the local session.
      _currentUserId = user.id;

      return RegistrationResult(
        status: AuthStatus.success,
        user: user,
        message: 'Account created successfully.',
      );
    } on _AuthOperationException catch (error) {
      return RegistrationResult(
        status: error.status,
        message: error.message,
      );
    } catch (_) {
      return const RegistrationResult(
        status: AuthStatus.error,
        message: 'Unable to create your account. Please try again.',
      );
    }
  }

  // ==========================================================
  // LOGIN
  // ==========================================================

  Future<AuthResult> login({
    required String identifier,
    required String password,
  }) async {
    try {
      final cleanIdentifier = identifier.trim();

      if (cleanIdentifier.isEmpty || password.isEmpty) {
        return AuthResult.failure(
          AuthStatus.invalidInput,
          'Enter your username or email and password.',
        );
      }

      final normalizedIdentifier =
      cleanIdentifier.toLowerCase();

      // Search by normalised username or email.
      final user = await (_database.select(
        _database.usersTable,
      )..where((table) {
        return table.normalizedUsername.equals(
          normalizedIdentifier,
        ) |
        table.normalizedEmail.equals(
          normalizedIdentifier,
        );
      })).getSingleOrNull();

      if (user == null) {
        return AuthResult.failure(
          AuthStatus.invalidCredentials,
          'Invalid username or password.',
        );
      }

      if (!user.isActive ||
          user.accountStatus != 'active' ||
          user.deletedAt != null) {
        return AuthResult.failure(
          AuthStatus.accountInactive,
          'This account is inactive.',
        );
      }

      final now = DateTime.now();

      // ------------------------------------------------------
      // CHECK ACCOUNT LOCKOUT
      // ------------------------------------------------------

      final lockedUntil = user.lockedUntil == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(user.lockedUntil!, isUtc: true);

      if (lockedUntil != null &&
          lockedUntil.isAfter(now)) {
        return AuthResult.failure(
          AuthStatus.accountLocked,
          'Account temporarily locked. Please try again later.',
          lockedUntil: lockedUntil,
        );
      }

      // ------------------------------------------------------
      // VERIFY PASSWORD
      // ------------------------------------------------------

      final passwordMatches =
      await _passwordHashService.verifyPassword(
        password: password,
        passwordHash: user.passwordHash,
      );

      if (!passwordMatches) {
        final attempts = user.failedLoginAttempts + 1;

        final shouldLock =
            attempts >= maximumFailedAttempts;

        final newLockedUntil = shouldLock
            ? now.add(lockoutDuration)
            : null;

        await (_database.update(
          _database.usersTable,
        )..where((table) {
          return table.id.equals(user.id);
        })).write(
          UsersTableCompanion(
            failedLoginAttempts: Value(attempts),
            lastFailedLoginAt: Value(now.millisecondsSinceEpoch),
            lockedUntil: Value(newLockedUntil?.millisecondsSinceEpoch),
            updatedAt: Value(now.millisecondsSinceEpoch),
          ),
        );

        if (shouldLock) {
          return AuthResult.failure(
            AuthStatus.accountLocked,
            'Too many failed attempts. Account locked for 15 minutes.',
            lockedUntil: newLockedUntil,
          );
        }

        return AuthResult.failure(
          AuthStatus.invalidCredentials,
          'Invalid username or password.',
        );
      }

      // ------------------------------------------------------
      // SUCCESSFUL LOGIN
      // ------------------------------------------------------

      await (_database.update(
        _database.usersTable,
      )..where((table) {
        return table.id.equals(user.id);
      })).write(
        UsersTableCompanion(
          failedLoginAttempts: const Value(0),
          lockedUntil: const Value(null),
          lastLoginAt: Value(now.millisecondsSinceEpoch),
          lastVerifiedAt: Value(now.millisecondsSinceEpoch),
          loginCount: Value(user.loginCount + 1),
          updatedAt: Value(now.millisecondsSinceEpoch),
        ),
      );

      final updatedUser = await (_database.select(
        _database.usersTable,
      )..where((table) {
        return table.id.equals(user.id);
      })).getSingle();

      _currentUserId = updatedUser.id;

      return AuthResult.success(updatedUser);
    } catch (_) {
      return AuthResult.failure(
        AuthStatus.error,
        'Unable to log in. Please try again.',
      );
    }
  }

  // ==========================================================
  // LOGOUT
  // ==========================================================

  /// Clears the current in-memory authentication session.
  ///
  /// This does not delete the account or its data.
  Future<void> logout() async {
    _currentUserId = null;
  }

  // ==========================================================
  // PASSWORD CHANGE
  // ==========================================================

  Future<AuthResult> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmNewPassword,
  }) async {
    try {
      final userId = _currentUserId;

      if (userId == null) {
        return AuthResult.failure(
          AuthStatus.userNotFound,
          'Please log in first.',
        );
      }

      if (newPassword.length < minimumPasswordLength) {
        return AuthResult.failure(
          AuthStatus.invalidInput,
          'New password must contain at least 8 characters.',
        );
      }

      if (newPassword != confirmNewPassword) {
        return AuthResult.failure(
          AuthStatus.passwordMismatch,
          'New passwords do not match.',
        );
      }

      final user = await (_database.select(
        _database.usersTable,
      )..where((table) {
        return table.id.equals(userId);
      })).getSingleOrNull();

      if (user == null ||
          !user.isActive ||
          user.accountStatus != 'active' ||
          user.deletedAt != null) {
        _currentUserId = null;

        return AuthResult.failure(
          AuthStatus.userNotFound,
          'Account not found or no longer active.',
        );
      }

      final matches =
      await _passwordHashService.verifyPassword(
        password: currentPassword,
        passwordHash: user.passwordHash,
      );

      if (!matches) {
        return AuthResult.failure(
          AuthStatus.passwordIncorrect,
          'Current password is incorrect.',
        );
      }

      if (currentPassword == newPassword) {
        return AuthResult.failure(
          AuthStatus.invalidInput,
          'Choose a different password.',
        );
      }

      final newHash =
      await _passwordHashService.hashPassword(newPassword);

      final now = DateTime.now();

      await (_database.update(
        _database.usersTable,
      )..where((table) {
        return table.id.equals(userId);
      })).write(
        UsersTableCompanion(
          passwordHash: Value(newHash),
          passwordChangedAt: Value(now.millisecondsSinceEpoch),
          failedLoginAttempts: const Value(0),
          lockedUntil: const Value(null),
          updatedAt: Value(now.millisecondsSinceEpoch),
        ),
      );

      final updatedUser = await (_database.select(
        _database.usersTable,
      )..where((table) {
        return table.id.equals(userId);
      })).getSingle();

      return AuthResult.success(updatedUser);
    } catch (_) {
      return AuthResult.failure(
        AuthStatus.error,
        'Unable to change your password.',
      );
    }
  }

  // ==========================================================
  // RECOVERY PIN VERIFICATION
  // ==========================================================

  Future<AuthResult> verifyRecoveryPin({
    required String username,
    required String recoveryPin,
  }) async {
    try {
      final normalizedUsername =
      _normalizeUsername(username);

      if (!_isValidRecoveryPin(recoveryPin)) {
        return AuthResult.failure(
          AuthStatus.invalidInput,
          'Enter a valid 6-digit recovery PIN.',
        );
      }

      final user = await (_database.select(
        _database.usersTable,
      )..where((table) {
        return table.normalizedUsername.equals(
          normalizedUsername,
        );
      })).getSingleOrNull();

      if (user == null ||
          !user.isActive ||
          user.accountStatus != 'active' ||
          user.deletedAt != null) {
        return AuthResult.failure(
          AuthStatus.userNotFound,
          'Account not found.',
        );
      }

      final pinHash = user.recoveryPinHash;

      if (pinHash == null || pinHash.isEmpty) {
        return AuthResult.failure(
          AuthStatus.invalidInput,
          'No recovery PIN is configured for this account.',
        );
      }

      final matches =
      await _passwordHashService.verifyRecoveryPin(
        pin: recoveryPin,
        pinHash: pinHash,
      );

      if (!matches) {
        return AuthResult.failure(
          AuthStatus.recoveryPinIncorrect,
          'Recovery PIN is incorrect.',
        );
      }

      return AuthResult.success(user);
    } catch (_) {
      return AuthResult.failure(
        AuthStatus.error,
        'Unable to verify the recovery PIN.',
      );
    }
  }

  // ==========================================================
  // ACCOUNT DELETION
  // ==========================================================

  /// Permanently deletes a local account after password
  /// verification.
  ///
  /// Call this only after the user has explicitly confirmed
  /// account deletion in the UI.
  ///
  /// The cleanup callback should stop user-specific services
  /// and remove user-owned files before database deletion.
  Future<AuthResult> deleteAccount({
    required int userId,
    required String password,
    required bool confirmed,
  }) async {
    try {
      if (!confirmed) {
        return AuthResult.failure(
          AuthStatus.invalidInput,
          'Please confirm account deletion.',
        );
      }

      final activeUserId = _currentUserId;
      if (activeUserId == null || activeUserId != userId) {
        return AuthResult.failure(
          AuthStatus.userNotFound,
          'You can only delete the currently signed-in account.',
        );
      }

      final user = await (_database.select(
        _database.usersTable,
      )..where((table) {
        return table.id.equals(userId);
      })).getSingleOrNull();

      if (user == null ||
          !user.isActive ||
          user.accountStatus != 'active' ||
          user.deletedAt != null) {
        _currentUserId = null;
        return AuthResult.failure(
          AuthStatus.userNotFound,
          'Account not found or no longer active.',
        );
      }

      final matches =
      await _passwordHashService.verifyPassword(
        password: password,
        passwordHash: user.passwordHash,
      );

      if (!matches) {
        return AuthResult.failure(
          AuthStatus.passwordIncorrect,
          'Password is incorrect.',
        );
      }

      // Stop services and clean up user-specific resources.
      await beforeAccountDeletion?.call(userId);

      // Delete the user and rely on configured foreign-key
      // cascades for dependent records.
      await _database.transaction(() async {
        await (_database.delete(
          _database.usersTable,
        )..where((table) {
          return table.id.equals(userId);
        })).go();
      });

      if (_currentUserId == userId) {
        _currentUserId = null;
      }

      return AuthResult(
        status: AuthStatus.accountDeleted,
        message: 'Account deleted successfully.',
      );
    } catch (_) {
      return AuthResult.failure(
        AuthStatus.error,
        'Unable to delete the account. Please try again.',
      );
    }
  }

  // ==========================================================
  // USER LOOKUP
  // ==========================================================

  Future<AppUser?> getUserById(int userId) async {
    if (userId <= 0) return null;

    return (_database.select(
      _database.usersTable,
    )..where((table) {
      return table.id.equals(userId) &
      table.isActive.equals(true) &
      table.accountStatus.equals('active') &
      table.deletedAt.isNull();
    })).getSingleOrNull();
  }

  Future<bool> usernameExists(String username) async {
    final normalized = _normalizeUsername(username);

    final user = await (_database.select(
      _database.usersTable,
    )..where((table) {
      return table.normalizedUsername.equals(normalized);
    })).getSingleOrNull();

    return user != null;
  }

  Future<bool> emailExists(String email) async {
    final normalized = _normalizeEmail(email);

    final user = await (_database.select(
      _database.usersTable,
    )..where((table) {
      return table.normalizedEmail.equals(normalized);
    })).getSingleOrNull();

    return user != null;
  }

  // ==========================================================
  // NORMALISATION AND VALIDATION
  // ==========================================================

  String _normalizeUsername(String value) {
    return value.trim().toLowerCase();
  }

  String _normalizeEmail(String value) {
    return value.trim().toLowerCase();
  }

  bool _isValidEmail(String value) {
    return RegExp(
      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
    ).hasMatch(value);
  }

  bool _isValidRecoveryPin(String value) {
    return RegExp(r'^\d{6}$').hasMatch(value);
  }
}

/// Internal authentication operation exception.
class _AuthOperationException implements Exception {
  const _AuthOperationException(
      this.status,
      this.message,
      );

  final AuthStatus status;
  final String message;
}
