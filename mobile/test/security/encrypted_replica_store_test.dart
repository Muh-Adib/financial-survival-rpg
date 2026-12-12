import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsr_mobile/security/encrypted_replica_store.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';
import 'package:path/path.dart' as p;

class _FakeSqlCipherHandle implements SqlCipherDatabaseHandle {
  final List<String> executedSql = <String>[];
  final Map<String, Map<String, Object?>> outbox =
      <String, Map<String, Object?>>{};
  final Map<String, Map<String, Object?>> meta =
      <String, Map<String, Object?>>{};
  bool closed = false;
  bool failCipherProbe = false;

  String _outboxKey(String scopeId, String cmdId) => '$scopeId::$cmdId';

  @override
  Future<void> close() async {
    closed = true;
  }

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    executedSql.add(sql);
    if (sql.contains('CREATE TABLE')) {
      return;
    }
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    executedSql.add(sql);
    if (failCipherProbe && sql.contains('sqlite_master')) {
      throw StateError('file is not a database (code 26 SQLITE_NOTADB)');
    }
    if (sql.contains('PRAGMA cipher_version')) {
      return <Map<String, Object?>>[
        <String, Object?>{'cipher_version': '4.10.0 community'},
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
      final row = outbox[_outboxKey(scopeId, cmdId)];
      if (row != null) {
        return <Map<String, Object?>>[row];
      }
      return <Map<String, Object?>>[];
    }
    if (sql.contains('FROM pending_outbox WHERE owner_scope_id = ?')) {
      final scopeId = arguments![0] as String;
      final rows =
          outbox.values.where((r) => r['owner_scope_id'] == scopeId).toList()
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
    if (sql.contains('FROM replica_meta WHERE owner_scope_id = ?')) {
      final scopeId = arguments![0] as String;
      final row = meta[scopeId];
      return row == null
          ? <Map<String, Object?>>[]
          : <Map<String, Object?>>[row];
    }
    return <Map<String, Object?>>[];
  }

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) async {
    executedSql.add(sql);
    if (sql.contains('INSERT INTO pending_outbox')) {
      final seqNo = outbox.length + 1;
      final cmdId = arguments![0] as String;
      final scopeId = arguments[1] as String;
      outbox[_outboxKey(scopeId, cmdId)] = <String, Object?>{
        'seq_no': seqNo,
        'command_id': cmdId,
        'owner_scope_id': scopeId,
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
    if (sql.contains('INSERT INTO replica_meta')) {
      final scopeId = arguments![0] as String;
      meta[scopeId] = <String, Object?>{
        'owner_scope_id': scopeId,
        'ledger_version': arguments[1],
        'feed_sequence': arguments[2],
        'updated_at_utc': arguments[3],
      };
      return 1;
    }
    return 0;
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(SqlCipherDatabaseHandle txn) action,
  ) async {
    return action(this);
  }
}

class _FakeSqlCipherDriver implements SqlCipherDriver {
  final _FakeSqlCipherHandle handle = _FakeSqlCipherHandle();
  final List<_FakeSqlCipherHandle> openedHandles = <_FakeSqlCipherHandle>[];
  String? lastOpenedPath;
  String? lastOpenedPassword;
  bool throwOnOpen = false;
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
    lastOpenedPath = path;
    lastOpenedPassword = password;
    final hook = onOpenHook;
    if (hook != null) {
      await hook(openCount);
    }
    if (throwOnOpen) {
      throw StateError('SQLCipher open error: wrong key');
    }
    final opened = openCount == 1 ? handle : _FakeSqlCipherHandle();
    openedHandles.add(opened);
    await onCreate(opened, version);
    return opened;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const validKey =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  const otherValidKey =
      'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

  group('EncryptedReplicaStore (W1-02 / ADR-0009 / FND-10)', () {
    test('rejects empty or invalid keys before opening SQLCipher (no plaintext fallback)', () async {
      final driver = _FakeSqlCipherDriver();
      final store = EncryptedReplicaStore(
        dbPath: '/tmp/synthetic_fsr_replica.db',
        driver: driver,
      );

      for (final badKey in <String>['', 'short', '0' * 64, 'g' * 64]) {
        await expectLater(
          store.open(encryptionKeyHex: badKey),
          throwsA(isA<InvalidKeyMaterialException>()),
        );
      }
      expect(driver.openCount, equals(0));
    });

    test(
      'wrong key triggers fail-closed WrongKeyOrCorruptDatabaseException',
      () async {
        final driver = _FakeSqlCipherDriver()..handle.failCipherProbe = true;
        final store = EncryptedReplicaStore(
          dbPath: '/tmp/synthetic_fsr_replica.db',
          driver: driver,
        );

        await expectLater(
          store.open(encryptionKeyHex: validKey),
          throwsA(isA<WrongKeyOrCorruptDatabaseException>()),
        );
        expect(driver.handle.closed, isTrue);
        expect(store.isOpen, isFalse);
      },
    );

    test(
      'serializes concurrent open and close without stale handle publication',
      () async {
        final openEntered = Completer<void>();
        final releaseOpen = Completer<void>();
        final driver = _FakeSqlCipherDriver()
          ..onOpenHook = (openIndex) async {
            if (openIndex == 1) {
              openEntered.complete();
              await releaseOpen.future;
            }
          };

        final store = EncryptedReplicaStore(
          dbPath: '/tmp/synthetic_fsr_concurrent.db',
          driver: driver,
        );

        final openA = store.open(encryptionKeyHex: validKey);
        await openEntered.future;
        final openB = store.open(encryptionKeyHex: validKey);
        await Future<void>.delayed(Duration.zero);
        expect(driver.openCount, equals(1));

        releaseOpen.complete();
        await Future.wait<void>(<Future<void>>[openA, openB]);
        expect(driver.openCount, equals(1));
        expect(store.isOpen, isTrue);

        // Re-opening an already-open store with a mismatched key must fail closed.
        await expectLater(
          store.open(encryptionKeyHex: otherValidKey),
          throwsA(isA<WrongKeyOrCorruptDatabaseException>()),
        );

        await store.close();

        // Now verify close() racing an in-flight open() prevents stale publication.
        final open2Entered = Completer<void>();
        final releaseOpen2 = Completer<void>();
        driver.onOpenHook = (openIndex) async {
          if (openIndex == 2) {
            open2Entered.complete();
            await releaseOpen2.future;
          }
        };
        final openC = store.open(encryptionKeyHex: validKey);
        await open2Entered.future;
        final closeFuture = store.close();
        releaseOpen2.complete();
        await openC;
        await closeFuture;

        expect(store.isOpen, isFalse);
        expect(driver.openedHandles.last.closed, isTrue);
      },
    );

    test('computePayloadSha256 prevents delimiter collisions and binds explicit dependency intent', () {
      final base = OfflineDraftCommand(
        commandId: 'cmd-1',
        ownerScopeId: 'scope\na',
        commandType: 'EXPENSE',
        canonicalPayloadJson: '{"note":"ok"}',
        amountMinorStr: '1000',
        baseScopeVersion: 1,
      );
      final shiftedNewline = OfflineDraftCommand(
        commandId: 'cmd-1',
        ownerScopeId: 'scope',
        commandType: 'a\nEXPENSE',
        canonicalPayloadJson: '{"note":"ok"}',
        amountMinorStr: '1000',
        baseScopeVersion: 1,
      );
      final nullVsStringPreview = OfflineDraftCommand(
        commandId: 'cmd-1',
        ownerScopeId: 'scope-x',
        commandType: 'EXPENSE',
        canonicalPayloadJson: '{"note":"x\n1"}',
        amountMinorStr: '1000',
        baseScopeVersion: null,
        previewHash: null,
      );
      final splitPreview = OfflineDraftCommand(
        commandId: 'cmd-1',
        ownerScopeId: 'scope-x',
        commandType: 'EXPENSE',
        canonicalPayloadJson: '{"note":"x"}',
        amountMinorStr: '1000',
        baseScopeVersion: 1,
        previewHash: '',
      );
      final depNull = OfflineDraftCommand(
        commandId: 'cmd-2',
        ownerScopeId: 'scope-x',
        commandType: 'EXPENSE',
        canonicalPayloadJson: '{"note":"ok"}',
        amountMinorStr: '1000',
        dependsOnCommandId: null,
      );
      final depExplicit = OfflineDraftCommand(
        commandId: 'cmd-2',
        ownerScopeId: 'scope-x',
        commandType: 'EXPENSE',
        canonicalPayloadJson: '{"note":"ok"}',
        amountMinorStr: '1000',
        dependsOnCommandId: 'cmd-1',
      );

      expect(
        EncryptedReplicaStore.computePayloadSha256(base),
        isNot(
          equals(EncryptedReplicaStore.computePayloadSha256(shiftedNewline)),
        ),
      );
      expect(
        EncryptedReplicaStore.computePayloadSha256(nullVsStringPreview),
        isNot(equals(EncryptedReplicaStore.computePayloadSha256(splitPreview))),
      );
      expect(
        EncryptedReplicaStore.computePayloadSha256(depNull),
        isNot(equals(EncryptedReplicaStore.computePayloadSha256(depExplicit))),
      );
    });

    test('enforces FIFO causal outbox, explicit dependency binding, retry tail preservation, and zero mutation on conflict', () async {
      final driver = _FakeSqlCipherDriver();
      final store = EncryptedReplicaStore(
        dbPath: '/tmp/synthetic_fsr_replica.db',
        driver: driver,
      );
      await store.open(encryptionKeyHex: validKey);
      expect(store.cipherVersion, equals('4.10.0 community'));

      // Rejects float/malformed/non-positive minor amount strings (FND-10).
      await expectLater(
        store.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-bad-float',
            ownerScopeId: 'scope-a',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"12.5"}',
            amountMinorStr: '12.5',
            baseScopeVersion: 1,
          ),
        ),
        throwsA(isA<InvalidAmountFormatException>()),
      );

      // Accepts >53-bit JS-unsafe integer minor unit string losslessly via BigInt.
      final first = await store.enqueueOfflineDraft(
        OfflineDraftCommand(
          commandId: 'cmd-001',
          ownerScopeId: 'scope-a',
          commandType: 'RECORD_EXPENSE',
          canonicalPayloadJson: '{"amount":"9007199254740993"}',
          amountMinorStr: '9007199254740993',
          baseScopeVersion: 1,
        ),
      );
      expect(first.idempotentReplay, isFalse);
      expect(first.dependsOnCommandId, isNull);

      // Second queued command (null explicit dep) auto-links FIFO dependsOnCommandId to cmd-001.
      final second = await store.enqueueOfflineDraft(
        OfflineDraftCommand(
          commandId: 'cmd-002',
          ownerScopeId: 'scope-a',
          commandType: 'RECORD_EXPENSE',
          canonicalPayloadJson: '{"amount":"50000"}',
          amountMinorStr: '50000',
          baseScopeVersion: 1,
        ),
      );
      expect(second.dependsOnCommandId, equals('cmd-001'));

      // Third command with explicit dependsOnCommandId: 'cmd-001' advances tail to cmd-003.
      final third = await store.enqueueOfflineDraft(
        OfflineDraftCommand(
          commandId: 'cmd-003',
          ownerScopeId: 'scope-a',
          dependsOnCommandId: 'cmd-001',
          commandType: 'RECORD_EXPENSE',
          canonicalPayloadJson: '{"amount":"25000"}',
          amountMinorStr: '25000',
          baseScopeVersion: 1,
        ),
      );
      expect(third.dependsOnCommandId, equals('cmd-001'));

      // Unchanged retry of auto-tailed cmd-002 preserves resolved 'cmd-001' even after cmd-003 became tail.
      final replayAuto = await store.enqueueOfflineDraft(
        OfflineDraftCommand(
          commandId: 'cmd-002',
          ownerScopeId: 'scope-a',
          commandType: 'RECORD_EXPENSE',
          canonicalPayloadJson: '{"amount":"50000"}',
          amountMinorStr: '50000',
          baseScopeVersion: 1,
        ),
      );
      expect(replayAuto.idempotentReplay, isTrue);
      expect(replayAuto.dependsOnCommandId, equals('cmd-001'));

      // Unchanged retry of explicit cmd-003 returns idempotentReplay: true.
      final replayExplicit = await store.enqueueOfflineDraft(
        OfflineDraftCommand(
          commandId: 'cmd-003',
          ownerScopeId: 'scope-a',
          dependsOnCommandId: 'cmd-001',
          commandType: 'RECORD_EXPENSE',
          canonicalPayloadJson: '{"amount":"25000"}',
          amountMinorStr: '25000',
          baseScopeVersion: 1,
        ),
      );
      expect(replayExplicit.idempotentReplay, isTrue);
      expect(replayExplicit.dependsOnCommandId, equals('cmd-001'));

      // Conflict 1: Same commandId/payload with changed explicit parent rejects.
      await expectLater(
        store.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-003',
            ownerScopeId: 'scope-a',
            dependsOnCommandId: 'cmd-002',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"25000"}',
            amountMinorStr: '25000',
            baseScopeVersion: 1,
          ),
        ),
        throwsA(isA<OutboxConflictException>()),
      );

      // Conflict 2: Same commandId/payload changing explicit parent -> null rejects.
      await expectLater(
        store.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-003',
            ownerScopeId: 'scope-a',
            dependsOnCommandId: null,
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"25000"}',
            amountMinorStr: '25000',
            baseScopeVersion: 1,
          ),
        ),
        throwsA(isA<OutboxConflictException>()),
      );

      // Conflict 3: Same commandId/payload changing null -> explicit policy rejects (even if same resolved parent).
      await expectLater(
        store.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-002',
            ownerScopeId: 'scope-a',
            dependsOnCommandId: 'cmd-001',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"50000"}',
            amountMinorStr: '50000',
            baseScopeVersion: 1,
          ),
        ),
        throwsA(isA<OutboxConflictException>()),
      );

      // Conflict 4: Same commandId with mutated payload rejects with OutboxConflictException.
      await expectLater(
        store.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-001',
            ownerScopeId: 'scope-a',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"999999"}',
            amountMinorStr: '999999',
            baseScopeVersion: 1,
          ),
        ),
        throwsA(isA<OutboxConflictException>()),
      );

      // Scope isolation: scope-b cannot see scope-a drafts or depend on them,
      // and can independently reuse commandId 'cmd-001' within its own scope.
      final scopeBDrafts = await store.listPendingOutbox(
        ownerScopeId: 'scope-b',
      );
      expect(scopeBDrafts, isEmpty);
      await expectLater(
        store.enqueueOfflineDraft(
          OfflineDraftCommand(
            commandId: 'cmd-cross',
            ownerScopeId: 'scope-b',
            dependsOnCommandId: 'cmd-001',
            commandType: 'RECORD_EXPENSE',
            canonicalPayloadJson: '{"amount":"1000"}',
            amountMinorStr: '1000',
            baseScopeVersion: 1,
          ),
        ),
        throwsA(isA<OutboxDependencyException>()),
      );
      final scopeBOwnCmd = await store.enqueueOfflineDraft(
        OfflineDraftCommand(
          commandId: 'cmd-001',
          ownerScopeId: 'scope-b',
          commandType: 'RECORD_EXPENSE',
          canonicalPayloadJson: '{"amount":"777"}',
          amountMinorStr: '777',
          baseScopeVersion: 1,
        ),
      );
      expect(scopeBOwnCmd.dependsOnCommandId, isNull);

      // Cursor bootstrap updates replica_meta while preserving pending_outbox without any conflict mutation.
      await store.recordSnapshotBootstrap(
        ownerScopeId: 'scope-a',
        ledgerVersion: 7,
        feedSequence: 12,
      );
      final meta = await store.readReplicaMeta(ownerScopeId: 'scope-a');
      expect(meta?.ledgerVersion, equals(7));
      expect(meta?.feedSequence, equals(12));
      final remaining = await store.listPendingOutbox(ownerScopeId: 'scope-a');
      expect(
        remaining.map((e) => e.commandId),
        equals(<String>['cmd-001', 'cmd-002', 'cmd-003']),
      );
      expect(remaining[1].dependsOnCommandId, equals('cmd-001'));
      expect(remaining[2].dependsOnCommandId, equals('cmd-001'));
    });

    test('SqfliteSqlCipherDriver probes existing DB read-only before read-write open to prevent DefaultDatabaseErrorHandler wipe', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_plugin_probe_',
      );
      const channel = MethodChannel('com.davidmartos96.sqflite_sqlcipher');
      final openCalls = <Map<Object?, Object?>>[];
      var nextDbId = 1;
      final dbReadOnlyFlags = <int, bool>{};

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'openDatabase') {
              final args = Map<Object?, Object?>.from(
                call.arguments as Map<Object?, Object?>,
              );
              openCalls.add(args);
              final readOnly = args['readOnly'] == true;
              // Simulate Android DefaultDatabaseErrorHandler deleting file if opened read-write with wrong key!
              if (!readOnly && args['password'] != validKey) {
                File(args['path'] as String).deleteSync();
                throw PlatformException(
                  code: 'sqlite_error',
                  message: 'open_failed file is not a database',
                );
              }
              final id = nextDbId++;
              dbReadOnlyFlags[id] = readOnly;
              return <String, Object?>{'id': id};
            }
            if (call.method == 'query') {
              final args = call.arguments as Map<Object?, Object?>;
              final sql = args['sql'] as String;
              final lastArgs = openCalls.last;
              if (sql.contains('PRAGMA cipher_version')) {
                return <String, Object?>{
                  'columns': <String>['cipher_version'],
                  'rows': <List<Object?>>[
                    <Object?>['4.10.0 community'],
                  ],
                };
              }
              if (sql.contains('sqlite_master')) {
                if (lastArgs['password'] != validKey) {
                  throw PlatformException(
                    code: 'sqlite_error',
                    message: 'file is not a database',
                  );
                }
                return <String, Object?>{
                  'columns': <String>['cnt'],
                  'rows': <List<Object?>>[
                    <Object?>[2],
                  ],
                };
              }
              if (sql.contains('PRAGMA user_version')) {
                return <String, Object?>{
                  'columns': <String>['user_version'],
                  'rows': <List<Object?>>[
                    <Object?>[1],
                  ],
                };
              }
              return <String, Object?>{
                'columns': <String>[],
                'rows': <List<Object?>>[],
              };
            }
            if (call.method == 'closeDatabase') {
              return null;
            }
            return null;
          });

      try {
        final dbPath = p.join(tempDir.path, 'existing_replica.db');
        // Non-SQLite ciphertext bytes (>= 4096 bytes) representing an existing encrypted SQLCipher DB.
        final ciphertextBytes = List<int>.filled(4096, 0xAB);
        await File(dbPath).writeAsBytes(ciphertextBytes, flush: true);

        final store = EncryptedReplicaStore(
          dbPath: dbPath,
          driver: const SqfliteSqlCipherDriver(),
        );

        // Wrong key must probe readOnly=true FIRST, fail closed, and NEVER invoke readOnly=false openDatabase!
        await expectLater(
          store.open(encryptionKeyHex: otherValidKey),
          throwsA(isA<WrongKeyOrCorruptDatabaseException>()),
        );
        expect(File(dbPath).existsSync(), isTrue);
        expect(File(dbPath).readAsBytesSync(), equals(ciphertextBytes));
        expect(openCalls.length, equals(1));
        expect(openCalls.single['readOnly'], isTrue);
        expect(openCalls.single['singleInstance'], isFalse);

        // Plaintext SQLite file header must fail closed before calling plugin.
        openCalls.clear();
        final plaintextPath = p.join(tempDir.path, 'plaintext_sneaky.db');
        await File(plaintextPath)
            .writeAsString('SQLite format 3\x00${'x' * 4096}');
        final plaintextStore = EncryptedReplicaStore(
          dbPath: plaintextPath,
          driver: const SqfliteSqlCipherDriver(),
        );
        await expectLater(
          plaintextStore.open(encryptionKeyHex: validKey),
          throwsA(isA<WrongKeyOrCorruptDatabaseException>()),
        );
        expect(openCalls, isEmpty);
        expect(File(plaintextPath).existsSync(), isTrue);

        // Valid key on existing encrypted DB runs readOnly probe first, closes probe, then opens read-write.
        await store.open(encryptionKeyHex: validKey);
        expect(store.isOpen, isTrue);
        expect(openCalls.length, equals(2));
        expect(openCalls[0]['readOnly'], isTrue);
        expect(openCalls[1]['readOnly'], isNot(isTrue));
        await store.close();
      } finally {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        tempDir.deleteSync(recursive: true);
      }
    });

    test('FlutterSecureStoragePort forwards fail-closed Android and ThisDeviceOnly iOS options on MethodChannel', () async {
      const storageChannel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final recordedCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(storageChannel, (call) async {
            recordedCalls.add(call);
            return null;
          });
      try {
        const port = FlutterSecureStoragePort(
          FlutterSecureStorage(
            aOptions: KeystoreKeyManager.androidOptions,
            iOptions: KeystoreKeyManager.iosOptions,
          ),
        );

        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        await port.write(
          key: KeystoreKeyManager.dbKeyStorageKey,
          value: validKey,
        );
        await port.read(key: KeystoreKeyManager.dbKeyStorageKey);

        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        await port.read(key: KeystoreKeyManager.dbKeyStorageKey);

        expect(recordedCalls.length, equals(3));
        final androidArgs = recordedCalls[0].arguments as Map<Object?, Object?>;
        final androidOpts = androidArgs['options'] as Map<Object?, Object?>;
        expect(androidOpts['resetOnError'], equals('false'));
        expect(androidOpts['migrateWithBackup'], equals('false'));
        expect(
          androidOpts['keyCipherAlgorithm'],
          equals('RSA_ECB_OAEPwithSHA_256andMGF1Padding'),
        );
        expect(
          androidOpts['storageCipherAlgorithm'],
          equals('AES_GCM_NoPadding'),
        );

        final iosArgs = recordedCalls[2].arguments as Map<Object?, Object?>;
        final iosOpts = iosArgs['options'] as Map<Object?, Object?>;
        expect(iosOpts['synchronizable'], equals('false'));
        expect(iosOpts['accessibility'], equals('first_unlock_this_device'));
      } finally {
        debugDefaultTargetPlatformOverride = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(storageChannel, null);
      }
    });

    test('ReplicaPathCoordinator rejects mismatched-key concurrent handles and invalidates all live stores on wipe', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'fsr_w1_02_store_registry_',
      );
      try {
        final dbPath = p.join(tempDir.path, 'shared_store.db');
        final driver = _FakeSqlCipherDriver();
        final store1 = EncryptedReplicaStore(dbPath: dbPath, driver: driver);
        final store2 = EncryptedReplicaStore(
          dbPath: p.join(tempDir.path, '.', 'shared_store.db'),
          driver: driver,
        );
        final storeWrongKey = EncryptedReplicaStore(
          dbPath: dbPath,
          driver: driver,
        );

        await store1.open(encryptionKeyHex: validKey);
        await store2.open(encryptionKeyHex: validKey);
        expect(store1.isOpen, isTrue);
        expect(store2.isOpen, isTrue);

        // Live handle on same canonical path with different key must fail closed.
        await expectLater(
          storeWrongKey.open(encryptionKeyHex: otherValidKey),
          throwsA(isA<WrongKeyOrCorruptDatabaseException>()),
        );
        expect(storeWrongKey.isOpen, isFalse);

        // Pre-wipe handle invalidation closes both live handles and blocks subsequent calls.
        ReplicaPathCoordinator.beginWipeRequest(
          ReplicaPathCoordinator.canonicalizeDbPath(dbPath),
        );
        await ReplicaPathCoordinator.invalidateAndCloseAllLiveStores(
          ReplicaPathCoordinator.canonicalizeDbPath(dbPath),
        );
        ReplicaPathCoordinator.finishWipeRequest(
          ReplicaPathCoordinator.canonicalizeDbPath(dbPath),
          ReplicaPathCoordinator.currentWipeGeneration(
            ReplicaPathCoordinator.canonicalizeDbPath(dbPath),
          ),
        );

        expect(store1.isOpen, isFalse);
        expect(store2.isOpen, isFalse);
        expect(driver.openedHandles.every((h) => h.closed), isTrue);

        for (final stale in <EncryptedReplicaStore>[store1, store2]) {
          await expectLater(
            stale.listPendingOutbox(ownerScopeId: 'scope-a'),
            throwsA(isA<ReplicaHandleInvalidatedException>()),
          );
          await expectLater(
            stale.enqueueOfflineDraft(
              OfflineDraftCommand(
                commandId: 'cmd-stale',
                ownerScopeId: 'scope-a',
                commandType: 'RECORD_EXPENSE',
                canonicalPayloadJson: '{"amount":"100"}',
                amountMinorStr: '100',
              ),
            ),
            throwsA(isA<ReplicaHandleInvalidatedException>()),
          );
          await expectLater(
            stale.recordSnapshotBootstrap(
              ownerScopeId: 'scope-a',
              ledgerVersion: 1,
              feedSequence: 1,
            ),
            throwsA(isA<ReplicaHandleInvalidatedException>()),
          );
          await expectLater(
            stale.readReplicaMeta(ownerScopeId: 'scope-a'),
            throwsA(isA<ReplicaHandleInvalidatedException>()),
          );
          await expectLater(
            stale.open(encryptionKeyHex: validKey),
            throwsA(isA<ReplicaHandleInvalidatedException>()),
          );
        }
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
