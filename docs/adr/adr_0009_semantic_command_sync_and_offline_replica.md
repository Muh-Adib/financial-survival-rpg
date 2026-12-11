# ADR-0009: Semantic Command Synchronization & Encrypted Offline Replica

- **Status:** Adopted WP0 Baseline (Owner general GO `#7#issuecomment-7605515228` & Supervisor relay `#7#issuecomment-7607571582`; Subject to `B06` Exact-SHA Clearance)
- **Date:** 2026-12-10
- **Supersedes / Extends:** Local-authoritative sync drafts in `ADR-0005`/`ADR-0007`; formalizes `D21 A`, `D25`, `D56`
- **Authority Decisions:** `D19.1`, `D21`, `D25`, `D53`, `D56`

## Context
Under `D21 A`, the server is the sole authoritative writer for committed financial postings while mobile devices must still allow offline viewing and durable recording of real-world spending (`D19.1`, `D53`). Naive optimistic locking (`expectedVersion` on every command) causes false `409` failures when queuing two offline actual expenses, and LWW or pruning idempotency keys causes silent financial corruption or double-posting (`FND-08`).

## Decision
1. **Two Distinct Staleness Classes for Commands (`POST /v1/commands`):**
   - **Class A — Observed Actual Events** (e.g., cash expense, income receipt, CC charge, repayment): send advisory `baseScopeVersion`. Under per-scope lock, the server evaluates the command against **current** ledger state. If physical source & invariants pass (including approved `D` route), commit as `200/201 POSTED`; if recorded physical source is insufficient (`F17`/`D53`) or consent is newly required, **never discard** — persist durably as `202 NEEDS_RECONCILIATION` linked to `observationId` and mint a durable command ack.
   - **Class B — Planned / Protected-Consent / Structural Commands** (reallocations, `Break Shield`, deficit recovery `F07`, cycle close `F38`, reversal replacement `F30`): require strict `expectedLedgerVersion` + `previewHash`. If `ledgerVersion` advanced or consent impact changed materially, reject with `409 STALE_PREVIEW` returning current snapshot state; client must re-preview, get renewed user confirmation, and **mint a new `commandId`**.
2. **Separated Monotonic Sequences:**
   - `ledgerVersion` increments **only** on canonical ledger/allocation commits (`POSTED`).
   - `feedSequence` increments on **every** durable synchronized state change (`POSTED`, `NEEDS_RECONCILIATION` inbox additions/resolutions, cycle/goal/reward events) so multi-device clients sync unresolved items reliably without spuriously invalidating `ledgerVersion`.
3. **Permanent Scoped Idempotency & Causal Outbox:**
   - Local outbox persists immutable `(commandId, canonicalPayloadHash, dependsOnCommandId)` before submission and executes in strict FIFO causal order (`dependsOnCommandId` ack required before child proceeds).
   - Server retains `(owner_scope_id, idempotency_key) -> (request_hash, status, ack_payload)` **permanently for active scopes** (strictly prohibiting TTL pruning of financial idempotency records so long-offline device retries never double-post). Same key + different payload hash fails `409 IDEMPOTENCY_PAYLOAD_MISMATCH`.
4. **Cursor Sync, Bootstrap & Revoked Quarantine:**
   - `GET /v1/changes?cursor=...` returns atomic monotonic pages applied alongside cursor updates in one local encrypted DB transaction.
   - On expired/invalidated cursor, `GET /v1/snapshot` bootstraps canonical state while **preserving all unacknowledged local outbox items** and reconciling existing server acks (`GET /v1/commands/{id}`) before any retry.
   - If a device/session is revoked while holding unsynced local drafts, sync is blocked (`401/403`); drafts remain safely quarantined locally for step-up re-authentication on that device or explicit passphrase-encrypted local export (`W3-04`/`W3-05`).

## Consequences
- **Positive:** Eliminates multi-offline false `409` rejections, prevents silent loss of real receipts, prevents retry double-posting after months offline, and eliminates LWW balance corruption.
- **Trade-offs / Gates:** Requires strict separation of ack/pending/canonical projections in Flutter UI and comprehensive concurrency/ack-loss/cursor-expiry tests (`W3-02..04`).
