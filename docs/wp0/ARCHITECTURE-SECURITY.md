# Architecture, API, Security and Operations — WP0 Closure Update
Sources: `D18–D25, D27–D28, D31–D32, D52, D55, D56, D59`; formalized in [ADR-0008](../adr/adr_0008_rust_postgresql_modular_monolith.md)–[ADR-0013](../adr/adr_0013_staged_release_and_cost_governance.md). Resolves `FND-08`, `FND-09`, `FND-10`, `FND-14`, `FND-18`, `FND-24`. Do not implement app code or provision infrastructure until `G0` + explicit Owner GO.

## System Boundaries & Web Prologue (`FND-18`, `FND-20`)
- **Flutter Mobile Client (`D18 A`, `D24.2 A`):** Presentation, pure conditional previews, encrypted SQLCipher read replica, FIFO pending outbox, native capture adapters (`P1` conditional); **zero authoritative ledger commits**.
- **Rust Authoritative Modular Monolith (`D24 C`, `D24.1 D`):** `Axum + Tokio + SQLx + PostgreSQL` hosting bounded modules: `identity`, `domain_ledger`, `accounts_pockets`, `commitments_cycles`, `reconciliation_inbox`, `projections_reports`, `sync_feed`, `progression_rpg`, `companion_sim`, `mcp_gateway` (`P1`), `audit_export`. Background worker strictly for idempotent non-ledger jobs (exports/scheduled checks). No Redis, Kafka, Kubernetes, or microservices unless load evidence demands.
- **Browser Playable Prologue (`W4-06` / `FND-18`):** **Lightweight static TypeScript/HTML SPA** (not heavy Flutter Web bundle), using **`BigInt`** / decimal-string arithmetic validated against the single shared JSON golden corpus (`W1-04`). Runs 100% client-side with zero PII upload or telemetry; exports an optional one-way private handoff package (local JSON / QR / non-server deep link) reviewed explicitly inside `W4-02` onboarding.
- **Python Reference (`M1-B`):** Frozen executable oracle (`src/financial_survival/`); update expectations explicitly for deliberate `D13–D56` policy changes. Defer Rust FFI/WASM unless measurable drift/perf evidence requires it; enforce 3-runtime parity via one shared JSON golden vector suite.

```mermaid
flowchart TD
  UI[Flutter UX] --> CACHE[SQLCipher Encrypted Replica + FIFO Outbox]
  CACHE --> API[Typed HTTPS REST /v1]
  API --> AUTH[OIDC + Scope Auth + Token Hygiene]
  AUTH --> APP[Modular Monolith Services]
  APP --> FIN[Checked i128 Financial Domain + Invariants]
  FIN --> PG[(Private PostgreSQL: FORCE RLS + REVOKE UPDATE/DELETE)]
  APP --> SIM[Pure Simulation & Read Projections]
  APP --> RPG[Idempotent Evidence & Progression]
  RPG --> PG
  PG --> FEED[Dual-Sequence Feed: ledgerVersion & feedSequence]
  FEED --> CACHE
  MCP[Optional P1 MCP Gateway: RFC 8707 aud=mcp-gateway] --> APP
  PG --> BACKUP[Off-Host Encrypted Backup + Restore Drill]
  PRO[Static TS/BigInt Web Prologue] -->|One-Way Local Reviewed Handoff| UI
```

## PostgreSQL Schema Hardening & Precision (`FND-10`, `ADR-0008`)
- **Non-Superuser & Tenant Isolation:** Application connects via non-superuser DB role; every scoped table enforces `ENABLE ROW LEVEL SECURITY` + **`FORCE ROW LEVEL SECURITY`** bound to `SET LOCAL app.owner_scope_id = '<uuid>'` inside each transaction. Cross-scope refs rejected at both domain & composite FK layers.
- **Append-Only Enforcement:** `REVOKE UPDATE, DELETE` on `transactions`, `ledger_postings`, `pocket_postings`, `asset_valuations`, `reconciliation_reclassifications`, `reward_events`, `security_audit_log`, plus DB triggers as defense-in-depth.
- **Deterministic Lock Order (Deadlock Prevention):**
  1. `SET LOCAL lock_timeout = '2000ms'` -> `SELECT ... FROM owner_scopes WHERE id = $1 FOR UPDATE` (timeouts map cleanly to retryable HTTP `503` with `Retry-After`).
  2. Check/insert `(owner_scope_id, idempotency_key)` in `command_requests` (NEVER insert before scope lock).
  3. Validate referents, versions, balances, invariants, checked `i64`/`i128` (and parse PG `SUM(BIGINT)` `NUMERIC` through checked `i128` overflow bounds).
  4. Commit postings, inbox items, `ledger_version`/`feed_sequence`, `command_requests`, and `reward_events` atomically.
- **Permanent Financial Idempotency:** Never TTL-prune `(owner_scope_id, idempotency_key)` records for active scopes (`FND-08`).

## REST API & Semantic Sync Protocol (`FND-08`, `ADR-0009`)
- **Versioned Endpoints (`/v1`):** `POST /v1/commands`, `GET /v1/commands/{id}`, `POST /v1/previews` (read-only), `GET /v1/snapshot`, `GET /v1/changes?cursor=...&limit=...`, scoped projection GETs (`/accounts`, `/pockets`, `/cycles`, `/inbox`, `/reports`, `/commitments`, `/goals`, `/progression`), plus step-up endpoints for export, deletion, and device/consent management.
- **Two Staleness Classes:**
  1. **Observed Actual Commands** (`RECORD_EXPENSE`, `RECORD_INCOME`, `CC_CHARGE`, `SETTLEMENT`, etc.): carry advisory `baseScopeVersion`. Evaluated against live locked state -> returns `200/201 POSTED` or durable `202 NEEDS_RECONCILIATION` (`observationId` persisted in inbox; NEVER discarded on stale version).
  2. **Planned / Protected-Consent / Structural Commands** (`REALLOCATE`, `BREAK_SHIELD`, `RECOVER_DEFICIT`, `CLOSE_CYCLE`, `ACTIVE_REVERSAL`): carry strict `expectedLedgerVersion` + `previewHash`. Stale version or changed consent material impact returns `409 STALE_PREVIEW`; client re-previews, obtains fresh confirmation, and **mints a new `commandId`**.
- **Dual Sequences & Causal Outbox:**
  - `ledgerVersion`: increments ONLY on canonical `POSTED` ledger/allocation commits.
  - `feedSequence`: increments on ALL synchronized state changes (`POSTED`, `NEEDS_RECONCILIATION`, inbox status, goals, rewards).
  - Local SQLCipher outbox enforces strict FIFO execution with `dependsOnCommandId`; same key + same payload hash returns persisted ack; same key + different payload hash fails `409 IDEMPOTENCY_PAYLOAD_MISMATCH`.
  - Cursor expiration triggers atomic `GET /v1/snapshot` bootstrap while **preserving pending outbox entries** and querying `GET /v1/commands/{id}` before retrying.
  - *(Historical note: D21 Option C local device-writer handoff was explicitly superseded by `D21 A` server authority; `FND-24` fixed.)*

## Identity, Privacy, Encryption & UU PDP Compliance (`FND-14`, `ADR-0010`)
- **Provider-Neutral Identity (`D23 C`, `OD-08a`):** Standards-based OIDC (`iss`, `aud`, signature, `exp`, `nonce`, `state`, PKCE). Proposed P0: Google OIDC + Verified Email OTP/Magic Link (plus **mandatory Sign in with Apple** per Apple Guideline 4.8 whenever iOS is enabled). Account linking requires proof of control of **both** identities (never auto-link by email); cannot remove last verified recovery method.
- **Token Security:** Short-lived access tokens + rotating refresh tokens with **token-family reuse detection** (replay immediately revokes entire session family). Anti-enumeration rate limits; step-up auth for device revocation, data export, and account deletion.
- **Device Encryption & Key-Loss UX (`ADR-0007` amended):**
  - Random CSPRNG per-DB key stored in Keystore/Keychain with **`ThisDeviceOnly` / cloud auto-backup excluded**.
  - SQLCipher encrypted on every connection, fail closed (zero plaintext fallback).
  - **Key-Loss / Reinstall UX:** Show explicit notice that local unreadable drafts/LKP cannot be recovered without user's prior encrypted export -> require user confirmation -> wipe corrupt local file -> re-bootstrap canonical state from server.
  - **Revoked Device Quarantine:** Sync returns `401/403`; pending drafts remain encrypted locally, recoverable via step-up re-auth on device or explicit passphrase-encrypted local export (`W3-04`/`W3-05`).
- **UU PDP Compliance (`UU No. 27/2022`, `OD-08c`):**
  - Server data minimized (`D22 C`: NOT zero-knowledge E2EE; notes, raw images/notifications, LKP local by default).
  - Verified erasure request hard-deletes/crypto-shreds active PostgreSQL owner data immediately and enforces/discloses bounded off-host backup expiration (proposed `<=30 days`).

## MCP & Companion Security (`FND-09`, `ADR-0012`)
- **Audience Isolation (RFC 8707):** MCP OAuth 2.1 + PKCE tokens carry `aud = mcp-gateway`. `/v1/commands` middleware rejects `aud = mcp-gateway` unconditionally (`401/403`).
- **Scope Minimization & Indirect Prompt Injection Defense:**
  - Default MCP scope is **read-only** (`read_summary`, `read_debt_summary`, `read_goals`, `read_approved_context`, `read_skill_inventory`, `simulate_scenario`). `simulate_scenario` reads only fields allowed by the token's read scopes.
  - Opt-in `draft:write` scope (`draft_recovery_plan`, `draft_quest`, `draft_week_review`, `draft_schedule`) enforces strict plain-text sanitization (strips HTML/Markdown active links, rejects non-allowlisted URLs), enforces bounded draft queue limits & rate limits, and attaches non-removable UI provenance: *"Draft dari AI Eksternal [Client] — Belum Diverifikasi"*.
  - Zero SQL access, zero financial posting, zero XP award, zero auto-external submission.

## Threat Control Matrix

| Threat | Technical Control | Mandatory Evidence Gate |
|---|---|---|
| ID manipulation / cross-owner leak | Server-derived `owner_scope_id` + PG `FORCE ROW LEVEL SECURITY` + scoped FKs | Negative PG/API cross-owner & no-context queries (`W1-03`, `W3-01`) |
| Replay / race / double-post / corrupt mutation | Deterministic `owner_scopes FOR UPDATE` lock + permanent idempotency + `REVOKE UPDATE/DELETE` + checked `i128` | 50-session contention, ack-loss, 90d retry & DB permission fail tests (`W2-01`, `W3-02`) |
| Account takeover / token replay | OIDC validation, proof-both-sides linking, refresh-token reuse family revocation, step-up | Replay attack, email-only takeover & anti-enum tests (`W3-01`, `W8-02`) |
| Stolen device / backup / key loss | CSPRNG key in `ThisDeviceOnly`, SQLCipher fail-closed, key-loss re-bootstrap | Physical device wrong-key fail, restart & reinstall drills (`W1-02`, `W3-05`) |
| MCP injection / confused-deputy | RFC 8707 `aud=mcp-gateway` block on `/v1/commands`, read-only default, plain-text `draft_*` sanitize | Adversarial token replay & phishing prompt-injection tests (`W7-02`, `W8-02`) |
| Outage / data loss / UU PDP erasure | FIFO outbox, snapshot bootstrap preserving pending, off-host encrypted backup + erasure audit | Chaos interruption, restore drill & erasure verification (`W9-01`, `W9-00`) |

## Operations & Hosting Governance (`D59 B` / `OD-09`)
Minimum initial staging cost without waiving production safety. Isolated local synthetic PG -> lean self-hosted staging -> isolated production upon `B05`/`OD-09` sign-off (host, region, monthly spend ceiling, backup target/custody, `RPO/RTO` targets, incident owner). Load ramp `1/10/50/100` concurrent sessions measuring predeclared dimensions (`W8-03`, `W9-01`). Kill-switch required for optional capture/MCP adapters and new onboarding pause if integrity risk arises.
