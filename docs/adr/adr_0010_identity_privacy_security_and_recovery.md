# ADR-0010: Identity, Privacy-Minimized Server, Encryption, Recovery & UU PDP Compliance

- **Status:** Adopted WP0 Baseline (Owner general GO `#7#issuecomment-7605515228` & Supervisor relay `#7#issuecomment-7607571582`; Subject to `B06` Exact-SHA Clearance)
- **Date:** 2026-12-10
- **Supersedes / Extends:** `ADR-0007` (retains native SQLCipher/fail-closed guarantees while replacing local authority with server authority + mandatory account)
- **Authority Decisions:** `D19`, `D22`, `D23`, `D28`

## Context
Financial records are sensitive personal data in Indonesia (**UU No. 27/2022 — UU PDP**), yet `D21 A` requires the server to read and validate canonical postings (`D22 C`: privacy-minimized server, explicitly NOT zero-knowledge E2EE). On mobile, local cache/outbox encryption (`ADR-0007`), identity verification, token rotation, device loss, and account erasure must fit together without false security promises.

## Decision
1. **Provider-Neutral Identity & Step-Up Auth (`D23 C`):**
   - Stable internal `user_id` and `owner_scope_id` decoupled from email/provider strings.
   - Standards-based OIDC verification (issuer, audience, signature, expiry, nonce, state, PKCE). Primary providers subject to `OD-08a`: Google OIDC + Verified Email OTP/Magic Link (and **mandatory Sign in with Apple** per App Store Guideline 4.8 whenever iOS is enabled).
   - **Never link accounts by email alone:** linking/unlinking requires active proof of control of both identities; disallow removing the last verified recovery method.
   - **Token Hardening:** Short-lived access tokens; rotating refresh tokens with **token-family reuse detection** (replay revokes the entire session family); anti-enumeration rate limiting; step-up re-auth for device revocation, data export, and account deletion.
2. **Privacy-Minimized Server & Local-Default Sensitive Context (`D22 C`):**
   - Server receives only identity/device metadata, canonical postings, accounts/pockets/cycles/commitments/assets/receivables, reward evidence, and audit/consent records.
   - Raw receipt images, raw OCR/notification payloads, freeform personal notes, and Life Knowledge Profile (LKP) remain **local encrypted by default**; external sharing requires explicit scoped opt-in.
   - Logs, crash reports, and analytics redact all amounts, freeform text, tokens, and PII.
3. **On-Device Encrypted Storage & Key-Loss UX (`ADR-0007` + `FND-14`):**
   - Per-DB CSPRNG key stored in Android Keystore / iOS Keychain with **`ThisDeviceOnly` / cloud backup exclusion** (never auto-synced across devices via Android Auto Backup / iCloud Keychain alongside raw DB files).
   - SQLCipher (or verified equivalent) initialized on every connection with **fail-closed** startup (wrong-key/corrupt DB test mandatory in `W1-02`; zero plaintext fallback). Biometric prompt is UI convenience unlock only.
   - **Local Key-Loss / Reinstall Protocol:** Under `D21 A`, if local key is lost/invalidated, UI fails closed, explains transparently that unsynced local drafts/local-only LKP cannot be recovered without a separate user-held encrypted export, obtains explicit confirmation to wipe local unreadable store, and re-bootstraps canonical state from server.
4. **UU PDP Erasure & Backup Retention (`FND-14` / `OD-08c`):**
   - Verified user deletion hard-deletes active PostgreSQL owner data (and/or shreds per-owner application DEK) and documents exact bounded off-host backup expiration window (proposed `<=30 days` per `OD-08c`) transparently prior to confirmation.

## Consequences
- **Positive:** Clear honesty (no false E2EE claim), strong cross-device & UU PDP guarantees, explicit recovery limits, and resilient token/storage posture.
- **Trade-offs / Gates:** Physical device wrong-key failure (`W1-02`), refresh-token replay (`W3-01`), backup restore drill (`W9-01`), and UU PDP privacy/store compliance (`W9-00`) are mandatory release gates.
