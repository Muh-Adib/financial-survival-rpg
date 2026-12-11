import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fsr_mobile/security/encrypted_replica_store.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';
import 'package:fsr_mobile/security/local_encrypted_foundation_service.dart';
import 'package:path/path.dart' as p;

class _TestSecureStoragePort implements SecureKeyValuePort {
  final Map<String, String> values = <String, String>{};
  int readCalls = 0;
  int writeCalls = 0;
  Future<void> Function(int callIndex)? onReadHook;

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }

  @override
  Future<String?> read({required String key}) async {
    readCalls += 1;
    final hook = onReadHook;
    if (hook != null) {
      await hook(readCalls);
    }
    return values[key];
  }

  @override
  Future<void> write({required String key, required String value}) async {
    writeCalls += 1;
    values[key] = value;
  }
}

class _TestHandle implements SqlCipherDatabaseHandle {
  _TestHandle(this._state);

  final _DiskBackedState _state;
  bool closed = false;

  @override
  Future<void> close() async {
    closed = true;
  }

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {}

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) async {
    if (sql.contains('INSERT INTO pending_outbox')) {
      final seqNo = _state.outbox.length + 1;
      final cmdId = arguments![0] as String;
      _state.outbox[cmdId] = <String, Object?>{
        'seq_no': seqNo,
        'command_id': cmdId,
        'owner_scope_id': arguments[1],
        'depends_on_command_id': arguments[2],
        'explicit_depends_on_command_id': arguments[3],
        'command_type': arguments[4],
        'canonical_payload_json': arguments[5],
        'canonical_payload_sha256': arguments[6],
        'base_scope_version': arguments[7],
        'expected_ledger_version': arguments[8],
        'preview_hash': arguments[9],
        'amount_minor_str': arguments[10],
        'status': arguments[11],
        'created_at_utc': arguments[12],
      };
      return seqNo;
    }
    return 1;
  }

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
    if (sql.contains('FROM pending_outbox WHERE command_id = ?')) {
      final cmdId = arguments![0] as String;
      final scopeId = arguments[1] as String;
      final row = _state.outbox[cmdId];
      if (row != null && row['owner_scope_id'] == scopeId) {
        return <Map<String, Object?>>[row];
      }
      return <Map<String, Object?>>[];
    }
    if (sql.contains('FROM pending_outbox WHERE owner_scope_id = ?')) {
      final scopeId = arguments![0] as String;
      final rows =
          _state.outbox.values
              .where((r) => r['owner_scope_id'] == scopeId)
              .toList()
            ..sort(
              (a, b) => (a['seq_no'] as int).compareTo(b['seq_no'] as int),
            );
      if (sql.contains('ORDER BY seq_no DESC LIMIT 1')) {
        return rows.isEmpty
            ? <Map<String, Object?>>[]
            : <Map<String, Object?>>[rows.last];
      }
      return rows;
    }
    return <Map<String, Object?>>[];
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(SqlCipherDatabaseHandle txn) action,
  ) => action(this);
}

class _DiskBackedState {
  _DiskBackedState(this.key);
  final String key;
  final Map<String, Map<String, Object?>> outbox =
      <String, Map<String, Object?>>{};
}

class _TestSqlCipherDriver implements SqlCipherDriver {
  final Map<String, _DiskBackedState> _dbByPath = <String, _DiskBackedState>{};
  final List<_TestHandle> openedHandles = <_TestHandle>[];
  int openCount = 0;
  Future<void> Function(int openIndex)? onOpenHook;

  @override
  Future<SqlCipherDatabaseHandle> openEncryptedDatabase({
    required String path,
    required String password,
    required int version,
    required Future<void> Function(SqlCipherDatabaseHandle db, int version)
    onCreate,
  }) async {
    openCount += 1;
    final hook = onOpenHook;
    if (hook != null) {
      await hook(openCount);
    }
    final file = File(path);
    if (!file.existsSync()) {
      _dbByPath[path] = _DiskBackedState(password);
      await file.create(recursive: true);
      await file.writeAsString('ENCRYPTED_PLACEHOLDER');
    } else {
      final state = _dbByPath[path];
      if (state == null || state.key != password) {
        throw StateError('Wrong SQLCipher key for $path');
      }
    }
    final state = _dbByPath[path]!;
    final h = _TestHandle(state);
    openedHandles.add(h);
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
        final driver = _TestSqlCipherDriver();
        final service = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: driver,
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
          sqlCipherDriver: driver,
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

    test('serializes concurrent first-open calls across instances with barrier and recovers drafts after restart', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_concurrent_',
      );
      try {
        final dbPath = p.join(tempDir.path, 'fsr_local_replica.db');
        final storage = _TestSecureStoragePort();
        final openEntered = Completer<void>();
        final releaseOpen = Completer<void>();
        final driver = _TestSqlCipherDriver()
          ..onOpenHook = (openIndex) async {
            if (openIndex == 1) {
              openEntered.complete();
              await releaseOpen.future;
            }
          };

        final service1 = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: driver,
        );
        final service2 = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: driver,
        );

        final sameInstanceInitA = service1.initialize();
        await openEntered.future;
        final sameInstanceInitB = service1.initialize();
        final otherInstanceInit = service2.initialize();
        await Future<void>.delayed(Duration.zero);

        // Second caller on same instance and concurrent second instance must wait.
        expect(driver.openCount, equals(1));
        expect(storage.writeCalls, equals(1));

        releaseOpen.complete();
        final outcomes = await Future.wait<LocalBootstrapOutcome>(
          <Future<LocalBootstrapOutcome>>[
            sameInstanceInitA,
            sameInstanceInitB,
            otherInstanceInit,
          ],
        );

        expect(outcomes.every((o) => o.encryptedReplicaReady), isTrue);
        // Only one keystore write across all concurrent callers.
        expect(storage.writeCalls, equals(1));
        final persistedKey =
            storage.values[KeystoreKeyManager.dbKeyStorageKey]!;
        expect(KeystoreKeyManager.isValidDbKeyHex(persistedKey), isTrue);

        // Enqueue offline draft through service1, dispose both, restart fresh, recover draft.
        await service1.store!.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-concurrent-01',
            ownerScopeId: 'scope-a',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"9007199254740993"}',
            amountMinorStr: '9007199254740993',
            baseScopeVersion: 1,
          ),
        );
        await service1.dispose();
        await service2.dispose();

        final restarted = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: driver,
        );
        final restartOutcome = await restarted.initialize();
        expect(restartOutcome.encryptedReplicaReady, isTrue);
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          equals(persistedKey),
        );
        final drafts = await restarted.store!.listPendingOutbox(
          ownerScopeId: 'scope-a',
        );
        expect(drafts.map((e) => e.commandId), equals(['cmd-concurrent-01']));
        expect(drafts.single.amountMinorStr, equals('9007199254740993'));
        await restarted.dispose();
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('prevents stale handle publication when dispose or wipe races in-flight initialize', () async {
      final tempDir = Directory.systemTemp.createTempSync('fsr_w1_02_race_');
      try {
        final dbPath = p.join(tempDir.path, 'fsr_local_replica.db');
        final storage = _TestSecureStoragePort();
        final openEntered = Completer<void>();
        final releaseOpen = Completer<void>();
        final driver = _TestSqlCipherDriver()
          ..onOpenHook = (openIndex) async {
            if (openIndex == 1) {
              openEntered.complete();
              await releaseOpen.future;
            }
          };

        final service = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: driver,
        );

        final initFuture = service.initialize();
        await openEntered.future;

        // Dispose races while initialize is paused inside openEncryptedDatabase.
        final disposeFuture = service.dispose();
        releaseOpen.complete();

        final initOutcome = await initFuture;
        await disposeFuture;

        expect(initOutcome.encryptedReplicaReady, isFalse);
        expect(service.store, isNull);
        expect(driver.openedHandles.single.closed, isTrue);

        // Now verify confirmWipeAndRebootstrap racing in-flight initialize on a second service.
        final readEntered = Completer<void>();
        final releaseRead = Completer<void>();
        var readAttempt = 0;
        storage.onReadHook = (callIndex) async {
          readAttempt += 1;
          if (readAttempt == 1) {
            readEntered.complete();
            await releaseRead.future;
          }
        };

        final service2 = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: _TestSqlCipherDriver()
            .._dbByPath[dbPath] = driver._dbByPath[dbPath]!,
        );
        final keyBeforeWipe =
            storage.values[KeystoreKeyManager.dbKeyStorageKey];

        final init2Future = service2.initialize();
        await readEntered.future;

        final wipe2Future = service2.confirmWipeAndRebootstrap(
          explicitUserConfirmed: true,
        );
        releaseRead.complete();

        final init2Outcome = await init2Future;
        final wipe2Outcome = await wipe2Future;

        // Superseded initialize must fail closed without publishing stale handle;
        // wipe completes cleanly with a fresh key and active open store.
        expect(init2Outcome.encryptedReplicaReady, isFalse);
        expect(wipe2Outcome.encryptedReplicaReady, isTrue);
        expect(service2.store, isNotNull);
        expect(service2.store!.isOpen, isTrue);
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          isNot(equals(keyBeforeWipe)),
        );
        await service2.dispose();
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
