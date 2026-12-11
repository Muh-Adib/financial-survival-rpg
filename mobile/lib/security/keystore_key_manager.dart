import 'dart:async';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SecureKeyValuePort {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String value});
  Future<void> delete({required String key});
}

class FlutterSecureStoragePort implements SecureKeyValuePort {
  const FlutterSecureStoragePort(this._storage);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read({required String key}) {
    return _storage.read(key: key);
  }

  @override
  Future<void> write({required String key, required String value}) {
    return _storage.write(key: key, value: value);
  }

  @override
  Future<void> delete({required String key}) {
    return _storage.delete(key: key);
  }
}

class InvalidKeyMaterialException implements Exception {
  InvalidKeyMaterialException(this.message);
  final String message;

  @override
  String toString() => 'InvalidKeyMaterialException: $message';
}

class KeyCorruptOrLostException implements Exception {
  KeyCorruptOrLostException(this.message);
  final String message;

  @override
  String toString() => 'KeyCorruptOrLostException: $message';
}

class KeystoreAccessException implements Exception {
  KeystoreAccessException(this.message, [this.cause]);
  final String message;
  final Object? cause;

  @override
  String toString() => 'KeystoreAccessException: $message';
}

class ExplicitConsentRequiredException implements Exception {
  ExplicitConsentRequiredException(this.message);
  final String message;

  @override
  String toString() => 'ExplicitConsentRequiredException: $message';
}

class _AsyncMutex {
  Future<void> _tail = Future<void>.value();

  Future<T> synchronized<T>(Future<T> Function() action) {
    final prev = _tail;
    final completer = Completer<void>();
    _tail = completer.future;

    return prev.then((_) => action()).whenComplete(() {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
  }
}

class _RefCountedMutex {
  final _AsyncMutex mutex = _AsyncMutex();
  int activeWaiters = 0;
}

/// Manages the local 256-bit SQLCipher database key using device-bound secure storage
/// (`ThisDeviceOnly` on Apple Keychain and `resetOnError: false` / `migrateWithBackup: false`
/// on Android Keystore) per ADR-0010 (`W1-02`).
class KeystoreKeyManager {
  KeystoreKeyManager({
    SecureKeyValuePort? storage,
    required this.databaseFileExists,
    required this.deleteDatabaseFiles,
    Random? csprng,
    this.keyStorageKey = dbKeyStorageKey,
    this.lockIdentity,
  }) : _storage =
           storage ??
           const FlutterSecureStoragePort(
             FlutterSecureStorage(
               aOptions: androidOptions,
               iOptions: iosOptions,
             ),
           ),
       _csprng = csprng ?? Random.secure();

  static const String dbKeyStorageKey = 'fsr_sqlcipher_db_key_v1';

  /// CRITICAL: `resetOnError` MUST be false so Keystore errors fail closed instead of
  /// silently erasing the DB encryption key while offline drafts exist on disk.
  static const AndroidOptions androidOptions = AndroidOptions(
    resetOnError: false,
    migrateWithBackup: false,
    keyCipherAlgorithm:
        KeyCipherAlgorithm.RSA_ECB_OAEPwithSHA_256andMGF1Padding,
    storageCipherAlgorithm: StorageCipherAlgorithm.AES_GCM_NoPadding,
  );

  /// Enforces `ThisDeviceOnly` (non-synchronizable) iOS Keychain storage.
  static const IOSOptions iosOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
    synchronizable: false,
  );

  static final RegExp _hex64Pattern = RegExp(r'^[0-9a-f]{64}$');
  static final String _allZeroHex = '0' * 64;
  static final Map<String, _RefCountedMutex> _namedIdentityLocks =
      <String, _RefCountedMutex>{};
  static final Expando<Map<String, _AsyncMutex>> _portLocks =
      Expando<Map<String, _AsyncMutex>>('fsrKeystorePortLocks');

  final SecureKeyValuePort _storage;
  final Future<bool> Function() databaseFileExists;
  final Future<void> Function() deleteDatabaseFiles;
  final Random _csprng;
  final String keyStorageKey;
  final String? lockIdentity;

  static bool isValidDbKeyHex(String? candidate) {
    if (candidate == null || candidate.length != 64) {
      return false;
    }
    if (candidate == _allZeroHex) {
      return false;
    }
    return _hex64Pattern.hasMatch(candidate);
  }

  Future<T> _withIdentityLock<T>(Future<T> Function() action) async {
    final explicitId = lockIdentity;
    if (explicitId != null && explicitId.isNotEmpty) {
      final compositeKey = '$explicitId::$keyStorageKey';
      final entry = _namedIdentityLocks.putIfAbsent(
        compositeKey,
        _RefCountedMutex.new,
      );
      entry.activeWaiters += 1;
      try {
        return await entry.mutex.synchronized(action);
      } finally {
        entry.activeWaiters -= 1;
        if (entry.activeWaiters == 0) {
          _namedIdentityLocks.remove(compositeKey);
        }
      }
    }

    final locksByKey = _portLocks[_storage] ??= <String, _AsyncMutex>{};
    final mutex = locksByKey.putIfAbsent(keyStorageKey, _AsyncMutex.new);
    return mutex.synchronized(action);
  }

  String _generate256BitHexKey() {
    final buffer = StringBuffer();
    for (var i = 0; i < 32; i += 1) {
      final byte = _csprng.nextInt(256);
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    final key = buffer.toString();
    if (!isValidDbKeyHex(key)) {
      throw InvalidKeyMaterialException(
        'CSPRNG generated degenerate key material',
      );
    }
    return key;
  }

  /// Obtains the existing 256-bit key or provisions a fresh one ONLY on clean install
  /// (when no local SQLCipher DB file exists yet). Fails closed on key-loss or storage errors.
  Future<String> obtainOrProvisionDbKey() {
    return _withIdentityLock(() async {
      String? rawKey;
      try {
        rawKey = await _storage.read(key: keyStorageKey);
      } catch (err) {
        throw KeystoreAccessException(
          'Secure keystore read failed; local encrypted store remains locked.',
          err,
        );
      }

      if (rawKey == null) {
        final dbExists = await databaseFileExists();
        if (dbExists) {
          throw KeyCorruptOrLostException(
            'Local encrypted database exists without a device key. '
            'Explicit user confirmation is required before wiping and re-bootstrapping.',
          );
        }
        final newKey = _generate256BitHexKey();
        try {
          await _storage.write(key: keyStorageKey, value: newKey);
        } catch (err) {
          throw KeystoreAccessException(
            'Failed to persist generated key into device keystore.',
            err,
          );
        }
        return newKey;
      }

      if (!isValidDbKeyHex(rawKey)) {
        throw InvalidKeyMaterialException(
          'Stored keystore material is malformed; refusing plaintext fallback.',
        );
      }
      return rawKey;
    });
  }

  /// ADR-0010 Key-Loss / Reinstall Protocol: wipes local unreadable encrypted DB + old key
  /// ONLY after explicit user confirmation, then provisions a fresh 256-bit key.
  Future<String> confirmWipeAndRebootstrap({
    required bool explicitUserConfirmed,
  }) {
    if (!explicitUserConfirmed) {
      return Future<String>.error(
        ExplicitConsentRequiredException(
          'Wiping the unreadable encrypted local replica requires explicit user confirmation.',
        ),
      );
    }

    return _withIdentityLock(() async {
      await deleteDatabaseFiles();
      try {
        await _storage.delete(key: keyStorageKey);
        final freshKey = _generate256BitHexKey();
        await _storage.write(key: keyStorageKey, value: freshKey);
        return freshKey;
      } catch (err) {
        throw KeystoreAccessException(
          'Failed to re-provision keystore key during re-bootstrap.',
          err,
        );
      }
    });
  }
}
