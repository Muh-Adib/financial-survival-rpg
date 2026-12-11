import 'dart:async';
import 'dart:io';

import 'package:fsr_mobile/security/encrypted_replica_store.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LocalBootstrapOutcome {
  const LocalBootstrapOutcome({
    required this.encryptedReplicaReady,
    required this.keyLossDetected,
    required this.cipherVersion,
    required this.errorSummary,
  });

  final bool encryptedReplicaReady;
  final bool keyLossDetected;
  final String cipherVersion;
  final String? errorSummary;
}

class _ServiceAsyncMutex {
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

class _RefCountedServiceMutex {
  final _ServiceAsyncMutex mutex = _ServiceAsyncMutex();
  int activeWaiters = 0;
}

/// Integrates [KeystoreKeyManager] (`ThisDeviceOnly`, `resetOnError: false`)
/// with [EncryptedReplicaStore] (`sqflite_sqlcipher`) on disk (`ADR-0010` / `W1-02`).
class LocalEncryptedFoundationService {
  LocalEncryptedFoundationService({
    required this.dbPath,
    SecureKeyValuePort? storagePort,
    this.sqlCipherDriver,
    this.keyStorageKey = KeystoreKeyManager.dbKeyStorageKey,
  }) : _canonicalDbPath = p.normalize(p.absolute(dbPath)) {
    _keyManager = KeystoreKeyManager(
      storage: storagePort,
      databaseFileExists: () async => File(dbPath).exists(),
      deleteDatabaseFiles: _deleteDatabaseArtifacts,
      keyStorageKey: keyStorageKey,
      lockIdentity: 'db:$_canonicalDbPath',
    );
  }

  static Future<LocalEncryptedFoundationService> createDefault({
    String fileName = 'fsr_local_replica.db',
  }) async {
    final dir = await getApplicationSupportDirectory();
    return LocalEncryptedFoundationService(dbPath: p.join(dir.path, fileName));
  }

  static final Map<String, _RefCountedServiceMutex> _dbLifecycleLocks =
      <String, _RefCountedServiceMutex>{};

  final String dbPath;
  final String _canonicalDbPath;
  final String keyStorageKey;
  final SqlCipherDriver? sqlCipherDriver;
  late final KeystoreKeyManager _keyManager;
  EncryptedReplicaStore? _store;
  int _lifecycleEpoch = 0;
  bool _disposed = false;

  EncryptedReplicaStore? get store => _store;

  Future<T> _withDbLifecycleLock<T>(Future<T> Function() action) async {
    final lockKey = '$_canonicalDbPath::$keyStorageKey';
    final entry = _dbLifecycleLocks.putIfAbsent(
      lockKey,
      _RefCountedServiceMutex.new,
    );
    entry.activeWaiters += 1;
    try {
      return await entry.mutex.synchronized(action);
    } finally {
      entry.activeWaiters -= 1;
      if (entry.activeWaiters == 0) {
        _dbLifecycleLocks.remove(lockKey);
      }
    }
  }

  Future<void> _deleteDatabaseArtifacts() async {
    for (final suffix in const <String>['', '-journal', '-wal', '-shm']) {
      final f = File('$dbPath$suffix');
      if (await f.exists()) {
        await f.delete();
      }
    }
  }

  Future<LocalBootstrapOutcome> initialize() async {
    if (_disposed) {
      return const LocalBootstrapOutcome(
        encryptedReplicaReady: false,
        keyLossDetected: false,
        cipherVersion: 'disposed',
        errorSummary: 'Service instance has already been disposed.',
      );
    }
    final myEpoch = _lifecycleEpoch;

    return _withDbLifecycleLock(() async {
      if (_disposed || _lifecycleEpoch != myEpoch) {
        return const LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: false,
          cipherVersion: 'lifecycle_superseded',
          errorSummary:
              'Initialization superseded by concurrent wipe or dispose.',
        );
      }

      final existingStore = _store;
      if (existingStore != null && existingStore.isOpen) {
        return LocalBootstrapOutcome(
          encryptedReplicaReady: true,
          keyLossDetected: false,
          cipherVersion: existingStore.cipherVersion ?? 'unknown',
          errorSummary: null,
        );
      }

      EncryptedReplicaStore? candidateStore;
      try {
        final dbKey = await _keyManager.obtainOrProvisionDbKey();
        if (_disposed || _lifecycleEpoch != myEpoch) {
          return const LocalBootstrapOutcome(
            encryptedReplicaReady: false,
            keyLossDetected: false,
            cipherVersion: 'lifecycle_superseded',
            errorSummary:
                'Initialization superseded before opening encrypted replica.',
          );
        }

        candidateStore = EncryptedReplicaStore(
          dbPath: dbPath,
          driver: sqlCipherDriver,
        );
        await candidateStore.open(encryptionKeyHex: dbKey);

        if (_disposed || _lifecycleEpoch != myEpoch) {
          await candidateStore.close();
          return const LocalBootstrapOutcome(
            encryptedReplicaReady: false,
            keyLossDetected: false,
            cipherVersion: 'lifecycle_superseded',
            errorSummary:
                'Initialization superseded before handle publication.',
          );
        }

        _store = candidateStore;
        return LocalBootstrapOutcome(
          encryptedReplicaReady: true,
          keyLossDetected: false,
          cipherVersion: candidateStore.cipherVersion ?? 'unknown',
          errorSummary: null,
        );
      } on KeyCorruptOrLostException catch (err) {
        await candidateStore?.close();
        return LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: true,
          cipherVersion: 'locked_key_missing',
          errorSummary: err.message,
        );
      } on WrongKeyOrCorruptDatabaseException catch (err) {
        await candidateStore?.close();
        return LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: true,
          cipherVersion: 'locked_wrong_key',
          errorSummary: err.message,
        );
      } on KeystoreAccessException catch (err) {
        await candidateStore?.close();
        return LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: false,
          cipherVersion: 'keystore_unavailable',
          errorSummary: err.message,
        );
      } on InvalidKeyMaterialException catch (err) {
        await candidateStore?.close();
        return LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: true,
          cipherVersion: 'invalid_key_material',
          errorSummary: err.message,
        );
      }
    });
  }

  Future<LocalBootstrapOutcome> confirmWipeAndRebootstrap({
    required bool explicitUserConfirmed,
  }) async {
    if (!explicitUserConfirmed) {
      throw ExplicitConsentRequiredException(
        'Wiping the unreadable encrypted local replica requires explicit user confirmation.',
      );
    }
    if (_disposed) {
      return const LocalBootstrapOutcome(
        encryptedReplicaReady: false,
        keyLossDetected: false,
        cipherVersion: 'disposed',
        errorSummary: 'Service instance has already been disposed.',
      );
    }

    _lifecycleEpoch += 1;
    final myEpoch = _lifecycleEpoch;

    return _withDbLifecycleLock(() async {
      if (_disposed || _lifecycleEpoch != myEpoch) {
        return const LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: false,
          cipherVersion: 'lifecycle_superseded',
          errorSummary: 'Wipe & re-bootstrap superseded by newer lifecycle op.',
        );
      }

      await _store?.close();
      _store = null;

      EncryptedReplicaStore? candidateStore;
      try {
        final freshKey = await _keyManager.confirmWipeAndRebootstrap(
          explicitUserConfirmed: explicitUserConfirmed,
        );
        if (_disposed || _lifecycleEpoch != myEpoch) {
          return const LocalBootstrapOutcome(
            encryptedReplicaReady: false,
            keyLossDetected: false,
            cipherVersion: 'lifecycle_superseded',
            errorSummary: 'Wipe & re-bootstrap superseded before store open.',
          );
        }

        candidateStore = EncryptedReplicaStore(
          dbPath: dbPath,
          driver: sqlCipherDriver,
        );
        await candidateStore.open(encryptionKeyHex: freshKey);

        if (_disposed || _lifecycleEpoch != myEpoch) {
          await candidateStore.close();
          return const LocalBootstrapOutcome(
            encryptedReplicaReady: false,
            keyLossDetected: false,
            cipherVersion: 'lifecycle_superseded',
            errorSummary:
                'Wipe & re-bootstrap superseded before handle publication.',
          );
        }

        _store = candidateStore;
        return LocalBootstrapOutcome(
          encryptedReplicaReady: true,
          keyLossDetected: false,
          cipherVersion: candidateStore.cipherVersion ?? 'unknown',
          errorSummary: null,
        );
      } on WrongKeyOrCorruptDatabaseException catch (err) {
        await candidateStore?.close();
        return LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: true,
          cipherVersion: 'locked_wrong_key',
          errorSummary: err.message,
        );
      } on KeystoreAccessException catch (err) {
        await candidateStore?.close();
        return LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: false,
          cipherVersion: 'keystore_unavailable',
          errorSummary: err.message,
        );
      } on InvalidKeyMaterialException catch (err) {
        await candidateStore?.close();
        return LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: true,
          cipherVersion: 'invalid_key_material',
          errorSummary: err.message,
        );
      }
    });
  }

  Future<void> dispose() async {
    _disposed = true;
    _lifecycleEpoch += 1;
    await _withDbLifecycleLock(() async {
      await _store?.close();
      _store = null;
    });
  }
}
