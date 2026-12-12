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

  String get namespaceKey {
    final a = _storage.aOptions;
    final iMap = _storage.iOptions.toMap();
    return 'flutter_secure_storage|'
        'a_ns=${a.storageNamespace ?? ''}|'
        'a_prefix=${a.preferencesKeyPrefix ?? ''}|'
        'i_acct=${iMap['accountName'] ?? ''}|'
        'i_grp=${iMap['groupId'] ?? ''}';
  }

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

class StorageBindingConflictException implements Exception {
  StorageBindingConflictException(this.message);
  final String message;

  @override
  String toString() => 'StorageBindingConflictException: $message';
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

class _SlotBindingRecord {
  _SlotBindingRecord({
    required this.identity,
    required this.dbExistsCheck,
    this.syncDbExistsCheck,
    this.isLiveCheck,
  });

  final String identity;
  Future<bool> Function() dbExistsCheck;
  bool Function()? syncDbExistsCheck;
  bool Function()? isLiveCheck;
  int activeOps = 0;
  bool hasProvisionedKey = false;
  bool managedByServiceRegistry = false;
}

class _IdentityBindingRecord {
  _IdentityBindingRecord({
    required this.keyStorageKey,
    required this.storageNamespace,
    required this.dbExistsCheck,
    this.syncDbExistsCheck,
    this.isLiveCheck,
    this.isNamespaceLiveCheck,
  });

  final String keyStorageKey;
  final Object storageNamespace;
  Future<bool> Function() dbExistsCheck;
  bool Function()? syncDbExistsCheck;
  bool Function()? isLiveCheck;
  bool Function(Object namespaceToken)? isNamespaceLiveCheck;
  int activeOps = 0;
  bool hasProvisionedKey = false;
  bool managedByServiceRegistry = false;
}

class _StorageNamespaceState {
  final Map<String, _AsyncMutex> slotLocks = <String, _AsyncMutex>{};
  final Map<String, _SlotBindingRecord> slotBindings =
      <String, _SlotBindingRecord>{};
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
    this.isBindingLiveCheck,
    this.isNamespaceLiveCheck,
  }) : _storage =
           storage ??
           const FlutterSecureStoragePort(
             FlutterSecureStorage(
               aOptions: androidOptions,
               iOptions: iosOptions,
             ),
           ),
       _csprng = csprng ?? Random.secure() {
    if (keyStorageKey.trim().isEmpty) {
      throw InvalidKeyMaterialException(
        'keyStorageKey must not be empty or whitespace.',
      );
    }
  }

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
  static final Map<String, Object> _namedStorageNamespaces = <String, Object>{};
  static final Expando<Object> _customStorageNamespaces = Expando<Object>(
    'fsrCustomStorageNamespaces',
  );
  static final Expando<_StorageNamespaceState> _namespaceStates =
      Expando<_StorageNamespaceState>('fsrStorageNamespaceStates');
  static final Map<String, _IdentityBindingRecord> _identityBindings =
      <String, _IdentityBindingRecord>{};

  final SecureKeyValuePort _storage;
  final Future<bool> Function() databaseFileExists;
  final Future<void> Function() deleteDatabaseFiles;
  final Random _csprng;
  final String keyStorageKey;
  final String? lockIdentity;
  final bool Function()? isBindingLiveCheck;
  final bool Function(Object namespaceToken)? isNamespaceLiveCheck;

  static Object storageNamespaceToken(SecureKeyValuePort port) {
    if (port is FlutterSecureStoragePort) {
      return _namedStorageNamespaces.putIfAbsent(port.namespaceKey, Object.new);
    }
    return _customStorageNamespaces[port] ??= Object();
  }

  static _StorageNamespaceState _stateForToken(Object token) {
    return _namespaceStates[token] ??= _StorageNamespaceState();
  }

  static bool isValidDbKeyHex(String? candidate) {
    if (candidate == null || candidate.length != 64) {
      return false;
    }
    if (candidate == _allZeroHex) {
      return false;
    }
    return _hex64Pattern.hasMatch(candidate);
  }

  /// Synchronously validates and binds `(storage, keyStorageKey) <-> lockIdentity`
  /// for callers that manage explicit DB lifecycle/disk state (such as
  /// `LocalEncryptedFoundationService`). Throws [StorageBindingConflictException]
  /// before any mutation when a slot/DB conflict exists.
  static void claimCanonicalServiceBinding({
    required SecureKeyValuePort storage,
    required String keyStorageKey,
    required String lockIdentity,
    required bool Function() isBindingLiveCheck,
    required bool Function(Object namespaceToken) isNamespaceLiveCheck,
    required bool Function() syncDbArtifactsExistCheck,
    required bool forMutation,
  }) {
    if (keyStorageKey.trim().isEmpty) {
      throw InvalidKeyMaterialException(
        'keyStorageKey must not be empty or whitespace.',
      );
    }
    if (lockIdentity.trim().isEmpty) {
      throw StorageBindingConflictException(
        'lockIdentity must not be empty when claiming canonical binding.',
      );
    }

    final nsToken = storageNamespaceToken(storage);
    final nsState = _stateForToken(nsToken);

    final existingSlot = nsState.slotBindings[keyStorageKey];
    if (existingSlot != null && existingSlot.identity != lockIdentity) {
      final stillBound =
          existingSlot.activeOps > 0 ||
          (existingSlot.isLiveCheck?.call() ?? false) ||
          (existingSlot.syncDbExistsCheck?.call() ?? false) ||
          (!existingSlot.managedByServiceRegistry &&
              existingSlot.hasProvisionedKey);
      if (stillBound) {
        throw StorageBindingConflictException(
          'Storage slot "$keyStorageKey" is already bound to "${existingSlot.identity}" '
          'and cannot be used for "$lockIdentity".',
        );
      }
      if (existingSlot.managedByServiceRegistry) {
        nsState.slotBindings.remove(keyStorageKey);
        final otherId = _identityBindings[existingSlot.identity];
        if (otherId != null && otherId.activeOps == 0) {
          _identityBindings.remove(existingSlot.identity);
        }
      } else {
        throw StorageBindingConflictException(
          'Storage slot "$keyStorageKey" is already bound to "${existingSlot.identity}".',
        );
      }
    }

    final existingId = _identityBindings[lockIdentity];
    if (existingId != null) {
      final idStillBound =
          existingId.activeOps > 0 ||
          (existingId.isLiveCheck?.call() ?? false) ||
          (!existingId.managedByServiceRegistry &&
              existingId.hasProvisionedKey) ||
          syncDbArtifactsExistCheck();
      if (idStillBound) {
        if (existingId.keyStorageKey != keyStorageKey) {
          throw StorageBindingConflictException(
            'Database "$lockIdentity" is already bound to storage slot '
            '"${existingId.keyStorageKey}" and cannot use "$keyStorageKey".',
          );
        }
        if (existingId.storageNamespace != nsToken) {
          final existingNsState = _stateForToken(existingId.storageNamespace);
          final existingSlotRec = existingNsState.slotBindings[keyStorageKey];
          final boundNsLive = existingId.isNamespaceLiveCheck != null
              ? existingId.isNamespaceLiveCheck!(existingId.storageNamespace)
              : (existingId.isLiveCheck?.call() ?? false);
          final activeRuntime =
              existingId.activeOps > 0 ||
              (existingSlotRec?.activeOps ?? 0) > 0 ||
              boundNsLive;
          if (activeRuntime || forMutation) {
            throw StorageBindingConflictException(
              'Database "$lockIdentity" is bound to a different secure storage instance.',
            );
          }
        }
      } else if (existingId.managedByServiceRegistry) {
        final oldNsState = _stateForToken(existingId.storageNamespace);
        final oldSlot = oldNsState.slotBindings[existingId.keyStorageKey];
        if (oldSlot != null &&
            oldSlot.identity == lockIdentity &&
            oldSlot.activeOps == 0) {
          oldNsState.slotBindings.remove(existingId.keyStorageKey);
        }
        _identityBindings.remove(lockIdentity);
      }
    }

    final slotRecord = nsState.slotBindings.putIfAbsent(
      keyStorageKey,
      () => _SlotBindingRecord(
        identity: lockIdentity,
        dbExistsCheck: () async => syncDbArtifactsExistCheck(),
        syncDbExistsCheck: syncDbArtifactsExistCheck,
        isLiveCheck: isBindingLiveCheck,
      ),
    );
    slotRecord.dbExistsCheck = () async => syncDbArtifactsExistCheck();
    slotRecord.syncDbExistsCheck = syncDbArtifactsExistCheck;
    slotRecord.isLiveCheck = isBindingLiveCheck;
    slotRecord.managedByServiceRegistry = true;

    final idRecord = _identityBindings.putIfAbsent(
      lockIdentity,
      () => _IdentityBindingRecord(
        keyStorageKey: keyStorageKey,
        storageNamespace: nsToken,
        dbExistsCheck: () async => syncDbArtifactsExistCheck(),
        syncDbExistsCheck: syncDbArtifactsExistCheck,
        isLiveCheck: isBindingLiveCheck,
        isNamespaceLiveCheck: isNamespaceLiveCheck,
      ),
    );
    if (idRecord.storageNamespace == nsToken &&
        idRecord.keyStorageKey == keyStorageKey) {
      idRecord.dbExistsCheck = () async => syncDbArtifactsExistCheck();
      idRecord.syncDbExistsCheck = syncDbArtifactsExistCheck;
      idRecord.isLiveCheck = isBindingLiveCheck;
      idRecord.isNamespaceLiveCheck = isNamespaceLiveCheck;
      idRecord.managedByServiceRegistry = true;
    }
  }

  /// Releases a service-managed binding ONLY when no active ops/services/stores
  /// remain and all database artifacts on disk have been removed.
  static void releaseUnusedServiceBinding({
    required SecureKeyValuePort storage,
    required String keyStorageKey,
    required String lockIdentity,
  }) {
    final nsToken = storageNamespaceToken(storage);
    final nsState = _stateForToken(nsToken);
    final slotRecord = nsState.slotBindings[keyStorageKey];
    if (slotRecord != null &&
        slotRecord.identity == lockIdentity &&
        slotRecord.managedByServiceRegistry &&
        slotRecord.activeOps == 0 &&
        !(slotRecord.isLiveCheck?.call() ?? false) &&
        !(slotRecord.syncDbExistsCheck?.call() ?? false)) {
      nsState.slotBindings.remove(keyStorageKey);
    }
    final idRecord = _identityBindings[lockIdentity];
    if (idRecord != null &&
        idRecord.managedByServiceRegistry &&
        idRecord.activeOps == 0 &&
        !(idRecord.isLiveCheck?.call() ?? false) &&
        !(idRecord.syncDbExistsCheck?.call() ?? false)) {
      _identityBindings.remove(lockIdentity);
    }
  }

  Future<bool> _isRecordStillBound(
    _SlotBindingRecord? slotRecord,
    _IdentityBindingRecord? idRecord,
  ) async {
    if (slotRecord != null) {
      if (slotRecord.activeOps > 0) {
        return true;
      }
      if (slotRecord.isLiveCheck?.call() ?? false) {
        return true;
      }
      if (!slotRecord.managedByServiceRegistry &&
          slotRecord.hasProvisionedKey) {
        return true;
      }
      if (await slotRecord.dbExistsCheck()) {
        return true;
      }
    }
    if (idRecord != null) {
      if (idRecord.activeOps > 0) {
        return true;
      }
      if (idRecord.isLiveCheck?.call() ?? false) {
        return true;
      }
      if (!idRecord.managedByServiceRegistry && idRecord.hasProvisionedKey) {
        return true;
      }
      if (await idRecord.dbExistsCheck()) {
        return true;
      }
    }
    return false;
  }

  Future<T> _withBoundSlotLock<T>(
    Future<T> Function(
      _SlotBindingRecord? slotRecord,
      _IdentityBindingRecord? idRecord,
    )
    action, {
    required bool forMutation,
  }) async {
    final nsToken = storageNamespaceToken(_storage);
    final nsState = _stateForToken(nsToken);
    final explicitId = lockIdentity;

    _SlotBindingRecord? claimedSlotRecord;
    _IdentityBindingRecord? claimedIdRecord;

    if (explicitId != null && explicitId.isNotEmpty) {
      final existingSlot = nsState.slotBindings[keyStorageKey];
      if (existingSlot != null && existingSlot.identity != explicitId) {
        final fastBound =
            existingSlot.activeOps > 0 ||
            (existingSlot.isLiveCheck?.call() ?? false) ||
            (!existingSlot.managedByServiceRegistry &&
                existingSlot.hasProvisionedKey);
        if (fastBound || await _isRecordStillBound(existingSlot, null)) {
          throw StorageBindingConflictException(
            'Storage slot "$keyStorageKey" is already bound to "${existingSlot.identity}" '
            'and cannot be used for "$explicitId".',
          );
        }
        nsState.slotBindings.remove(keyStorageKey);
        final staleId = _identityBindings[existingSlot.identity];
        if (staleId != null && staleId.activeOps == 0) {
          _identityBindings.remove(existingSlot.identity);
        }
      }

      final existingId = _identityBindings[explicitId];
      if (existingId != null) {
        if (existingId.keyStorageKey != keyStorageKey) {
          final fastBound =
              existingId.activeOps > 0 ||
              (existingId.isLiveCheck?.call() ?? false) ||
              (!existingId.managedByServiceRegistry &&
                  existingId.hasProvisionedKey);
          if (fastBound || await _isRecordStillBound(null, existingId)) {
            throw StorageBindingConflictException(
              'Identity "$explicitId" is already bound to storage slot '
              '"${existingId.keyStorageKey}" and cannot use "$keyStorageKey".',
            );
          }
          final oldNs = _stateForToken(existingId.storageNamespace);
          final oldSlot = oldNs.slotBindings[existingId.keyStorageKey];
          if (oldSlot != null &&
              oldSlot.identity == explicitId &&
              oldSlot.activeOps == 0) {
            oldNs.slotBindings.remove(existingId.keyStorageKey);
          }
          _identityBindings.remove(explicitId);
        } else if (existingId.storageNamespace != nsToken) {
          final boundNsLive = existingId.isNamespaceLiveCheck != null
              ? existingId.isNamespaceLiveCheck!(existingId.storageNamespace)
              : (existingId.isLiveCheck?.call() ?? false);
          final isLive = existingId.activeOps > 0 || boundNsLive;
          if (isLive || forMutation) {
            throw StorageBindingConflictException(
              'Identity "$explicitId" is bound to a different secure storage instance.',
            );
          }
        }
      }

      // Re-check synchronously after any optional async dbExistsCheck above.
      final postAwaitSlot = nsState.slotBindings[keyStorageKey];
      if (postAwaitSlot != null && postAwaitSlot.identity != explicitId) {
        throw StorageBindingConflictException(
          'Storage slot "$keyStorageKey" was claimed concurrently by "${postAwaitSlot.identity}".',
        );
      }
      final postAwaitId = _identityBindings[explicitId];
      if (postAwaitId != null && postAwaitId.keyStorageKey != keyStorageKey) {
        throw StorageBindingConflictException(
          'Identity "$explicitId" was claimed concurrently by slot "${postAwaitId.keyStorageKey}".',
        );
      }

      claimedSlotRecord = nsState.slotBindings.putIfAbsent(
        keyStorageKey,
        () => _SlotBindingRecord(
          identity: explicitId,
          dbExistsCheck: databaseFileExists,
          isLiveCheck: isBindingLiveCheck,
        ),
      );
      claimedSlotRecord.dbExistsCheck = databaseFileExists;
      claimedSlotRecord.isLiveCheck =
          isBindingLiveCheck ?? claimedSlotRecord.isLiveCheck;
      claimedSlotRecord.activeOps += 1;

      final existingOrNewId = _identityBindings.putIfAbsent(
        explicitId,
        () => _IdentityBindingRecord(
          keyStorageKey: keyStorageKey,
          storageNamespace: nsToken,
          dbExistsCheck: databaseFileExists,
          isLiveCheck: isBindingLiveCheck,
          isNamespaceLiveCheck: isNamespaceLiveCheck,
        ),
      );
      if (existingOrNewId.storageNamespace == nsToken &&
          existingOrNewId.keyStorageKey == keyStorageKey) {
        existingOrNewId.dbExistsCheck = databaseFileExists;
        existingOrNewId.isLiveCheck =
            isBindingLiveCheck ?? existingOrNewId.isLiveCheck;
        existingOrNewId.isNamespaceLiveCheck =
            isNamespaceLiveCheck ?? existingOrNewId.isNamespaceLiveCheck;
      }
      existingOrNewId.activeOps += 1;
      claimedIdRecord = existingOrNewId;
    }

    try {
      final mutex = nsState.slotLocks.putIfAbsent(
        keyStorageKey,
        _AsyncMutex.new,
      );
      return await mutex.synchronized(
        () => action(claimedSlotRecord, claimedIdRecord),
      );
    } finally {
      if (claimedSlotRecord != null) {
        claimedSlotRecord.activeOps -= 1;
      }
      if (claimedIdRecord != null) {
        claimedIdRecord.activeOps -= 1;
      }
    }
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
    return _withBoundSlotLock((slotRecord, idRecord) async {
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
        slotRecord?.hasProvisionedKey = true;
        idRecord?.hasProvisionedKey = true;
        return newKey;
      }

      if (!isValidDbKeyHex(rawKey)) {
        throw InvalidKeyMaterialException(
          'Stored keystore material is malformed; refusing plaintext fallback.',
        );
      }
      slotRecord?.hasProvisionedKey = true;
      idRecord?.hasProvisionedKey = true;
      return rawKey;
    }, forMutation: false);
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

    return _withBoundSlotLock((slotRecord, idRecord) async {
      await deleteDatabaseFiles();
      try {
        slotRecord?.hasProvisionedKey = false;
        idRecord?.hasProvisionedKey = false;
        await _storage.delete(key: keyStorageKey);
        final freshKey = _generate256BitHexKey();
        await _storage.write(key: keyStorageKey, value: freshKey);
        slotRecord?.hasProvisionedKey = true;
        idRecord?.hasProvisionedKey = true;
        return freshKey;
      } catch (err) {
        throw KeystoreAccessException(
          'Failed to re-provision keystore key during re-bootstrap.',
          err,
        );
      }
    }, forMutation: true);
  }
}
