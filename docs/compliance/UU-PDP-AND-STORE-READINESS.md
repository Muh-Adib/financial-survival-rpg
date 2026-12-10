# UU PDP, Privacy & App Store Compliance Readiness (`W9-00`)

- **Regulatory Basis:** Indonesia UU No. 27 Tahun 2022 (UU PDP), Google Play Data Safety, Apple App Store Review Guideline 4.8.
- **Decisions Locked:** `D22 C`, `D23 C`, `OD-07a`, `OD-08a`, `OD-08c`.

## 1. Data Minimization & Server Visibility (`D22 C` / `ADR-0010`)
- Server stores only structured accounting postings, scope allocations, cycle snapshots, sync feed metadata, and hashed/sanitized security audit logs (`FORCE ROW LEVEL SECURITY`).
- **Explicitly Client-Local Encrypted Only (SQLCipher `ThisDeviceOnly`):** Personal journal notes, raw OCR receipt text, unfiltered device notifications, and the **Life Knowledge Profile (LKP)** never leave the device unless exported manually by the user.

## 2. UU PDP Erasure & Off-Host Encrypted Backup Disclosure (`OD-08c`)
1. Verified user deletion request requires fresh **step-up authentication**.
2. Active PostgreSQL owner scope data is **hard-deleted / crypto-shredded immediately** (`pg_store::erase_scope_uu_pdp`).
3. Off-host encrypted WAL/snapshot archives rotate strictly within **`<= 30 days`**, disclosed clearly to the user in app settings prior to deletion confirmation.

## 3. Store Readiness (`OD-07a` / `FND-14`)
- **Android P0 (`API 26+`):** Data Safety declaration covers Account Auth ID, User-entered financial entries (encrypted in transit via TLS, encrypted at rest via PG/disk + client SQLCipher `ThisDeviceOnly`), zero third-party ad SDKs, zero biometric/financial data selling, zero background SMS scraping at P0.
- **iOS Condition (`Apple Guideline 4.8`):** Because OIDC third-party login (`Google`) is supported, `AuthProvider::AppleOidc` is wired structurally in `backend/src/auth_sync.rs` and enabled unconditionally before any iOS App Store submission.
