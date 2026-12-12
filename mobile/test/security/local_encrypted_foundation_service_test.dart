import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsr_mobile/security/encrypted_replica_store.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';
import 'package:fsr_mobile/security/local_encrypted_foundation_service.dart';
import 'package:path/path.dart' as p;

class _TestSecureStoragePort implements SecureKeyValuePort {
  final Map<String, String> values = <String, String>{};
  int readCalls = 0;
  int writeCalls = 0;
  int deleteCalls = 0;
  Future<void> Function(int callIndex)? onReadHook;
  Future<void> Function(int callIndex)? onDeleteHook;

  @override
  Future<void> delete({required String key}) async {
    deleteCalls += 1;
    final hook = onDeleteHook;
    if (hook != null) {
      await hook(deleteCalls);
    }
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
  _TestHandle(this._state, this._driver);

  final _DiskBackedState _state;
  final _TestSqlCipherDriver _driver;
  bool closed = false;

  void _requireOpen() {
    if (closed) {
      throw StateError('Database handle has already been closed');
    }
  }

  @override
  Future<void> close() async {
    closed = true;
  }

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    _requireOpen();
  }

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) async {
    _requireOpen();
    if (sql.contains('INSERT INTO pending_outbox')) {
      final hook = _driver.onInsertOutboxHook;
      if (hook != null) {
        await hook();
      }
      _requireOpen();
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
    _requireOpen();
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
      if (!sql.contains('ORDER BY seq_no DESC LIMIT 1')) {
        final hook = _driver.onListOutboxHook;
        if (hook != null) {
          await hook();
        }
        _requireOpen();
      }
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
  ) async {
    _requireOpen();
    final snapshot = <String, Map<String, Object?>>{
      for (final entry in _state.outbox.entries)
        entry.key: Map<String, Object?>.from(entry.value),
    };
    try {
      return await action(this);
    } catch (_) {
      _state.outbox
        ..clear()
        ..addAll(snapshot);
      rethrow;
    }
  }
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
  Future<void> Function()? onListOutboxHook;
  Future<void> Function()? onInsertOutboxHook;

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
    final h = _TestHandle(state, this);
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

    test('two simultaneously live services invalidate and close every handle before consented wipe and reject unconfirmed wipe without data loss', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_two_live_',
      );
      try {
        final dbPath = p.join(tempDir.path, 'fsr_local_replica.db');
        final walPath = '$dbPath-wal';
        final shmPath = '$dbPath-shm';
        final storage = _TestSecureStoragePort();
        var observedClosedBeforeDelete = false;
        var observedService2ClearedBeforeDelete = false;

        storage.onDeleteHook = (_) async {
          observedClosedBeforeDelete =
              !File(dbPath).existsSync() &&
              !File(walPath).existsSync() &&
              !File(shmPath).existsSync();
        };

        final driver = _TestSqlCipherDriver();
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

        final boot1 = await service1.initialize();
        final boot2 = await service2.initialize();
        expect(boot1.encryptedReplicaReady, isTrue);
        expect(boot2.encryptedReplicaReady, isTrue);
        expect(service1.store, isNotNull);
        expect(service2.store, isNotNull);

        await service2.store!.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-live-01',
            ownerScopeId: 'scope-live',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"50000"}',
            amountMinorStr: '50000',
            baseScopeVersion: 1,
          ),
        );
        await File(walPath).writeAsString('WAL_BYTES');
        await File(shmPath).writeAsString('SHM_BYTES');

        final capturedStore2 = service2.store!;
        final handle2 = driver.openedHandles[1];
        final keyBeforeWipe =
            storage.values[KeystoreKeyManager.dbKeyStorageKey];

        // Unconfirmed wipe must fail without closing handles, deleting files, or rotating key.
        await expectLater(
          service1.confirmWipeAndRebootstrap(explicitUserConfirmed: false),
          throwsA(isA<ExplicitConsentRequiredException>()),
        );
        expect(handle2.closed, isFalse);
        expect(capturedStore2.isOpen, isTrue);
        expect(service2.store, isNotNull);
        expect(File(dbPath).existsSync(), isTrue);
        expect(File(walPath).existsSync(), isTrue);
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          equals(keyBeforeWipe),
        );
        expect(
          (await capturedStore2.listPendingOutbox(ownerScopeId: 'scope-live'))
              .map((e) => e.commandId),
          equals(<String>['cmd-live-01']),
        );

        // Pause inside keystore delete to prove every handle is already closed & invalidated
        // BEFORE key rotation and after DB/WAL/SHM deletion.
        final deleteEntered = Completer<void>();
        final releaseDelete = Completer<void>();
        storage.onDeleteHook = (_) async {
          observedClosedBeforeDelete =
              handle2.closed &&
              !capturedStore2.isOpen &&
              !File(dbPath).existsSync() &&
              !File(walPath).existsSync() &&
              !File(shmPath).existsSync();
          observedService2ClearedBeforeDelete = service2.store == null;
          deleteEntered.complete();
          await releaseDelete.future;
        };

        final wipeFuture = service1.confirmWipeAndRebootstrap(
          explicitUserConfirmed: true,
        );
        await deleteEntered.future;

        expect(observedClosedBeforeDelete, isTrue);
        expect(observedService2ClearedBeforeDelete, isTrue);

        // Stale handle captured from service2 must fail closed immediately during wipe.
        await expectLater(
          capturedStore2.listPendingOutbox(ownerScopeId: 'scope-live'),
          throwsA(isA<ReplicaHandleInvalidatedException>()),
        );
        await expectLater(
          capturedStore2.enqueueOfflineDraft(
            OfflineDraftCommand(
              commandId: 'cmd-stale-during-wipe',
              ownerScopeId: 'scope-live',
              commandType: 'RECORD_EXPENSE',
              canonicalPayloadJson: '{"amount":"1000"}',
              amountMinorStr: '1000',
              baseScopeVersion: 1,
            ),
          ),
          throwsA(isA<ReplicaHandleInvalidatedException>()),
        );

        releaseDelete.complete();
        final wipeOutcome = await wipeFuture;
        expect(wipeOutcome.encryptedReplicaReady, isTrue);
        expect(service2.store, isNull);
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          isNot(equals(keyBeforeWipe)),
        );

        // Stale handle remains permanently invalidated after wipe finishes.
        await expectLater(
          capturedStore2.listPendingOutbox(ownerScopeId: 'scope-live'),
          throwsA(isA<ReplicaHandleInvalidatedException>()),
        );
        await expectLater(
          capturedStore2.open(encryptionKeyHex: keyBeforeWipe!),
          throwsA(isA<ReplicaHandleInvalidatedException>()),
        );
        expect(
          await service1.store!.listPendingOutbox(ownerScopeId: 'scope-live'),
          isEmpty,
        );

        await service1.dispose();
        await service2.dispose();
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('wipe vs in-flight other-service enqueue and read prevents stale success and drains before deleting DB', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_wipe_vs_ops_',
      );
      try {
        final dbPath = p.join(tempDir.path, 'fsr_local_replica.db');
        final storage = _TestSecureStoragePort();
        final driver = _TestSqlCipherDriver();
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
        await service1.initialize();
        await service2.initialize();

        await service1.store!.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-seed',
            ownerScopeId: 'scope-race',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"10000"}',
            amountMinorStr: '10000',
            baseScopeVersion: 1,
          ),
        );

        // Case A: service2 read paused at barrier while service1 initiates wipe.
        final readEntered = Completer<void>();
        final releaseRead = Completer<void>();
        driver.onListOutboxHook = () async {
          if (!readEntered.isCompleted) {
            readEntered.complete();
            await releaseRead.future;
          }
        };

        final keyBeforeWipe1 =
            storage.values[KeystoreKeyManager.dbKeyStorageKey];
        final readFuture = service2.store!.listPendingOutbox(
          ownerScopeId: 'scope-race',
        );
        await readEntered.future;

        final wipe1Future = service1.confirmWipeAndRebootstrap(
          explicitUserConfirmed: true,
        );
        await Future<void>.delayed(Duration.zero);

        // Wipe must wait for in-flight query drain before deleting DB or rotating key.
        expect(File(dbPath).existsSync(), isTrue);
        expect(storage.deleteCalls, equals(0));
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          equals(keyBeforeWipe1),
        );

        releaseRead.complete();
        await expectLater(
          readFuture,
          throwsA(isA<ReplicaHandleInvalidatedException>()),
        );
        final wipe1Outcome = await wipe1Future;
        expect(wipe1Outcome.encryptedReplicaReady, isTrue);
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          isNot(equals(keyBeforeWipe1)),
        );
        driver.onListOutboxHook = null;

        // Re-initialize service2 on the fresh post-wipe DB and race wipe vs enqueue.
        final reboot2 = await service2.initialize();
        expect(reboot2.encryptedReplicaReady, isTrue);

        final insertEntered = Completer<void>();
        final releaseInsert = Completer<void>();
        driver.onInsertOutboxHook = () async {
          if (!insertEntered.isCompleted) {
            insertEntered.complete();
            await releaseInsert.future;
          }
        };

        final keyBeforeWipe2 =
            storage.values[KeystoreKeyManager.dbKeyStorageKey];
        final enqueueFuture = service2.store!.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-raced-enqueue',
            ownerScopeId: 'scope-race',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"25000"}',
            amountMinorStr: '25000',
            baseScopeVersion: 1,
          ),
        );
        await insertEntered.future;

        final wipe2Future = service1.confirmWipeAndRebootstrap(
          explicitUserConfirmed: true,
        );
        await Future<void>.delayed(Duration.zero);
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          equals(keyBeforeWipe2),
        );

        releaseInsert.complete();
        await expectLater(
          enqueueFuture,
          throwsA(isA<ReplicaHandleInvalidatedException>()),
        );
        final wipe2Outcome = await wipe2Future;
        expect(wipe2Outcome.encryptedReplicaReady, isTrue);
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          isNot(equals(keyBeforeWipe2)),
        );
        expect(
          await service1.store!.listPendingOutbox(ownerScopeId: 'scope-race'),
          isEmpty,
        );

        await service1.dispose();
        await service2.dispose();
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('rejects same storage slot across different DB paths before any mutation or unrelated key rotation', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_same_slot_',
      );
      try {
        final pathA = p.join(tempDir.path, 'db_a.db');
        final pathB = p.join(tempDir.path, 'db_b.db');
        final readEntered = Completer<void>();
        final releaseRead = Completer<void>();
        final storage = _TestSecureStoragePort()
          ..onReadHook = (callIndex) async {
            if (callIndex == 1) {
              readEntered.complete();
              await releaseRead.future;
            }
          };
        final driver = _TestSqlCipherDriver();

        final serviceA = LocalEncryptedFoundationService(
          dbPath: pathA,
          storagePort: storage,
          sqlCipherDriver: driver,
        );
        final serviceB = LocalEncryptedFoundationService(
          dbPath: pathB,
          storagePort: storage,
          sqlCipherDriver: driver,
        );

        // Concurrent race while serviceA is paused inside initial keystore read.
        final initAFuture = serviceA.initialize();
        await readEntered.future;

        await expectLater(
          serviceB.initialize(),
          throwsA(isA<StorageBindingConflictException>()),
        );
        await expectLater(
          serviceB.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
          throwsA(isA<StorageBindingConflictException>()),
        );
        expect(storage.readCalls, equals(1));
        expect(storage.writeCalls, equals(0));
        expect(storage.deleteCalls, equals(0));
        expect(File(pathB).existsSync(), isFalse);

        releaseRead.complete();
        final bootA = await initAFuture;
        expect(bootA.encryptedReplicaReady, isTrue);
        final keyA = storage.values[KeystoreKeyManager.dbKeyStorageKey];
        expect(KeystoreKeyManager.isValidDbKeyHex(keyA), isTrue);

        await serviceA.store!.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-db-a',
            ownerScopeId: 'scope-a',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"42000"}',
            amountMinorStr: '42000',
            baseScopeVersion: 1,
          ),
        );

        // Even after serviceA is disposed (while db_a.db remains on disk), serviceB
        // MUST NOT read, initialize, or wipe/rotate the shared slot.
        await serviceA.dispose();
        await expectLater(
          serviceB.initialize(),
          throwsA(isA<StorageBindingConflictException>()),
        );
        await expectLater(
          serviceB.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
          throwsA(isA<StorageBindingConflictException>()),
        );
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          equals(keyA),
        );
        expect(storage.deleteCalls, equals(0));
        expect(File(pathA).existsSync(), isTrue);
        expect(File(pathB).existsSync(), isFalse);

        // Canonical path equivalence (./db_a.db) resolves to the same DB and succeeds.
        final serviceAEquivalent = LocalEncryptedFoundationService(
          dbPath: p.join(tempDir.path, '.', 'db_a.db'),
          storagePort: storage,
          sqlCipherDriver: driver,
        );
        final bootEq = await serviceAEquivalent.initialize();
        expect(bootEq.encryptedReplicaReady, isTrue);
        expect(
          (await serviceAEquivalent.store!.listPendingOutbox(
            ownerScopeId: 'scope-a',
          )).map((e) => e.commandId),
          equals(<String>['cmd-db-a']),
        );
        await serviceAEquivalent.dispose();
        await serviceB.dispose();
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('rejects same DB path with different storage slots before any mutation or data loss', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_same_path_',
      );
      try {
        final dbPath = p.join(tempDir.path, 'shared_path.db');
        final readEntered = Completer<void>();
        final releaseRead = Completer<void>();
        final storage = _TestSecureStoragePort()
          ..onReadHook = (callIndex) async {
            if (callIndex == 1) {
              readEntered.complete();
              await releaseRead.future;
            }
          };
        final driver = _TestSqlCipherDriver();

        final serviceSlot1 = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: driver,
          keyStorageKey: 'slot_primary',
        );
        final serviceSlot2 = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: storage,
          sqlCipherDriver: driver,
          keyStorageKey: 'slot_secondary',
        );

        final init1Future = serviceSlot1.initialize();
        await readEntered.future;

        await expectLater(
          serviceSlot2.initialize(),
          throwsA(isA<StorageBindingConflictException>()),
        );
        await expectLater(
          serviceSlot2.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
          throwsA(isA<StorageBindingConflictException>()),
        );
        expect(storage.readCalls, equals(1));
        expect(storage.writeCalls, equals(0));
        expect(storage.deleteCalls, equals(0));

        releaseRead.complete();
        final boot1 = await init1Future;
        expect(boot1.encryptedReplicaReady, isTrue);
        final key1 = storage.values['slot_primary'];
        expect(KeystoreKeyManager.isValidDbKeyHex(key1), isTrue);

        await serviceSlot1.store!.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-slot1-keep',
            ownerScopeId: 'scope-a',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"88000"}',
            amountMinorStr: '88000',
            baseScopeVersion: 1,
          ),
        );

        // Live conflicting slot must not wipe shared_path.db or touch slot_primary/slot_secondary.
        await expectLater(
          serviceSlot2.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
          throwsA(isA<StorageBindingConflictException>()),
        );
        expect(serviceSlot1.store!.isOpen, isTrue);
        expect(File(dbPath).existsSync(), isTrue);
        expect(storage.values['slot_primary'], equals(key1));
        expect(storage.values.containsKey('slot_secondary'), isFalse);
        expect(
          (await serviceSlot1.store!.listPendingOutbox(ownerScopeId: 'scope-a'))
              .map((e) => e.commandId),
          equals(<String>['cmd-slot1-keep']),
        );

        // Conflict stays rejected after dispose while shared_path.db exists on disk.
        await serviceSlot1.dispose();
        await expectLater(
          serviceSlot2.initialize(),
          throwsA(isA<StorageBindingConflictException>()),
        );
        await expectLater(
          serviceSlot2.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
          throwsA(isA<StorageBindingConflictException>()),
        );
        expect(File(dbPath).existsSync(), isTrue);
        expect(storage.values['slot_primary'], equals(key1));
        expect(storage.values.containsKey('slot_secondary'), isFalse);

        await serviceSlot2.dispose();
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('rejects stale handle when another service initiates wipe while initialize is paused in open', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_cross_init_wipe_',
      );
      try {
        final dbPath = p.join(tempDir.path, 'fsr_local_replica.db');
        final storage = _TestSecureStoragePort();
        final open2Entered = Completer<void>();
        final releaseOpen2 = Completer<void>();
        final driver = _TestSqlCipherDriver()
          ..onOpenHook = (openIndex) async {
            if (openIndex == 2) {
              open2Entered.complete();
              await releaseOpen2.future;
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

        final boot1 = await service1.initialize();
        expect(boot1.encryptedReplicaReady, isTrue);
        final keyBeforeWipe =
            storage.values[KeystoreKeyManager.dbKeyStorageKey];

        final init2Future = service2.initialize();
        await open2Entered.future;

        final wipe1Future = service1.confirmWipeAndRebootstrap(
          explicitUserConfirmed: true,
        );
        releaseOpen2.complete();

        final init2Outcome = await init2Future;
        final wipe1Outcome = await wipe1Future;

        expect(init2Outcome.encryptedReplicaReady, isFalse);
        expect(init2Outcome.cipherVersion, equals('lifecycle_superseded'));
        expect(service2.store, isNull);
        expect(driver.openedHandles[1].closed, isTrue);
        expect(wipe1Outcome.encryptedReplicaReady, isTrue);
        expect(service1.store!.isOpen, isTrue);
        expect(
          storage.values[KeystoreKeyManager.dbKeyStorageKey],
          isNot(equals(keyBeforeWipe)),
        );

        await service1.dispose();
        await service2.dispose();
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('rejects distinct DB paths sharing the default FlutterSecureStoragePort namespace', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const storageChannel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final channelStore = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(storageChannel, (call) async {
            final args = call.arguments as Map<Object?, Object?>?;
            final key = args?['key'] as String?;
            if (call.method == 'read' && key != null) {
              return channelStore[key];
            }
            if (call.method == 'write' && key != null) {
              channelStore[key] = args!['value'] as String;
              return null;
            }
            if (call.method == 'delete' && key != null) {
              channelStore.remove(key);
              return null;
            }
            return null;
          });

      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_default_slot_',
      );
      try {
        final pathA = p.join(tempDir.path, 'default_a.db');
        final pathB = p.join(tempDir.path, 'default_b.db');
        final driver = _TestSqlCipherDriver();

        // Two distinct FlutterSecureStoragePort instances with default options share
        // the same platform keystore namespace and default dbKeyStorageKey.
        final serviceA = LocalEncryptedFoundationService(
          dbPath: pathA,
          storagePort: const FlutterSecureStoragePort(
            FlutterSecureStorage(
              aOptions: KeystoreKeyManager.androidOptions,
              iOptions: KeystoreKeyManager.iosOptions,
            ),
          ),
          sqlCipherDriver: driver,
        );
        final serviceB = LocalEncryptedFoundationService(
          dbPath: pathB,
          storagePort: FlutterSecureStoragePort(
            FlutterSecureStorage(
              aOptions: KeystoreKeyManager.androidOptions,
              iOptions: KeystoreKeyManager.iosOptions,
            ),
          ),
          sqlCipherDriver: driver,
        );

        final bootA = await serviceA.initialize();
        expect(bootA.encryptedReplicaReady, isTrue);
        final keyA = channelStore[KeystoreKeyManager.dbKeyStorageKey];
        expect(KeystoreKeyManager.isValidDbKeyHex(keyA), isTrue);

        await expectLater(
          serviceB.initialize(),
          throwsA(isA<StorageBindingConflictException>()),
        );
        await expectLater(
          serviceB.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
          throwsA(isA<StorageBindingConflictException>()),
        );
        expect(channelStore[KeystoreKeyManager.dbKeyStorageKey], equals(keyA));
        expect(File(pathB).existsSync(), isFalse);

        await serviceA.dispose();
        await serviceB.dispose();
      } finally {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(storageChannel, null);
        tempDir.deleteSync(recursive: true);
      }
    });

    test('rejects different storagePort on same path while live or mutating while permitting post-dispose wrong-key check', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_port_scope_',
      );
      try {
        final dbPath = p.join(tempDir.path, 'port_scoped.db');
        final primaryStorage = _TestSecureStoragePort();
        final overrideStorage = _TestSecureStoragePort()
          ..values[KeystoreKeyManager.dbKeyStorageKey] = 'f' * 64;
        final driver = _TestSqlCipherDriver();

        final primary = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: primaryStorage,
          sqlCipherDriver: driver,
        );
        final overrideSvc = LocalEncryptedFoundationService(
          dbPath: dbPath,
          storagePort: overrideStorage,
          sqlCipherDriver: driver,
        );

        final bootPrimary = await primary.initialize();
        expect(bootPrimary.encryptedReplicaReady, isTrue);

        // While primary is live, overrideStorage cannot open or wipe dbPath.
        await expectLater(
          overrideSvc.initialize(),
          throwsA(isA<StorageBindingConflictException>()),
        );
        await expectLater(
          overrideSvc.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
          throwsA(isA<StorageBindingConflictException>()),
        );

        // After primary disposes, overrideStorage still cannot wipe/mutate dbPath,
        // though read-only wrong-key initialize probe fails closed with locked_wrong_key.
        await primary.dispose();
        await expectLater(
          overrideSvc.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
          throwsA(isA<StorageBindingConflictException>()),
        );
        final wrongKeyOutcome = await overrideSvc.initialize();
        expect(wrongKeyOutcome.encryptedReplicaReady, isFalse);
        expect(wrongKeyOutcome.keyLossDetected, isTrue);
        expect(wrongKeyOutcome.cipherVersion, equals('locked_wrong_key'));
        expect(File(dbPath).existsSync(), isTrue);

        await overrideSvc.dispose();
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
