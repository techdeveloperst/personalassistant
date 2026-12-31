import 'package:flutter/foundation.dart';

import '../models/user_model.dart';

/// Authentication state exposed to the Flutter UI.
enum AuthStatus {
  initial,
  loading,
  authenticated,
  unauthenticated,
  error,
}

/// Result status for authentication operations.
enum AuthOperationStatus {
  success,
  invalidInput,
  userNotFound,
  usernameAlreadyExists,
  emailAlreadyExists,
  invalidCredentials,
  accountDisabled,
  accountLocked,
  permissionDenied,
  sessionExpired,
  storageError,
  error,
}

/// Generic result returned by AuthProvider operations.
class AuthOperationResult<T> {
  const AuthOperationResult({
    required this.status,
    this.data,
    this.message,
    this.errors = const [],
    this.error,
  });

  final AuthOperationStatus status;
  final T? data;
  final String? message;
  final List<String> errors;
  final Object? error;

  bool get isSuccess => status == AuthOperationStatus.success;

  bool get hasError => !isSuccess;

  factory AuthOperationResult.success(
      T data, {
        String? message,
      }) {
    return AuthOperationResult<T>(
      status: AuthOperationStatus.success,
      data: data,
      message: message,
    );
  }

  factory AuthOperationResult.failure(
      AuthOperationStatus status,
      String message, {
        List<String> errors = const [],
        Object? error,
      }) {
    return AuthOperationResult<T>(
      status: status,
      message: message,
      errors: errors,
      error: error,
    );
  }
}

/// Contract implemented by AuthService.
///
/// AuthProvider does not directly access the database or hash passwords.
/// AuthService must implement these operations using the local database,
/// Argon2id password hashing and secure local session handling.
///
/// Do not store plain-text passwords or recovery PINs.
abstract interface class AuthProviderService {
  /// Restores the previously authenticated local user.
  ///
  /// Returns null if there is no valid saved session.
  Future<UserModel?> restoreSession();

  /// Registers a local user.
  ///
  /// AuthService must:
  /// - Validate and normalize registration input.
  /// - Hash the password using Argon2id.
  /// - Generate a secure random salt.
  /// - Hash the optional recovery PIN separately.
  /// - Enforce unique usernames.
  /// - Insert the user into the local database.
  /// - Return the persisted user with a positive userId.
  Future<UserModel> register({
    required String fullName,
    required String username,
    String? email,
    required String password,
    String? recoveryPin,
  });

  /// Authenticates a local user.
  ///
  /// AuthService must verify the password hash and enforce lockout rules.
  Future<UserModel> login({
    required String username,
    required String password,
  });

  /// Clears the current local session.
  ///
  /// Logout must not delete the user's account or personal data.
  Future<void> logout();

  /// Updates non-sensitive profile fields.
  Future<UserModel> updateProfile({
    required int userId,
    required String fullName,
    required String username,
    String? email,
  });

  /// Changes the current user's password.
  ///
  /// AuthService must verify the old password and hash the new password.
  Future<UserModel> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  });

  /// Changes the recovery PIN.
  ///
  /// AuthService must verify the current password before changing the PIN,
  /// then hash the new PIN with a fresh salt.
  Future<UserModel> changeRecoveryPin({
    required int userId,
    required String currentPassword,
    String? newRecoveryPin,
  });

  /// Deletes a local account and its associated local data.
  ///
  /// This must be implemented transactionally where possible.
  /// The service must clear secure session data and encryption keys
  /// after dependent data has been deleted safely.
  Future<void> deleteAccount({
    required int userId,
    required String currentPassword,
  });
}

/// Central authentication state provider for Kutty.
///
/// Responsibilities:
/// - Restore the local user session.
/// - Register and log in users.
/// - Maintain the current user.
/// - Expose authentication state.
/// - Update user profile.
/// - Change password and recovery PIN.
/// - Log out without deleting user data.
/// - Request account deletion through AuthService.
///
/// This provider does not:
/// - Store plain-text passwords.
/// - Hash or verify passwords directly.
/// - Access SQLite directly.
/// - Store authentication data on a remote server.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    required AuthProviderService authService,
  }) : _authService = authService;

  final AuthProviderService _authService;

  // ---------------------------------------------------------------------------
  // Internal state
  // ---------------------------------------------------------------------------

  UserModel? _currentUser;

  AuthStatus _status = AuthStatus.initial;

  String? _errorMessage;

  bool _isRestoringSession = false;

  bool _isRegistering = false;

  bool _isLoggingIn = false;

  bool _isLoggingOut = false;

  bool _isUpdatingProfile = false;

  bool _isChangingPassword = false;

  bool _isChangingRecoveryPin = false;

  bool _isDeletingAccount = false;

  bool _isDisposed = false;

  int _operationGeneration = 0;

  // ---------------------------------------------------------------------------
  // Public getters
  // ---------------------------------------------------------------------------

  UserModel? get currentUser => _currentUser;

  AuthStatus get status => _status;

  String? get errorMessage => _errorMessage;

  bool get isAuthenticated =>
      _status == AuthStatus.authenticated &&
          _currentUser != null;

  bool get isUnauthenticated =>
      _status == AuthStatus.unauthenticated;

  bool get isLoading => _status == AuthStatus.loading;

  bool get isRestoringSession => _isRestoringSession;

  bool get isRegistering => _isRegistering;

  bool get isLoggingIn => _isLoggingIn;

  bool get isLoggingOut => _isLoggingOut;

  bool get isUpdatingProfile => _isUpdatingProfile;

  bool get isChangingPassword => _isChangingPassword;

  bool get isChangingRecoveryPin => _isChangingRecoveryPin;

  bool get isDeletingAccount => _isDeletingAccount;

  bool get isBusy =>
      _isRestoringSession ||
          _isRegistering ||
          _isLoggingIn ||
          _isLoggingOut ||
          _isUpdatingProfile ||
          _isChangingPassword ||
          _isChangingRecoveryPin ||
          _isDeletingAccount;

  /// The persisted local user ID.
  ///
  /// Null means there is no authenticated user.
  int? get currentUserId {
    if (!isAuthenticated) return null;

    final id = _currentUser?.userId;

    if (id == null || id <= 0) return null;

    return id;
  }

  String? get currentUsername => _currentUser?.username;

  String? get currentFullName => _currentUser?.fullName;

  String? get currentEmail => _currentUser?.email;

  bool get hasRecoveryPin =>
      _currentUser?.hasRecoveryPin ?? false;

  // ---------------------------------------------------------------------------
  // Session restoration
  // ---------------------------------------------------------------------------

  /// Restores the saved local session when the app starts.
  ///
  /// Call this once during application initialization.
  Future<AuthOperationResult<UserModel?>> restoreSession() async {
    if (_isRestoringSession) {
      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        'Session restoration is already in progress.',
      );
    }

    final generation = ++_operationGeneration;

    _isRestoringSession = true;
    _status = AuthStatus.loading;
    _errorMessage = null;

    try {
      // restoreSession() may be called from an authentication gate's
      // initState while Flutter is still mounting the widget tree.
      // Yield before notifying Provider listeners so notifyListeners()
      // cannot mark an inherited provider dirty during that build.
      await Future<void>.delayed(Duration.zero);

      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Session restoration was superseded.',
        );
      }

      _notifySafely();

      final user = await _authService.restoreSession();

      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Session restoration was superseded.',
        );
      }

      if (user == null) {
        _currentUser = null;
        _status = AuthStatus.unauthenticated;

        return AuthOperationResult.success(
          null,
          message: 'No active local session.',
        );
      }

      final validationErrors = user.validate(
        requirePersistedId: true,
      );

      if (validationErrors.isNotEmpty || !user.isActive) {
        _currentUser = null;
        _status = AuthStatus.unauthenticated;

        return AuthOperationResult.failure(
          AuthOperationStatus.sessionExpired,
          'The saved local session is invalid or inactive.',
          errors: validationErrors,
        );
      }

      _currentUser = user;
      _status = AuthStatus.authenticated;

      return AuthOperationResult.success(
        user,
        message: 'Local session restored.',
      );
    } catch (error) {
      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Session restoration was superseded.',
          error: error,
        );
      }

      _currentUser = null;
      _status = AuthStatus.unauthenticated;
      _errorMessage = 'Unable to restore the local session.';

      return AuthOperationResult.failure(
        AuthOperationStatus.storageError,
        _errorMessage!,
        error: error,
      );
    } finally {
      if (_isCurrentOperation(generation)) {
        _isRestoringSession = false;
        _notifySafely();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Registration
  // ---------------------------------------------------------------------------

  Future<AuthOperationResult<UserModel>> register({
    required String fullName,
    required String username,
    String? email,
    required String password,
    String? recoveryPin,
  }) async {
    if (_isRegistering || _isLoggingIn || isBusy) {
      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        'Another authentication operation is in progress.',
      );
    }

    final errors = _validateRegistrationInput(
      fullName: fullName,
      username: username,
      email: email,
      password: password,
      recoveryPin: recoveryPin,
    );

    if (errors.isNotEmpty) {
      return AuthOperationResult.failure(
        AuthOperationStatus.invalidInput,
        'Please correct the registration details.',
        errors: errors,
      );
    }

    final generation = ++_operationGeneration;

    _isRegistering = true;
    _errorMessage = null;
    _status = AuthStatus.loading;
    _notifySafely();

    try {
      final user = await _authService.register(
        fullName: fullName.trim(),
        username: username.trim().toLowerCase(),
        email: _normalizeEmail(email),
        password: password,
        recoveryPin: recoveryPin,
      );

      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Registration was superseded.',
        );
      }

      final userErrors = user.validate(
        requirePersistedId: true,
      );

      if (userErrors.isNotEmpty || !user.isActive) {
        _status = AuthStatus.unauthenticated;

        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'The registration service returned an invalid user.',
          errors: userErrors,
        );
      }

      _currentUser = user;
      _status = AuthStatus.authenticated;

      return AuthOperationResult.success(
        user,
        message: 'Local account created successfully.',
      );
    } catch (error) {
      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Registration was superseded.',
          error: error,
        );
      }

      _status = AuthStatus.unauthenticated;
      _errorMessage = 'Unable to create the local account.';

      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        _errorMessage!,
        error: error,
      );
    } finally {
      if (_isCurrentOperation(generation)) {
        _isRegistering = false;
        _notifySafely();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Login
  // ---------------------------------------------------------------------------

  Future<AuthOperationResult<UserModel>> login({
    required String username,
    required String password,
  }) async {
    if (_isLoggingIn || _isRegistering || isBusy) {
      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        'Another authentication operation is in progress.',
      );
    }

    if (username.trim().isEmpty || password.isEmpty) {
      return AuthOperationResult.failure(
        AuthOperationStatus.invalidInput,
        'Username and password are required.',
      );
    }

    final generation = ++_operationGeneration;

    _isLoggingIn = true;
    _errorMessage = null;
    _status = AuthStatus.loading;
    _notifySafely();

    try {
      final user = await _authService.login(
        username: username.trim().toLowerCase(),
        password: password,
      );

      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Login was superseded.',
        );
      }

      final errors = user.validate(
        requirePersistedId: true,
      );

      if (errors.isNotEmpty || !user.isActive || user.isLocked) {
        _currentUser = null;
        _status = AuthStatus.unauthenticated;

        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'The authentication service returned an invalid user.',
          errors: errors,
        );
      }

      _currentUser = user;
      _status = AuthStatus.authenticated;

      return AuthOperationResult.success(
        user,
        message: 'Login successful.',
      );
    } catch (error) {
      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Login was superseded.',
          error: error,
        );
      }

      _currentUser = null;
      _status = AuthStatus.unauthenticated;
      _errorMessage = 'Login failed. Check your credentials and try again.';

      return AuthOperationResult.failure(
        AuthOperationStatus.invalidCredentials,
        _errorMessage!,
        error: error,
      );
    } finally {
      if (_isCurrentOperation(generation)) {
        _isLoggingIn = false;
        _notifySafely();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Logout
  // ---------------------------------------------------------------------------

  /// Logs out the current user without deleting their account or data.
  Future<AuthOperationResult<void>> logout() async {
    if (_isLoggingOut) {
      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        'Logout is already in progress.',
      );
    }

    if (_currentUser == null) {
      _status = AuthStatus.unauthenticated;
      _notifySafely();

      return AuthOperationResult.success(
        null,
        message: 'There is no active session.',
      );
    }

    final generation = ++_operationGeneration;

    _isLoggingOut = true;
    _errorMessage = null;
    _notifySafely();

    try {
      await _authService.logout();

      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Logout was superseded.',
        );
      }

      _currentUser = null;
      _status = AuthStatus.unauthenticated;

      return AuthOperationResult.success(
        null,
        message: 'Logged out successfully.',
      );
    } catch (error) {
      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Logout was superseded.',
          error: error,
        );
      }

      _errorMessage = 'Unable to complete logout.';

      return AuthOperationResult.failure(
        AuthOperationStatus.storageError,
        _errorMessage!,
        error: error,
      );
    } finally {
      if (_isCurrentOperation(generation)) {
        _isLoggingOut = false;
        _notifySafely();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Update profile
  // ---------------------------------------------------------------------------

  Future<AuthOperationResult<UserModel>> updateProfile({
    required String fullName,
    required String username,
    String? email,
  }) async {
    final user = _requireCurrentUser();

    if (user == null) {
      return _notAuthenticatedResult<UserModel>();
    }

    if (_isUpdatingProfile || isBusy) {
      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        'Another account operation is in progress.',
      );
    }

    final errors = _validateProfileInput(
      fullName: fullName,
      username: username,
      email: email,
    );

    if (errors.isNotEmpty) {
      return AuthOperationResult.failure(
        AuthOperationStatus.invalidInput,
        'Please correct the profile details.',
        errors: errors,
      );
    }

    final generation = ++_operationGeneration;

    _isUpdatingProfile = true;
    _errorMessage = null;
    _notifySafely();

    try {
      final updatedUser = await _authService.updateProfile(
        userId: user.userId,
        fullName: fullName.trim(),
        username: username.trim().toLowerCase(),
        email: _normalizeEmail(email),
      );

      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Profile update was superseded.',
        );
      }

      if (updatedUser.userId != user.userId) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'The profile service returned a different user ID.',
        );
      }

      final errors = updatedUser.validate(
        requirePersistedId: true,
      );

      if (errors.isNotEmpty) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'The updated profile is invalid.',
          errors: errors,
        );
      }

      _currentUser = updatedUser;

      return AuthOperationResult.success(
        updatedUser,
        message: 'Profile updated successfully.',
      );
    } catch (error) {
      _errorMessage = 'Unable to update your profile.';

      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        _errorMessage!,
        error: error,
      );
    } finally {
      if (_isCurrentOperation(generation)) {
        _isUpdatingProfile = false;
        _notifySafely();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Change password
  // ---------------------------------------------------------------------------

  Future<AuthOperationResult<UserModel>> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final user = _requireCurrentUser();

    if (user == null) {
      return _notAuthenticatedResult<UserModel>();
    }

    if (_isChangingPassword || isBusy) {
      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        'Another account operation is in progress.',
      );
    }

    final errors = <String>[];

    if (currentPassword.isEmpty) {
      errors.add('Current password is required.');
    }

    if (newPassword.length < 8) {
      errors.add('New password must contain at least 8 characters.');
    }

    if (newPassword == currentPassword) {
      errors.add('New password must be different from the current password.');
    }

    if (newPassword != confirmPassword) {
      errors.add('New password and confirmation do not match.');
    }

    if (errors.isNotEmpty) {
      return AuthOperationResult.failure(
        AuthOperationStatus.invalidInput,
        'Please correct the password details.',
        errors: errors,
      );
    }

    final generation = ++_operationGeneration;

    _isChangingPassword = true;
    _errorMessage = null;
    _notifySafely();

    try {
      final updatedUser = await _authService.changePassword(
        userId: user.userId,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );

      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Password update was superseded.',
        );
      }

      if (updatedUser.userId != user.userId) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'The password service returned a different user ID.',
        );
      }

      _currentUser = updatedUser;

      return AuthOperationResult.success(
        updatedUser,
        message: 'Password changed successfully.',
      );
    } catch (error) {
      _errorMessage = 'Unable to change the password.';

      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        _errorMessage!,
        error: error,
      );
    } finally {
      if (_isCurrentOperation(generation)) {
        _isChangingPassword = false;
        _notifySafely();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Change recovery PIN
  // ---------------------------------------------------------------------------

  Future<AuthOperationResult<UserModel>> changeRecoveryPin({
    required String currentPassword,
    String? newRecoveryPin,
    String? confirmRecoveryPin,
  }) async {
    final user = _requireCurrentUser();

    if (user == null) {
      return _notAuthenticatedResult<UserModel>();
    }

    if (_isChangingRecoveryPin || isBusy) {
      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        'Another account operation is in progress.',
      );
    }

    final errors = <String>[];

    if (currentPassword.isEmpty) {
      errors.add('Current password is required.');
    }

    if (newRecoveryPin != null) {
      if (!RegExp(r'^\d{4,8}$').hasMatch(newRecoveryPin)) {
        errors.add('Recovery PIN must contain 4 to 8 digits.');
      }

      if (newRecoveryPin != confirmRecoveryPin) {
        errors.add('Recovery PIN and confirmation do not match.');
      }
    } else if (confirmRecoveryPin != null &&
        confirmRecoveryPin.isNotEmpty) {
      errors.add('A new recovery PIN is required.');
    }

    if (errors.isNotEmpty) {
      return AuthOperationResult.failure(
        AuthOperationStatus.invalidInput,
        'Please correct the recovery PIN details.',
        errors: errors,
      );
    }

    final generation = ++_operationGeneration;

    _isChangingRecoveryPin = true;
    _errorMessage = null;
    _notifySafely();

    try {
      final updatedUser = await _authService.changeRecoveryPin(
        userId: user.userId,
        currentPassword: currentPassword,
        newRecoveryPin: newRecoveryPin,
      );

      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Recovery PIN update was superseded.',
        );
      }

      if (updatedUser.userId != user.userId) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'The recovery PIN service returned a different user ID.',
        );
      }

      _currentUser = updatedUser;

      return AuthOperationResult.success(
        updatedUser,
        message: newRecoveryPin == null
            ? 'Recovery PIN removed.'
            : 'Recovery PIN updated successfully.',
      );
    } catch (error) {
      _errorMessage = 'Unable to update the recovery PIN.';

      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        _errorMessage!,
        error: error,
      );
    } finally {
      if (_isCurrentOperation(generation)) {
        _isChangingRecoveryPin = false;
        _notifySafely();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Delete account
  // ---------------------------------------------------------------------------

  /// Deletes the local account after password confirmation.
  ///
  /// AuthService must handle associated local records, secure storage,
  /// background services, and encryption-key cleanup.
  Future<AuthOperationResult<void>> deleteAccount({
    required String currentPassword,
  }) async {
    final user = _requireCurrentUser();

    if (user == null) {
      return _notAuthenticatedResult<void>();
    }

    if (_isDeletingAccount || isBusy) {
      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        'Another account operation is in progress.',
      );
    }

    if (currentPassword.isEmpty) {
      return AuthOperationResult.failure(
        AuthOperationStatus.invalidInput,
        'Enter your password to confirm account deletion.',
      );
    }

    final generation = ++_operationGeneration;

    _isDeletingAccount = true;
    _errorMessage = null;
    _notifySafely();

    try {
      await _authService.deleteAccount(
        userId: user.userId,
        currentPassword: currentPassword,
      );

      if (!_isCurrentOperation(generation)) {
        return AuthOperationResult.failure(
          AuthOperationStatus.error,
          'Account deletion was superseded.',
        );
      }

      _currentUser = null;
      _status = AuthStatus.unauthenticated;

      return AuthOperationResult.success(
        null,
        message: 'Local account deleted successfully.',
      );
    } catch (error) {
      _errorMessage = 'Unable to delete the local account.';

      return AuthOperationResult.failure(
        AuthOperationStatus.error,
        _errorMessage!,
        error: error,
      );
    } finally {
      if (_isCurrentOperation(generation)) {
        _isDeletingAccount = false;
        _notifySafely();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Session helpers
  // ---------------------------------------------------------------------------

  /// Clears only the provider's in-memory user state.
  ///
  /// This does not clear the secure session or database.
  /// Use logout() for a real logout.
  void clearCurrentUser() {
    ++_operationGeneration;

    _currentUser = null;
    _status = AuthStatus.unauthenticated;
    _errorMessage = null;

    _isRestoringSession = false;
    _isRegistering = false;
    _isLoggingIn = false;
    _isLoggingOut = false;
    _isUpdatingProfile = false;
    _isChangingPassword = false;
    _isChangingRecoveryPin = false;
    _isDeletingAccount = false;

    _notifySafely();
  }

  /// Clears the current visible error.
  void clearError() {
    if (_errorMessage == null) return;

    _errorMessage = null;
    _notifySafely();
  }

  // ---------------------------------------------------------------------------
  // Internal validation
  // ---------------------------------------------------------------------------

  UserModel? _requireCurrentUser() {
    if (!isAuthenticated) return null;

    final user = _currentUser;

    if (user == null || user.userId <= 0) return null;

    return user;
  }

  AuthOperationResult<T> _notAuthenticatedResult<T>() {
    return AuthOperationResult.failure(
      AuthOperationStatus.permissionDenied,
      'Please log in to continue.',
    );
  }

  List<String> _validateRegistrationInput({
    required String fullName,
    required String username,
    required String? email,
    required String password,
    required String? recoveryPin,
  }) {
    final errors = <String>[];

    if (fullName.trim().isEmpty) {
      errors.add('Full name is required.');
    } else if (fullName.trim().length > 100) {
      errors.add('Full name cannot exceed 100 characters.');
    }

    final normalizedUsername = username.trim().toLowerCase();

    if (normalizedUsername.length < 3 ||
        normalizedUsername.length > 30) {
      errors.add('Username must contain between 3 and 30 characters.');
    } else if (!RegExp(r'^[a-z0-9._]+$').hasMatch(normalizedUsername)) {
      errors.add(
        'Username can contain letters, numbers, dots and underscores only.',
      );
    }

    final normalizedEmail = _normalizeEmail(email);

    if (normalizedEmail != null &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
            .hasMatch(normalizedEmail)) {
      errors.add('Enter a valid email address.');
    }

    if (password.length < 8) {
      errors.add('Password must contain at least 8 characters.');
    }

    if (recoveryPin != null &&
        !RegExp(r'^\d{4,8}$').hasMatch(recoveryPin)) {
      errors.add('Recovery PIN must contain 4 to 8 digits.');
    }

    return errors;
  }

  List<String> _validateProfileInput({
    required String fullName,
    required String username,
    required String? email,
  }) {
    final errors = <String>[];

    if (fullName.trim().isEmpty) {
      errors.add('Full name is required.');
    } else if (fullName.trim().length > 100) {
      errors.add('Full name cannot exceed 100 characters.');
    }

    final normalizedUsername = username.trim().toLowerCase();

    if (normalizedUsername.length < 3 ||
        normalizedUsername.length > 30) {
      errors.add('Username must contain between 3 and 30 characters.');
    } else if (!RegExp(r'^[a-z0-9._]+$').hasMatch(normalizedUsername)) {
      errors.add(
        'Username can contain letters, numbers, dots and underscores only.',
      );
    }

    final normalizedEmail = _normalizeEmail(email);

    if (normalizedEmail != null &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
            .hasMatch(normalizedEmail)) {
      errors.add('Enter a valid email address.');
    }

    return errors;
  }

  String? _normalizeEmail(String? email) {
    final value = email?.trim().toLowerCase();

    if (value == null || value.isEmpty) return null;

    return value;
  }

  // ---------------------------------------------------------------------------
  // Async operation safety
  // ---------------------------------------------------------------------------

  bool _isCurrentOperation(int generation) {
    return !_isDisposed && generation == _operationGeneration;
  }

  void _notifySafely() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    ++_operationGeneration;
    super.dispose();
  }
}
