import 'package:flutter_test/flutter_test.dart';
import 'package:fsr_mobile/security/encrypted_replica_store.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';

class _FakeSqlCipherHandle implements SqlCipherDatabaseHandle {
  final List<String> executedSql = <String>[];
  final Map<String, Map<String, Object?>> outbox =
      <String, Map<String, Object?>>{};
  final Map<String, Map<String, Object?>> meta =
      <String, Map<String, Object?>>{};
  bool closed = false;
  bool failCipherProbe = false;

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
      final row = outbox[cmdId];
      if (row != null && row['owner_scope_id'] == scopeId) {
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
      outbox[cmdId] = <String, Object?>{
        'seq_no': seqNo,
        'command_id': cmdId,
        'owner_scope_id': arguments[1],
        'depends_on_command_id': arguments[2],
        'command_type': arguments[3],
        'canonical_payload_json': arguments[4],
        'canonical_payload_sha256': arguments[5],
        'base_scope_version': arguments[6],
        'expected_ledger_version': arguments[7],
        'preview_hash': arguments[8],
        'amount_minor_str': arguments[9],
        'status': arguments[10],
        'created_at_utc': arguments[11],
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
  String? lastOpenedPath;
  String? lastOpenedPassword;
  bool throwOnOpen = false;
  int openCount = 0;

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
    if (throwOnOpen) {
      throw StateError('SQLCipher open error: wrong key');
    }
    await onCreate(handle, version);
    return handle;
  }
}

void main() {
  const validKey =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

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

    test('enforces FIFO causal outbox, lossless BigInt amounts, and idempotency', () async {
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

      // Second queued command automatically links FIFO dependsOnCommandId to cmd-001.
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

      // Identical retry returns idempotentReplay: true.
      final replay = await store.enqueueOfflineDraft(
        OfflineDraftCommand(
          commandId: 'cmd-001',
          ownerScopeId: 'scope-a',
          commandType: 'RECORD_EXPENSE',
          canonicalPayloadJson: '{"amount":"9007199254740993"}',
          amountMinorStr: '9007199254740993',
          baseScopeVersion: 1,
        ),
      );
      expect(replay.idempotentReplay, isTrue);

      // Same commandId with mutated payload rejects with OutboxConflictException.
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

      // Scope isolation: scope-b cannot see scope-a drafts or depend on them.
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

      // Cursor bootstrap updates replica_meta while preserving pending_outbox.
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
        equals(<String>['cmd-001', 'cmd-002']),
      );
    });
  });
}
