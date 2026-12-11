# Changelog

All notable project milestones for **Financial Survival RPG** follow [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [`VERSIONING.md`](VERSIONING.md).

> **Note:** Draft PR `#13` (`5b6f0c36dfc1ba4ada9ca4eb2b67dfd544292174`) is preserved strictly as an **unreleased prototype reference** with documented findings (`FSR-Q01`–`Q06` + Codex review threads) and is excluded from versioned releases.

---

## [Unreleased]

### [0.0.1-dev.1] - 2026-12-11 — WP0 `B06` Spec Closure Candidate, Adaptive Roadmap & Governance Baseline
*(Docs-only branch `docs/w0-01-b06-closure-and-v0-0-1-roadmap` — Pending `B06` independent exact-SHA review; zero application code changes)*

- **Resolved All 5 `B06` Independent Review Threads (`#7#issuecomment-7606942091`):**
  - `F16b` / `F16c` (`4881212166`): Closed-form overdraft sweep (`U +(cash_delta + used_reserve)`, `OverdraftReserve -used_reserve`) guaranteeing `ΔP + ΔD == ΔL` across full, partial, zero, sub-overdraft, and internal transfer cases.
  - `F25b` / `F26` / `F26b` / `F27` (`4881212175`): Component-aware card refund & cashback waterfall (`C_c_principal` first, then `C_c_accrued`, then `IssuerCredit_c`; `C_c_accrued` first for waivers `F26b`) keeping liability balances `>= 0`.
  - Cycle Uniqueness & `DUE_TODAY` (`4881212181`): Restricted persisted `financial_cycles.status` strictly to `{DRAFT, ACTIVE, OVERTIME, CLOSED}` with `uq_one_open_cycle_per_scope WHERE status NOT IN ('DRAFT', 'CLOSED')`; defined `DUE_TODAY` as a derived read/UI state.
  - `Recovery XP` Anti-Round-Trip (`4881212193`): Required `net_unrefunded_trigger_deficit_minor > 0` (`max 1/cycle`) on `F07` and append-only negative `reward_event` clawback on post-`F07` trigger reversals, blocking `F04 -> F24 -> F07` loops.
  - Net Worth Restricted Cash Parity (`4881212202`): Added `Restricted_Cash` as a mutually exclusive bucket in `NW = L + Restricted_Cash + OffBudget_Assets_Valuation + Active_Receivables + IssuerCredit - Actual_Liabilities` (`ΔNW == 0` across `F32b`/`F32`).
  - Published `docs/wp0/W0-01-B06-REVIEWED-VECTORS.md` with balanced journal & state assertions for all 5 threads.
- **Resolved PR `#12` Art-Spec & PR `#11` Skill Findings:**
  - Fixed `ART-DIRECTION-BIBLE.md` orthographic scale (`sqrt(2) = 1.414214` for `256x128` 1x1 diamond, `2.828427` for `512px` 2x2) and camera-aligned `(grid_x - grid_y, layer_z, grid_x)` depth sorting.
  - Fixed `ASSET-MANIFEST-SCHEMA.md` to store `{path, sha256}` per output file.
  - Aligned `ledger-invariants` & `spec-gate` with `B06` gate & repository files, deferred `spec-to-code-compliance`, and verified live Antigravity loading (`list_skills` = 32 project skills, `lookup_skills` OK -> **`FSR-Q05 VERIFIED`**).
- **Adaptive Delivery Governance:**
  - Created `VERSIONING.md`, `CHANGELOG.md`, `docs/ROADMAP.md`, reconciled `docs/wp0/TRACEABILITY-MATRIX.md`, `docs/audit/FSR-Q01-Q06-REMEDIATION-AND-G0-RECONCILIATION.md`, and machine-readable `docs/roadmap/milestone_traceability.v1.json` covering all **`75` unique Decision IDs** (`D01`–`D60` + `15` subdecisions incl. `D32`, zero overlapping counts).
  - Packaged official Antigravity Native Persistent `/automation` configuration (`docs/audit/scheduler-templates/fsr-automation-sidecar.json`) staggered at `:20` WIB.
