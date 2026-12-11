# ADR-0013: Staged Early Access, Complete-Product Closure, Minimum Cost & Risk Gates

- **Status:** Adopted WP0 Baseline (Owner general GO `#7#issuecomment-7605515228` & Supervisor relay `#7#issuecomment-7607571582`; Subject to `B06` Exact-SHA Clearance)
- **Date:** 2026-12-10
- **Supersedes / Extends:** PRD §1.3 release staging; reconciles `D11`, `D12`, `D20`, `D24.3`, `D32`, `D57`, `D58`, `D59`, `D60`
- **Authority Decisions:** `D11`, `D12`, `D20`, `D24.3`, `D32`, `D57`, `D58`, `D59`, `D60`

## Context
Owner decisions establish both an ambitious full-product objective (`D57 B`) and a staged Early Access release (`D58 C`) operated at minimum practical initial hosting cost (`D59 B`), while also mandating server-authoritative sync and cloud accounts for all users (`D19 B`, `D21 A`). Without explicit reconciliation and split release gates, teams risk either (a) hidden feature deletion, (b) unbudgeted free-user hosting overhead, or (c) skipping security/restore evidence under schedule pressure.

## Decision
1. **Reconciled Product vs Release Timing (`D57 B` + `D58 C` + `D11` / `OD-06`):**
   - `D57 B` complete agreed scope remains the **mandatory closure baseline** tracked end-to-end in [TRACEABILITY-MATRIX](../wp0/TRACEABILITY-MATRIX.md). Zero v1 financial invariants or agreed features may be silently deleted.
   - `D58 C` authorizes staged delivery: `P0` (gated Early Access: `P0-M1` core finance/sync + `P0-M2` RPG/2.5D/Companion/Prologue per `OD-07b`), `P1` (gated native capture + MCP + expanded content/reports), and `P2` (Party, full FX, bank links, advanced business/cosmetics).
   - Pending `OD-06`, mandatory account + basic server-authoritative sync is part of the **free core foundation** (not an unpaid-blocked paywall), protected during Early Access via cohort/device caps bound to `B05` cost ceilings.
2. **Minimum Initial Cost Without Waiving Safety (`D24.3 A` + `D59 B`):**
   - Local and staging environments optimize for zero/minimal hosting spend (e.g., local synthetic PG + single lean self-hosted VPS once provisioned under `B05`).
   - Production real-user onboarding (`G6b`/`G6c`) NEVER waives TLS, PostgreSQL isolation/RLS, off-host encrypted backup & tested restore drills, log redaction, or UU PDP erasure compliance.
3. **Separated Release Gates (`G0`–`G6c` + `FND-19`):**
   - `G0` Specification & Owner Decision Sign-Off -> `G1` Foundation & Native Proof -> `G2` Financial Domain Parity & PG Invariants -> `G3` Sync, Auth & Security -> `G4` Integrated Experience, Progression & A11y -> `G5` Performance & Backup Restore Rehearsal -> `G6a` Synthetic Full-Cycle Soak -> `G6b` Consented Closed Pilot -> `G6c` Public Early Access GO.
   - **Exact-SHA & Independent Review Rule (`D20`, `D32`):** Every task verdict binds to an immutable Git commit SHA and executed command logs; new commits invalidate prior sign-off for changed risk; authors never self-approve final release gates.

## Consequences
- **Positive:** Honest separation between synthetic verification, closed real-data testing, and public early access; preserves full scope accountability while keeping initial infrastructure lean.
- **Trade-offs / Gates:** Operational parameters (`OD-09` / `B05`) and platform scope (`OD-07`) require explicit owner sign-off; no infrastructure provisioning, real-user onboarding, or automated merge/deploy is implied by accepting this ADR.
