# Financial Domain and Canonical Posting Matrix — WP0 Closure Update
Sources: `D13–D16, D21, D25–D26.4, D33–D39, D44–D56`, `ADR-0001–0004`, `ADR-0008–0011`, and PRD §§3–9. Resolves engineer-side findings `FND-01`–`FND-07`, `FND-12`, `FND-13`, `FND-15`, `FND-21`. Remaining owner policy choices are isolated cleanly to [OWNER-DECISION-PACKET](OWNER-DECISION-PACKET.md) (`OD-01`–`OD-05`). All examples synthetic IDR; not financial advice.

## Vocabulary and Invariants
- **Owner Scope:** Stable authenticated boundary (`USER` active P0; `PARTY` schema-ready disabled).
- **Accounts & Eligibility (`D51` / `CP02`):**
  - `ON_BUDGET_LIQUID` eligible cash positions enter Liquidity Pool `L = sum(eligible_pos)`.
  - `RESTRICTED` positions (frozen/minimum-balance/escrow) and `OFF_BUDGET` holdings/assets are excluded from `L` and counted once in Net Worth (`NW`). Mixed physical accounts track paired scoped `eligible` + `restricted` positions whose sum equals observed bank balance (reconciliation MUST compare statement total against `eligible + restricted`, avoiding false gaps).
  - `PendingHold`: distinct validated external authorization/manual reservation with lifecycle & expiry, **strictly separate** from offline pending outbox drafts and per-card `R_c`.
- **Virtual Pockets & Deficit (`D13, D45, D46`):**
  - Nominal allocations `P = sum(P_i >= 0)` across `OPERATIONAL`, `BILLS`, `VAULT`, `INVESTMENT`, `UNALLOCATED`, `GOAL`, `CC_PAYMENT_RESERVE`, optional `OVERDRAFT_RESERVE` (`OD-01`), and optional `UNCLASSIFIED_REVIEW` (`OD-03`).
  - `Unfunded Deficit` (`D <= 0`): system contra-allocation, never an asset/liability/spend source.
  - **Main Invariant:** `L = P + D`. Every commit guarantees `sum(pocket_postings.delta_minor) == delta(L)` and `sum(DEBIT) == sum(CREDIT)` per base currency (`IDR`).
  - **Conservative Per-Pool Capacity (`CP02` verified):** For pool `i` with nominal sum `P_i` and pool holds `holds_i`, `effective_cap_i = max(0, max(0, P_i + D) - holds_i)` (clamped `<= P_i`). For disjoint pools `sum_i effective_cap_i <= L`. Reality-first actual expenses post against identified physical source (`D13/D53`), never rejected merely by displayed planning cap.
- **Assets & Net Worth (`D49` / `FND-01` Model A Locked):**
  - **Model A (`CP04`):** Financial ledger stores historical acquisition cost (`H`). Manual dated valuations (including `UNKNOWN` for incomplete items) live in immutable `asset_valuations` subledger reconciled independently to `NW`. Never duplicate cost + unrealized gain in `L` or `NW`.
  - `NW = L + OffBudget_Assets_Valuation + Active_Receivables + IssuerCredit - Actual_Liabilities`. Unknown asset value marks `NW` explicitly incomplete (`UNKNOWN != 0`).
- **Liabilities, Per-Card Reserve & Sub-Balances (`D26.1, D47, FND-05`):**
  - Liability accounts separate `C_c_principal` vs `C_c_accrued_interest_fee`.
  - Per card `c`: reserve `R_c` (`CC_PAYMENT_RESERVE` scoped per card), `Unfunded_CC_Debt_c = max(C_c_principal - R_c, 0)`, aggregate `Unfunded CC = sum_c Unfunded_CC_Debt_c` (zero cross-card netting).
  - Settlement consumes `min(R_c, principal_paid)` from card `c` own reserve; `OD-04b` recommended cap forbids releasing `R_c` below `C_c_principal` (`release <= max(R_c - C_c_principal, 0)`).
  - Proven card overpayment or refund exceeding `C_c` creates `IssuerCredit_c` asset (excluded from `L`, counted in `NW`).
- **Numeric Precision & Timestamps (`D34, D52, FND-10`):**
  - Integer minor units (`IDR` 1 rupiah = 1 minor unit), checked `i64` bounds validated via `i128` (DB `NUMERIC` sums parsed via checked `i128`; JSON decimal strings on wire; Web `BigInt`; zero floats/bools). Asset quantity `DECIMAL(20,8)`.
  - Timestamps: `effective_at` (real event time), `recorded_at` (client/input time), `committed_at` (authoritative server UTC), monotonic `ledger_version` and `feed_sequence`.

## Canonical Posting Matrix (`F01`–`F40` + Required Sub-Cases)
Notation: `Dr/Cr` financial accounts; `P` pocket, `U` Unallocated, `D` Unfunded Deficit; `A, B` eligible on-budget liquid accounts; `C_c` liability; `H` asset holding (historical cost); `Q` receivable; `IssuerCredit_c` off-liquidity card credit asset.

| ID | Typed Event / Conditions | Financial Journal (`Dr` = `Cr`) | Allocation Delta & Invariant Result |
|---|---|---|---|
| `F01` | Opening eligible cash 1m confirmed once | `Dr A 1m` / `Cr Equity:Opening 1m` | `U +1m`; `L +1m`; duplicate key returns ack; distinct second opening rejected/corrected (`FND-04`) |
| `F01b` | Opening existing off-budget / asset holding (`cost` known/unknown, `dated valuation` or `UNKNOWN`) | `Dr H cost` (or `valuation_snapshot` only if cost `UNKNOWN`) / `Cr Equity:Opening` | `ΔL=0, ΔP=0`; `NW` adds latest known valuation or marks incomplete; one-time idempotent (`FND-04`) |
| `F01c` | Opening existing CC / loan / PayLater liability (`principal` + `accrued_interest` optional) | `Dr Equity:Opening` / `Cr C_c (principal + accrued)` | `ΔL=0, ΔP=0`; `R_c=0` until explicit transfer; `NW -liability`; one-time idempotent (`FND-04`) |
| `F01d` | Opening existing confirmed receivable `Q` | `Dr Q` / `Cr Equity:Opening` | `ΔL=0, ΔP=0`; `NW +Q`; one-time idempotent (`FND-04`) |
| `F02` | Actual income / salary 5m (`expected` = no post) | `Dr A 5m` / `Cr Income 5m` | `U +5m` (`Payday`: previews `payday_deficit_recovery_opt_in` pre-fill per `OD-04c`); `NW +5m` |
| `F03` | Cash expense food 50k (`Op` sufficient) | `Dr Expense:Food 50k` / `Cr A 50k` | `Op -50k`; `L -50k`; `NW -50k` |
| `F04` | Cash overspend 250k (`Op 100k`, `A 1m` sufficient) | `Dr Expense:Food 250k` / `Cr A 250k` | `Op -100k -> 0`, `D -150k`; `Vault/Bills` untouched; `L 1m -> 750k`; triggers `OPERATIONAL_HP_DEPLETED` (pool) + `LIQUIDITY_ALLOCATION_DEFICIT` |
| `F05` | Internal transfer 500k `A->B`, fee 2.5k deducted from source `A` | `Dr B 500k + Dr Expense:Fee 2.5k` / `Cr A 502.5k` | Principal neutral; `FrictionPocket -min(2.5k, p)` + `D` fallback (`Default Friction Pocket` validated non-protected `FND-21`); `L -2.5k` |
| `F05b` | Internal transfer 500k `A->B`, fee 2.5k deducted at destination `B` (top-up) | `Dr B 497.5k + Dr Expense:Fee 2.5k` / `Cr A 500k` | Principal neutral; `FrictionPocket -min(2.5k, p)` + `D` fallback; `L -2.5k` (`FND-21`) |
| `F06` | Reallocation `Op->Vault 300k` or consented `Vault->Op` or surplus `R_c` release (`<= max(R_c - C_c_principal, 0)`) | `none` | `Source -300k`, `Target +300k` (protected source requires `previewHash` + `consentToken`); `ΔL=0, NW` unchanged |
| `F07` | Explicit deficit recovery `r <= -D` from eligible pocket `U`/`Op`/`Vault(consented)` | `none` | `Pocket -r`, `D +r -> 0`; `ΔL=0, NW` unchanged; resolves `LIQUIDITY_ALLOCATION_DEFICIT` when `D == 0` |
| `F08` | Actual bank admin fee 15k (`Friction 5k`) | `Dr Expense:BankFee 15k` / `Cr A 15k` | `Friction -5k -> 0`, `D -10k`; `L -15k`, `NW -15k` |
| `F09` | Actual CC purchase 200k (`Op 50k`; eligible sources: `Op`, `U`, `Goal`, or explicitly consented `Bills`/`Investment`) | `Dr Expense 200k` / `Cr C_c_principal 200k` | `Source -50k`, `R_c +50k`; `ΔL=0`, `NW -200k`, `Unfunded_CC_c +150k` |
| `F10` | CC principal payment 200k (`R_c = 50k`, `A` sufficient) | `Dr C_c_principal 200k` / `Cr A 200k` | `R_c -50k`, `D -150k` (unless explicit pocket funding selected); other cards unchanged; `NW` neutral |
| `F11` | Multi-card isolation: Card A 1m/`R_A 800k`, Card B 500k/`R_B 500k`; settle A 1m | `Dr C_A_principal 1m` / `Cr A 1m` | `R_A -800k`, `D -200k`; `R_B 500k` untouched; both `Unfunded_CC = 0` |
| `F12` | PayLater actual confirmed purchase 1.2m (approval/limit alone = no post) | `Dr Expense` or `Dr H 1.2m` / `Cr C_paylater_principal 1.2m` | `ΔL=0` (not locked into `R_c`); linked to `Commitment` schedule; `NW -1.2m` if expense, neutral if asset |
| `F13` | Installment payment: 400k principal + 20k unaccrued interest | `Dr C_principal 400k + Dr Expense:Interest 20k` / `Cr A 420k` | `Bills -min(420k, p_bills)` + `D` fallback; `NW -20k` |
| `F14` | Cash loan borrowing received 500k | `Dr A 500k` / `Cr C_loan_principal 500k` | `U +500k`; `L +500k`, `NW` neutral; zero ordinary income & zero XP |
| `F15` | Loan principal repayment 250k | `Dr C_loan_principal 250k` / `Cr A 250k` | Designated allocation `-min(250k, p)` + `D` fallback; `NW` neutral |
| `F16` | Confirmed overdraft payment 150k (`A 100k` cash + `50k` confirmed overdraft; `OD-01` pending owner selection) | `Dr Expense 150k` / `Cr A 100k + Cr C_overdraft 50k` | **OD-01 Rec (A):** cash `min(100k, Op)` + overdraft `min(50k, rem_Op)` -> `OverdraftReserve +50k` (zero phantom HP). **Alt (B):** max `100k` cash only from `Op`; `D` on cash shortfall |
| `F16b` | Subsequent deposit/income 200k into Account `A` carrying `50k` overdraft (`FND-03`) | `Dr C_overdraft 50k + Dr A 150k` / `Cr Income 200k` | Under `OD-01 A`: `OverdraftReserve -50k`, `U +150k` (`ΔL=+150k == ΔP`). Under `OD-01 B`: `Bills/U` explicit allocation; never double-charges HP |
| `F17` | Observed actual outflow 150k vs recorded `A 100k`, source unknown | `none` until resolved | Persisted durably (`202 NEEDS_RECONCILIATION`) in inbox with provenance; zero negative cash |
| `F18` | Asset purchase 1m from `Investment` or dedicated `Goal` pocket (`OD-04a` fee rule) | `Dr H 1m` (+ optional `Dr Expense:AcqFee` if `OD-04a=A`) / `Cr A (1m + fee)` | `Investment`/`Goal -1m` (-fee if `OD-04a=A`); `NW` neutral on principal; mixed cash+loan (`D26.3` motor) combines `F14/F18` atomically |
| `F18b` | Dedicated `Goal` asset purchase (e.g. laptop 8m from Goal pocket) (`D33`, `FND-21`) | `Dr H 8m` / `Cr A 8m` | `GoalPocket -8m`; goal progress switches to asset ownership/milestone completed without deleting completion history |
| `F19` | Manual dated asset valuation update (cost 1m -> 1.2m, or `UNKNOWN`) (`FND-01` **Model A Locked**) | `none` in financial ledger (`ASSET_VALUATION` immutable subledger event) | `ΔL=0, ΔP=0`; `NW` projection updates once (`+200k` or marks `NW` incomplete if `UNKNOWN`); zero cash/income/XP |
| `F20` | Full & partial asset disposal (Model A: cost 8m, val 5m, gross 4.5m, fee 100k net-deducted) (`FND-01`) | Net proceeds: `Dr A 4.4m + Dr Expense:DispFee 100k + Dr RealizedLoss 3.5m` / `Cr H 8m` (or gain `Cr RealizedGain`; partial lot: `floor(rem_cost * sold_qty / rem_qty)`, exact remainder on final unit) | `U +4.4m`; retires 5m valuation projection -> `NW -600k` vs latest valuation (`-3.6m` lifetime, zero double loss) |
| `F21` | Confirm enforceable loan receivable 1m | `Dr Q 1m` / `Cr A 1m` | Designated eligible pocket `-min(1m, p)` + `D` fallback; `NW` neutral |
| `F22` | Collect receivable principal 400k | `Dr A 400k` / `Cr Q 400k` | Restores original active eligible pocket (or `U` if closed/archived); `ΔL=+400k`; zero ordinary income |
| `F22b` | Collect confirmed interest earned on receivable 40k (`FND-07`) | `Dr A 40k` / `Cr Income:ReceivableInterest 40k` | `U +40k`; `NW +40k` |
| `F23` | Confirmed partial receivable write-off 200k (overdue alone != write-off) | `Dr Expense:BadDebt 200k` / `Cr Q 200k` | `ΔL=0, ΔP=0`; `NW -200k`; zero second HP deduction; remaining `Q=400k` |
| `F23b` | Subsequent recovery of previously written-off receivable 100k (`FND-07`) | `Dr A 100k` / `Cr Income:BadDebtRecovery 100k` | `U +100k`; `NW +100k`; `Q` unaffected (no double principal reduction) |
| `F24` | Actual cash refund 100k linked to original expense (`<= remaining_refundable`; anti-double-recovery) | `Dr A 100k` / `Cr OriginalExpense 100k` | Active cycle: original eligible pocket `+100k` (or `U` if archived/closed); **never auto-edits `D`** (if `D < 0`, prompt explicit `F07` recovery); `NW +100k` |
| `F25` | Cashback 10k to liquid account (distinct from expense refund) | `Dr A 10k` / `Cr Income:Cashback 10k` | `U +10k`; `NW +10k` |
| `F25b` | Statement cashback 10k credited directly to CC `c` (`FND-21`) | `Dr C_c_principal 10k` / `Cr Income:Cashback 10k` | `ΔL=0`; `R_c` excess becomes releasable per `OD-04b` cap; `NW +10k` |
| `F26` | Actual CC refund 100k while `C_c >= 100k` | `Dr C_c_principal 100k` / `Cr OriginalExpense 100k` | `ΔL=0`; excess `R_c` above `C_c_principal` eligible for explicit release (`F06`); `NW +100k` |
| `F27` | Actual card overpayment/refund above liability (`excess > 0`) (`CP03`) | Refund: `Dr C_c up to C_c + Dr IssuerCredit_c excess` / `Cr Expense`. Cash overpay: `Dr C_c + Dr IssuerCredit_c` / `Cr A` | Excluded from `L`; cash overpayment consumes `R_c` + explicit funding (or `D -excess` fallback); never nets other cards |
| `F27c` | Subsequent CC purchase 120k offset by existing `IssuerCredit_c 50k` (`FND-05`) | `Dr Expense 120k` / `Cr IssuerCredit_c 50k + Cr C_c_principal 70k` | Only new liability `70k` moves `min(70k, Op)` to `R_c` (avoids double HP hit); `ΔL=0` |
| `F28` | Confirmed negative unexplained reconciliation `-650k` (`unreclassified_minor = 650k` tracked) | `Dr Expense:ReconciliationLoss 650k` / `Cr A 650k` (excluded from operational P&L & XP) | `D -650k`; protected nominal untouched; `NW -650k`; later linked reclass (`<= unreclassified_minor`) uses `PriorCycleReclassification` tag if original cycle `CLOSED` (`FND-06`) |
| `F29` | Confirmed positive unexplained reconciliation (`+delta`, `unreclassified_minor = delta`) | `Dr A delta` / `Cr Income:ReconciliationGain delta` (excluded from operational P&L & XP) | **OD-03 Rec (A):** `UNCLASSIFIED_REVIEW +delta` (non-spendable hold until classified). **Alt (B):** `U +delta` w/ warning. Later reclass as `Transfer from B` (`Cr B`, `ΔL=-delta` from hold/`U`/`D`) or `Loan` (`Cr C_loan`) or `Income` |
| `F30` | Active-cycle correction (500k recorded -> 50k actual; net effect validated atomically) | Linked `REVERSAL` + `REPLACEMENT` (`effective_at` preserved, `recorded_at` new) | Restores `+450k` cash & allocation if feasible. **If reversing income moved to `Vault/Bills` (`OD-02`):** Rec (A) parks `PENDING_CORRECTION`; Alt (B) explicit `D` with consent |
| `F31` | Closed-cycle correction / late unseen actual (`OD-05a`) delta `+100k` or `-100k` (`FND-07`) | Linked delta journal in active cycle using `Equity/Adjustments:PriorCycleAdjustment` counterpart | `+100k`: `U +100k` (never auto-heals `D` without explicit `F07` recovery); `-100k`: `U` or `D` per `OD-05a`; closed snapshot immutable |
| `F32` | Restricted / off-budget principal 5m confirmed converted to eligible cash `A` | `Dr A 5m` / `Cr OffBudgetOrRestricted 5m` (plus separate interest/fee postings) | `U +5m`; `ΔL=+5m`, `NW` neutral on principal; zero new income (`FND-21` typo fixed) |
| `F32b` | Eligible cash 1m becomes restricted/frozen (`eligible -> restricted`) (`FND-12`) | `Dr Account:Restricted 1m` / `Cr Account:Eligible 1m` | Designated pocket `-1m` (or `D` fallback if involuntary freeze preserving protected nominal); `ΔL=-1m`, `NW` neutral |
| `F33` | Foreign purchase confirmed actual cash debit `IDR 160k + fee 5k` (USD metadata only) | `Dr Expense 160k + Dr Expense:FXFee 5k` / `Cr A 165k` | Designated pocket / `D`; `L -165k`; no indicative FX rate posted |
| `F33b` | Foreign purchase paid via IDR Credit Card confirmed `IDR 160k + FX fee 5k` (`FND-21`) | `Dr Expense 160k + Dr Expense:FXFee 5k` / `Cr C_c_principal 165k` | `Op -> R_c` up to `165k`; `ΔL=0`, `NW -165k`; USD metadata preserved |
| `F34` | Split cash + CC expense (`100k cash + 200k CC` from `Op 150k`) (`FND-02`) | Atomic multi-leg balanced journal (`Dr Expense 300k` / `Cr A 100k + Cr C_c 200k`) | **Deterministic Order Locked:** Cash leg(s) execute FIRST (`Op -100k -> 50k`), CC reserve leg(s) execute SECOND (`Op -50k -> 0, R_c +50k`), yielding `D=0, UnfundedCC=150k` |
| `F35` | Goal funding, pause, or cancellation | `none` | Consented pocket transfers (`F06`) only; funded != completed; cancel/pause performs zero auto-transfers |
| `F36` | Actual payment linked to scheduled commitment / bill / goal (`FND-21`) | Appropriate `F03/F10/F13/F15/F18b` journal | Linked via 1-to-many `commitment_settlement_links` (`sum(linked) <= commitment_amount`); updates `UNPAID->PARTIAL->PAID` |
| `F37` | Planned / forecast / simulation / pending inbox draft | `none` | Zero ledger, allocation, HP, NW, or financial XP effects until confirmed |
| `F38` | Confirm Financial Cycle close / open transition | `none` (unless explicit consented `F06` reallocation / `F02` payday in atomic group) | Locks closed snapshot at `committed_ledger_version` + `unresolved_ids` + carry-forward + `Life Rhythm`; zero auto-sweep/reset |
| `F39` | Duplicate / network timeout retry with identical `(scope, key, canonical_payload_hash)` | `none` (returns durable stored ack) | Zero duplicate postings; changed payload hash with same key rejects `409 IDEMPOTENCY_PAYLOAD_MISMATCH`; permanently retained |
| `F40` | Previously accrued interest vs actual interest payment | Accrual: `Dr Expense:Interest` / `Cr C_accrued`. Cash payment: `Dr C_accrued` / `Cr A` | `Bills/D` debited at cash payment only (zero duplicate expense); `C_c_principal` vs `C_c_accrued` tracked separately |

## Lifecycles and Time Boundaries (`FND-13`, `FND-15`)
- **Inbox States:** `CAPTURED -> NEEDS_REVIEW -> CONFIRMED -> PENDING_SYNC -> POSTED` | `NEEDS_RECONCILIATION` | `DISMISSED_DUPLICATE_OR_NON_EVENT`. Actual observations never dropped silently due to low recorded cash.
- **Cycle & Date Semantics (`B02` / `OD-05`):**
  - States: `DRAFT -> ACTIVE -> DUE_TODAY (anchor target_end_date) -> OVERTIME (as_of > target_end_date) -> CLOSED`. One active/overtime cycle per scope enforced by partial unique index.
  - Anchor Cycle: On `as_of == target_end_date`, cycle displays **`DUE_TODAY` (Day 0 awaiting payday)** using conditional survival horizon rather than mislabeling morning hours as `Overtime +1`; `OVERTIME (+1..+N)` starts strictly when `as_of > target_end_date`.
  - Fixed Horizon: `remaining_days = (target_end_date - as_of).days + 1` on `[start_date, target_end_date]` (explicit intentional parity delta vs historical `engine.py:148`, logged in `W1-01`/`W1-04`).
  - Disciplined Mode (`OD-05c`): Daily allowance + accumulated unspent carry-forward (capped by pool effective backing), resetting carry-forward quota on confirmed cycle close while pocket cash stays intact. Tagging an expense `Essential` **still deducts real cash/pocket balances** and exempts only gameplay variance / `Survival XP` penalties.
  - Timezone: Explicit IANA zone per scope; changes take effect next financial local midnight (`00:00`) prospectively; DST transitions use calendar dates, never 24h seconds arithmetic.
- **`RecoveryEvent` Aggregation Contract (`FND-13`):**
  - `OPERATIONAL_HP_DEPLETED`: opens/remains `OPEN` at **`HP Pool` level** when `effective_pool_hp == 0` (individual zero sub-pocket inside positive pool shows a pocket alert, not full-pool depletion).
  - `LIQUIDITY_ALLOCATION_DEFICIT`: **one aggregate active record per scope** (`deficit_amount = -D > 0`) referencing all contributing `trigger_tx_ids` and partial `recovery_tx_ids`; transitions to `RESOLVED` strictly when `D == 0`.
