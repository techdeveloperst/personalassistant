
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'authentication_service.dart';

/// ---------------------------------------------------------------------------
/// PASSWORD SERVICE - KUTTY PERSONAL ASSISTANT
/// ---------------------------------------------------------------------------
///
/// Uses Argon2id for:
/// - Account passwords
/// - Recovery PINs
///
/// Security features:
/// - Cryptographically secure random salts
/// - Argon2id version 19
/// - 19 MiB memory cost
/// - 2 iterations
/// - 1 parallel lane
/// - 32-byte derived key
/// - Constant-time hash comparison
/// - Isolate-based hashing to avoid blocking the Flutter UI
///
/// Implements PasswordHasher from authentication_service.dart.
/// ---------------------------------------------------------------------------

class PasswordService implements PasswordHasher {
  // -------------------------------------------------------------------------
  // ARGON2ID CONFIGURATION
  // -------------------------------------------------------------------------

  static const int _memoryCost = 19456; // KiB = 19 MiB
  static const int _iterations = 2;
  static const int _parallelism = 1;
  static const int _saltLength = 16;
  static const int _hashLength = 32;

  static const int _argon2Version = 19;

  static const String _algorithm = 'argon2id';

  static const String _hashPrefix =
      'argon2id\$v=19\$m=19456,t=2,p=1\$';

  // -------------------------------------------------------------------------
  // SALT GENERATION
  // -------------------------------------------------------------------------

  Uint8List _generateSalt() {
    final random = Random.secure();

    return Uint8List.fromList(
      List<int>.generate(
        _saltLength,
            (_) => random.nextInt(256),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // DERIVE ARGON2ID KEY
  // -------------------------------------------------------------------------

  static Uint8List _deriveKeyInIsolate(
      Map<String, Object> arguments,
      ) {
    final passwordBytes =
    arguments['password'] as Uint8List;

    final saltBytes =
    arguments['salt'] as Uint8List;

    final generator = Argon2BytesGenerator();

    final parameters = Argon2Parameters(
      Argon2Parameters.ARGON2_id,
      saltBytes,
      desiredKeyLength: _hashLength,
      iterations: _iterations,
      memory: _memoryCost,
      lanes: _parallelism,
      version: Argon2Parameters.ARGON2_VERSION_13,
    );

    generator.init(parameters);

    return generator.process(passwordBytes);
  }

  Future<Uint8List> _deriveKey({
    required String secret,
    required Uint8List salt,
  }) async {
    final passwordBytes = Uint8List.fromList(
      utf8.encode(secret),
    );

    try {
      final result = await Isolate.run(
            () => _deriveKeyInIsolate({
          'password': passwordBytes,
          'salt': salt,
        }),
      );

      if (result.length != _hashLength) {
        throw StateError(
          'Argon2id generated an invalid hash length.',
        );
      }

      return result;
    } finally {
      // Best-effort cleanup of the temporary password bytes.
      passwordBytes.fillRange(
        0,
        passwordBytes.length,
        0,
      );
    }
  }

  // -------------------------------------------------------------------------
  // HASH GENERATION
  // -------------------------------------------------------------------------

  @override
  Future<PasswordHash> hash(String secret) async {
    if (secret.isEmpty) {
      throw ArgumentError(
        'Password or recovery PIN cannot be empty.',
      );
    }

    if (secret.length > 128) {
      throw ArgumentError(
        'Password or recovery PIN is too long.',
      );
    }

    final salt = _generateSalt();

    try {
      final derivedKey = await _deriveKey(
        secret: secret,
        salt: salt,
      );

      try {
        final encodedHash = base64Encode(derivedKey);
        final encodedSalt = base64Encode(salt);

        return PasswordHash(
          hash: '$_hashPrefix$encodedHash',
          salt: encodedSalt,
        );
      } finally {
        derivedKey.fillRange(
          0,
          derivedKey.length,
          0,
        );
      }
    } catch (_) {
      throw StateError(
        'Unable to generate a secure password hash.',
      );
    } finally {
      salt.fillRange(
        0,
        salt.length,
        0,
      );
    }
  }

  // -------------------------------------------------------------------------
  // HASH FORMAT VALIDATION
  // -------------------------------------------------------------------------

  bool _isSupportedHashFormat(String hash) {
    return hash.startsWith(_hashPrefix);
  }

  Uint8List? _decodeStoredHash(String hash) {
    if (!_isSupportedHashFormat(hash)) {
      return null;
    }

    final encodedHash = hash.substring(
      _hashPrefix.length,
    );

    try {
      final decoded = base64Decode(encodedHash);

      if (decoded.length != _hashLength) {
        return null;
      }

      return Uint8List.fromList(decoded);
    } catch (_) {
      return null;
    }
  }

  Uint8List? _decodeSalt(String salt) {
    try {
      final decoded = base64Decode(salt);

      if (decoded.length != _saltLength) {
        return null;
      }

      return Uint8List.fromList(decoded);
    } catch (_) {
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // CONSTANT-TIME COMPARISON
  // -------------------------------------------------------------------------

  bool _constantTimeEquals(
      Uint8List first,
      Uint8List second,
      ) {
    if (first.length != second.length) {
      return false;
    }

    var difference = 0;

    for (var i = 0; i < first.length; i++) {
      difference |= first[i] ^ second[i];
    }

    return difference == 0;
  }

  // -------------------------------------------------------------------------
  // PASSWORD VERIFICATION
  // -------------------------------------------------------------------------

  @override
  Future<bool> verify({
    required String secret,
    required String hash,
    required String salt,
  }) async {
    if (secret.isEmpty || secret.length > 128) {
      return false;
    }

    final storedHash = _decodeStoredHash(hash);
    final decodedSalt = _decodeSalt(salt);

    if (storedHash == null || decodedSalt == null) {
      return false;
    }

    Uint8List? calculatedHash;

    try {
      calculatedHash = await _deriveKey(
        secret: secret,
        salt: decodedSalt,
      );

      return _constantTimeEquals(
        calculatedHash,
        storedHash,
      );
    } catch (_) {
      // Never treat hashing errors as successful authentication.
      return false;
    } finally {
      storedHash.fillRange(
        0,
        storedHash.length,
        0,
      );

      decodedSalt.fillRange(
        0,
        decodedSalt.length,
        0,
      );

      calculatedHash?.fillRange(
        0,
        calculatedHash.length,
        0,
      );
    }
  }
}
