# ADR-0008: Rust/Axum/PostgreSQL Authoritative Modular Monolith & Scope Transaction Authority

- **Status:** Adopted WP0 Baseline (Owner general GO `#7#issuecomment-7605515228` & Supervisor relay `#7#issuecomment-7607571582`; Subject to `B06` Exact-SHA Clearance)
- **Date:** 2026-12-10
- **Supersedes / Extends:** PRD §8, §10; supersedes local-authoritative SQLite execution assumption for production (`ADR-0007`)
- **Authority Decisions:** `D21`, `D24`, `D24.1`, `D24.2`, `D25`, `D55`

## Context
Financial Survival RPG requires strict atomic double-entry journals (`ledger_postings`), budget allocations (`pocket_postings`), commitment/cycle state transitions, durable idempotency, and cross-device consistency (`D21 A`). Client-direct BaaS database mutations lack a trusted multi-table invariant boundary, while early microservices create distributed transaction complexity without scale justification (`D24 C`).

## Decision
1. **Modular Monolith Topology:** Deploy a single authoritative backend binary in **Rust (`Axum` + `Tokio` + `SQLx`)** backed by **private PostgreSQL** (`D24 C`, `D24.1 D`). Internal crate/module boundaries isolate: `identity`, `domain_ledger`, `accounts_pockets`, `commitments_cycles`, `reconciliation_inbox`, `projections_reports`, `sync_feed`, `progression_rpg`, `companion_sim`, `mcp_gateway` (optional/gated), and `audit_export`.
2. **Pure Authoritative Domain Core:** One domain crate validates all typed commands (`F01–F40`), checked integer monetary arithmetic (`i64` minor units validated via `i128` intermediate bounds; PostgreSQL `NUMERIC` sums parsed through checked `i128`; zero floats/bools), and pre-commit invariants (`SUM(Dr)=SUM(Cr)`, `SUM(ΔP)+ΔD=ΔL`, `D<=0`, `P_i>=0`).
3. **Database Hardening & Deterministic Lock Order:**
   - Application connects using a **non-superuser PostgreSQL role**.
   - Every tenant-owned table enforces **`FORCE ROW LEVEL SECURITY`** bound to `SET LOCAL app.owner_scope_id` inside each transaction (`FND-10`).
   - Append-only tables (`transactions`, `ledger_postings`, `pocket_postings`, `asset_valuations`, `reward_events`, `security_audit_log`) have **`REVOKE UPDATE, DELETE`** on the application role plus DB triggers as defense-in-depth.
   - Write transactions follow one deterministic lock order to avoid deadlocks: **Step 1** `SELECT ... FROM owner_scopes WHERE id = $1 FOR UPDATE` (with bounded `SET LOCAL lock_timeout` mapping contention to retryable HTTP `503`), **Step 2** idempotency check (`owner_scope_id, idempotency_key`), **Step 3** invariant validation + atomic commit (`ledger_postings`, `pocket_postings`, `change_feed`, `command_requests`, `reward_events`).
4. **Python Reference & Client Boundary:** Python (`src/financial_survival/`) remains frozen as an historical regression oracle (with explicit policy deltas documented for `D13–D56`). Flutter remains the mobile client (`D24.2 A`) holding only encrypted local cache, durable pending outbox, and pure non-authoritative previews validated against a single shared JSON golden corpus (`W1-04`).

## Consequences
- **Positive:** Single ACID boundary eliminates cross-service distributed transaction failure; RLS + privilege revocation protect against single-query developer mistakes; shared JSON golden corpus prevents Rust/Dart/Web formula drift without premature FFI complexity.
- **Trade-offs / Gates:** Schema DDL, RLS policies, lock contention under 10/50/100 concurrent sessions, and forward/rollback migrations (`W1-05`) MUST be proven against real isolated PostgreSQL in `W1-03`/`W2-01` before `G2`.
