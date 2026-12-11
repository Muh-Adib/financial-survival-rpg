# Changelog

All notable project milestones for **Financial Survival RPG** follow [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [`VERSIONING.md`](VERSIONING.md).

> **Note:** Draft PR `#13` (`5b6f0c36dfc1ba4ada9ca4eb2b67dfd544292174`) is preserved strictly as an **unreleased prototype reference** with documented findings (`FSR-Q01`–`Q06` + Codex review threads) and is excluded from versioned releases.

---

## [Unreleased]

### [0.0.1-dev.1] - 2026-12-11 — WP0 `B06` Spec Closure Candidate, Adaptive Roadmap & Governance Baseline
*(Docs-only branch `docs/w0-01-b06-closure-and-v0-0-1-roadmap` — Pending `B06` independent exact-SHA review; zero application code changes)*

- **Resolved All 5 `B06` Independent Review Threads (`#7#issuecomment-7606942091`), Follow-Up Corrections (`#7#issuecomment-7608051335`), PR `#15` Codex Findings (`4884501237`, `4884501260`, `4884501280`, `4884501290`), & Delta Review (`#7#issuecomment-7615161624`):**
  - `F16` / `F16b` / `F16c` (`4881212166`, `#7608051335`, `4884501290`): Capped initial overdraft reserve `reserve_add = min(od_amt, rem_avail)` routing only unfunded cash shortfall to `D` (`V-B06-01j..01m`), closed-form overdraft sweep (`U +(cash_delta + used_reserve)`, `OverdraftReserve -used_reserve`), and deterministic `F16c` planned reject vs actual involuntary pocket-first split protecting unconsented `Vault`/`Bills`.
  - `F25b` / `F26` / `F26b` / `F27` (`4881212175`, `4884487626`, `#7615161624`): Component-aware card refund & cashback waterfall (`C_c_principal` first, then `C_c_accrued`, then `IssuerCredit_c`; `C_c_accrued` first for waivers `F26b`) keeping liability balances `>= 0`, restored `Unfunded_CC_Debt_c = max(C_c_total - R_c, 0)` across `DOMAIN-AND-POSTING.md` and `ledger-invariants`, and aligned `DOMAIN-AND-POSTING.md` `F26` example (`post 0 prin + 50k accr`) with `V-B06-02a`.
  - Cycle Uniqueness & `DUE_TODAY` (`4881212181`): Restricted persisted `financial_cycles.status` strictly to `{DRAFT, ACTIVE, OVERTIME, CLOSED}` with `uq_one_open_cycle_per_scope WHERE status NOT IN ('DRAFT', 'CLOSED')`; defined `DUE_TODAY` as a derived read/UI state.
  - `Recovery XP` Per-Trigger Residual, Idempotency & Refinancing (`4881212193`, `#7608051335`, `4884501260`): Replaced aggregate refund subtraction with per-trigger `trigger_residual_i = max(0, trigger_deficit_minor_i - linked_reversal_refund_minor_i)`, idempotent grant/reversal keys (`sum(revoked) <= original_granted`), cross-cycle negative `reward_event` clawback preserving immutable closed cycle snapshots, debt-reduction anti-refinancing checks (`V-B06-04f`), and gave `V-B06-04d` sufficient starting cash (`L=300k`) with step-by-step `L >= 0` enforcement in `verify_w0_01_spec.py`.
  - Restricted vs Off-Budget Cash Net Worth Parity (`4881212202`, `#7608051335`, `#7615161624`): Split `F32` (`RESTRICTED -> ELIGIBLE`, `Restricted_Cash -X`) from `F32c` (`OFF_BUDGET -> ELIGIBLE`, `OffBudget_Assets_Valuation_Known -V`, `Restricted_Cash` untouched, carrying value vs realized proceeds with fee/gain/loss), specified **`scope.nw_incomplete = (remaining_unknown_positions > 0)`** retaining `Restricted_Cash`, other known holdings, `Active_Receivables`, `IssuerCredit`, and `Actual_Liabilities` in `NW_known`, and added multi-holding aggregate vector `V-B06-05g`.
  - Published `docs/wp0/W0-01-B06-REVIEWED-VECTORS.md` (`33` vectors: `13+4+3+6+7`), canonical fixture `docs/wp0/w0_01_b06_vectors.v1.json` (`33` JSON vectors across all 5 groups), and hardened spec-only verifier `docs/wp0/verify_w0_01_spec.py` (with `F26`/`F32c` prose parity guards).
- **Resolved PR `#12` Art-Spec & PR `#11` Skill Findings:**
  - Fixed `ART-DIRECTION-BIBLE.md` orthographic scale (`sqrt(2) = 1.414214` for `256x128` 1x1 diamond, `2.828427` for `512px` 2x2) and camera-aligned `(grid_x - grid_y, layer_z, grid_x)` depth sorting.
  - Fixed `ASSET-MANIFEST-SCHEMA.md` to store `{path, sha256}` per output file.
  - Aligned `ledger-invariants` & `spec-gate` with `B06` gate & repository files, deferred `spec-to-code-compliance`, and verified live Antigravity loading (`list_skills` = 32 project skills, `lookup_skills` OK -> **`FSR-Q05 VERIFIED`**).
- **Adaptive Delivery Governance & Read-Only Sidecar Hardening (`4884501237`, `4884501280`):**
  - Updated `docs/wp0/README.md` status from `G0 IMPLEMENTATION GO` to `B06_REVIEW_REQUIRED / WITHHOLD_APP_CODE` and aligned `docs/wp0/ADR-AMENDMENTS.md` citations with `OWNER-DECISION-PACKET.md`.
  - Created `VERSIONING.md`, `CHANGELOG.md`, `docs/ROADMAP.md`, reconciled `docs/wp0/TRACEABILITY-MATRIX.md`, `docs/audit/FSR-Q01-Q06-REMEDIATION-AND-G0-RECONCILIATION.md`, and upgraded `docs/roadmap/milestone_traceability.v1.json` (`schema_version 2.0.0`) with **`75` unique Decision IDs** (`258` split `atomic_capabilities`, `dependencies`, `release_gate`, `actual_evidence` `0/75 runtime_verified` vs `planned_evidence`).
  - Restricted `docs/audit/scheduler-templates/fsr-automation-sidecar.json` `access_grants` strictly to 3 non-file-writing read-only commands (`gh issue view 7 -R ...`, `gh pr list -R ...`, `git status`), moving `git diff`, `git log` (`--output`), `git fetch origin` (`--upload-pack`), and unpinned `gh pr view` to `interactive_only_excluded`.
