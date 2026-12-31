
import '../models/user_model.dart';
import '../providers/auth_provider.dart';

/// ---------------------------------------------------------------------------
/// AUTHENTICATION SERVICE
/// ---------------------------------------------------------------------------
///
/// Responsibilities:
/// - Local account registration
/// - Local login and logout
/// - Session restoration
/// - Profile updates
/// - Password changes
/// - Recovery PIN management
/// - Password recovery
/// - Account deletion
///
/// This service does not directly depend on Drift table or DAO names.
/// Connect the interfaces below to your existing database and secure storage.
///
/// IMPORTANT:
/// Inject a real Argon2id implementation through [PasswordHasher].
/// Never replace it with a plain SHA-256 hash for password storage.
/// ---------------------------------------------------------------------------


// ===========================================================================
// 1. PASSWORD HASH MODELS
// ===========================================================================

class PasswordHash {
  final String hash;
  final String salt;

  const PasswordHash({
    required this.hash,
    required this.salt,
  });
}


// ===========================================================================
// 2. PASSWORD HASHER CONTRACT
// ===========================================================================

abstract class PasswordHasher {
  /// Generates a new random salt and hashes the supplied secret.
  ///
  /// Implementation must use Argon2id with appropriate parameters.
  Future<PasswordHash> hash(String secret);

  /// Verifies a secret against its stored hash and salt.
  Future<bool> verify({
    required String secret,
    required String hash,
    required String salt,
  });
}


// ===========================================================================
// 3. LOCAL DATABASE CONTRACT
// ===========================================================================

abstract class AuthLocalDataSource {
  /// Find account using normalized username.
  Future<UserModel?> findByUsername(String username);

  /// Find account using normalized email.
  Future<UserModel?> findByEmail(String email);

  /// Find account by local database ID.
  Future<UserModel?> findById(int userId);

  /// Insert a new account and return the persisted model with its ID.
  Future<UserModel> insertUser(UserModel user);

  /// Update an existing account.
  Future<void> updateUser(UserModel user);

  /// Delete the account and all account-owned information.
  ///
  /// This operation must be transactional.
  /// It must delete notes, reminders, routines, commands, history,
  /// app access rules, and other user-owned records.
  Future<void> deleteUserCascade(int userId);
}


// ===========================================================================
// 4. SECURE SESSION STORAGE CONTRACT
// ===========================================================================

abstract class AuthSessionStorage {
  /// Returns the locally stored authenticated user ID.
  Future<int?> readSessionUserId();

  /// Saves the authenticated user ID securely.
  Future<void> saveSessionUserId(int userId);

  /// Removes the active session.
  Future<void> clearSession();
}


// ===========================================================================
// 5. AUTHENTICATION EXCEPTIONS
// ===========================================================================

class AuthenticationException implements Exception {
  final AuthOperationStatus status;
  final String message;

  const AuthenticationException(
      this.status,
      this.message,
      );

  @override
  String toString() => message;
}


// ===========================================================================
// 6. AUTHENTICATION SERVICE
// ===========================================================================

class AuthenticationService implements AuthProviderService {
  final AuthLocalDataSource database;
  final AuthSessionStorage sessionStorage;
  final PasswordHasher passwordHasher;

  /// Number of failed attempts before temporary lockout.
  final int maximumFailedAttempts;

  /// Temporary lockout duration.
  final Duration lockoutDuration;

  AuthenticationService({
    required this.database,
    required this.sessionStorage,
    required this.passwordHasher,
    this.maximumFailedAttempts = 5,
    this.lockoutDuration = const Duration(minutes: 5),
  });

  // -------------------------------------------------------------------------
  // INTERNAL HELPERS
  // -------------------------------------------------------------------------

  String _normalizeUsername(String value) {
    return value.trim().toLowerCase();
  }

  String _normalizeEmail(String value) {
    return value.trim().toLowerCase();
  }

  String _normalizeFullName(String value) {
    return value.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  Never _throw(
      AuthOperationStatus status,
      String message,
      ) {
    throw AuthenticationException(status, message);
  }

  void _validateFullName(String fullName) {
    final value = _normalizeFullName(fullName);

    if (value.length < 2 || value.length > 80) {
      _throw(
        AuthOperationStatus.invalidInput,
        'Full name must contain between 2 and 80 characters.',
      );
    }
  }

  void _validateUsername(String username) {
    final value = _normalizeUsername(username);

    if (value.length < 3 || value.length > 30) {
      _throw(
        AuthOperationStatus.invalidInput,
        'Username must contain between 3 and 30 characters.',
      );
    }

    if (!RegExp(r'^[a-z0-9._]+$').hasMatch(value)) {
      _throw(
        AuthOperationStatus.invalidInput,
        'Username contains invalid characters.',
      );
    }
  }

  void _validateEmail(String? email) {
    if (email == null || email.trim().isEmpty) {
      return;
    }

    if (!RegExp(
      r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
    ).hasMatch(email.trim())) {
      _throw(
        AuthOperationStatus.invalidInput,
        'Please enter a valid email address.',
      );
    }
  }

  void _validatePassword(String password) {
    if (password.length < 8 || password.length > 128) {
      _throw(
        AuthOperationStatus.invalidInput,
        'Password must contain between 8 and 128 characters.',
      );
    }
  }

  void _validateRecoveryPin(String? pin) {
    if (pin == null) return;

    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      _throw(
        AuthOperationStatus.invalidInput,
        'Recovery PIN must contain 4 to 6 digits.',
      );
    }
  }

  Future<void> _ensureUsernameAvailable(
      String username, {
        int? excludeUserId,
      }) async {
    final existing = await database.findByUsername(
      _normalizeUsername(username),
    );

    if (existing != null && existing.userId != excludeUserId) {
      _throw(
        AuthOperationStatus.usernameAlreadyExists,
        'This username is already registered.',
      );
    }
  }

  Future<void> _ensureEmailAvailable(
      String? email, {
        int? excludeUserId,
      }) async {
    if (email == null || email.trim().isEmpty) return;

    final existing = await database.findByEmail(
      _normalizeEmail(email),
    );

    if (existing != null && existing.userId != excludeUserId) {
      _throw(
        AuthOperationStatus.emailAlreadyExists,
        'This email is already registered.',
      );
    }
  }

  Future<UserModel> _requireActiveUser(int userId) async {
    final user = await database.findById(userId);

    if (user == null) {
      _throw(
        AuthOperationStatus.userNotFound,
        'Account not found.',
      );
    }

    if (!user.isActive) {
      _throw(
        AuthOperationStatus.accountDisabled,
        'This account is disabled.',
      );
    }

    return user;
  }

  Future<void> _verifyCurrentPassword(
      UserModel user,
      String password,
      ) async {
    final valid = await passwordHasher.verify(
      secret: password,
      hash: user.passwordHash,
      salt: user.passwordSalt,
    );

    if (!valid) {
      _throw(
        AuthOperationStatus.invalidCredentials,
        'Current password is incorrect.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // SESSION RESTORATION
  // -------------------------------------------------------------------------

  @override
  Future<UserModel?> restoreSession() async {
    try {
      final userId = await sessionStorage.readSessionUserId();

      if (userId == null || userId <= 0) {
        return null;
      }

      final user = await database.findById(userId);

      if (user == null || !user.isActive) {
        await sessionStorage.clearSession();
        return null;
      }

      return user;
    } catch (_) {
      // Do not restore a partially validated session.
      await sessionStorage.clearSession();
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // REGISTRATION
  // -------------------------------------------------------------------------

  @override
  Future<UserModel> register({
    required String fullName,
    required String username,
    String? email,
    required String password,
    String? recoveryPin,
  }) async {
    try {
      final normalizedName = _normalizeFullName(fullName);
      final normalizedUsername = _normalizeUsername(username);

      final normalizedEmail =
      email == null || email.trim().isEmpty
          ? null
          : _normalizeEmail(email);

      _validateFullName(normalizedName);
      _validateUsername(normalizedUsername);
      _validateEmail(normalizedEmail);
      _validatePassword(password);
      _validateRecoveryPin(recoveryPin);

      await _ensureUsernameAvailable(normalizedUsername);
      await _ensureEmailAvailable(normalizedEmail);

      // Hash the password using the injected Argon2id implementation.
      final passwordResult = await passwordHasher.hash(password);

      PasswordHash? recoveryResult;

      if (recoveryPin != null) {
        recoveryResult = await passwordHasher.hash(recoveryPin);
      }

      final now = DateTime.now();

      final newUser = UserModel(
        userId: 0,
        fullName: normalizedName,
        username: normalizedUsername,
        email: normalizedEmail,
        passwordHash: passwordResult.hash,
        passwordSalt: passwordResult.salt,
        recoveryPinHash: recoveryResult?.hash,
        recoveryPinSalt: recoveryResult?.salt,
        isActive: true,
        isEmailVerified: false,
        failedLoginAttempts: 0,
        lockedUntil: null,
        createdAt: now,
        updatedAt: now,
        lastLoginAt: now,
        lastPasswordChangedAt: now,
        lastRecoveryPinChangedAt:
        recoveryResult == null ? null : now,
      );

      newUser.validate();

      // Insert account first. The data source should enforce unique
      // constraints at the database level as well.
      final savedUser = await database.insertUser(newUser);

      if (!savedUser.hasValidId) {
        throw Exception('Database did not return a valid user ID.');
      }

      // Establish the session only after successful account insertion.
      try {
        await sessionStorage.saveSessionUserId(savedUser.userId);
      } catch (_) {
        // Do not leave a newly created account half-authenticated.
        // The account itself remains saved, so the user can sign in.
        await sessionStorage.clearSession();
        rethrow;
      }

      return savedUser;
    } on AuthenticationException {
      rethrow;
    } catch (_) {
      _throw(
        AuthOperationStatus.storageError,
        'Unable to create your local account. Please try again.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // LOGIN
  // -------------------------------------------------------------------------

  @override
  Future<UserModel> login({
    required String username,
    required String password,
  }) async {
    try {
      final normalizedUsername = _normalizeUsername(username);

      if (normalizedUsername.isEmpty || password.isEmpty) {
        _throw(
          AuthOperationStatus.invalidInput,
          'Enter your username and password.',
        );
      }

      final user = await database.findByUsername(normalizedUsername);

      if (user == null) {
        // Keep the response generic to avoid revealing registered accounts.
        _throw(
          AuthOperationStatus.invalidCredentials,
          'Username or password is incorrect.',
        );
      }

      if (!user.isActive) {
        _throw(
          AuthOperationStatus.accountDisabled,
          'This account is disabled.',
        );
      }

      final now = DateTime.now();

      if (user.lockedUntil != null &&
          user.lockedUntil!.isAfter(now)) {
        _throw(
          AuthOperationStatus.accountLocked,
          'Too many failed attempts. Please try again later.',
        );
      }

      // If the previous lockout expired, reset the attempt counter.
      var workingUser = user;

      if (workingUser.lockedUntil != null &&
          !workingUser.lockedUntil!.isAfter(now)) {
        workingUser = workingUser.copyWith(
          failedLoginAttempts: 0,
          clearLockedUntil: true,
          updatedAt: now,
        );

        await database.updateUser(workingUser);
      }

      final passwordMatches = await passwordHasher.verify(
        secret: password,
        hash: workingUser.passwordHash,
        salt: workingUser.passwordSalt,
      );

      if (!passwordMatches) {
        final attempts = workingUser.failedLoginAttempts + 1;

        final shouldLock = attempts >= maximumFailedAttempts;

        final updatedUser = workingUser.copyWith(
          failedLoginAttempts: attempts,
          lockedUntil: shouldLock
              ? now.add(lockoutDuration)
              : null,
          updatedAt: now,
        );

        await database.updateUser(updatedUser);

        if (shouldLock) {
          _throw(
            AuthOperationStatus.accountLocked,
            'Too many failed attempts. Your account is temporarily locked.',
          );
        }

        _throw(
          AuthOperationStatus.invalidCredentials,
          'Username or password is incorrect.',
        );
      }

      final authenticatedUser = workingUser.copyWith(
        failedLoginAttempts: 0,
        clearLockedUntil: true,
        lastLoginAt: now,
        updatedAt: now,
      );

      await database.updateUser(authenticatedUser);

      // Save the session after credentials are verified and account updated.
      await sessionStorage.saveSessionUserId(
        authenticatedUser.userId,
      );

      return authenticatedUser;
    } on AuthenticationException {
      rethrow;
    } catch (_) {
      _throw(
        AuthOperationStatus.storageError,
        'Unable to sign in. Please try again.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // LOGOUT
  // -------------------------------------------------------------------------

  @override
  Future<void> logout() async {
    try {
      await sessionStorage.clearSession();
    } catch (_) {
      _throw(
        AuthOperationStatus.storageError,
        'Unable to clear the local session.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // UPDATE PROFILE
  // -------------------------------------------------------------------------

  @override
  Future<UserModel> updateProfile({
    required int userId,
    required String fullName,
    required String username,
    String? email,
  }) async {
    try {
      final user = await _requireActiveUser(userId);

      final normalizedName = _normalizeFullName(fullName);
      final normalizedUsername = _normalizeUsername(username);

      final normalizedEmail =
      email == null || email.trim().isEmpty
          ? null
          : _normalizeEmail(email);

      _validateFullName(normalizedName);
      _validateUsername(normalizedUsername);
      _validateEmail(normalizedEmail);

      await _ensureUsernameAvailable(
        normalizedUsername,
        excludeUserId: userId,
      );

      await _ensureEmailAvailable(
        normalizedEmail,
        excludeUserId: userId,
      );

      final updatedUser = user.copyWith(
        fullName: normalizedName,
        username: normalizedUsername,
        email: normalizedEmail,
        updatedAt: DateTime.now(),
      );

      updatedUser.validate(requirePersistedId: true);

      await database.updateUser(updatedUser);

      return updatedUser;
    } on AuthenticationException {
      rethrow;
    } catch (_) {
      _throw(
        AuthOperationStatus.storageError,
        'Unable to update your profile.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // CHANGE PASSWORD
  // -------------------------------------------------------------------------

  @override
  Future<UserModel> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final user = await _requireActiveUser(userId);

      _validatePassword(newPassword);

      await _verifyCurrentPassword(user, currentPassword);

      // Prevent reusing the current password.
      final samePassword = await passwordHasher.verify(
        secret: newPassword,
        hash: user.passwordHash,
        salt: user.passwordSalt,
      );

      if (samePassword) {
        _throw(
          AuthOperationStatus.invalidInput,
          'Choose a password different from your current password.',
        );
      }

      final result = await passwordHasher.hash(newPassword);
      final now = DateTime.now();

      final updatedUser = user.copyWith(
        passwordHash: result.hash,
        passwordSalt: result.salt,
        failedLoginAttempts: 0,
        clearLockedUntil: true,
        lastPasswordChangedAt: now,
        updatedAt: now,
      );

      await database.updateUser(updatedUser);

      // Existing session remains valid on this device.
      return updatedUser;
    } on AuthenticationException {
      rethrow;
    } catch (_) {
      _throw(
        AuthOperationStatus.storageError,
        'Unable to change your password.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // CHANGE OR REMOVE RECOVERY PIN
  // -------------------------------------------------------------------------

  @override
  Future<UserModel> changeRecoveryPin({
    required int userId,
    required String currentPassword,
    String? newRecoveryPin,
  }) async {
    try {
      final user = await _requireActiveUser(userId);

      await _verifyCurrentPassword(user, currentPassword);

      _validateRecoveryPin(newRecoveryPin);

      final now = DateTime.now();

      if (newRecoveryPin == null) {
        final updatedUser = user.copyWith(
          clearRecoveryPin: true,
          clearLastRecoveryPinChangedAt: true,
          updatedAt: now,
        );

        await database.updateUser(updatedUser);
        return updatedUser;
      }

      final result = await passwordHasher.hash(newRecoveryPin);

      final updatedUser = user.copyWith(
        recoveryPinHash: result.hash,
        recoveryPinSalt: result.salt,
        lastRecoveryPinChangedAt: now,
        updatedAt: now,
      );

      await database.updateUser(updatedUser);

      return updatedUser;
    } on AuthenticationException {
      rethrow;
    } catch (_) {
      _throw(
        AuthOperationStatus.storageError,
        'Unable to update your recovery PIN.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // PASSWORD RECOVERY
  // -------------------------------------------------------------------------
  //
  // This method is intentionally an additional service method.
  // The AuthProvider interface supplied earlier does not yet declare it.
  // Add it to AuthProviderService and AuthProvider before connecting
  // RecoveryScreen to this method.
  // -------------------------------------------------------------------------

  Future<UserModel> recoverPassword({
    required String username,
    required String recoveryPin,
    required String newPassword,
  }) async {
    try {
      final normalizedUsername = _normalizeUsername(username);

      if (normalizedUsername.isEmpty || recoveryPin.isEmpty) {
        _throw(
          AuthOperationStatus.invalidInput,
          'Enter your username and recovery PIN.',
        );
      }

      _validatePassword(newPassword);

      final user = await database.findByUsername(normalizedUsername);

      // Use a generic error to avoid account enumeration.
      if (user == null ||
          !user.isActive ||
          !user.hasRecoveryPin) {
        _throw(
          AuthOperationStatus.invalidCredentials,
          'Unable to verify your recovery details.',
        );
      }

      final pinMatches = await passwordHasher.verify(
        secret: recoveryPin,
        hash: user.recoveryPinHash!,
        salt: user.recoveryPinSalt!,
      );

      if (!pinMatches) {
        _throw(
          AuthOperationStatus.invalidCredentials,
          'Unable to verify your recovery details.',
        );
      }

      final samePassword = await passwordHasher.verify(
        secret: newPassword,
        hash: user.passwordHash,
        salt: user.passwordSalt,
      );

      if (samePassword) {
        _throw(
          AuthOperationStatus.invalidInput,
          'Choose a new password different from your old password.',
        );
      }

      final result = await passwordHasher.hash(newPassword);
      final now = DateTime.now();

      final updatedUser = user.copyWith(
        passwordHash: result.hash,
        passwordSalt: result.salt,
        failedLoginAttempts: 0,
        clearLockedUntil: true,
        lastPasswordChangedAt: now,
        updatedAt: now,
      );

      await database.updateUser(updatedUser);

      // Recovery is performed while unauthenticated.
      // Do not silently create a new authenticated session here.
      await sessionStorage.clearSession();

      return updatedUser;
    } on AuthenticationException {
      rethrow;
    } catch (_) {
      _throw(
        AuthOperationStatus.storageError,
        'Unable to recover your password.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // DELETE ACCOUNT
  // -------------------------------------------------------------------------

  @override
  Future<void> deleteAccount({
    required int userId,
    required String currentPassword,
  }) async {
    try {
      final user = await _requireActiveUser(userId);

      await _verifyCurrentPassword(user, currentPassword);

      // Clear the session before deleting the local account.
      await sessionStorage.clearSession();

      // The database implementation must perform a transaction
      // and cascade-delete every user-owned record.
      await database.deleteUserCascade(userId);
    } on AuthenticationException {
      rethrow;
    } catch (_) {
      _throw(
        AuthOperationStatus.storageError,
        'Unable to delete your account. Please try again.',
      );
    }
  }
}