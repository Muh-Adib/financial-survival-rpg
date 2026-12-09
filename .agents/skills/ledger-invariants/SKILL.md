---
name: ledger-invariants
description: Implement or review authoritative financial postings, money precision, owner scope RLS, per-card reserves, asset/receivable lifecycles, and recovery invariants.
---
# Ledger Invariant Checklist (WP0 / ADR-0001–0004, ADR-0008)
- **Trigger:** Any domain, posting, SQL schema, migration, or financial test work (`W2-*`, `W1-03..05`, `F01–F40`).
- **Inputs:** `docs/wp0/DOMAIN-AND-POSTING.md`, `OPEN-CONTRACT-PROPOSALS.md`, `docs/adr/adr_0008_rust_postgresql_modular_monolith.md`.
- **Mandatory Checks:**
  1. **Balanced Double-Entry & Liquidity Invariant:** `SUM(DEBIT) == SUM(CREDIT)` per base currency (`IDR`); `SUM(pocket_postings.delta_minor) == delta(L)`; `L = P + D`, `D <= 0`, `P_i >= 0`. Pure reallocations invent zero financial postings.
  2. **Money & Quantity Precision:** Integer minor units (`i64` checked via `i128`; PostgreSQL `NUMERIC` sums parsed via checked `i128`; Web `BigInt`); asset quantities `DECIMAL(20,8)`. Reject floats, bools, raw cross-currency sums.
  3. **Authoritative Concurrency & Hardening:** All financial writes inside one PostgreSQL transaction (`owner_scopes FOR UPDATE` first -> idempotency check -> commit), non-superuser role with `FORCE ROW LEVEL SECURITY`, `REVOKE UPDATE, DELETE` on append-only tables, permanent financial `(owner_scope_id, idempotency_key)` retention.
  4. **Reality-First & Protection:** Never silently debit `Vault`/`Bills`; never create negative physical liquid cash (`F17 -> NEEDS_RECONCILIATION`); per-card `R_c` (`Unfunded CC = sum max(C_c_principal - R_c, 0)`) with `principal/accrued` split and no cross-card offset; cash-first deterministic order on `F34`; Model A historical cost + immutable valuation subledger (`F19/F20`); `F24` refund never auto-heals `D`; closed cycle snapshots immutable (`PriorCycleAdjustment`).
- **Evidence & Stop Condition:** Balanced golden vectors (`W1-04`), property-based tests, PG isolation/rollback/concurrency proof. Stop and flag `B01` if any `OD-01`–`OD-04` choice remains unapproved for the affected handler.
