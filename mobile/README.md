# fsr_mobile (`W1-02` Foundation)

Non-authoritative Flutter mobile foundation for Financial Survival RPG (`D18 A`, `D21 A`, `ADR-0009`, `ADR-0010`).

- **Encrypted local store:** `sqflite_sqlcipher: 3.4.1` (`net.zetetic:sqlcipher-android:4.10.0@aar`) with strict 256-bit key validation and zero plaintext fallback.
- **Device-bound key storage:** `flutter_secure_storage: 11.2.0` (`resetOnError: false`, `migrateWithBackup: false`, `KeychainAccessibility.first_unlock_this_device`, `synchronizable: false`, Android `allowBackup="false"` + `data_extraction_rules.xml`).
- **Verification commands:**
  - `flutter pub get --enforce-lockfile`
  - `flutter analyze`
  - `flutter test -r expanded`
  - `flutter build apk --debug`
  - `cd android && ./gradlew assembleDebugAndroidTest`
- **Physical device gate (`B03b` / `ENV-DEVICE-01`):** On-device execution of `SqlCipherKeystoreProofTest` requires an attached Android `API 26+` (`>=3 GB RAM`) device or KVM emulator (`connectedDebugAndroidTest`).
