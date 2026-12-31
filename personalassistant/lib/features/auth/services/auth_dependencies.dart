import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../data/database/app_database.dart';
import '../../../services/secure_storage_service.dart';
import '../models/user_model.dart';
import 'authentication_service.dart';

/// Connects the feature authentication service to the application's Drift DB.
///
/// The current users table stores passwordHash and recoveryPinHash as single
/// columns, while UserModel keeps hash and salt separately. This adapter packs
/// both values into a versioned JSON string in those existing columns. This
/// avoids changing the existing SQLite schema or requiring a migration.
class DriftAuthLocalDataSource implements AuthLocalDataSource {
  DriftAuthLocalDataSource(this.database);

  final AppDatabase database;

  static String _packCredential(String hash, String salt) {
    return jsonEncode(<String, String>{
      'version': '1',
      'hash': hash,
      'salt': salt,
    });
  }

  static _StoredCredential _unpackCredential(String stored) {
    try {
      final decoded = jsonDecode(stored);
      if (decoded is Map<String, dynamic> &&
          decoded['hash'] is String &&
          decoded['salt'] is String) {
        return _StoredCredential(
          hash: decoded['hash'] as String,
          salt: decoded['salt'] as String,
        );
      }
    } catch (_) {
      // An older row may contain only a hash. It cannot be verified by the
      // current PasswordService without its salt, so return an empty salt.
    }

    return _StoredCredential(hash: stored, salt: '');
  }

  DateTime _date(int milliseconds) =>
      DateTime.fromMillisecondsSinceEpoch(milliseconds);

  DateTime? _nullableDate(int? milliseconds) =>
      milliseconds == null ? null : _date(milliseconds);

  int? _milliseconds(DateTime? value) =>
      value?.millisecondsSinceEpoch;

  UserModel _toModel(AppUser row) {
    final password = _unpackCredential(row.passwordHash);
    final recovery = row.recoveryPinHash == null
        ? null
        : _unpackCredential(row.recoveryPinHash!);

    return UserModel(
      userId: row.id,
      fullName: row.fullName,
      username: row.normalizedUsername,
      email: row.normalizedEmail,
      passwordHash: password.hash,
      passwordSalt: password.salt,
      recoveryPinHash: recovery?.hash,
      recoveryPinSalt: recovery?.salt,
      isActive: row.isActive && row.accountStatus == 'active',
      isEmailVerified: false,
      failedLoginAttempts: row.failedLoginAttempts,
      lockedUntil: _nullableDate(row.lockedUntil),
      createdAt: _date(row.createdAt),
      updatedAt: _date(row.updatedAt),
      lastLoginAt: _nullableDate(row.lastLoginAt),
      lastPasswordChangedAt: _nullableDate(row.passwordChangedAt),
      metadataJson: row.bio == null
          ? null
          : jsonEncode(<String, String>{'bio': row.bio!}),
    );
  }

  @override
  Future<UserModel?> findByUsername(String username) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) return null;

    final row = await (database.select(database.usersTable)
      ..where((table) => table.normalizedUsername.equals(normalized)))
        .getSingleOrNull();

    return row == null ? null : _toModel(row);
  }

  @override
  Future<UserModel?> findByEmail(String email) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return null;

    final row = await (database.select(database.usersTable)
      ..where((table) => table.normalizedEmail.equals(normalized)))
        .getSingleOrNull();

    return row == null ? null : _toModel(row);
  }

  @override
  Future<UserModel?> findById(int userId) async {
    if (userId <= 0) return null;

    final row = await (database.select(database.usersTable)
      ..where((table) => table.id.equals(userId)))
        .getSingleOrNull();

    return row == null ? null : _toModel(row);
  }

  @override
  Future<UserModel> insertUser(UserModel user) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final existingUsers = await database.select(database.usersTable).get();

    final passwordHash = _packCredential(
      user.passwordHash,
      user.passwordSalt,
    );

    final recoveryHash = user.hasRecoveryPin
        ? _packCredential(
      user.recoveryPinHash!,
      user.recoveryPinSalt!,
    )
        : null;

    final insertedId = await database.into(database.usersTable).insert(
      UsersTableCompanion.insert(
        fullName: user.fullName.trim(),
        normalizedFullName:
        user.fullName.trim().toLowerCase().replaceAll(
          RegExp(r'\s+'),
          ' ',
        ),
        username: user.username.trim(),
        normalizedUsername: user.normalizedUsername,
        email: Value<String?>(user.normalizedEmail),
        normalizedEmail: Value<String?>(user.normalizedEmail),
        passwordHash: passwordHash,
        recoveryPinHash: Value<String?>(recoveryHash),
        accountStatus: const Value<String>('active'),
        isActive: Value<bool>(user.isActive),
        failedLoginAttempts: Value<int>(user.failedLoginAttempts),
        lockedUntil: Value<int?>(_milliseconds(user.lockedUntil)),
        lastLoginAt: Value<int?>(_milliseconds(user.lastLoginAt)),
        passwordChangedAt:
        Value<int?>(_milliseconds(user.lastPasswordChangedAt)),
        isFirstAccount: Value<bool>(existingUsers.isEmpty),
        createdAt: user.createdAt.millisecondsSinceEpoch,
        updatedAt: user.updatedAt.millisecondsSinceEpoch == 0
            ? now
            : user.updatedAt.millisecondsSinceEpoch,
      ),
    );

    final saved = await findById(insertedId);
    if (saved == null) {
      throw StateError('The new account could not be read after insertion.');
    }
    return saved;
  }

  @override
  Future<void> updateUser(UserModel user) async {
    if (user.userId <= 0) {
      throw ArgumentError('A persisted user ID is required.');
    }

    final updatedRows = await (database.update(database.usersTable)
      ..where((table) => table.id.equals(user.userId)))
        .write(
      UsersTableCompanion(
        fullName: Value<String>(user.fullName.trim()),
        normalizedFullName: Value<String>(
          user.fullName.trim().toLowerCase().replaceAll(
            RegExp(r'\s+'),
            ' ',
          ),
        ),
        username: Value<String>(user.username.trim()),
        normalizedUsername: Value<String>(user.normalizedUsername),
        email: Value<String?>(user.normalizedEmail),
        normalizedEmail: Value<String?>(user.normalizedEmail),
        passwordHash: Value<String>(
          _packCredential(user.passwordHash, user.passwordSalt),
        ),
        recoveryPinHash: Value<String?>(
          user.hasRecoveryPin
              ? _packCredential(
            user.recoveryPinHash!,
            user.recoveryPinSalt!,
          )
              : null,
        ),
        accountStatus: Value<String>(user.isActive ? 'active' : 'disabled'),
        isActive: Value<bool>(user.isActive),
        failedLoginAttempts: Value<int>(user.failedLoginAttempts),
        lockedUntil: Value<int?>(_milliseconds(user.lockedUntil)),
        lastLoginAt: Value<int?>(_milliseconds(user.lastLoginAt)),
        passwordChangedAt:
        Value<int?>(_milliseconds(user.lastPasswordChangedAt)),
        updatedAt: Value<int>(user.updatedAt.millisecondsSinceEpoch),
      ),
    );

    if (updatedRows == 0) {
      throw StateError('The account to update was not found.');
    }
  }

  @override
  Future<void> deleteUserCascade(int userId) async {
    if (userId <= 0) {
      throw ArgumentError('A valid user ID is required.');
    }

    final id = userId.toString();

    await database.transaction(() async {
      // Remove child rows first. These tables use the local user ID as text.
      await database.customStatement(
        'DELETE FROM routine_actions '
            'WHERE routine_id IN '
            '(SELECT id FROM routines WHERE user_id = ?)',
        [Variable<String>(id)],
      );

      const userOwnedTables = <String>[
        'reminders',
        'notes',
        'command_history',
        'custom_commands',
        'app_access_rules',
        'assistant_settings',
        'routines',
      ];

      for (final table in userOwnedTables) {
        await database.customStatement(
          'DELETE FROM $table WHERE user_id = ?',
          [Variable<String>(id)],
        );
      }

      await (database.delete(database.usersTable)
        ..where((table) => table.id.equals(userId)))
          .go();
    });
  }
}

class _StoredCredential {
  const _StoredCredential({
    required this.hash,
    required this.salt,
  });

  final String hash;
  final String salt;
}

/// Adapts the result-based secure-storage API to the authentication contract.
class SecureAuthSessionStorage implements AuthSessionStorage {
  SecureAuthSessionStorage(this.storage);

  final SecureStorageService storage;

  @override
  Future<int?> readSessionUserId() async {
    final result = await storage.getCurrentUserId();

    if (result.isSuccess) {
      return result.data;
    }

    if (result.isNotFound) {
      return null;
    }

    throw StateError(
      result.message ?? 'Unable to read the local account session.',
    );
  }

  @override
  Future<void> saveSessionUserId(int userId) async {
    final result = await storage.saveCurrentUserId(userId: userId);

    if (!result.isSuccess) {
      throw StateError(
        result.message ?? 'Unable to save the local account session.',
      );
    }
  }

  @override
  Future<void> clearSession() async {
    final result = await storage.clearCurrentSession();

    if (!result.isSuccess && !result.isNotFound) {
      throw StateError(
        result.message ?? 'Unable to clear the local account session.',
      );
    }
  }
}
