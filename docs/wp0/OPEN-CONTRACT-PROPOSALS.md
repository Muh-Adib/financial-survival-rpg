# Open Contract Proposals — `W0-01` (`B06`) Resolved Candidate Contracts
Status: Option A defaults adopted as WP0 baseline under Owner general GO (`#7#issuecomment-7605515228`) and Supervisor relay (`#7#issuecomment-7607571582`), [OWNER-DECISION-PACKET](OWNER-DECISION-PACKET.md); this update resolves all `5` independent review threads (`4881212166`, `4881212175`, `4881212181`, `4881212193`, `4881212202`) and follow-up review [`#7#issuecomment-7608051335`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7608051335) across [DOMAIN-AND-POSTING](DOMAIN-AND-POSTING.md), [GAME-UX-COMPANION](GAME-UX-COMPANION.md), and [W0-01-B06-REVIEWED-VECTORS](W0-01-B06-REVIEWED-VECTORS.md). **Remains subject to `B06` independent exact-SHA sign-off prior to implementation.**

## `CP01` — Unidentified Reconciliation & Later Classification (`D44, D45`)
- **Review Disposition:** **`OD-03 A ADOPTED (PENDING B06)`**
- **Contract (`F28/F29`):**
  - Distinct `Expense:ReconciliationLoss` and `Income:ReconciliationGain` accounts excluded from ordinary operational P&L metrics and XP eligibility.
  - Adjustment rows track strict remaining `unreclassified_minor` (`>= 0`); linked reclassifications (`sum <= original_adjustment`) reject excess with HTTP `422` (`FND-06`).
  - Reclassifying an adjustment whose original transaction belongs to a `CLOSED` cycle tags the reclassified entry `PriorCycleReclassification` so active-cycle expense reports remain uncorrupted.
  - Non-cash reclassifications supported (`Dr Liability / Cr ReconLoss`, `Dr Asset / Cr ReconLoss`, `Dr ReconGain / Cr B` transfer from B using designated allocation or consented `D`).
  - **Adopted Default (`OD-03 A`):** Positive `F29` (`+delta`) routes to non-spendable `UNCLASSIFIED_REVIEW` hold until classified, plus soft audit warning above `>= Rp1,000,000` or `>20%` of `L`.

## `CP02` — Eligibility, Backing & Multiple Pools (`D26, D45, D46, D51`)
- **Review Disposition:** **`OD-01/FND-12 RESOLVED`**
- **Verified Formula:** For homogeneous eligible pool `L = sum(P_i) + D` (`P_i >= 0, D <= 0`), conservative per-pool backed capacity before holds is `max(0, P_i + D)` (`<= P_i`). For `k >= 1` positive pools, `sum(P_i + D) = sum(P_i) + kD <= P + D = L` (verified exact). Subtract pool-specific `PendingHold` items (`clamp >= 0`). Never sum alternate maxima across overlapping simulations.
- **Revisions Incorporated (`FND-12` + Thread `4881212202` + Review `#7608051335`):**
  - Added `F32b` (`eligible -> restricted` freeze/lock) consuming designated source allocation or `D` on involuntary freeze while preserving protected nominal balances.
  - **Source-Specific `F32` vs `F32c` NW Parity Formula (`FND-12` fixed):** `NW = L + Restricted_Cash + OffBudget_Assets_Valuation + Active_Receivables + IssuerCredit - Actual_Liabilities`. Position buckets (`ELIGIBLE`, `RESTRICTED`, `OFF_BUDGET`, `RECEIVABLE`, `ISSUER_CREDIT`) are strictly disjoint. `F32` (`RESTRICTED -> ELIGIBLE`) debits `Restricted_Cash` only (`ΔNW == 0`). `F32c` (`OFF_BUDGET -> ELIGIBLE`) debits `OffBudget_Assets_Valuation` only (never `Restricted_Cash`), posting carrying value vs net realized proceeds with separate fee/gain/loss (or `Equity:PriorUnvaluedRealization` if historical cost `UNKNOWN`) and transitioning prior `UNKNOWN` valuation from `nw_incomplete=true` to complete without silent zero coercion.
  - Mixed accounts verify `observed_bank_balance == eligible_position + restricted_position` during statement reconciliation.
  - `PendingHold` formally defined as distinct external authorization/manual reservation with TTL/release, separate from offline pending outbox drafts and `R_c`.

## `CP03` — Partial Settlements, Surplus & Issuer Credit (`D26.1, D47, D48`)
- **Review Disposition:** **`OD-01 A / OD-04b A RESOLVED` (`4881212166`, `4881212175`, `#7608051335`)**
- **Contract (`F09–F16c, F25b–F27c, F40`):**
  - Liability accounts separate `C_c_principal >= 0` vs `C_c_accrued_interest_fee >= 0` (`C_c_total = C_c_principal + C_c_accrued_interest_fee`).
  - **Component-Aware Refund / Cashback Waterfall (`4881212175`):** Merchant refunds (`F26`/`F27`) & statement cashback (`F25b`) of `X > 0` debit **`principal_applied = min(X, C_c_principal)`** first, then **`accrued_applied = min(X - principal_applied, C_c_accrued)`**, then **`issuer_credit_excess = X - principal_applied - accrued_applied`** (`Dr IssuerCredit_c`). Explicit interest/fee waivers (`F26b`) debit `C_c_accrued` first, then `C_c_principal`, then `IssuerCredit_c`. Guarantees `C_c_principal >= 0` and `C_c_accrued >= 0` unconditionally.
  - Settlement consumes `min(R_c, principal_paid)` from card `c`'s own reserve only; zero cross-card reserve offset.
  - **Release Cap (`OD-04b A`):** Voluntary `R_c` surplus release capped strictly at `release <= max(R_c - C_c_principal, 0)`.
  - **Issuer Credit & Purchase Offset (`F27`, `F27c`):** Credit refund exceeding `C_c_total` or proven cash overpayment creates off-liquidity `IssuerCredit_c` asset (cash overpayment without explicit source falls back to `D -excess`). When `IssuerCredit_c` offsets a new CC purchase (`120k = 50k IssuerCredit + 70k new C_c`), only the **new `70k` liability** moves `Op -> R_c`.
  - **Overdraft Reserve & Sweep Formula (`OD-01 A` / `4881212166` / `#7608051335` / `4884501290`):** On confirmed overdraft payment (`cash_out` from `A` + `od_amt` creating `C_od`): with `avail = 0` for unconsented `Vault`/`Bills` else `P_src`, `cash_take = min(cash_out, avail)`, `cash_deficit = cash_out - cash_take` (`D -cash_deficit`), `rem_avail = avail - cash_take`, **`reserve_add = min(od_amt, rem_avail)`** -> `SourcePocket -(cash_take + reserve_add)` and **`OverdraftReserve +reserve_add`** (`ΔP + ΔD = -cash_out == ΔL`; unfunded overdraft never creates `D`). On subsequent deposit/income `I > 0` into overdrawn `A` (`C_od > 0, R_od >= 0`): `sweep = min(I, C_od)`, `cash_delta = I - sweep` (`= ΔL`), `used_reserve = min(R_od, sweep)`. Allocations adjust by **`OverdraftReserve -used_reserve`** and **`U +(cash_delta + used_reserve)`** (`ΔP + ΔD == ΔL`). On internal transfer `T` from eligible `B` (`F16c`): `unfunded_sweep = sweep - used_reserve`; planned transfer without consent/pocket rejects (`403`/`422`); actual involuntary transfer protects unconsented `Vault`/`Bills` (`avail = 0`), takes `pocket_take = min(P_src, unfunded_sweep)` (`P_src_post >= 0`), and routes `deficit_take = unfunded_sweep - pocket_take` to `D` (`ΔP + ΔD = -sweep == ΔL`).

## `CP04` — Assets, Receivables & Corrections (`D15, D48–D50`)
- **Review Disposition:** **`OD-02 A / OD-04a A ADOPTED (PENDING B06)`**
- **Revisions Incorporated (`FND-01, FND-07`):**
  - **Model A Locked:** Financial ledger retains historical acquisition cost (`H`). `ASSET_VALUATION` / `UNKNOWN` live in immutable `asset_valuations` subledger reconciled to `NW` (`F19/F20` unified; compound net-proceeds disposal when fee deducted before payout: `Dr A 4.4m + Dr Fee 100k + Dr Loss 3.5m / Cr H 8m`).
  - **Partial Disposal Rounding:** Single homogeneous lot (and explicit selected lots) allocates cost via `allocated_cost = floor(remaining_cost * sold_qty / remaining_qty)` using exact rational/decimal arithmetic, assigning exact `remaining_cost` on final unit disposal (`sold_qty == remaining_qty`); remaining valuation adjusts proportionally or is marked `STALE` pending manual refresh.
  - **Receivables (`F21–F23b`):** Added `F22b` (receivable interest income) and `F23b` (recovery of written-off debt via `Income:BadDebtRecovery`, leaving `Q` unchanged).
  - **Corrections & Refunds (`F24, F30, F31`):** `F31` uses `PriorCycleAdjustment` counterpart; active `F24` refund restores original eligible pocket (or `U`) and **never auto-heals `D`** (offers explicit `F07`).
  - **Adopted Policy Defaults:** `OD-04a A` (asset acquisition fee = immediate expense) and `OD-02 A` (active reversal of funds already moved to `Vault` = `PENDING_CORRECTION` until explicit release).

## `CP05` — Timeline, Quota, Cycle & Reward (`D14, D16, D34, D35, D42, D43, D54`)
- **Review Disposition:** **`OD-05 A / FND-15 / FND-16 RESOLVED` (`4881212181`, `4881212193`, `#7608051335`)**
- **Revisions Incorporated:**
  - **Cycle State Separation (`4881212181`):** DB `financial_cycles.status` strictly persists `{DRAFT, ACTIVE, OVERTIME, CLOSED}` with partial unique index **`ON financial_cycles(owner_scope_id) WHERE status NOT IN ('DRAFT', 'CLOSED')`**. `DUE_TODAY` is strictly a derived UI/read status when `cycle_type == 'ANCHOR_PAYDAY' AND status == 'ACTIVE' AND as_of_local_date == target_end_date`.
  - Financial day boundary uses scope IANA timezone (`00:00`); changes apply prospectively at next local midnight. Fixed Horizon inclusive `+1` days logged as intentional delta against `engine.py:148`.
  - **Anti-Farming Invariants (`4881212193` / `#7608051335`):** `Shield XP` requires sustained Vault growth + `net_total_liability_delta <= 0`. **`Recovery XP` on `F07`** requires `D == 0` AND **`net_unrefunded_trigger_deficit_minor = min(episode_peak_deficit, sum_i max(0, trigger_deficit_minor_i - linked_reversal_refund_minor_i)) > 0`** (per-trigger clamped residual isolating unrelated triggers; max 1 grant/cycle), idempotent grant/reversal keys (`sum(revoked_xp) <= original_granted_xp`), cross-cycle negative `reward_event` clawback in active cycle keeping closed cycle snapshots immutable, and debt-reduction `net_debt_reduction > 0` check blocking borrow-repay/refinancing churn. Weekly `SELF_REPORT` cap isolated.
  - **Adopted Policy Defaults (`OD-05`):** `05a A` (`F31` via `U`/`D`), `05b A` (`Life Rhythm` `>=3/7` days/wk + grace), `05c A` (carry-forward reset at close), `05d A` (D16 baseline + deterministic level recompute).

## `CP06` — Sync Edge Conditions (`D21, D23, D25, D56`)
- **Review Disposition:** **`REVISE` (All Engineer-Resolvable under `ADR-0009` + `B03`)**
- **Revisions Incorporated (`FND-08, FND-14`):**
  - Separate **Actual Commands** (`baseScopeVersion` advisory -> `POSTED` or durable `202 NEEDS_RECONCILIATION`) from **Planned/Consent Commands** (strict `expectedLedgerVersion + previewHash` -> `409 STALE_PREVIEW`, requiring re-preview + **new `commandId`**).
  - Separate `ledgerVersion` (canonical ledger mutations) from `feedSequence` (all synchronized changes incl. inbox items).
  - Local outbox enforces strict FIFO causal ordering via `dependsOnCommandId`.
  - **Prohibit pruning financial idempotency records** `(owner_scope_id, idempotency_key)` for active scopes so long-offline retries never double-post.
  - Cursor-expired snapshot bootstrap preserves all pending outbox items and reconciles via `GET /v1/commands/{id}` before retrying.
  - Revoked-device quarantined drafts recover via step-up re-auth on device or explicit passphrase-encrypted export (`W3-04`/`W3-05`); offline access window & provider gates sit in `OD-08`.