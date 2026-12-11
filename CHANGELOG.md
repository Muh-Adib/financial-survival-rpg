# Changelog

All notable project milestones for **Financial Survival RPG** follow [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [`VERSIONING.md`](VERSIONING.md).

> **Note:** Draft PR `#13` (`5b6f0c36dfc1ba4ada9ca4eb2b67dfd544292174`) is preserved strictly as an **unreleased prototype reference** with documented findings (`FSR-Q01`–`Q06` + Codex review threads) and is excluded from versioned releases.

---

## [Unreleased]

### [0.0.1-dev.1] - 2026-12-11 — WP0 `B06` Spec Closure Candidate, Adaptive Roadmap & Governance Baseline
*(Docs-only branch `docs/w0-01-b06-closure-and-v0-0-1-roadmap` — Pending `B06` independent exact-SHA review; zero application code changes)*

- **Resolved All 5 `B06` Independent Review Threads (`#7#issuecomment-7606942091`) & Follow-Up Corrections (`#7#issuecomment-7608051335`):**
  - `F16b` / `F16c` (`4881212166`, `#7608051335`): Closed-form overdraft sweep (`U +(cash_delta + used_reserve)`, `OverdraftReserve -used_reserve`) and deterministic `F16c` planned reject vs actual involuntary pocket-first split protecting unconsented `Vault`/`Bills` and accumulating cleanly onto preexisting `D`.
  - `F25b` / `F26` / `F26b` / `F27` (`4881212175`): Component-aware card refund & cashback waterfall (`C_c_principal` first, then `C_c_accrued`, then `IssuerCredit_c`; `C_c_accrued` first for waivers `F26b`) keeping liability balances `>= 0`.
  - Cycle Uniqueness & `DUE_TODAY` (`4881212181`): Restricted persisted `financial_cycles.status` strictly to `{DRAFT, ACTIVE, OVERTIME, CLOSED}` with `uq_one_open_cycle_per_scope WHERE status NOT IN ('DRAFT', 'CLOSED')`; defined `DUE_TODAY` as a derived read/UI state.
  - `Recovery XP` Per-Trigger Residual, Idempotency & Refinancing (`4881212193`, `#7608051335`): Replaced aggregate refund subtraction with per-trigger `trigger_residual_i = max(0, trigger_deficit_minor_i - linked_reversal_refund_minor_i)`, idempotent grant/reversal keys (`sum(revoked) <= original_granted`), cross-cycle negative `reward_event` clawback preserving immutable closed cycle snapshots, and debt-reduction anti-refinancing checks (`V-B06-04f`).
  - Restricted vs Off-Budget Cash Net Worth Parity (`4881212202`, `#7608051335`): Split `F32` (`RESTRICTED -> ELIGIBLE`, `Restricted_Cash -X`) from `F32c` (`OFF_BUDGET -> ELIGIBLE`, `OffBudget_Assets_Valuation -V`, `Restricted_Cash` untouched, carrying value vs realized proceeds with fee/gain/loss, and `UNKNOWN` valuation transition clearing `nw_incomplete`).
  - Published `docs/wp0/W0-01-B06-REVIEWED-VECTORS.md` (`28` vectors), canonical fixture `docs/wp0/w0_01_b06_vectors.v1.json` (`28` JSON vectors across all 5 groups), and spec-only verifier `docs/wp0/verify_w0_01_spec.py`.
- **Resolved PR `#12` Art-Spec & PR `#11` Skill Findings:**
  - Fixed `ART-DIRECTION-BIBLE.md` orthographic scale (`sqrt(2) = 1.414214` for `256x128` 1x1 diamond, `2.828427` for `512px` 2x2) and camera-aligned `(grid_x - grid_y, layer_z, grid_x)` depth sorting.
  - Fixed `ASSET-MANIFEST-SCHEMA.md` to store `{path, sha256}` per output file.
  - Aligned `ledger-invariants` & `spec-gate` with `B06` gate & repository files, deferred `spec-to-code-compliance`, and verified live Antigravity loading (`list_skills` = 32 project skills, `lookup_skills` OK -> **`FSR-Q05 VERIFIED`**).
- **Adaptive Delivery Governance & Read-Only Sidecar Hardening:**
  - Created `VERSIONING.md`, `CHANGELOG.md`, `docs/ROADMAP.md`, reconciled `docs/wp0/TRACEABILITY-MATRIX.md`, `docs/audit/FSR-Q01-Q06-REMEDIATION-AND-G0-RECONCILIATION.md`, and upgraded `docs/roadmap/milestone_traceability.v1.json` (`schema_version 2.0.0`) with **`75` unique Decision IDs** (`258` split `atomic_capabilities`, `dependencies`, `release_gate`, `actual_evidence` `0/75 runtime_verified` vs `planned_evidence`).
  - Restricted `docs/audit/scheduler-templates/fsr-automation-sidecar.json` `access_grants` strictly to read-only exact-repo commands (removing `gh api`, `git push`, `python3`, `git checkout`, etc.) and documented ephemeral Remote DevBox VM cursor reality (`ENV-SCHED-01` partial).
