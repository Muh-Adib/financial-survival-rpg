---
name: offline-sync
description: Semantic command synchronization, dual staleness classes (actual vs 409 planned), FIFO causal outbox, and cursor bootstrap preserving pending drafts.
---
# Semantic Offline Synchronization (`ADR-0009` / `D21 A` / `D56`)
- **Trigger:** Tasks `W3-02`, `W3-03`, `W3-04`, `W4-03` (after `G0` + dependencies).
- **Inputs:** `docs/wp0/ARCHITECTURE-SECURITY.md`, `OPEN-CONTRACT-PROPOSALS.md` (`CP06`), `docs/adr/adr_0009_semantic_command_sync_and_offline_replica.md`.
- **Mandatory Rules:**
  1. **Dual Staleness Classes:** Observed actual commands carry advisory `baseScopeVersion` (`200/201 POSTED` or durable `202 NEEDS_RECONCILIATION`); Planned/Consent commands (`Reallocate`, `BreakShield`, `F07`, `F38`, `F30`) enforce strict `expectedLedgerVersion + previewHash` -> `409 STALE_PREVIEW` requiring re-preview + **new `commandId`**.
  2. **Separated Monotonic Sequences:** `ledgerVersion` advances only on canonical ledger commits; `feedSequence` advances on all synced events incl. inbox items.
  3. **Client Outbox & Bootstrap:** Persist immutable `(commandId, canonicalPayloadHash, dependsOnCommandId)` in encrypted SQLCipher before submit; execute FIFO; `GET /v1/changes` updates cache + cursor atomically; cursor expiry triggers `GET /v1/snapshot` **preserving all unacked outbox items** and reconciling `GET /v1/commands/{id}`. Never claim `synced` while outbox is non-empty; quarantine revoked device drafts cleanly.
- **Evidence & Stop Condition:** Multi-device offline conflict tests (`G14`), 90d retry non-dup, ack loss, cursor expiry & chaos restart tests. Stop on unresolved `B03a`/`B03b`.
