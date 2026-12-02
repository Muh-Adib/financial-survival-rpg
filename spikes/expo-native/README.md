# Disposable Expo native capability probe

Synthetic-only diagnostic; not a wallet, not production. Read docs/EXPO_SPIKE.md and proposed ADRs. No auto-permission requests, no notification listener yet, no OCR, no production encryption. Camera permission and biometric prompt are explicit actions; no image capture or storage in this slice. SQLite probe creates a new disposable file and deletes it on completion. SQLCipher build configuration is a prerequisite only, not encryption validation.

## Headless (no npm install)
node --experimental-strip-types --test ledger.test.mjs
tsc --strict --noEmit --target ES2022 ledger.ts

## Networked Linux / verified InstaBox
1. Confirm runner label, Node >=22.13, Java/Android SDK compatibility, disk/RAM and cost. No cloud EAS.
2. Review proposed dependency versions and licenses against official SDK 58 documentation. Generate and inspect package-lock.json with npm install --package-lock-only --ignore-scripts; audit packages and install hooks before npm ci. Commit lockfile in this branch after review. No guessed lockfile.
3. Run npm ci, npm run typecheck, npm run test:headless and npx expo install --check. Resolve compatibility on the branch; record exact versions.
4. npx expo prebuild --platform android; cd android; ./gradlew assembleRelease. For synthetic internal testing only, use the template debug signing if available; inspect signing and verify embedded JS bundle (no Metro requirement). Do not use production signing keys. Record APK hash and test on device in airplane mode.
5. iOS: compatible macOS/Xcode runner; prebuild, compile and sign for test device with authorized credentials only.
6. Record device/OS, commit, commands and actual outcomes in docs/EXPO_SPIKE.md; do not mark any device check passed without running it.

No GitHub Actions workflow activated in this PR. CI can be configured after the actual runner is verified and dependency lock is reviewed.
