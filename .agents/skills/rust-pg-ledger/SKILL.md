---
name: rust-pg-ledger
description: Authoritative Rust/Axum/SQLx/PostgreSQL financial engine, checked i128 bounds, FORCE RLS, and deadlock-free scope locking.
---
# Rust & PostgreSQL Ledger Engineering (`ADR-0008`)
- **Trigger:** Tasks `W1-03`, `W1-05`, `W2-01`–`W2-08`, `W3-02` (after `G0` + Wave GO).
- **Inputs:** `docs/wp0/DOMAIN-AND-POSTING.md`, `ARCHITECTURE-SECURITY.md`, `docs/adr/adr_0008_rust_postgresql_modular_monolith.md`.
- **Mandatory Rules:**
  1. Pure authoritative domain crate independent of Axum HTTP DTOs; all money parsed as integer `i64` minor units via checked `i128` (including PG `SUM(BIGINT)` `NUMERIC` aggregates); reject floats/bools; asset qty `DECIMAL(20,8)`.
  2. Non-superuser app PG role; enforce `FORCE ROW LEVEL SECURITY` via `SET LOCAL app.owner_scope_id` inside every transaction; `REVOKE UPDATE, DELETE` on append-only tables (`transactions`, `ledger_postings`, `pocket_postings`, `asset_valuations`, `reconciliation_reclassifications`, `reward_events`, `security_audit_log`).
  3. Lock order: `SET LOCAL lock_timeout` -> `SELECT ... FROM owner_scopes FOR UPDATE` -> idempotency check/insert -> domain validation -> atomic commit (`postings + change_feed + command_requests + reward_events`). Map lock timeouts to retryable `503`.
  4. Never TTL-prune active-scope financial `(owner_scope_id, idempotency_key)` rows.
- **Evidence & Stop Condition:** Passing Cargo tests against isolated real PG (`10/50/100` concurrent scope contention, RLS negative queries, DB permission failure, rollback on invariant error) + JSON golden parity (`W1-04`). Stop on unresolved `B01`.
