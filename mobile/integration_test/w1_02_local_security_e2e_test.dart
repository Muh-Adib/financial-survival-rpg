import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsr_mobile/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fsr_mobile/security/encrypted_replica_store.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';
import 'package:fsr_mobile/security/local_encrypted_foundation_service.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class _InMemoryKeyOverridePort implements SecureKeyValuePort {
  _InMemoryKeyOverridePort(this._key);
  String? _key;

  @override
  Future<void> delete({required String key}) async {
    _key = null;
  }

  @override
  Future<String?> read({required String key}) async => _key;

  @override
  Future<void> write({required String key, required String value}) async {
    _key = value;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const e2eKeyStorageKey = 'fsr_w1_02_e2e_db_key_v1';
  const e2eDbFileName = 'fsr_w1_02_e2e_replica.db';
  const wrongKey =
      'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

  const realSecureStorage = FlutterSecureStorage(
    aOptions: KeystoreKeyManager.androidOptions,
    iOptions: KeystoreKeyManager.iosOptions,
  );

  Future<String> resolveDbPath(String fileName) async {
    final supportDir = await getApplicationSupportDirectory();
    return p.join(supportDir.path, fileName);
  }

  Future<void> cleanupArtifacts(String dbPath, String storageKey) async {
    await realSecureStorage.delete(key: storageKey);
    for (final suffix in const <String>['', '-journal', '-wal', '-shm']) {
      final f = File('$dbPath$suffix');
      if (await f.exists()) {
        await f.delete();
      }
    }
  }

  group('W1-02 Real App-Path SQLCipher & Keystore E2E (B03b)', () {
    testWidgets(
      'provisions key via FlutterSecureStorage, persists drafts across restart, preserves DB on wrong/missing key, and gates wipe on explicit consent',
      (WidgetTester tester) async {
        final dbPath = await resolveDbPath(e2eDbFileName);
        final corruptPath = await resolveDbPath('fsr_w1_02_e2e_corrupt.db');
        final plaintextPath = await resolveDbPath('fsr_w1_02_e2e_plain.db');
        await cleanupArtifacts(dbPath, e2eKeyStorageKey);
        await cleanupArtifacts(corruptPath, 'unused_corrupt_key');
        await cleanupArtifacts(plaintextPath, 'unused_plain_key');

        try {
          // 1. Clean install provisioning via real FlutterSecureStorage + real SqfliteSqlCipherDriver.
          final service1 = LocalEncryptedFoundationService(
            dbPath: dbPath,
            keyStorageKey: e2eKeyStorageKey,
          );
          final boot1 = await service1.initialize();
          expect(boot1.encryptedReplicaReady, isTrue);
          expect(boot1.keyLossDetected, isFalse);
          expect(boot1.cipherVersion.trim(), isNotEmpty);

          final provisionedKey = await realSecureStorage.read(
            key: e2eKeyStorageKey,
          );
          expect(KeystoreKeyManager.isValidDbKeyHex(provisionedKey), isTrue);

          await service1.store!.enqueueOfflineDraft(
            OfflineDraftCommand(
              commandId: 'cmd-e2e-01',
              ownerScopeId: 'scope-e2e',
              commandType: 'RECORD_EXPENSE',
              canonicalPayloadJson: '{"amount":"9007199254740993"}',
              amountMinorStr: '9007199254740993',
              baseScopeVersion: 1,
            ),
          );
          final secondReceipt = await service1.store!.enqueueOfflineDraft(
            OfflineDraftCommand(
              commandId: 'cmd-e2e-02',
              ownerScopeId: 'scope-e2e',
              commandType: 'RECORD_EXPENSE',
              canonicalPayloadJson: '{"amount":"50000"}',
              amountMinorStr: '50000',
              baseScopeVersion: 1,
            ),
          );
          expect(secondReceipt.dependsOnCommandId, equals('cmd-e2e-01'));
          await service1.dispose();

          // Verify ciphertext on disk has no plaintext SQLite header and no plaintext draft values.
          final dbBytes = await File(dbPath).readAsBytes();
          expect(dbBytes.length, greaterThanOrEqualTo(4096));
          final asciiHeader = String.fromCharCodes(dbBytes.take(15));
          expect(asciiHeader, isNot(startsWith('SQLite format 3')));
          final rawLatin1 = String.fromCharCodes(dbBytes);
          expect(rawLatin1, isNot(contains('cmd-e2e-01')));
          expect(rawLatin1, isNot(contains('9007199254740993')));

          // 2. Restart recovery using real keystore & SQLCipher plugin.
          final service2 = LocalEncryptedFoundationService(
            dbPath: dbPath,
            keyStorageKey: e2eKeyStorageKey,
          );
          final boot2 = await service2.initialize();
          expect(boot2.encryptedReplicaReady, isTrue);
          expect(
            await realSecureStorage.read(key: e2eKeyStorageKey),
            equals(provisionedKey),
          );
          final recoveredDrafts = await service2.store!.listPendingOutbox(
            ownerScopeId: 'scope-e2e',
          );
          expect(
            recoveredDrafts.map((e) => e.commandId),
            equals(<String>['cmd-e2e-01', 'cmd-e2e-02']),
          );
          expect(recoveredDrafts[0].amountMinorStr, equals('9007199254740993'));
          await service2.dispose();

          // 3. Wrong key via actual SqfliteSqlCipherDriver MUST fail closed AND preserve DB bytes on disk!
          final bytesBeforeWrongKey = await File(dbPath).readAsBytes();
          final wrongKeyService = LocalEncryptedFoundationService(
            dbPath: dbPath,
            storagePort: _InMemoryKeyOverridePort(wrongKey),
            keyStorageKey: e2eKeyStorageKey,
          );
          final wrongKeyOutcome = await wrongKeyService.initialize();
          expect(wrongKeyOutcome.encryptedReplicaReady, isFalse);
          expect(wrongKeyOutcome.keyLossDetected, isTrue);
          expect(wrongKeyOutcome.cipherVersion, equals('locked_wrong_key'));
          expect(File(dbPath).existsSync(), isTrue);
          expect(await File(dbPath).readAsBytes(), equals(bytesBeforeWrongKey));
          await wrongKeyService.dispose();

          // 4. Plaintext SQLite & corrupt files fail closed with zero plaintext fallback.
          await File(plaintextPath)
              .writeAsString('SQLite format 3\x00${'p' * 4096}');
          final plainStore = EncryptedReplicaStore(dbPath: plaintextPath);
          await expectLater(
            plainStore.open(encryptionKeyHex: provisionedKey!),
            throwsA(isA<WrongKeyOrCorruptDatabaseException>()),
          );
          expect(File(plaintextPath).existsSync(), isTrue);

          await File(corruptPath).writeAsBytes(List<int>.filled(4096, 0x5A));
          final corruptStore = EncryptedReplicaStore(dbPath: corruptPath);
          await expectLater(
            corruptStore.open(encryptionKeyHex: provisionedKey),
            throwsA(isA<WrongKeyOrCorruptDatabaseException>()),
          );
          expect(File(corruptPath).existsSync(), isTrue);

          // 5. Missing key fails closed, rejects unconfirmed wipe, preserves DB & outbox, then wipes on consent.
          await realSecureStorage.delete(key: e2eKeyStorageKey);
          final missingKeyService = LocalEncryptedFoundationService(
            dbPath: dbPath,
            keyStorageKey: e2eKeyStorageKey,
          );
          final lockedMissing = await missingKeyService.initialize();
          expect(lockedMissing.encryptedReplicaReady, isFalse);
          expect(lockedMissing.keyLossDetected, isTrue);
          expect(lockedMissing.cipherVersion, equals('locked_key_missing'));

          await expectLater(
            missingKeyService.confirmWipeAndRebootstrap(
              explicitUserConfirmed: false,
            ),
            throwsA(isA<ExplicitConsentRequiredException>()),
          );
          expect(File(dbPath).existsSync(), isTrue);

          // Render honest key-loss shell UI at 200% scale cleanly.
          await tester.pumpWidget(
            MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 640),
                textScaler: TextScaler.linear(2.0),
              ),
              child: FsrFoundationApp(
                initialState: FoundationShellState(
                  keystoreMode: 'ThisDeviceOnly (resetOnError=false)',
                  sqlCipherVersion: lockedMissing.cipherVersion,
                  encryptedReplicaReady: lockedMissing.encryptedReplicaReady,
                  pendingOutboxCount: 0,
                  keyLossDetected: lockedMissing.keyLossDetected,
                  deviceExecutionBlocked: false,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            find.byKey(const Key('confirm_wipe_rebootstrap_button')),
            findsOneWidget,
          );

          // Confirm drafts are still intact when original key is present before wiping.
          await realSecureStorage.write(
            key: e2eKeyStorageKey,
            value: provisionedKey,
          );
          final verifyPreserved = await missingKeyService.initialize();
          expect(verifyPreserved.encryptedReplicaReady, isTrue);
          expect(
            (await missingKeyService.store!.listPendingOutbox(
              ownerScopeId: 'scope-e2e',
            )).length,
            equals(2),
          );

          // Explicit consent wipe provisions fresh distinct key and clears unreadable drafts.
          final rebooted = await missingKeyService.confirmWipeAndRebootstrap(
            explicitUserConfirmed: true,
          );
          expect(rebooted.encryptedReplicaReady, isTrue);
          expect(rebooted.keyLossDetected, isFalse);
          final freshKey = await realSecureStorage.read(key: e2eKeyStorageKey);
          expect(KeystoreKeyManager.isValidDbKeyHex(freshKey), isTrue);
          expect(freshKey, isNot(equals(provisionedKey)));
          expect(
            await missingKeyService.store!.listPendingOutbox(
              ownerScopeId: 'scope-e2e',
            ),
            isEmpty,
          );
          await missingKeyService.dispose();

          // 6. Concurrent first-open calls via real plugins converge on one persisted key.
          final concurrentPath = await resolveDbPath('fsr_w1_02_concurrent.db');
          const concurrentKey = 'fsr_w1_02_concurrent_key_v1';
          await cleanupArtifacts(concurrentPath, concurrentKey);
          final concurrentService = LocalEncryptedFoundationService(
            dbPath: concurrentPath,
            keyStorageKey: concurrentKey,
          );
          final concurrentOutcomes = await Future.wait<LocalBootstrapOutcome>(
            <Future<LocalBootstrapOutcome>>[
              concurrentService.initialize(),
              concurrentService.initialize(),
            ],
          );
          expect(
            concurrentOutcomes.every((o) => o.encryptedReplicaReady),
            isTrue,
          );
          final convergedKey = await realSecureStorage.read(key: concurrentKey);
          expect(KeystoreKeyManager.isValidDbKeyHex(convergedKey), isTrue);
          await concurrentService.dispose();
          await cleanupArtifacts(concurrentPath, concurrentKey);

          // 7. Two live services on real SQLCipher + FlutterSecureStorage: binding conflicts
          //    reject before mutation, and consented wipe invalidates/closes all live handles.
          final liveDbPath = await resolveDbPath('fsr_w1_02_live_ownership.db');
          final otherLiveDbPath = await resolveDbPath(
            'fsr_w1_02_live_ownership_other.db',
          );
          const liveKey = 'fsr_w1_02_live_ownership_key_v1';
          const altLiveKey = 'fsr_w1_02_live_ownership_alt_key_v1';
          await cleanupArtifacts(liveDbPath, liveKey);
          await cleanupArtifacts(otherLiveDbPath, altLiveKey);

          final liveService1 = LocalEncryptedFoundationService(
            dbPath: liveDbPath,
            keyStorageKey: liveKey,
          );
          final liveService2 = LocalEncryptedFoundationService(
            dbPath: liveDbPath,
            keyStorageKey: liveKey,
          );
          try {
            final liveBoot1 = await liveService1.initialize();
            final liveBoot2 = await liveService2.initialize();
            expect(liveBoot1.encryptedReplicaReady, isTrue);
            expect(liveBoot2.encryptedReplicaReady, isTrue);

            await liveService1.store!.enqueueOfflineDraft(
              OfflineDraftCommand(
                commandId: 'cmd-live-e2e-01',
                ownerScopeId: 'scope-live-e2e',
                commandType: 'RECORD_EXPENSE',
                canonicalPayloadJson: '{"amount":"15000"}',
                amountMinorStr: '15000',
                baseScopeVersion: 1,
              ),
            );
            expect(
              (await liveService2.store!.listPendingOutbox(
                ownerScopeId: 'scope-live-e2e',
              )).map((e) => e.commandId),
              equals(<String>['cmd-live-e2e-01']),
            );

            // Reject same slot on a different DB path and same DB path on a different slot.
            final diffPathSvc = LocalEncryptedFoundationService(
              dbPath: otherLiveDbPath,
              keyStorageKey: liveKey,
            );
            final diffSlotSvc = LocalEncryptedFoundationService(
              dbPath: liveDbPath,
              keyStorageKey: altLiveKey,
            );
            await expectLater(
              diffPathSvc.initialize(),
              throwsA(isA<StorageBindingConflictException>()),
            );
            await expectLater(
              diffSlotSvc.confirmWipeAndRebootstrap(
                explicitUserConfirmed: true,
              ),
              throwsA(isA<StorageBindingConflictException>()),
            );
            expect(File(otherLiveDbPath).existsSync(), isFalse);

            // Unconfirmed wipe preserves liveService2 handle and draft data.
            await expectLater(
              liveService1.confirmWipeAndRebootstrap(
                explicitUserConfirmed: false,
              ),
              throwsA(isA<ExplicitConsentRequiredException>()),
            );
            expect(liveService2.store!.isOpen, isTrue);

            // Consented wipe closes/invalidates liveService2's handle and rotates key.
            final keyBeforeLiveWipe = await realSecureStorage.read(
              key: liveKey,
            );
            final staleStore2 = liveService2.store!;
            final wipeLiveOutcome = await liveService1
                .confirmWipeAndRebootstrap(explicitUserConfirmed: true);
            expect(wipeLiveOutcome.encryptedReplicaReady, isTrue);
            expect(liveService2.store, isNull);
            expect(staleStore2.isOpen, isFalse);
            expect(
              await realSecureStorage.read(key: liveKey),
              isNot(equals(keyBeforeLiveWipe)),
            );
            await expectLater(
              staleStore2.listPendingOutbox(ownerScopeId: 'scope-live-e2e'),
              throwsA(isA<ReplicaHandleInvalidatedException>()),
            );
            await expectLater(
              staleStore2.enqueueOfflineDraft(
                OfflineDraftCommand(
                  commandId: 'cmd-stale-e2e',
                  ownerScopeId: 'scope-live-e2e',
                  commandType: 'RECORD_EXPENSE',
                  canonicalPayloadJson: '{"amount":"500"}',
                  amountMinorStr: '500',
                ),
              ),
              throwsA(isA<ReplicaHandleInvalidatedException>()),
            );
            expect(
              await liveService1.store!.listPendingOutbox(
                ownerScopeId: 'scope-live-e2e',
              ),
              isEmpty,
            );
            await diffPathSvc.dispose();
            await diffSlotSvc.dispose();
          } finally {
            await liveService1.dispose();
            await liveService2.dispose();
            await cleanupArtifacts(liveDbPath, liveKey);
            await cleanupArtifacts(otherLiveDbPath, altLiveKey);
          }
        } finally {
          await cleanupArtifacts(dbPath, e2eKeyStorageKey);
          await cleanupArtifacts(corruptPath, 'unused_corrupt_key');
          await cleanupArtifacts(plaintextPath, 'unused_plain_key');
        }
      },
    );
  });
}
