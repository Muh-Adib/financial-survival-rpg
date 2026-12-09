# Open Contract Proposals — Consolidated & Independently Reviewed
Status: Independent review applied to `CP01`–`CP06`. Engineer-resolvable revisions from `FND-01`–`FND-08`, `FND-12`–`FND-16` are incorporated below and cross-linked to [DOMAIN-AND-POSTING](DOMAIN-AND-POSTING.md), [ARCHITECTURE-SECURITY](ARCHITECTURE-SECURITY.md), and [OWNER-DECISION-PACKET](OWNER-DECISION-PACKET.md) (`OD-01`–`OD-05`). No executable code or runtime test claims.

## `CP01` — Unidentified Reconciliation & Later Classification (`D44, D45`)
- **Review Disposition:** **`REVISE + OWNER DECISION (OD-03)`**
- **Contract (`F28/F29`):**
  - Distinct `Expense:ReconciliationLoss` and `Income:ReconciliationGain` accounts excluded from ordinary operational P&L metrics and XP eligibility.
  - Adjustment rows track strict remaining `unreclassified_minor` (`>= 0`); linked reclassifications (`sum <= original_adjustment`) reject excess with HTTP `422` (`FND-06`).
  - Reclassifying an adjustment whose original transaction belongs to a `CLOSED` cycle tags the reclassified entry `PriorCycleReclassification` so active-cycle expense reports remain uncorrupted.
  - Non-cash reclassifications supported (`Dr Liability / Cr ReconLoss`, `Dr Asset / Cr ReconLoss`, `Dr ReconGain / Cr B` transfer from B using designated allocation or consented `D`).
  - **Pending Owner Decision (`OD-03`):** Positive `F29` (`+delta`) quarantined in non-spendable `UNCLASSIFIED_REVIEW` hold (Recommended Option A) vs immediately spendable `U` with warning (Option B), plus soft audit/step-up warning threshold.

## `CP02` — Eligibility, Backing & Multiple Pools (`D26, D45, D46, D51`)
- **Review Disposition:** **`ACCEPT FORMULA / REVISE DETAILS`**
- **Verified Formula:** For homogeneous eligible pool `L = sum(P_i) + D` (`P_i >= 0, D <= 0`), conservative per-pool backed capacity before holds is `max(0, P_i + D)` (`<= P_i`). For `k >= 1` positive pools, `sum(P_i + D) = sum(P_i) + kD <= P + D = L` (verified exact). Subtract pool-specific `PendingHold` items (`clamp >= 0`). Never sum alternate maxima across overlapping simulations.
- **Revisions Incorporated (`FND-12`):**
  - Added `F32b` (`eligible -> restricted` freeze/lock) consuming designated source allocation or `D` on involuntary freeze while preserving protected nominal balances.
  - Mixed accounts verify `observed_bank_balance == eligible_position + restricted_position` during statement reconciliation.
  - `PendingHold` formally defined as distinct external authorization/manual reservation with TTL/release, separate from offline pending outbox drafts and `R_c`.

## `CP03` — Partial Settlements, Surplus & Issuer Credit (`D26.1, D47, D48`)
- **Review Disposition:** **`REVISE + OWNER DECISION (OD-01, OD-04b)`**
- **Contract (`F09–F16b, F26–F27c, F40`):**
  - Liability accounts separate `C_c_principal` vs `C_c_accrued_interest_fee`.
  - Settlement consumes `min(R_c, principal_paid)` from card `c`'s own reserve only; zero cross-card reserve offset.
  - **Release Cap (`OD-04b` Rec A):** Voluntary `R_c` surplus release capped strictly at `release <= max(R_c - C_c_principal, 0)`.
  - **Issuer Credit & Purchase Offset (`F27`, `F27c`):** Credit refund exceeding `C_c` or proven cash overpayment creates off-liquidity `IssuerCredit_c` asset (cash overpayment without explicit source falls back to `D -excess`). When `IssuerCredit_c` offsets a new CC purchase (`120k = 50k IssuerCredit + 70k new C_c`), only the **new `70k` liability** moves `Op -> R_c`.
  - **Pending Owner Decision (`OD-01`):** Confirmed bank overdraft `F16` uses Capped Overdraft Reserve (Rec Option A, immediate full HP drop + `F16b` auto-sweep) vs Unreserved Liability (Option B).

## `CP04` — Assets, Receivables & Corrections (`D15, D48–D50`)
- **Review Disposition:** **`REVISE + OWNER DECISION (OD-02, OD-04a)`**
- **Revisions Incorporated (`FND-01, FND-07`):**
  - **Model A Locked:** Financial ledger retains historical acquisition cost (`H`); `ASSET_VALUATION` / `UNKNOWN` live in immutable `asset_valuations` subledger reconciled to `NW` (`F19/F20` unified; compound net-proceeds disposal when fee deducted before payout: `Dr A 4.4m + Dr Fee 100k + Dr Loss 3.5m / Cr H 8m`).
  - **Partial Disposal Rounding:** Single homogeneous lot (and explicit selected lots) allocates cost via `allocated_cost = floor(remaining_cost * sold_qty / remaining_qty)` using exact rational/decimal arithmetic, assigning exact `remaining_cost` on final unit disposal (`sold_qty == remaining_qty`); remaining valuation adjusts proportionally or is marked `STALE` pending manual refresh.
  - **Receivables (`F21–F23b`):** Added `F22b` (receivable interest income) and `F23b` (recovery of written-off debt via `Income:BadDebtRecovery`, leaving `Q` unchanged).
  - **Corrections & Refunds (`F24, F30, F31`):** `F31` uses `PriorCycleAdjustment` counterpart; active `F24` refund restores original eligible pocket (or `U`) and **never auto-heals `D`** (offers explicit `F07`).
  - **Pending Owner Decisions:** `OD-04a` (asset acquisition fee = immediate expense vs capitalize) and `OD-02` (active reversal of funds already moved to `Vault` = `PENDING_CORRECTION` vs controlled `D`).

## `CP05` — Timeline, Quota, Cycle & Reward (`D14, D16, D34, D35, D42, D43, D54`)
- **Review Disposition:** **`REVISE + OWNER DECISION (OD-05)`**
- **Revisions Incorporated (`FND-15, FND-16`):**
  - Financial day boundary uses scope IANA timezone (`00:00`); changes apply prospectively at next local midnight. Anchor `as_of == target_end_date` displays `DUE_TODAY (Day 0)` with conditional survival horizon; `OVERTIME (+1..+N)` starts strictly on `as_of > target_end_date`.
  - Fixed Horizon inclusive `+1` days logged as intentional delta against `engine.py:148`.
  - Anti-farming invariants added: `Shield XP` requires sustained Vault growth + `net_total_liability_delta <= 0`; `Recovery XP` requires verified net total liability reduction or `F07`; weekly `SELF_REPORT` cap isolated; invalid XP revocation bounded by `revoked_xp <= original_granted_xp`.
  - **Pending Owner Decisions (`OD-05`):** `05a` Closed-cycle late unseen actual via `F31` (`U`/`D`); `05b` Formal `Life Rhythm` contract (`>=3/7` meaningful days/wk + grace); `05c` Disciplined quota carry-forward reset at cycle close; `05d` D16 XP baseline + deterministic level recomputation.

## `CP06` — Sync Edge Conditions (`D21, D23, D25, D56`)
- **Review Disposition:** **`REVISE` (All Engineer-Resolvable under `ADR-0009` + `B03`)**
- **Revisions Incorporated (`FND-08, FND-14`):**
  - Separate **Actual Commands** (`baseScopeVersion` advisory -> `POSTED` or durable `202 NEEDS_RECONCILIATION`) from **Planned/Consent Commands** (strict `expectedLedgerVersion + previewHash` -> `409 STALE_PREVIEW`, requiring re-preview + **new `commandId`**).
  - Separate `ledgerVersion` (canonical ledger mutations) from `feedSequence` (all synchronized changes incl. inbox items).
  - Local outbox enforces strict FIFO causal ordering via `dependsOnCommandId`.
  - **Prohibit pruning financial idempotency records** `(owner_scope_id, idempotency_key)` for active scopes so long-offline retries never double-post.
  - Cursor-expired snapshot bootstrap preserves all pending outbox items and reconciles via `GET /v1/commands/{id}` before retrying.
  - Revoked-device quarantined drafts recover via step-up re-auth on device or explicit passphrase-encrypted export (`W3-04`/`W3-05`); offline access window & provider gates sit in `OD-08`.