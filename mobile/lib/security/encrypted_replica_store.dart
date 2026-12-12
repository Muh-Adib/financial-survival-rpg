import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';
import 'package:path/path.dart' as p;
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

class ReplicaHandleInvalidatedException
    extends WrongKeyOrCorruptDatabaseException {
  ReplicaHandleInvalidatedException(super.message);

  @override
  String toString() => 'ReplicaHandleInvalidatedException: $message';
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

class _PathStoreState {
  int wipeGeneration = 0;
  int activeOps = 0;
  bool wipeRequested = false;
  final Set<EncryptedReplicaStore> liveStores = <EncryptedReplicaStore>{};
  final List<Completer<void>> _idleWaiters = <Completer<void>>[];

  void notifyIfIdle() {
    if (activeOps != 0 || _idleWaiters.isEmpty) {
      return;
    }
    final waiters = List<Completer<void>>.from(_idleWaiters);
    _idleWaiters.clear();
    for (final waiter in waiters) {
      if (!waiter.isCompleted) {
        waiter.complete();
      }
    }
  }

  Future<void> waitForIdle() {
    if (activeOps == 0) {
      return Future<void>.value();
    }
    final completer = Completer<void>();
    _idleWaiters.add(completer);
    return completer.future;
  }
}

/// Coordinates per-canonical-path live [EncryptedReplicaStore] handles,
/// active query/transaction barriers, and pre-wipe handle invalidation.
class ReplicaPathCoordinator {
  static final Map<String, _PathStoreState> _pathStates =
      <String, _PathStoreState>{};

  static String canonicalizeDbPath(String rawPath) {
    if (rawPath == ':memory:') {
      return rawPath;
    }
    final absNormalized = p.normalize(p.absolute(rawPath));
    try {
      final file = File(absNormalized);
      if (file.existsSync()) {
        return p.normalize(file.resolveSymbolicLinksSync());
      }
      final parent = Directory(p.dirname(absNormalized));
      if (parent.existsSync()) {
        return p.normalize(
          p.join(parent.resolveSymbolicLinksSync(), p.basename(absNormalized)),
        );
      }
    } on FileSystemException {
      // Fall back to normalized absolute path if symlink lookup fails.
    }
    return absNormalized;
  }

  static _PathStoreState _stateFor(String canonicalDbPath) {
    return _pathStates.putIfAbsent(canonicalDbPath, _PathStoreState.new);
  }

  static int currentWipeGeneration(String canonicalDbPath) {
    return _pathStates[canonicalDbPath]?.wipeGeneration ?? 0;
  }

  static bool hasLiveStoresOrOps(String canonicalDbPath) {
    final state = _pathStates[canonicalDbPath];
    if (state == null) {
      return false;
    }
    return state.liveStores.isNotEmpty ||
        state.activeOps > 0 ||
        state.wipeRequested;
  }

  static int beginWipeRequest(String canonicalDbPath) {
    final state = _stateFor(canonicalDbPath);
    state.wipeGeneration += 1;
    state.wipeRequested = true;
    for (final store in state.liveStores) {
      store._markClosingForWipe();
    }
    return state.wipeGeneration;
  }

  static Future<void> waitForActiveOpsToDrain(String canonicalDbPath) {
    final state = _pathStates[canonicalDbPath];
    if (state == null) {
      return Future<void>.value();
    }
    return state.waitForIdle();
  }

  static Future<void> invalidateAndCloseAllLiveStores(
    String canonicalDbPath,
  ) async {
    final state = _pathStates[canonicalDbPath];
    if (state == null) {
      return;
    }
    final stores = state.liveStores.toList(growable: false);
    for (final store in stores) {
      await store.invalidateAndCloseForWipe();
    }
  }

  static void finishWipeRequest(String canonicalDbPath, int wipeGen) {
    final state = _pathStates[canonicalDbPath];
    if (state != null && state.wipeGeneration == wipeGen) {
      state.wipeRequested = false;
    }
  }
}

/// Non-authoritative encrypted local SQLCipher replica + FIFO pending draft outbox
/// (`D21 A` / `ADR-0009` / `ADR-0010` / `W1-02`).
/// Never commits authoritative financial ledger balances locally.
class EncryptedReplicaStore {
  EncryptedReplicaStore({required this.dbPath, SqlCipherDriver? driver})
    : _driver = driver ?? const SqfliteSqlCipherDriver(),
      _canonicalDbPath = ReplicaPathCoordinator.canonicalizeDbPath(dbPath);

  static final RegExp _canonicalIntPattern = RegExp(r'^(0|-?[1-9][0-9]*)$');

  final String dbPath;
  final String _canonicalDbPath;
  final SqlCipherDriver _driver;
  final _StoreAsyncMutex _lifecycleLock = _StoreAsyncMutex();

  SqlCipherDatabaseHandle? _db;
  String? _cipherVersion;
  String? _activeKeyHex;
  int _lifecycleEpoch = 0;
  int _boundWipeGeneration = 0;
  bool _closingForWipe = false;
  bool _permanentlyInvalidated = false;

  bool get isOpen =>
      _db != null && !_closingForWipe && !_permanentlyInvalidated;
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

  void _markClosingForWipe() {
    _closingForWipe = true;
    _permanentlyInvalidated = true;
  }

  Future<void> open({required String encryptionKeyHex}) {
    return _openInternal(
      encryptionKeyHex: encryptionKeyHex,
      expectedWipeGeneration: null,
      allowDuringActiveWipe: false,
    );
  }

  Future<void> openForServiceLifecycle({
    required String encryptionKeyHex,
    required int expectedWipeGeneration,
    required bool allowDuringActiveWipe,
  }) {
    return _openInternal(
      encryptionKeyHex: encryptionKeyHex,
      expectedWipeGeneration: expectedWipeGeneration,
      allowDuringActiveWipe: allowDuringActiveWipe,
    );
  }

  Future<void> _openInternal({
    required String encryptionKeyHex,
    required int? expectedWipeGeneration,
    required bool allowDuringActiveWipe,
  }) async {
    if (_permanentlyInvalidated || _closingForWipe) {
      throw ReplicaHandleInvalidatedException(
        'Encrypted replica handle was invalidated by a wipe/rebootstrap.',
      );
    }
    if (!KeystoreKeyManager.isValidDbKeyHex(encryptionKeyHex)) {
      throw InvalidKeyMaterialException(
        'Refusing to open SQLCipher without a valid 256-bit key.',
      );
    }

    final myEpoch = _lifecycleEpoch;
    await _lifecycleLock.synchronized(() async {
      if (_permanentlyInvalidated || _closingForWipe) {
        throw ReplicaHandleInvalidatedException(
          'Encrypted replica handle was invalidated by a wipe/rebootstrap.',
        );
      }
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

      final pathState = _canonicalDbPath == ':memory:'
          ? null
          : ReplicaPathCoordinator._stateFor(_canonicalDbPath);
      var openWipeGen = expectedWipeGeneration ?? 0;
      if (pathState != null) {
        if (!allowDuringActiveWipe && pathState.wipeRequested) {
          throw ReplicaHandleInvalidatedException(
            'Encrypted replica wipe in progress; refusing stale store open.',
          );
        }
        if (expectedWipeGeneration != null &&
            pathState.wipeGeneration != expectedWipeGeneration) {
          throw ReplicaHandleInvalidatedException(
            'Encrypted replica lifecycle was superseded by a newer wipe.',
          );
        }
        for (final other in pathState.liveStores) {
          if (other._activeKeyHex != null &&
              other._activeKeyHex != encryptionKeyHex) {
            throw WrongKeyOrCorruptDatabaseException(
              'Another live encrypted replica store is open on this path with a different key.',
            );
          }
        }
        openWipeGen = expectedWipeGeneration ?? pathState.wipeGeneration;
      }

      SqlCipherDatabaseHandle? handle;
      try {
        handle = await _driver.openEncryptedDatabase(
          path: _canonicalDbPath,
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

        if (_permanentlyInvalidated ||
            _closingForWipe ||
            (pathState != null && pathState.wipeGeneration != openWipeGen)) {
          await handle.close();
          throw ReplicaHandleInvalidatedException(
            'Encrypted replica open was superseded by a wipe/rebootstrap.',
          );
        }

        if (_lifecycleEpoch != myEpoch) {
          await handle.close();
          return;
        }

        _db = handle;
        _cipherVersion = cipherVer;
        _activeKeyHex = encryptionKeyHex;
        _boundWipeGeneration = openWipeGen;
        pathState?.liveStores.add(this);
      } catch (err) {
        await handle?.close();
        if (_lifecycleEpoch == myEpoch) {
          pathState?.liveStores.remove(this);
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

  Future<T> _runScopedOperation<T>(
    Future<T> Function(
      SqlCipherDatabaseHandle db,
      void Function() assertStillValid,
    )
    action,
  ) async {
    if (_permanentlyInvalidated || _closingForWipe) {
      throw ReplicaHandleInvalidatedException(
        'Encrypted replica handle was invalidated by a wipe/rebootstrap.',
      );
    }
    final db = _requireOpenDb();
    final pathState = _canonicalDbPath == ':memory:'
        ? null
        : ReplicaPathCoordinator._stateFor(_canonicalDbPath);
    final opWipeGen = _boundWipeGeneration;
    if (pathState != null &&
        (pathState.wipeRequested || pathState.wipeGeneration != opWipeGen)) {
      throw ReplicaHandleInvalidatedException(
        'Encrypted replica handle was superseded by a wipe/rebootstrap.',
      );
    }

    void assertStillValid() {
      if (_permanentlyInvalidated || _closingForWipe || _db != db) {
        throw ReplicaHandleInvalidatedException(
          'Encrypted replica handle was invalidated during operation.',
        );
      }
      if (pathState != null &&
          (pathState.wipeRequested || pathState.wipeGeneration != opWipeGen)) {
        throw ReplicaHandleInvalidatedException(
          'Encrypted replica handle was superseded by wipe during operation.',
        );
      }
    }

    if (pathState != null) {
      pathState.activeOps += 1;
    }
    try {
      return await action(db, assertStillValid);
    } finally {
      if (pathState != null) {
        pathState.activeOps -= 1;
        pathState.notifyIfIdle();
      }
    }
  }

  Future<OutboxEnqueueReceipt> enqueueOfflineDraft(
    OfflineDraftCommand cmd,
  ) async {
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

    return _runScopedOperation((db, assertStillValid) async {
      final receipt = await db.transaction((txn) async {
        assertStillValid();
        final existing = await txn.rawQuery(
          'SELECT command_id, depends_on_command_id, explicit_depends_on_command_id, '
          'canonical_payload_sha256 '
          'FROM pending_outbox WHERE command_id = ? AND owner_scope_id = ?',
          <Object?>[cmd.commandId, cmd.ownerScopeId],
        );
        assertStillValid();
        if (existing.isNotEmpty) {
          final existingRow = existing.first;
          final existingHash =
              existingRow['canonical_payload_sha256'] as String?;
          final existingExplicitDep =
              existingRow['explicit_depends_on_command_id'] as String?;
          if (existingHash == payloadDigest &&
              existingExplicitDep == cmd.dependsOnCommandId) {
            return OutboxEnqueueReceipt(
              commandId: cmd.commandId,
              dependsOnCommandId:
                  existingRow['depends_on_command_id'] as String?,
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
          assertStillValid();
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
          assertStillValid();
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

        // Must check BEFORE transaction commit so an invalidated/superseded
        // write rolls back rather than committing against a wiped database.
        assertStillValid();

        return OutboxEnqueueReceipt(
          commandId: cmd.commandId,
          dependsOnCommandId: resolvedDependsOn,
          canonicalPayloadSha256: payloadDigest,
          idempotentReplay: false,
        );
      });
      assertStillValid();
      return receipt;
    });
  }

  Future<List<QueuedOutboxEntry>> listPendingOutbox({
    required String ownerScopeId,
  }) async {
    if (ownerScopeId.trim().isEmpty) {
      throw OutboxDependencyException('ownerScopeId must not be empty');
    }
    return _runScopedOperation((db, assertStillValid) async {
      final rows = await db.rawQuery(
        'SELECT seq_no, command_id, owner_scope_id, depends_on_command_id, '
        'command_type, canonical_payload_json, canonical_payload_sha256, '
        'amount_minor_str, status '
        'FROM pending_outbox WHERE owner_scope_id = ? ORDER BY seq_no ASC',
        <Object?>[ownerScopeId],
      );
      assertStillValid();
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
    });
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
    final ts = (updatedAtUtc ?? DateTime.now().toUtc()).toIso8601String();
    await _runScopedOperation((db, assertStillValid) async {
      await db.transaction((txn) async {
        assertStillValid();
        await txn.rawInsert(
          'INSERT INTO replica_meta (owner_scope_id, ledger_version, feed_sequence, updated_at_utc) '
          'VALUES (?, ?, ?, ?) '
          'ON CONFLICT(owner_scope_id) DO UPDATE SET '
          'ledger_version = excluded.ledger_version, '
          'feed_sequence = excluded.feed_sequence, '
          'updated_at_utc = excluded.updated_at_utc',
          <Object?>[ownerScopeId, ledgerVersion, feedSequence, ts],
        );
        assertStillValid();
      });
      assertStillValid();
    });
  }

  Future<ReplicaMetaState?> readReplicaMeta({
    required String ownerScopeId,
  }) async {
    if (ownerScopeId.trim().isEmpty) {
      throw OutboxDependencyException('ownerScopeId must not be empty');
    }
    return _runScopedOperation((db, assertStillValid) async {
      final rows = await db.rawQuery(
        'SELECT owner_scope_id, ledger_version, feed_sequence, updated_at_utc '
        'FROM replica_meta WHERE owner_scope_id = ?',
        <Object?>[ownerScopeId],
      );
      assertStillValid();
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
    });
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

  Future<void> invalidateAndCloseForWipe() async {
    _closingForWipe = true;
    _permanentlyInvalidated = true;
    _lifecycleEpoch += 1;
    await _lifecycleLock.synchronized(() async {
      final pathState = _canonicalDbPath == ':memory:'
          ? null
          : ReplicaPathCoordinator._pathStates[_canonicalDbPath];
      pathState?.liveStores.remove(this);
      final db = _db;
      _db = null;
      _cipherVersion = null;
      _activeKeyHex = null;
      await db?.close();
    });
  }

  Future<void> close() async {
    _lifecycleEpoch += 1;
    await _lifecycleLock.synchronized(() async {
      final pathState = _canonicalDbPath == ':memory:'
          ? null
          : ReplicaPathCoordinator._pathStates[_canonicalDbPath];
      pathState?.liveStores.remove(this);
      final db = _db;
      _db = null;
      _cipherVersion = null;
      _activeKeyHex = null;
      await db?.close();
    });
  }
}
