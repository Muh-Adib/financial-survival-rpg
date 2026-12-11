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

/// Integrates [KeystoreKeyManager] (`ThisDeviceOnly`, `resetOnError: false`)
/// with [EncryptedReplicaStore] (`sqflite_sqlcipher`) on disk (`ADR-0010` / `W1-02`).
class LocalEncryptedFoundationService {
  LocalEncryptedFoundationService({
    required this.dbPath,
    SecureKeyValuePort? storagePort,
    this.sqlCipherDriver,
  }) {
    _keyManager = KeystoreKeyManager(
      storage: storagePort,
      databaseFileExists: () async => File(dbPath).exists(),
      deleteDatabaseFiles: _deleteDatabaseArtifacts,
    );
  }

  static Future<LocalEncryptedFoundationService> createDefault({
    String fileName = 'fsr_local_replica.db',
  }) async {
    final dir = await getApplicationSupportDirectory();
    return LocalEncryptedFoundationService(dbPath: p.join(dir.path, fileName));
  }

  final String dbPath;
  final SqlCipherDriver? sqlCipherDriver;
  late final KeystoreKeyManager _keyManager;
  EncryptedReplicaStore? _store;

  EncryptedReplicaStore? get store => _store;

  Future<void> _deleteDatabaseArtifacts() async {
    for (final suffix in const <String>['', '-journal', '-wal', '-shm']) {
      final f = File('$dbPath$suffix');
      if (await f.exists()) {
        await f.delete();
      }
    }
  }

  Future<LocalBootstrapOutcome> initialize() async {
    try {
      final dbKey = await _keyManager.obtainOrProvisionDbKey();
      final candidateStore = EncryptedReplicaStore(
        dbPath: dbPath,
        driver: sqlCipherDriver,
      );
      await candidateStore.open(encryptionKeyHex: dbKey);
      _store = candidateStore;
      return LocalBootstrapOutcome(
        encryptedReplicaReady: true,
        keyLossDetected: false,
        cipherVersion: candidateStore.cipherVersion ?? 'unknown',
        errorSummary: null,
      );
    } on KeyCorruptOrLostException catch (err) {
      return LocalBootstrapOutcome(
        encryptedReplicaReady: false,
        keyLossDetected: true,
        cipherVersion: 'locked_key_missing',
        errorSummary: err.message,
      );
    } on WrongKeyOrCorruptDatabaseException catch (err) {
      return LocalBootstrapOutcome(
        encryptedReplicaReady: false,
        keyLossDetected: true,
        cipherVersion: 'locked_wrong_key',
        errorSummary: err.message,
      );
    } on KeystoreAccessException catch (err) {
      return LocalBootstrapOutcome(
        encryptedReplicaReady: false,
        keyLossDetected: false,
        cipherVersion: 'keystore_unavailable',
        errorSummary: err.message,
      );
    } on InvalidKeyMaterialException catch (err) {
      return LocalBootstrapOutcome(
        encryptedReplicaReady: false,
        keyLossDetected: true,
        cipherVersion: 'invalid_key_material',
        errorSummary: err.message,
      );
    }
  }

  Future<LocalBootstrapOutcome> confirmWipeAndRebootstrap({
    required bool explicitUserConfirmed,
  }) async {
    if (!explicitUserConfirmed) {
      throw ExplicitConsentRequiredException(
        'Wiping the unreadable encrypted local replica requires explicit user confirmation.',
      );
    }
    await _store?.close();
    _store = null;
    final freshKey = await _keyManager.confirmWipeAndRebootstrap(
      explicitUserConfirmed: explicitUserConfirmed,
    );
    final candidateStore = EncryptedReplicaStore(
      dbPath: dbPath,
      driver: sqlCipherDriver,
    );
    await candidateStore.open(encryptionKeyHex: freshKey);
    _store = candidateStore;
    return LocalBootstrapOutcome(
      encryptedReplicaReady: true,
      keyLossDetected: false,
      cipherVersion: candidateStore.cipherVersion ?? 'unknown',
      errorSummary: null,
    );
  }

  Future<void> dispose() async {
    await _store?.close();
    _store = null;
  }
}
