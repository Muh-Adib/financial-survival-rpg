import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Android & iOS W1-02 Security Configuration Policy', () {
    test('build.gradle.kts sets minSdk >= 26 and androidTest runner', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('minSdk = 26'));
      expect(
        gradle,
        contains(
          'testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"',
        ),
      );
      expect(gradle, contains('net.zetetic:sqlcipher-android:4.10.0@aar'));
    });

    test('AndroidManifest disables backup and binds dataExtractionRules', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:fullBackupContent="false"'));
      expect(
        manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );

      final rules = File(
        'android/app/src/main/res/xml/data_extraction_rules.xml',
      ).readAsStringSync();
      expect(rules, contains('domain="database"'));
      expect(rules, contains('domain="sharedpref"'));
      expect(rules, contains('<cloud-backup>'));
      expect(rules, contains('<device-transfer>'));
    });

    test('pubspec.yaml pins sqflite_sqlcipher, flutter_secure_storage, and integration_test', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('sqflite_sqlcipher: 3.4.1'));
      expect(pubspec, contains('flutter_secure_storage: 11.2.0'));
      expect(pubspec, contains('integration_test:'));

      final lockfile = File('pubspec.lock').readAsStringSync();
      expect(lockfile, contains('sqflite_sqlcipher:'));
      expect(lockfile, contains('flutter_secure_storage:'));
      expect(lockfile, contains('integration_test:'));
      expect(
        File('integration_test/w1_02_local_security_e2e_test.dart')
            .existsSync(),
        isTrue,
      );
    });
  });
}
