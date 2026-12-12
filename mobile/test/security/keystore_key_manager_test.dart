import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';

class _InMemorySecureStoragePort implements SecureKeyValuePort {
  final Map<String, String> values = <String, String>{};
  bool throwOnRead = false;
  bool throwOnWrite = false;
  int readCalls = 0;
  int writeCalls = 0;
  int deleteCalls = 0;
  Future<void> Function(int callIndex)? onReadHook;
  Future<void> Function(int callIndex)? onWriteHook;

  @override
  Future<String?> read({required String key}) async {
    readCalls += 1;
    final hook = onReadHook;
    if (hook != null) {
      await hook(readCalls);
    }
    if (throwOnRead) {
      throw StateError('Simulated Android Keystore decryption failure');
    }
    return values[key];
  }

  @override
  Future<void> write({required String key, required String value}) async {
    writeCalls += 1;
    final hook = onWriteHook;
    if (hook != null) {
      await hook(writeCalls);
    }
    if (throwOnWrite) {
      throw StateError('Simulated Android Keystore write failure');
    }
    values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    deleteCalls += 1;
    values.remove(key);
  }
}

void main() {
  group('KeystoreKeyManager (W1-02 / ADR-0010 ThisDeviceOnly)', () {
    test(
      'enforces fail-closed AndroidOptions and non-sync iOS ThisDeviceOnly',
      () {
        const androidOpts = KeystoreKeyManager.androidOptions;
        final androidMap = androidOpts.toMap();
        expect(androidMap['resetOnError'], equals('false'));
        expect(androidMap['migrateWithBackup'], equals('false'));
        expect(
          androidMap['keyCipherAlgorithm'],
          equals('RSA_ECB_OAEPwithSHA_256andMGF1Padding'),
        );
        expect(
          androidMap['storageCipherAlgorithm'],
          equals('AES_GCM_NoPadding'),
        );

        const iosOpts = KeystoreKeyManager.iosOptions;
        final iosMap = iosOpts.toMap();
        expect(iosMap['synchronizable'], equals('false'));
        expect(
          iosOpts.accessibility,
          equals(KeychainAccessibility.first_unlock_this_device),
        );
      },
    );

    test(
      'generates 256-bit CSPRNG 64-hex key on clean install and reuses it',
      () async {
        final port = _InMemorySecureStoragePort();
        var dbExists = false;
        final manager = KeystoreKeyManager(
          storage: port,
          databaseFileExists: () async => dbExists,
          deleteDatabaseFiles: () async {
            dbExists = false;
          },
        );

        final firstKey = await manager.obtainOrProvisionDbKey();
        expect(KeystoreKeyManager.isValidDbKeyHex(firstKey), isTrue);
        expect(firstKey.length, equals(64));

        // Re-reading returns the exact persisted key.
        dbExists = true;
        final secondKey = await manager.obtainOrProvisionDbKey();
        expect(secondKey, equals(firstKey));

        // Distinct provisioned keys have high entropy and do not collide.
        final otherPort = _InMemorySecureStoragePort();
        final otherManager = KeystoreKeyManager(
          storage: otherPort,
          databaseFileExists: () async => false,
          deleteDatabaseFiles: () async {},
        );
        final thirdKey = await otherManager.obtainOrProvisionDbKey();
        expect(thirdKey, isNot(equals(firstKey)));
      },
    );

    test(
      'fails closed when DB exists on disk but key is missing (key-loss)',
      () async {
        final port = _InMemorySecureStoragePort();
        var dbDeleted = false;
        final manager = KeystoreKeyManager(
          storage: port,
          databaseFileExists: () async => true,
          deleteDatabaseFiles: () async {
            dbDeleted = true;
          },
        );

        await expectLater(
          manager.obtainOrProvisionDbKey(),
          throwsA(isA<KeyCorruptOrLostException>()),
        );
        expect(dbDeleted, isFalse);
        expect(port.values, isEmpty);
      },
    );

    test(
      'fails closed on Keystore read exception without resetting key',
      () async {
        final port = _InMemorySecureStoragePort()
          ..values[KeystoreKeyManager.dbKeyStorageKey] = 'a' * 64
          ..throwOnRead = true;
        var dbDeleted = false;
        final manager = KeystoreKeyManager(
          storage: port,
          databaseFileExists: () async => true,
          deleteDatabaseFiles: () async {
            dbDeleted = true;
          },
        );

        await expectLater(
          manager.obtainOrProvisionDbKey(),
          throwsA(isA<KeystoreAccessException>()),
        );
        expect(dbDeleted, isFalse);
        expect(port.deleteCalls, equals(0));
      },
    );

    test(
      'rejects invalid or all-zero key material retrieved from storage',
      () async {
        final port = _InMemorySecureStoragePort()
          ..values[KeystoreKeyManager.dbKeyStorageKey] = '0' * 64;
        final manager = KeystoreKeyManager(
          storage: port,
          databaseFileExists: () async => true,
          deleteDatabaseFiles: () async {},
        );

        await expectLater(
          manager.obtainOrProvisionDbKey(),
          throwsA(isA<InvalidKeyMaterialException>()),
        );
        expect(KeystoreKeyManager.isValidDbKeyHex(''), isFalse);
        expect(KeystoreKeyManager.isValidDbKeyHex('abc'), isFalse);
        expect(KeystoreKeyManager.isValidDbKeyHex('z' * 64), isFalse);
        expect(KeystoreKeyManager.isValidDbKeyHex('0' * 64), isFalse);
      },
    );

    test(
      'confirmWipeAndRebootstrap requires explicit consent before wiping',
      () async {
        final port = _InMemorySecureStoragePort()
          ..values[KeystoreKeyManager.dbKeyStorageKey] = 'b' * 64;
        var dbExists = true;
        final manager = KeystoreKeyManager(
          storage: port,
          databaseFileExists: () async => dbExists,
          deleteDatabaseFiles: () async {
            dbExists = false;
          },
        );

        await expectLater(
          manager.confirmWipeAndRebootstrap(explicitUserConfirmed: false),
          throwsA(isA<ExplicitConsentRequiredException>()),
        );
        expect(dbExists, isTrue);
        expect(
          port.values[KeystoreKeyManager.dbKeyStorageKey],
          equals('b' * 64),
        );

        final freshKey = await manager.confirmWipeAndRebootstrap(
          explicitUserConfirmed: true,
        );
        expect(dbExists, isFalse);
        expect(KeystoreKeyManager.isValidDbKeyHex(freshKey), isTrue);
        expect(freshKey, isNot(equals('b' * 64)));
      },
    );

    test('serializes concurrent obtainOrProvisionDbKey across shared identity with barrier', () async {
      final firstReadEntered = Completer<void>();
      final releaseFirstRead = Completer<void>();
      final port = _InMemorySecureStoragePort()
        ..onReadHook = (callIndex) async {
          if (callIndex == 1) {
            firstReadEntered.complete();
            await releaseFirstRead.future;
          }
        };
      var dbExists = false;
      final managerA = KeystoreKeyManager(
        storage: port,
        databaseFileExists: () async => dbExists,
        deleteDatabaseFiles: () async {
          dbExists = false;
        },
      );
      final managerB = KeystoreKeyManager(
        storage: port,
        databaseFileExists: () async => dbExists,
        deleteDatabaseFiles: () async {
          dbExists = false;
        },
      );

      final futureA = managerA.obtainOrProvisionDbKey();
      await firstReadEntered.future;
      final futureB = managerB.obtainOrProvisionDbKey();
      await Future<void>.delayed(Duration.zero);

      // Second caller must wait behind the serialized identity lock.
      expect(port.readCalls, equals(1));
      expect(port.writeCalls, equals(0));

      releaseFirstRead.complete();
      final results = await Future.wait<String>(<Future<String>>[
        futureA,
        futureB,
      ]);

      expect(results[0], equals(results[1]));
      expect(port.writeCalls, equals(1));
      expect(
        port.values[KeystoreKeyManager.dbKeyStorageKey],
        equals(results[0]),
      );
    });

    test('serializes obtainOrProvisionDbKey behind in-flight confirmWipeAndRebootstrap barrier', () async {
      final deleteEntered = Completer<void>();
      final releaseDelete = Completer<void>();
      final port = _InMemorySecureStoragePort()
        ..values[KeystoreKeyManager.dbKeyStorageKey] = 'c' * 64;
      var dbExists = true;
      final manager = KeystoreKeyManager(
        storage: port,
        databaseFileExists: () async => dbExists,
        deleteDatabaseFiles: () async {
          dbExists = false;
          deleteEntered.complete();
          await releaseDelete.future;
        },
      );

      final wipeFuture = manager.confirmWipeAndRebootstrap(
        explicitUserConfirmed: true,
      );
      await deleteEntered.future;
      final readFuture = manager.obtainOrProvisionDbKey();
      await Future<void>.delayed(Duration.zero);

      expect(port.readCalls, equals(0));
      releaseDelete.complete();

      final freshKey = await wipeFuture;
      final observedKey = await readFuture;
      expect(observedKey, equals(freshKey));
      expect(freshKey, isNot(equals('c' * 64)));
      expect(port.writeCalls, equals(1));
    });

    test('rejects conflicting slot/identity bindings before any keystore read, write, or delete', () async {
      final firstReadEntered = Completer<void>();
      final releaseFirstRead = Completer<void>();
      final port = _InMemorySecureStoragePort()
        ..onReadHook = (callIndex) async {
          if (callIndex == 1) {
            firstReadEntered.complete();
            await releaseFirstRead.future;
          }
        };
      var dbAExists = false;
      var dbBExists = false;
      var dbBDeleted = false;

      final managerA = KeystoreKeyManager(
        storage: port,
        databaseFileExists: () async => dbAExists,
        deleteDatabaseFiles: () async {
          dbAExists = false;
        },
        keyStorageKey: 'slot_shared',
        lockIdentity: 'db:/tmp/a.db',
      );
      final managerBDiffPath = KeystoreKeyManager(
        storage: port,
        databaseFileExists: () async => dbBExists,
        deleteDatabaseFiles: () async {
          dbBDeleted = true;
          dbBExists = false;
        },
        keyStorageKey: 'slot_shared',
        lockIdentity: 'db:/tmp/b.db',
      );
      final managerADiffSlot = KeystoreKeyManager(
        storage: port,
        databaseFileExists: () async => dbAExists,
        deleteDatabaseFiles: () async {
          dbAExists = false;
        },
        keyStorageKey: 'slot_other',
        lockIdentity: 'db:/tmp/a.db',
      );

      final futureA = managerA.obtainOrProvisionDbKey();
      await firstReadEntered.future;

      await expectLater(
        managerBDiffPath.obtainOrProvisionDbKey(),
        throwsA(isA<StorageBindingConflictException>()),
      );
      await expectLater(
        managerBDiffPath.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
        throwsA(isA<StorageBindingConflictException>()),
      );
      await expectLater(
        managerADiffSlot.obtainOrProvisionDbKey(),
        throwsA(isA<StorageBindingConflictException>()),
      );
      expect(port.readCalls, equals(1));
      expect(port.writeCalls, equals(0));
      expect(port.deleteCalls, equals(0));
      expect(dbBDeleted, isFalse);

      releaseFirstRead.complete();
      final keyA = await futureA;
      dbAExists = true;
      expect(KeystoreKeyManager.isValidDbKeyHex(keyA), isTrue);

      // Conflicts remain rejected once slot_shared and db:/tmp/a.db are established.
      await expectLater(
        managerBDiffPath.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
        throwsA(isA<StorageBindingConflictException>()),
      );
      await expectLater(
        managerADiffSlot.confirmWipeAndRebootstrap(explicitUserConfirmed: true),
        throwsA(isA<StorageBindingConflictException>()),
      );
      expect(port.values['slot_shared'], equals(keyA));
      expect(port.values.containsKey('slot_other'), isFalse);
      expect(dbAExists, isTrue);
    });
  });
}
