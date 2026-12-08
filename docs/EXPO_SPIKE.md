# Expo feasibility spike — evidence and handoff

**HISTORICAL / SUPERSEDED DIRECTION.** D18/D24.2 select Flutter; D21 selects server authority. Do not resume Expo spike. Retain past evidence; see [WP0](wp0/README.md).

Base: 03d029b6fcc07a35acfad054e7bc606a3d65fd64. Owner approved feasibility work, not unconditional migration. PR #4 Flutter remains draft; do not develop parallel product engines or merge either candidate until the decision.

## Executed locally 2026-12-02
- Node v22.16.0, SQLite 3.49.1, experimental node:sqlite and TS stripping.
- In spikes/expo-native: node --experimental-strip-types --test ledger.test.mjs. Red failed because ledger.ts did not exist. After implementation: 2/2 tests passed.
- tsc --strict --noEmit --target ES2022 ledger.ts passed.
- Two tested blob hashes: ledger.ts fc8351f22a09cc04af9c306559cc92f366923857; ledger.test.mjs ca61826a031aea08bc9727f9f30fc31089c5e744.
- Scope-local unique keys, immutable paired probe entries, invalid amount rejection and rollback. This is NOT the production ledger, full idempotency, or parity suite.
- GitHub and npm registry DNS fail in local container; adb and Android SDK not established. No package install, Expo typecheck, native build or device run occurred. Existing Python 29-test evidence is historical; no Python changes.
- HRIS main CI actually uses ubuntu-latest, not proof of an InstaBox runner. Runner list unavailable through connector. Confirm actual runner label, capacity and cost before running.

## Gate matrix
| ID | Evidence needed | State |
|---|---|---|
| S0 | Node/TypeScript/SQLite minimal probe | PASS locally |
| S1 | Audit package sources, resolve exact Expo SDK 58 dependencies, lockfile, full tsc, expo install --check | Pending registry |
| S2 | Linux Android compile, APK installation with embedded bundle offline | Pending runner |
| S3 | Native SQLite atomic rollback, scope, immutability; full production parity later | Source candidate; untested |
| S4 | Camera capture/cancel/deny, receipt OCR offline, temp cleanup | Pending device/native OCR |
| S5 | Android notification listener permission/deny/revoke, restricted content, background lifecycle and dedup | Pending Kotlin prototype/device |
| S6 | iOS compile, Shortcuts/App Intents handoff and fallback | Pending macOS/device |
| S7 | SQLCipher wrong key/reopen, SecureStore and biometric recovery | Pending native security probe/device |
| S8 | Permission minimization, offline fallback, review and owner ADR decision | Pending |

Use synthetic fixtures only. The app is a disposable diagnostic, not a product. Native source has not been typechecked or executed. Do not accept ADRs based on the headless test. Next slice S1, then S2/S3; do not build notification collection until permission and privacy design reviewed. No CI trigger or paid service enabled.
