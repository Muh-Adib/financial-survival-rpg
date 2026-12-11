import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fsr_mobile/security/encrypted_replica_store.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';
import 'package:fsr_mobile/security/local_encrypted_foundation_service.dart';
import 'package:path/path.dart' as p;

class _TestSecureStoragePort implements SecureKeyValuePort {
  final Map<String, String> values = <String, String>{};

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }

  @override
  Future<String?> read({required String key}) async => values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }
}

class _TestHandle implements SqlCipherDatabaseHandle {
  @override
  Future<void> close() async {}

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {}

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) async => 1;

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    if (sql.contains('PRAGMA cipher_version')) {
      return <Map<String, Object?>>[
        <String, Object?>{'cipher_version': '4.10.0'},
      ];
    }
    if (sql.contains('sqlite_master')) {
      return <Map<String, Object?>>[
        <String, Object?>{'cnt': 2},
      ];
    }
    return <Map<String, Object?>>[];
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(SqlCipherDatabaseHandle txn) action,
  ) => action(this);
}

class _TestSqlCipherDriver implements SqlCipherDriver {
  @override
  Future<SqlCipherDatabaseHandle> openEncryptedDatabase({
    required String path,
    required String password,
    required int version,
    required Future<void> Function(SqlCipherDatabaseHandle db, int version)
    onCreate,
  }) async {
    final file = File(path);
    await file.create(recursive: true);
    await file.writeAsString('ENCRYPTED_PLACEHOLDER');
    final h = _TestHandle();
    await onCreate(h, version);
    return h;
  }
}

void main() {
  group('LocalEncryptedFoundationService disk key-loss & rebootstrap', () {
    test('preserves existing encrypted file on key-loss until explicit confirm', () async {
      final tempDir = Directory.systemTemp.createTempSync('fsr_w1_02_test_');
      try {
        final dbPath = p.join(tempDir.path, 'fsr_local_replica.db');
        final storage = _TestSecureStoragePort();
        final service = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: _TestSqlCipherDriver(),
        );

        final first = await service.initialize();
        expect(first.encryptedReplicaReady, isTrue);
        expect(first.keyLossDetected, isFalse);
        final originalKey = storage.values[KeystoreKeyManager.dbKeyStorageKey];
        expect(KeystoreKeyManager.isValidDbKeyHex(originalKey), isTrue);
        await service.dispose();

        // Simulate reinstall / key loss while encrypted DB and WAL remain on disk.
        storage.values.clear();
        await File('$dbPath-wal').writeAsString('WAL_DATA');
        final secondService = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: _TestSqlCipherDriver(),
        );
        final locked = await secondService.initialize();
        expect(locked.encryptedReplicaReady, isFalse);
        expect(locked.keyLossDetected, isTrue);
        expect(File(dbPath).existsSync(), isTrue);
        expect(File('$dbPath-wal').existsSync(), isTrue);

        // Unconfirmed wipe rejects without touching files.
        await expectLater(
          secondService.confirmWipeAndRebootstrap(explicitUserConfirmed: false),
          throwsA(isA<ExplicitConsentRequiredException>()),
        );
        expect(File(dbPath).existsSync(), isTrue);

        // Explicit confirmation wipes old DB/WAL and creates fresh key + store.
        final rebooted = await secondService.confirmWipeAndRebootstrap(
          explicitUserConfirmed: true,
        );
        expect(rebooted.encryptedReplicaReady, isTrue);
        expect(rebooted.keyLossDetected, isFalse);
        expect(File('$dbPath-wal').existsSync(), isFalse);
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          isNot(equals(originalKey)),
        );
        await secondService.dispose();
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
