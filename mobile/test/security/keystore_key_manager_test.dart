import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsr_mobile/security/keystore_key_manager.dart';

class _InMemorySecureStoragePort implements SecureKeyValuePort {
  final Map<String, String> values = <String, String>{};
  bool throwOnRead = false;
  bool throwOnWrite = false;
  int deleteCalls = 0;

  @override
  Future<String?> read({required String key}) async {
    if (throwOnRead) {
      throw StateError('Simulated Android Keystore decryption failure');
    }
    return values[key];
  }

  @override
  Future<void> write({required String key, required String value}) async {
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
  });
}
