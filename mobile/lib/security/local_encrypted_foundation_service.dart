import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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

class _DbLifecycleState {
  _DbLifecycleState(this.canonicalDbPath);

  final String canonicalDbPath;
  final _ServiceAsyncMutex mutex = _ServiceAsyncMutex();
  final Set<LocalEncryptedFoundationService> registeredServices =
      <LocalEncryptedFoundationService>{};
  int activeLockWaiters = 0;

  bool isLive() =>
      registeredServices.isNotEmpty ||
      ReplicaPathCoordinator.hasLiveStoresOrOps(canonicalDbPath);

  bool isLiveForNamespace(Object namespaceToken) =>
      registeredServices.any(
        (s) =>
            KeystoreKeyManager.storageNamespaceToken(s._storagePort) ==
            namespaceToken,
      ) ||
      ReplicaPathCoordinator.hasLiveStoresOrOps(canonicalDbPath);
}

/// Integrates [KeystoreKeyManager] (`ThisDeviceOnly`, `resetOnError: false`)
/// with [EncryptedReplicaStore] (`sqflite_sqlcipher`) on disk (`ADR-0010` / `W1-02`).
class LocalEncryptedFoundationService {
  LocalEncryptedFoundationService({
    required this.dbPath,
    SecureKeyValuePort? storagePort,
    this.sqlCipherDriver,
    this.keyStorageKey = KeystoreKeyManager.dbKeyStorageKey,
  }) : _canonicalDbPath = ReplicaPathCoordinator.canonicalizeDbPath(dbPath),
       _storagePort =
           storagePort ??
           const FlutterSecureStoragePort(
             FlutterSecureStorage(
               aOptions: KeystoreKeyManager.androidOptions,
               iOptions: KeystoreKeyManager.iosOptions,
             ),
           ) {
    if (keyStorageKey.trim().isEmpty) {
      throw InvalidKeyMaterialException(
        'keyStorageKey must not be empty or whitespace.',
      );
    }
    _keyManager = KeystoreKeyManager(
      storage: _storagePort,
      databaseFileExists: () async =>
          _anyDbArtifactExistsSync(_canonicalDbPath),
      deleteDatabaseFiles: _deleteDatabaseArtifacts,
      keyStorageKey: keyStorageKey,
      lockIdentity: 'db:$_canonicalDbPath',
      isBindingLiveCheck: () =>
          _dbLifecycleStates[_canonicalDbPath]?.isLive() ?? false,
      isNamespaceLiveCheck: (ns) =>
          _dbLifecycleStates[_canonicalDbPath]?.isLiveForNamespace(ns) ?? false,
    );
  }

  static Future<LocalEncryptedFoundationService> createDefault({
    String fileName = 'fsr_local_replica.db',
  }) async {
    final dir = await getApplicationSupportDirectory();
    return LocalEncryptedFoundationService(dbPath: p.join(dir.path, fileName));
  }

  static final Map<String, _DbLifecycleState> _dbLifecycleStates =
      <String, _DbLifecycleState>{};

  final String dbPath;
  final String _canonicalDbPath;
  final SecureKeyValuePort _storagePort;
  final String keyStorageKey;
  final SqlCipherDriver? sqlCipherDriver;
  late final KeystoreKeyManager _keyManager;
  EncryptedReplicaStore? _store;
  int _lifecycleEpoch = 0;
  int _boundWipeGeneration = 0;
  bool _disposed = false;

  EncryptedReplicaStore? get store => _store;

  static bool _anyDbArtifactExistsSync(String canonicalPath) {
    for (final suffix in const <String>['', '-journal', '-wal', '-shm']) {
      if (File('$canonicalPath$suffix').existsSync()) {
        return true;
      }
    }
    return false;
  }

  _DbLifecycleState _stateForDb() {
    return _dbLifecycleStates.putIfAbsent(
      _canonicalDbPath,
      () => _DbLifecycleState(_canonicalDbPath),
    );
  }

  void _validateAndRegisterBinding({required bool forMutation}) {
    final dbState = _stateForDb();
    KeystoreKeyManager.claimCanonicalServiceBinding(
      storage: _storagePort,
      keyStorageKey: keyStorageKey,
      lockIdentity: 'db:$_canonicalDbPath',
      isBindingLiveCheck: dbState.isLive,
      isNamespaceLiveCheck: dbState.isLiveForNamespace,
      syncDbArtifactsExistCheck: () =>
          _anyDbArtifactExistsSync(_canonicalDbPath),
      forMutation: forMutation,
    );
    dbState.registeredServices.add(this);
  }

  Future<T> _withDbLifecycleLock<T>(Future<T> Function() action) async {
    final state = _stateForDb();
    state.activeLockWaiters += 1;
    try {
      return await state.mutex.synchronized(action);
    } finally {
      state.activeLockWaiters -= 1;
      if (state.activeLockWaiters == 0 &&
          !state.isLive() &&
          !_anyDbArtifactExistsSync(_canonicalDbPath)) {
        _dbLifecycleStates.remove(_canonicalDbPath);
      }
    }
  }

  Future<void> _deleteDatabaseArtifacts() async {
    for (final suffix in const <String>['', '-journal', '-wal', '-shm']) {
      final f = File('$_canonicalDbPath$suffix');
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

    // Validate canonical slot/DB binding synchronously BEFORE any mutation or wait.
    _validateAndRegisterBinding(forMutation: false);

    final myEpoch = _lifecycleEpoch;
    final capturedWipeGen = ReplicaPathCoordinator.currentWipeGeneration(
      _canonicalDbPath,
    );

    return _withDbLifecycleLock(() async {
      if (_disposed ||
          _lifecycleEpoch != myEpoch ||
          ReplicaPathCoordinator.currentWipeGeneration(_canonicalDbPath) !=
              capturedWipeGen) {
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
        if (_disposed ||
            _lifecycleEpoch != myEpoch ||
            ReplicaPathCoordinator.currentWipeGeneration(_canonicalDbPath) !=
                capturedWipeGen) {
          return const LocalBootstrapOutcome(
            encryptedReplicaReady: false,
            keyLossDetected: false,
            cipherVersion: 'lifecycle_superseded',
            errorSummary:
                'Initialization superseded before opening encrypted replica.',
          );
        }

        candidateStore = EncryptedReplicaStore(
          dbPath: _canonicalDbPath,
          driver: sqlCipherDriver,
        );
        await candidateStore.openForServiceLifecycle(
          encryptionKeyHex: dbKey,
          expectedWipeGeneration: capturedWipeGen,
          allowDuringActiveWipe: false,
        );

        if (_disposed ||
            _lifecycleEpoch != myEpoch ||
            ReplicaPathCoordinator.currentWipeGeneration(_canonicalDbPath) !=
                capturedWipeGen) {
          await candidateStore.invalidateAndCloseForWipe();
          return const LocalBootstrapOutcome(
            encryptedReplicaReady: false,
            keyLossDetected: false,
            cipherVersion: 'lifecycle_superseded',
            errorSummary:
                'Initialization superseded before handle publication.',
          );
        }

        _store = candidateStore;
        _boundWipeGeneration = capturedWipeGen;
        return LocalBootstrapOutcome(
          encryptedReplicaReady: true,
          keyLossDetected: false,
          cipherVersion: candidateStore.cipherVersion ?? 'unknown',
          errorSummary: null,
        );
      } on ReplicaHandleInvalidatedException catch (err) {
        await candidateStore?.invalidateAndCloseForWipe();
        return LocalBootstrapOutcome(
          encryptedReplicaReady: false,
          keyLossDetected: false,
          cipherVersion: 'lifecycle_superseded',
          errorSummary: err.message,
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

    // Validate canonical slot/DB binding BEFORE invalidating handles, deleting files,
    // or rotating keystore keys.
    _validateAndRegisterBinding(forMutation: true);

    _lifecycleEpoch += 1;
    final myEpoch = _lifecycleEpoch;
    final myWipeGen = ReplicaPathCoordinator.beginWipeRequest(_canonicalDbPath);

    final dbState = _stateForDb();
    for (final svc in dbState.registeredServices) {
      svc._store = null;
    }

    return _withDbLifecycleLock(() async {
      try {
        if (_disposed ||
            _lifecycleEpoch != myEpoch ||
            ReplicaPathCoordinator.currentWipeGeneration(_canonicalDbPath) !=
                myWipeGen) {
          return const LocalBootstrapOutcome(
            encryptedReplicaReady: false,
            keyLossDetected: false,
            cipherVersion: 'lifecycle_superseded',
            errorSummary:
                'Wipe & re-bootstrap superseded by newer lifecycle op.',
          );
        }

        // Wait for any in-flight operations on pre-wipe handles to drain and fail closed,
        // then close and invalidate every live store handle before deleting DB/WAL/SHM
        // and rotating the keystore key.
        await ReplicaPathCoordinator.waitForActiveOpsToDrain(_canonicalDbPath);
        await ReplicaPathCoordinator.invalidateAndCloseAllLiveStores(
          _canonicalDbPath,
        );
        for (final svc in dbState.registeredServices) {
          if (svc._boundWipeGeneration < myWipeGen) {
            svc._store = null;
          }
        }

        if (_disposed ||
            _lifecycleEpoch != myEpoch ||
            ReplicaPathCoordinator.currentWipeGeneration(_canonicalDbPath) !=
                myWipeGen) {
          return const LocalBootstrapOutcome(
            encryptedReplicaReady: false,
            keyLossDetected: false,
            cipherVersion: 'lifecycle_superseded',
            errorSummary:
                'Wipe & re-bootstrap superseded while draining live handles.',
          );
        }

        EncryptedReplicaStore? candidateStore;
        try {
          final freshKey = await _keyManager.confirmWipeAndRebootstrap(
            explicitUserConfirmed: explicitUserConfirmed,
          );
          if (_disposed ||
              _lifecycleEpoch != myEpoch ||
              ReplicaPathCoordinator.currentWipeGeneration(_canonicalDbPath) !=
                  myWipeGen) {
            return const LocalBootstrapOutcome(
              encryptedReplicaReady: false,
              keyLossDetected: false,
              cipherVersion: 'lifecycle_superseded',
              errorSummary: 'Wipe & re-bootstrap superseded before store open.',
            );
          }

          candidateStore = EncryptedReplicaStore(
            dbPath: _canonicalDbPath,
            driver: sqlCipherDriver,
          );
          await candidateStore.openForServiceLifecycle(
            encryptionKeyHex: freshKey,
            expectedWipeGeneration: myWipeGen,
            allowDuringActiveWipe: true,
          );

          if (_disposed ||
              _lifecycleEpoch != myEpoch ||
              ReplicaPathCoordinator.currentWipeGeneration(_canonicalDbPath) !=
                  myWipeGen) {
            await candidateStore.invalidateAndCloseForWipe();
            return const LocalBootstrapOutcome(
              encryptedReplicaReady: false,
              keyLossDetected: false,
              cipherVersion: 'lifecycle_superseded',
              errorSummary:
                  'Wipe & re-bootstrap superseded before handle publication.',
            );
          }

          _store = candidateStore;
          _boundWipeGeneration = myWipeGen;
          return LocalBootstrapOutcome(
            encryptedReplicaReady: true,
            keyLossDetected: false,
            cipherVersion: candidateStore.cipherVersion ?? 'unknown',
            errorSummary: null,
          );
        } on ReplicaHandleInvalidatedException catch (err) {
          await candidateStore?.invalidateAndCloseForWipe();
          return LocalBootstrapOutcome(
            encryptedReplicaReady: false,
            keyLossDetected: false,
            cipherVersion: 'lifecycle_superseded',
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
      } finally {
        ReplicaPathCoordinator.finishWipeRequest(_canonicalDbPath, myWipeGen);
      }
    });
  }

  Future<void> dispose() async {
    _disposed = true;
    _lifecycleEpoch += 1;
    await _withDbLifecycleLock(() async {
      final ownStore = _store;
      _store = null;
      await ownStore?.close();

      final dbState = _dbLifecycleStates[_canonicalDbPath];
      dbState?.registeredServices.remove(this);
      if (dbState != null &&
          !dbState.isLive() &&
          !_anyDbArtifactExistsSync(_canonicalDbPath)) {
        KeystoreKeyManager.releaseUnusedServiceBinding(
          storage: _storagePort,
          keyStorageKey: keyStorageKey,
          lockIdentity: 'db:$_canonicalDbPath',
        );
      }
    });
  }
}
