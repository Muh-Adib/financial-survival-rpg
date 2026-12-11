# `G0` Reconciliation, Isolated Bug Reproductions & `FSR-Q01`–`FSR-Q06` Remediation Plan

- **Audit Date:** `2026-12-11` (`Asia/Jakarta`)
- **Supervisor Review Reference:** `https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7592569589`
- **WP0 Baseline PR `#6`:** `db3eaf29b169fe85bf25b1827f9508c4157efdad` (UNTOUCHED)
- **Audited Feature Candidate PR `#13`:** `5b6f0c36dfc1ba4ada9ca4eb2b67dfd544292174` (UNTOUCHED; zero app code modified)
- **Current Gate Determination:** **`G0 = REVIEW_ONLY / WITHHOLD ENGINEERING GO`**

---

## 1. Reconciliation of `G0` & PR `#10` Governance Gap

1. **Why `G0` Remains `WITHHOLD`:** Previous engineering work on PR `#10` (`ee5267b7`) and PR `#13` (`5b6f0c36`) treated a conversational user prompt as valid `OD-01`–`OD-10` / `G0` sign-off and embedded an agent-written signoff block in `docs/wp0/OWNER-DECISION-PACKET.md:119-134` while leaving PR `#10`'s own PR description citing `db048b4` / awaiting signoff.
2. **Governance Rule Re-Enforced:** Under `AGENTS.md` and `safe-release`, NO agent-authored commit or conversational summary can self-certify `G0`. Application code remediation (`backend/`, `mobile/`, `prologue/`, binary assets) stays **frozen (`REVIEW_ONLY`)** until:
   - An **Owner-authored GitHub permalink** on Issue `#7` or PR `#10` explicitly confirms `OD-01`–`OD-10` and grants scoped `G0` Engineering GO, AND
   - Independent review (ChatGPT Senior Supervisor) clears the exact WP0 closure SHA.

---

## 2. Isolated Synthetic Reproductions Against Candidate `5b6f0c36` (Read-Only)

Executed against compiled `backend/target/debug/fsr-backend` on ephemeral `127.0.0.1:18089` (and static inspection of `mobile/`) with **zero edits to repository files**:

### `FSR-Q01` (CRITICAL — Authentication, Token Verification & Tenant/MCP Isolation)
- **Code Root Cause:** `backend/src/server.rs:15-33, 61-74, 86-94` constructs hardcoded `TokenClaims { sub: "user_1", owner_scope_id: "scope_1", issuer: "https://auth.fsr.local", exp_unix: 2_000_000_000, scope: "ledger:write", step_up_verified: true }` on `/v1/*` and hardcoded `McpToken { scopes: {"draft:write"}, revoked: false }` on `/mcp/tools/draft_recovery_plan`, reading `X-Token-Audience` directly from an unauthenticated request header (defaulting to `"fsr-mobile-api"`). No cryptographic Bearer JWT verification exists at the HTTP boundary.
- **Observed HTTP Repro #1 (Unauthenticated Read — NO `Authorization` header):**
  - Request: `GET /v1/snapshot` (zero auth headers)
  - Response: **`HTTP 200`** `{"deficitMinor":"0","feedSequence":0,"ledgerVersion":0,"liquidMinor":"0","netWorthComplete":true,"netWorthMinor":"0","ownerScopeId":"scope_demo","unfundedCcMinor":"0"}`
- **Observed HTTP Repro #2 (Unauthenticated MCP Draft Forgery):**
  - Request: `POST /mcp/tools/draft_recovery_plan` with raw header `X-Token-Audience: mcp-gateway` and zero OAuth bearer token/consent
  - Response: **`HTTP 200`** `{"provenance_banner":"Draft dari AI Eksternal [Claude/ChatGPT MCP] — Belum Diverifikasi", ...}`

### `FSR-Q02` (CRITICAL — PostgreSQL 16 Runtime Persistence & Atomic Posting Gap)
- **Code Root Cause:** `backend/src/main.rs:11-19` boots an in-memory `ScopeLedger::new("scope_demo", ...)` wrapped in `Arc<Mutex<ScopeLedger>>`. `backend/src/server.rs:15-76` has **zero** `POST /v1/commands`, `/v1/changes`, `/v1/cycles/close`, or `/v1/account/erase` HTTP routes wired to `PgLedgerStore` / PostgreSQL 16. Real PG16 was exercised inside `cargo test` (`integration_tests.rs`), NOT through the HTTP server runtime.
- **Observed HTTP Repro #3 (Missing Production Command Route):**
  - Request: `POST /v1/commands` (`{"commandType":"EXPENSE","amountMinor":"50000"}`)
  - Response: **`HTTP 404`** `{"code":"NOT_FOUND","message":"unknown route"}`

### `FSR-Q03` (CRITICAL — Flutter Real Backend Integration, SQLCipher & Native Platform Build)
- **Observed Code Reality on `5b6f0c36`:**
  - `mobile/pubspec.yaml:9-15`: Depends **solely on `flutter: sdk: flutter`** — ZERO HTTP/REST client, ZERO native SQLCipher dependency (`sqflite_sqlcipher`/`sqlcipher_flutter_libs`), ZERO platform keystore plugin (`flutter_secure_storage`).
  - `mobile/` directory listing: `[".dart_tool", "analysis_options.yaml", "assets", "build", "lib", "pubspec.lock", "pubspec.yaml", "test"]` — **NO `android/` and NO `ios/` folders exist**, preventing clean-checkout `flutter build apk` / `flutter install`.
  - `mobile/lib/main.dart:5,104,495` & `fsr_mobile_engine.dart:196-205`: Runs an in-memory `FsrAppController`, hardcodes `Sync v12` pill, seeds fake `cmd-101` in memory, and hardcodes `stepUpVerified: true` on single tap for UU PDP account erasure.

### `FSR-Q04` (HIGH — Visual Asset & Living World Craft)
- See detailed pixel-verified findings in [`VISUAL-ASSET-AUDIT.md`](./VISUAL-ASSET-AUDIT.md): all 6 icons share identical rounded-square+circle silhouettes; all 4 state illustrations are border+circle placeholders; avatar layers use plain geometric circles/rectangles and are uncomposited in `Today`; Blender `.blend` only saved Zone 1 while committing `.blend1` backups.

### `FSR-Q05` (HIGH — Audited Skill Enablement & Anti-Slop)
- **Resolved in this Review-Only Branch:** Audited & installed `6` inert `miqdadbadjuber/anti-slop` modules (`aff9f889`) + `riomulyadi/bug-slop` (`34ddabf7`) without executables/MCP launchers, updated `docs/SKILL-REGISTRY.md` (`32` skills total), did not reinstall `obra/superpowers`, rejected `slop-diet` executables/`!` hooks, and documented `generate-icons` as design reference only.

---

## 3. Substantive `D01`–`D60` + 15 Subdecisions Runtime Reality Audit (`FSR-Q06`)

Replaces superficial `VERIFIED_LOCAL` claims from `TRACEABILITY-MATRIX.md` with honest runtime classification across the 75 decision IDs:

| Decision Cluster | Count | Prior Claim (`5b6f0c3`) | Actual Substantive Status on `5b6f0c3` | Concrete Missing End-to-End Link |
|---|---|---|---|---|
| **Product Scope & Economic Rules (`D01`–`D05`, `D11`–`D12`, `D57`–`D60`)** | `11` | `VERIFIED_LOCAL` / `VERIFIED_PRE_G6B` | **`PARTIAL / GOVERNANCE_HOLD`** | `OD-01..10` Owner permalink missing on `#7`; P0/P1/P2 not integrated end-to-end across HTTP+PG+Flutter |
| **Financial Core & Accounting (`D13`–`D15`, `D26`–`D26.4`, `D33`–`D39`, `D44`–`D55`)** | `30` | `VERIFIED_LOCAL` | **`DOMAIN_UNIT_ONLY / UNWIRED_HTTP`** | Rust `ScopeLedger` + PG unit store tested via `cargo test`, but HTTP `POST /v1/commands` returns **`404`** and `main.rs` runs in-memory |
| **Auth, Sync, Privacy & UU PDP (`D19`–`D25`, `D28`, `D56`)** | `10` | `VERIFIED_LOCAL` | **`BROKEN_AT_BOUNDARY` (`Q01`/`Q02`/`Q03`)** | Hardcoded `user_1`/`scope_1` & spoofable `X-Token-Audience`; Flutter has no HTTP client, no real SQLCipher driver, no Android/iOS project |
| **UX, Flutter Client, Prologue & 2.5D Assets (`D06`–`D07.1`, `D10`–`D10.1`, `D18`, `D30`–`D31`)** | `9` | `VERIFIED_LOCAL` | **`PROTOTYPE_UI / PLACEHOLDER_ASSETS`** | Flutter UI uses in-memory controller, fake `Sync v12`, Material `CircleAvatar`, choice-chip zone image, placeholder PNG icons/illustrations (`Q03`/`Q04`) |
| **RPG Progression, Companion, MCP & Exports (`D04`, `D04.1`, `D08`–`D09.1`, `D16`–`D17`, `D27`–`D27.2`, `D29`, `D40`–`D43`)** | `15` | `VERIFIED_LOCAL` | **`DOMAIN_LOGIC_ONLY / UNWIRED_AUTH`** | `/mcp/tools/draft_recovery_plan` accepts unauthenticated forged requests; LKP encryption & real MCP OAuth token verification missing end-to-end |

*(Note: `11 + 30 + 10 + 9 + 15 = 75` distinct decision IDs audited honestly: `0/75` are end-to-end HTTP+PG+Mobile production verified today.)*

---

## 4. Ordered Post-`G0` Remediation Roadmap (Do NOT Execute Before `G0` Pass)

1. **`REM-01` (`FSR-Q01` + `FSR-Q02` Backend Runtime & Auth):** Wire Axum router (`POST /v1/commands`, `GET /v1/changes`, `GET /v1/snapshot`, `POST /v1/cycles/close`, `POST /v1/account/erase`, `POST /mcp/tools/draft_recovery_plan`), real asymmetric JWT/JWKS/OIDC + Email OTP verification, consent-checked RFC 8707 `aud=mcp-gateway` isolation, server-derived `owner_scope_id` with `FORCE RLS`, persistent `PgLedgerStore` transactions (surviving server restart + rollback), and negative auth/404/401/403 HTTP integration tests.
2. **`REM-02` (`FSR-Q03` Flutter Runtime, Native Scaffolding & Encrypted Cache):** Scaffold real `mobile/android/` & `mobile/ios/` (`flutter create`), add real HTTP client + SQLCipher (`sqflite_sqlcipher` or FFI verified) + Keystore/Keychain (`ThisDeviceOnly`) + real offline FIFO outbox replay against local `fsr-backend` + `PostgreSQL 16`, real step-up challenge for erasure, and verified clean-checkout Android APK build.
3. **`REM-03` (`FSR-Q04` Asset Craft & 2.5D UI Integration):** Clean `.blend1`, rebuild complete `.blend` & multi-path `.svg` sources with crafted silhouettes and denoised Cycles lighting, render recognizable icons/illustrations/avatar layers, wire layered avatar + interactive 2.5D Living World in Flutter, and capture in-app visual screenshots across themes & `200%` text scaling.
4. **`REM-04` (`FSR-Q06` Substantive Traceability & End-to-End Flows):** Map every one of the 75 decision IDs to HTTP+PG+Flutter runtime integration tests and failure-recovery drills (`SIGTERM` restart, duplicate idempotency, conflict `409 STALE_PREVIEW`, real 35-day API soak), followed by independent adversarial review using `bug-slop` + `independent-code-review`.

---

## 5. Genuine Owner / Human Blocker Register (Deliverable #11)

| Blocker ID | Description | Owner Required Action | Resume Condition |
|---|---|---|---|
| **`BLK-G0-OWNER`** (`OD-01..10`, `B07`, `PR #10`) | `PR #10` lacks an Owner-authored GitHub approval permalink and PR body still cites stale `db048b4` / NO-GO; `G0` cannot be self-certified by agents. | Product Owner reviews PR `#10` + this audit PR and posts explicit GitHub comment on Issue `#7` approving `OD-01`–`OD-10` and authorizing `G0` (plus update/clean PR `#10`). | Independent reviewer (ChatGPT) clears latest WP0 SHA **AND** Owner permalink on `#7` explicitly grants `G0`. |
| **`BLK-SCHED-01`** (`ENV-SCHED-01`) | Remote DevBox VM pauses between turns, lacks `cron`/`launchd`/active `systemd --user` D-Bus, and lacks `agy` CLI. | Owner chooses deployment path & explicitly approves activation: either (A) Antigravity App / Remote Agents `/automation` (`20 * * * *` `CRON_TZ=Asia/Jakarta`), OR (B) always-on Mac/Linux/Windows workstation with `agy` CLI + provided template. | Explicit Owner scheduler activation approval + verified `status` / test-run evidence on target host. |
| **`BLK-DEVICE-01`** (`B03b` / `G6b`) | Remote Linux DevBox has no physical Android/iOS USB phone attached. | Connect physical target device (`Android API 26+` >=3GB RAM / iPhone for iOS stage) or authorize TestLab/hardware run at `G6b`. | Clean APK install + offline airplane-mode/kill-restart SQLCipher proof on real hardware. |
| **`BLK-INFRA-01`** (`B05` / `OD-09`) | Live VPS host, monthly cost ceiling, off-host encrypted backup custody, and domain/TLS target belong to Owner infrastructure. | Provide VPS details & budget approval prior to `W9-01` / `G6b`/`G6c`. | Written `OD-09` config committed (secrets excluded, via runtime env only). |
| **`BLK-PILOT-01`** (`G6b` / `G6c`) | Consented human pilot & public release require explicit Product Owner sign-off after `G0`–`G6a` pass. | Separate formal signoff per gate (`G6b`, `G6c`). | All prior gates `VERIFIED` + independent reviewer approval. |
