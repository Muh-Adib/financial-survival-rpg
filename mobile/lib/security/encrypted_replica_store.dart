import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;

abstract interface class SqlCipherDatabaseHandle {
  Future<void> execute(String sql, [List<Object?>? arguments]);
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]);
  Future<int> rawInsert(String sql, [List<Object?>? arguments]);
  Future<T> transaction<T>(
    Future<T> Function(SqlCipherDatabaseHandle txn) action,
  );
  Future<void> close();
}

abstract interface class SqlCipherDriver {
  Future<SqlCipherDatabaseHandle> openEncryptedDatabase({
    required String path,
    required String password,
    required int version,
    required Future<void> Function(SqlCipherDatabaseHandle db, int version)
    onCreate,
  });
}

class _SqfliteSqlCipherExecutorHandle implements SqlCipherDatabaseHandle {
  _SqfliteSqlCipherExecutorHandle(this._executor, [this._rootDb]);

  final sqlcipher.DatabaseExecutor _executor;
  final sqlcipher.Database? _rootDb;

  @override
  Future<void> close() async {
    await _rootDb?.close();
  }

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) {
    return _executor.execute(sql, arguments);
  }

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) {
    return _executor.rawInsert(sql, arguments);
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) {
    return _executor.rawQuery(sql, arguments);
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(SqlCipherDatabaseHandle txn) action,
  ) {
    final db = _rootDb;
    if (db == null) {
      throw StateError('Nested SQLite transaction is not supported');
    }
    return db.transaction((txn) {
      return action(_SqfliteSqlCipherExecutorHandle(txn));
    });
  }
}

class SqfliteSqlCipherDriver implements SqlCipherDriver {
  const SqfliteSqlCipherDriver();

  static const List<int> _plaintextSqliteMagic = <int>[
    0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, 0x66, // "SQLite f"
    0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0x00, // "ormat 3\0"
  ];

  static Future<void> _verifyExistingFileHeaderAndProbe({
    required String path,
    required String password,
  }) async {
    final file = File(path);
    if (!await file.exists()) {
      return;
    }

    final length = await file.length();
    if (length == 0) {
      throw WrongKeyOrCorruptDatabaseException(
        'Existing encrypted replica file is empty (0 bytes); refusing silent re-creation.',
      );
    }

    final raf = await file.open();
    try {
      final header = await raf.read(16);
      if (header.length >= _plaintextSqliteMagic.length) {
        var matchesPlaintext = true;
        for (var i = 0; i < _plaintextSqliteMagic.length; i += 1) {
          if (header[i] != _plaintextSqliteMagic[i]) {
            matchesPlaintext = false;
            break;
          }
        }
        if (matchesPlaintext) {
          throw WrongKeyOrCorruptDatabaseException(
            'Database file has an unencrypted SQLite header; refusing plaintext fallback.',
          );
        }
      }
    } finally {
      await raf.close();
    }

    // CRITICAL: sqflite_sqlcipher opens read-write databases with errorHandler = null,
    // which causes Android SQLCipher's DefaultDatabaseErrorHandler to DELETE the DB file
    // on wrong-key or corruption errors. Opening read-only FIRST uses sqflite_sqlcipher's
    // non-destructive DatabaseErrorHandler so wrong-key / corrupt files stay preserved on disk.
    sqlcipher.Database? probeDb;
    try {
      probeDb = await sqlcipher.openDatabase(
        path,
        password: password,
        readOnly: true,
        singleInstance: false,
      );
      final cipherRows = await probeDb.rawQuery('PRAGMA cipher_version;');
      final cipherVer = cipherRows.isNotEmpty
          ? cipherRows.first['cipher_version']?.toString()
          : null;
      if (cipherVer == null || cipherVer.trim().isEmpty) {
        throw WrongKeyOrCorruptDatabaseException(
          'SQLCipher did not report a cipher_version during preflight probe.',
        );
      }
      await probeDb.rawQuery('SELECT count(*) AS cnt FROM sqlite_master;');
    } catch (err) {
      if (err is WrongKeyOrCorruptDatabaseException) {
        rethrow;
      }
      throw WrongKeyOrCorruptDatabaseException(
        'Encrypted store failed non-destructive read-only decryption probe.',
        err,
      );
    } finally {
      await probeDb?.close();
    }
  }

  @override
  Future<SqlCipherDatabaseHandle> openEncryptedDatabase({
    required String path,
    required String password,
    required int version,
    required Future<void> Function(SqlCipherDatabaseHandle db, int version)
    onCreate,
  }) async {
    if (path != ':memory:') {
      await _verifyExistingFileHeaderAndProbe(path: path, password: password);
    }

    final db = await sqlcipher.openDatabase(
      path,
      password: password,
      version: version,
      singleInstance: false,
      onCreate: (rawDb, ver) async {
        await onCreate(_SqfliteSqlCipherExecutorHandle(rawDb, rawDb), ver);
      },
    );
    return _SqfliteSqlCipherExecutorHandle(db, db);
  }
}

class WrongKeyOrCorruptDatabaseException implements Exception {
  WrongKeyOrCorruptDatabaseException(this.message, [this.cause]);
  final String message;
  final Object? cause;

  @override
  String toString() => 'WrongKeyOrCorruptDatabaseException: $message';
}

class InvalidAmountFormatException implements Exception {
  InvalidAmountFormatException(this.message);
  final String message;

  @override
  String toString() => 'InvalidAmountFormatException: $message';
}

class OutboxConflictException implements Exception {
  OutboxConflictException(this.message);
  final String message;

  @override
  String toString() => 'OutboxConflictException: $message';
}

class OutboxDependencyException implements Exception {
  OutboxDependencyException(this.message);
  final String message;

  @override
  String toString() => 'OutboxDependencyException: $message';
}

class OfflineDraftCommand {
  OfflineDraftCommand({
    required this.commandId,
    required this.ownerScopeId,
    required this.commandType,
    required this.canonicalPayloadJson,
    required this.amountMinorStr,
    this.dependsOnCommandId,
    this.baseScopeVersion,
    this.expectedLedgerVersion,
    this.previewHash,
    DateTime? createdAtUtc,
  }) : createdAtUtc = (createdAtUtc ?? DateTime.now().toUtc()).toUtc();

  final String commandId;
  final String ownerScopeId;
  final String? dependsOnCommandId;
  final String commandType;
  final String canonicalPayloadJson;
  final String amountMinorStr;
  final int? baseScopeVersion;
  final int? expectedLedgerVersion;
  final String? previewHash;
  final DateTime createdAtUtc;
}

class OutboxEnqueueReceipt {
  const OutboxEnqueueReceipt({
    required this.commandId,
    required this.dependsOnCommandId,
    required this.canonicalPayloadSha256,
    required this.idempotentReplay,
  });

  final String commandId;
  final String? dependsOnCommandId;
  final String canonicalPayloadSha256;
  final bool idempotentReplay;
}

class QueuedOutboxEntry {
  const QueuedOutboxEntry({
    required this.seqNo,
    required this.commandId,
    required this.ownerScopeId,
    required this.dependsOnCommandId,
    required this.commandType,
    required this.canonicalPayloadJson,
    required this.canonicalPayloadSha256,
    required this.amountMinorStr,
    required this.status,
  });

  final int seqNo;
  final String commandId;
  final String ownerScopeId;
  final String? dependsOnCommandId;
  final String commandType;
  final String canonicalPayloadJson;
  final String canonicalPayloadSha256;
  final String amountMinorStr;
  final String status;
}

class ReplicaMetaState {
  const ReplicaMetaState({
    required this.ownerScopeId,
    required this.ledgerVersion,
    required this.feedSequence,
    required this.updatedAtUtc,
  });

  final String ownerScopeId;
  final int ledgerVersion;
  final int feedSequence;
  final String updatedAtUtc;
}

class _StoreAsyncMutex {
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

/// Non-authoritative encrypted local SQLCipher replica + FIFO pending draft outbox
/// (`D21 A` / `ADR-0009` / `ADR-0010` / `W1-02`).
/// Never commits authoritative financial ledger balances locally.
class EncryptedReplicaStore {
  EncryptedReplicaStore({required this.dbPath, SqlCipherDriver? driver})
    : _driver = driver ?? const SqfliteSqlCipherDriver();

  static final RegExp _canonicalIntPattern = RegExp(r'^(0|-?[1-9][0-9]*)$');

  final String dbPath;
  final SqlCipherDriver _driver;
  final _StoreAsyncMutex _lifecycleLock = _StoreAsyncMutex();

  SqlCipherDatabaseHandle? _db;
  String? _cipherVersion;
  String? _activeKeyHex;
  int _lifecycleEpoch = 0;

  bool get isOpen => _db != null;
  String? get cipherVersion => _cipherVersion;

  static BigInt parseCanonicalMinorUnits(String raw) {
    if (!_canonicalIntPattern.hasMatch(raw)) {
      throw InvalidAmountFormatException(
        'Minor-unit amount must be a canonical integer string (got "$raw")',
      );
    }
    return BigInt.parse(raw);
  }

  /// Computes an unambiguous SHA-256 over a typed canonical JSON array so field
  /// boundaries, types (`null` vs `String` vs `int`), control chars (`\n`), and
  /// explicit dependency intent (`dependsOnCommandId`) cannot collide.
  static String computePayloadSha256(OfflineDraftCommand cmd) {
    final canonicalTuple = <Object?>[
      'fsr-outbox-digest-v2',
      cmd.ownerScopeId,
      cmd.commandId,
      cmd.dependsOnCommandId,
      cmd.commandType,
      cmd.amountMinorStr,
      cmd.canonicalPayloadJson,
      cmd.baseScopeVersion,
      cmd.expectedLedgerVersion,
      cmd.previewHash,
    ];
    return sha256.convert(utf8.encode(jsonEncode(canonicalTuple))).toString();
  }

  Future<void> open({required String encryptionKeyHex}) async {
    if (!KeystoreKeyManager.isValidDbKeyHex(encryptionKeyHex)) {
      throw InvalidKeyMaterialException(
        'Refusing to open SQLCipher without a valid 256-bit key.',
      );
    }

    final myEpoch = _lifecycleEpoch;
    await _lifecycleLock.synchronized(() async {
      if (_lifecycleEpoch != myEpoch) {
        return;
      }

      if (_db != null) {
        if (_activeKeyHex != encryptionKeyHex) {
          throw WrongKeyOrCorruptDatabaseException(
            'Encrypted store is already open with a different key.',
          );
        }
        return;
      }

      SqlCipherDatabaseHandle? handle;
      try {
        handle = await _driver.openEncryptedDatabase(
          path: dbPath,
          password: encryptionKeyHex,
          version: 1,
          onCreate: _createSchema,
        );
        final cipherRows = await handle.rawQuery('PRAGMA cipher_version;');
        final cipherVer = cipherRows.isNotEmpty
            ? cipherRows.first['cipher_version']?.toString()
            : null;
        if (cipherVer == null || cipherVer.trim().isEmpty) {
          throw WrongKeyOrCorruptDatabaseException(
            'SQLCipher did not report a cipher_version; refusing unencrypted fallback.',
          );
        }
        // Verify schema decryption immediately on open (fails closed on wrong key).
        await handle.rawQuery('SELECT count(*) AS cnt FROM sqlite_master;');

        if (_lifecycleEpoch != myEpoch) {
          await handle.close();
          return;
        }

        _db = handle;
        _cipherVersion = cipherVer;
        _activeKeyHex = encryptionKeyHex;
      } catch (err) {
        await handle?.close();
        if (_lifecycleEpoch == myEpoch) {
          _db = null;
          _cipherVersion = null;
          _activeKeyHex = null;
        }
        if (err is WrongKeyOrCorruptDatabaseException) {
          rethrow;
        }
        throw WrongKeyOrCorruptDatabaseException(
          'Encrypted store could not be decrypted with provided device key.',
          err,
        );
      }
    });
  }

  Future<void> _createSchema(SqlCipherDatabaseHandle db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS replica_meta (
        owner_scope_id TEXT PRIMARY KEY,
        ledger_version INTEGER NOT NULL,
        feed_sequence INTEGER NOT NULL,
        updated_at_utc TEXT NOT NULL
      );
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_outbox (
        seq_no INTEGER PRIMARY KEY AUTOINCREMENT,
        command_id TEXT NOT NULL,
        owner_scope_id TEXT NOT NULL,
        depends_on_command_id TEXT NULL,
        explicit_depends_on_command_id TEXT NULL,
        command_type TEXT NOT NULL,
        canonical_payload_json TEXT NOT NULL,
        canonical_payload_sha256 TEXT NOT NULL,
        base_scope_version INTEGER NULL,
        expected_ledger_version INTEGER NULL,
        preview_hash TEXT NULL,
        amount_minor_str TEXT NOT NULL,
        status TEXT NOT NULL CHECK (
          status IN ('QUEUED', 'SUBMITTING', 'NEEDS_RECONCILIATION', 'FAILED_CONFLICT')
        ),
        created_at_utc TEXT NOT NULL,
        UNIQUE (owner_scope_id, command_id)
      );
    ''');
  }

  Future<OutboxEnqueueReceipt> enqueueOfflineDraft(
    OfflineDraftCommand cmd,
  ) async {
    final db = _requireOpenDb();
    if (cmd.ownerScopeId.trim().isEmpty) {
      throw OutboxDependencyException('ownerScopeId must not be empty');
    }
    if (cmd.commandId.trim().isEmpty || cmd.commandType.trim().isEmpty) {
      throw OutboxDependencyException(
        'commandId and commandType must not be empty',
      );
    }
    if (cmd.dependsOnCommandId != null &&
        cmd.dependsOnCommandId!.trim().isEmpty) {
      throw OutboxDependencyException(
        'dependsOnCommandId must not be blank when provided.',
      );
    }
    parseCanonicalMinorUnits(cmd.amountMinorStr);
    final payloadDigest = computePayloadSha256(cmd);

    return db.transaction((txn) async {
      final existing = await txn.rawQuery(
        'SELECT command_id, depends_on_command_id, explicit_depends_on_command_id, '
        'canonical_payload_sha256 '
        'FROM pending_outbox WHERE command_id = ? AND owner_scope_id = ?',
        <Object?>[cmd.commandId, cmd.ownerScopeId],
      );
      if (existing.isNotEmpty) {
        final existingRow = existing.first;
        final existingHash = existingRow['canonical_payload_sha256'] as String?;
        final existingExplicitDep =
            existingRow['explicit_depends_on_command_id'] as String?;
        if (existingHash == payloadDigest &&
            existingExplicitDep == cmd.dependsOnCommandId) {
          return OutboxEnqueueReceipt(
            commandId: cmd.commandId,
            dependsOnCommandId: existingRow['depends_on_command_id'] as String?,
            canonicalPayloadSha256: payloadDigest,
            idempotentReplay: true,
          );
        }
        throw OutboxConflictException(
          'Duplicate commandId "${cmd.commandId}" with mismatched payload or dependency intent.',
        );
      }

      String? resolvedDependsOn = cmd.dependsOnCommandId;
      if (resolvedDependsOn != null) {
        if (resolvedDependsOn == cmd.commandId) {
          throw OutboxDependencyException(
            'dependsOnCommandId cannot reference itself.',
          );
        }
        final parentRows = await txn.rawQuery(
          'SELECT command_id FROM pending_outbox WHERE command_id = ? AND owner_scope_id = ?',
          <Object?>[resolvedDependsOn, cmd.ownerScopeId],
        );
        if (parentRows.isEmpty) {
          throw OutboxDependencyException(
            'Referenced parent command "$resolvedDependsOn" was not found in scope.',
          );
        }
      } else {
        final tailRows = await txn.rawQuery(
          'SELECT command_id FROM pending_outbox WHERE owner_scope_id = ? '
          'ORDER BY seq_no DESC LIMIT 1',
          <Object?>[cmd.ownerScopeId],
        );
        if (tailRows.isNotEmpty) {
          resolvedDependsOn = tailRows.first['command_id'] as String?;
        }
      }

      await txn.rawInsert(
        'INSERT INTO pending_outbox ('
        'command_id, owner_scope_id, depends_on_command_id, explicit_depends_on_command_id, '
        'command_type, canonical_payload_json, canonical_payload_sha256, base_scope_version, '
        'expected_ledger_version, preview_hash, amount_minor_str, status, created_at_utc'
        ') VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          cmd.commandId,
          cmd.ownerScopeId,
          resolvedDependsOn,
          cmd.dependsOnCommandId,
          cmd.commandType,
          cmd.canonicalPayloadJson,
          payloadDigest,
          cmd.baseScopeVersion,
          cmd.expectedLedgerVersion,
          cmd.previewHash,
          cmd.amountMinorStr,
          'QUEUED',
          cmd.createdAtUtc.toIso8601String(),
        ],
      );

      return OutboxEnqueueReceipt(
        commandId: cmd.commandId,
        dependsOnCommandId: resolvedDependsOn,
        canonicalPayloadSha256: payloadDigest,
        idempotentReplay: false,
      );
    });
  }

  Future<List<QueuedOutboxEntry>> listPendingOutbox({
    required String ownerScopeId,
  }) async {
    if (ownerScopeId.trim().isEmpty) {
      throw OutboxDependencyException('ownerScopeId must not be empty');
    }
    final db = _requireOpenDb();
    final rows = await db.rawQuery(
      'SELECT seq_no, command_id, owner_scope_id, depends_on_command_id, '
      'command_type, canonical_payload_json, canonical_payload_sha256, '
      'amount_minor_str, status '
      'FROM pending_outbox WHERE owner_scope_id = ? ORDER BY seq_no ASC',
      <Object?>[ownerScopeId],
    );
    return rows
        .map(
          (r) => QueuedOutboxEntry(
            seqNo: r['seq_no'] as int,
            commandId: r['command_id'] as String,
            ownerScopeId: r['owner_scope_id'] as String,
            dependsOnCommandId: r['depends_on_command_id'] as String?,
            commandType: r['command_type'] as String,
            canonicalPayloadJson: r['canonical_payload_json'] as String,
            canonicalPayloadSha256: r['canonical_payload_sha256'] as String,
            amountMinorStr: r['amount_minor_str'] as String,
            status: r['status'] as String,
          ),
        )
        .toList(growable: false);
  }

  /// Updates replica sequence watermark on cursor bootstrap while explicitly
  /// preserving all queued offline outbox entries (`ADR-0009`).
  Future<void> recordSnapshotBootstrap({
    required String ownerScopeId,
    required int ledgerVersion,
    required int feedSequence,
    DateTime? updatedAtUtc,
  }) async {
    if (ownerScopeId.trim().isEmpty) {
      throw OutboxDependencyException('ownerScopeId must not be empty');
    }
    final db = _requireOpenDb();
    final ts = (updatedAtUtc ?? DateTime.now().toUtc()).toIso8601String();
    await db.transaction((txn) async {
      await txn.rawInsert(
        'INSERT INTO replica_meta (owner_scope_id, ledger_version, feed_sequence, updated_at_utc) '
        'VALUES (?, ?, ?, ?) '
        'ON CONFLICT(owner_scope_id) DO UPDATE SET '
        'ledger_version = excluded.ledger_version, '
        'feed_sequence = excluded.feed_sequence, '
        'updated_at_utc = excluded.updated_at_utc',
        <Object?>[ownerScopeId, ledgerVersion, feedSequence, ts],
      );
    });
  }

  Future<ReplicaMetaState?> readReplicaMeta({
    required String ownerScopeId,
  }) async {
    if (ownerScopeId.trim().isEmpty) {
      throw OutboxDependencyException('ownerScopeId must not be empty');
    }
    final db = _requireOpenDb();
    final rows = await db.rawQuery(
      'SELECT owner_scope_id, ledger_version, feed_sequence, updated_at_utc '
      'FROM replica_meta WHERE owner_scope_id = ?',
      <Object?>[ownerScopeId],
    );
    if (rows.isEmpty) {
      return null;
    }
    final r = rows.first;
    return ReplicaMetaState(
      ownerScopeId: r['owner_scope_id'] as String,
      ledgerVersion: r['ledger_version'] as int,
      feedSequence: r['feed_sequence'] as int,
      updatedAtUtc: r['updated_at_utc'] as String,
    );
  }

  SqlCipherDatabaseHandle _requireOpenDb() {
    final db = _db;
    if (db == null) {
      throw WrongKeyOrCorruptDatabaseException(
        'Encrypted replica store is not open.',
      );
    }
    return db;
  }

  Future<void> close() async {
    _lifecycleEpoch += 1;
    await _lifecycleLock.synchronized(() async {
      final db = _db;
      _db = null;
      _cipherVersion = null;
      _activeKeyHex = null;
      await db?.close();
    });
  }
}
