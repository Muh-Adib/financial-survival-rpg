# `W0-01` Reviewed Balanced Golden Vectors (`B06` Closure — `28` Vectors)

- **Purpose:** Complete, mathematically specified financial, concurrency/cycle, anti-farming, and Net Worth vectors resolving all **5 `B06` independent review threads** (`4881212166`, `4881212175`, `4881212181`, `4881212193`, `4881212202`) from [`#7#issuecomment-7606942091`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7606942091) plus exact-SHA follow-up corrections (`#7#issuecomment-7608051335`).
- **Machine-Readable Companion File:** [`docs/wp0/w0_01_b06_vectors.v1.json`](./w0_01_b06_vectors.v1.json) (`28` vectors across all `5` groups: `9 + 4 + 3 + 6 + 6 = 28`) verified by spec-only self-check [`docs/wp0/verify_w0_01_spec.py`](./verify_w0_01_spec.py).
- **Important Gate Disclaimer:** These checks are **`W0-01` spec-only self-checks** (NOT independent runtime tests). **`W1-04`** (`spec/golden/financial_posting_corpus.v1.json`) remains the mandatory downstream dependency after `B06` / `G0` approval, where these vectors must execute across Rust/PG16, Python oracle, Dart, and TypeScript `BigInt` before implementing `W2-03`–`W2-08` or `W5-01`.
- **Units:** All currency quantities are integer **IDR minor units** (`1 = Rp 1`).

---

## Group 1 — `F16b / F16c` Overdraft Deposit & Transfer Sweep (`9` Vectors — Thread `4881212166`, `FND-03`, `#7608051335`)

**Closed-form formula:** Given overdrawn account `A` (`C_od > 0`, `R_od >= 0`):
- **Deposit `I > 0` (`F16b`):** `sweep = min(I, C_od)`, `cash_delta = I - sweep` (`= ΔL`), `used_reserve = min(R_od, sweep)`. Allocations: `OverdraftReserve -used_reserve`, `U +(cash_delta + used_reserve)`.
- **Internal Transfer `T > 0` (`F16c`):** `sweep = min(T, C_od)`, `cash_delta = T - sweep`, `used_reserve = min(R_od, sweep)`, `unfunded_sweep = sweep - used_reserve`.
  - **Planned (`F16c_PLANNED`):** Unconsented protected source (`Vault`/`Bills`) rejects `403 PROTECTED_POCKET_CONSENT_REQUIRED`; insufficient designated pocket (`P_src < unfunded_sweep`) rejects `422 INSUFFICIENT_SOURCE_POCKET`.
  - **Actual Confirmed (`F16c_ACTUAL`):** Unconsented protected `Vault`/`Bills` NEVER debited (`avail = 0`). For eligible/consented source `P_src >= 0`: `pocket_take = min(P_src, unfunded_sweep)`, `deficit_take = unfunded_sweep - pocket_take` -> `OverdraftReserve -used_reserve`, `SourcePocket -pocket_take` (`P_src_post >= 0`), `D -deficit_take` (`ΔP + ΔD = -sweep == ΔL`, accumulating cleanly onto preexisting `D <= 0`).

| Vector ID | Pre-State | Event | Journal (`Dr = Cr`) | Allocation Delta & Post-State | Invariant Check |
|---|---|---|---|---|---|
| **`V-B06-01a`** *(Full reserve)* | `B=500k, A=-50k (L=500k)`, `Op=450k, R_od=50k, D=0`, `C_od=50k` | `F16b`: Income `200k` into `A` | `Dr C_od 50k + Dr A 150k / Cr Income 200k` (`200k=200k`) | `R_od -50k -> 0`, `U +200k` (`Op=450k, U=200k -> L=650k`, `C_od=0`) | `ΔL=+150k`, `ΔP=-50k+200k=+150k == ΔL`, `ΔNW=+200k` |
| **`V-B06-01b`** *(Partial reserve)* | `B=500k, A=-50k (L=500k)`, `Op=480k, R_od=20k, D=0`, `C_od=50k` | `F16b`: Income `200k` into `A` | `Dr C_od 50k + Dr A 150k / Cr Income 200k` (`200k=200k`) | `R_od -20k -> 0`, `U +170k` (`Op=480k, U=170k -> L=650k`, `C_od=0`) | `ΔL=+150k`, `ΔP=-20k+170k=+150k == ΔL`, `ΔNW=+200k` |
| **`V-B06-01c`** *(Zero reserve)* | `B=500k, A=-50k (L=500k)`, `Op=500k, R_od=0, D=0`, `C_od=50k` | `F16b`: Income `200k` into `A` | `Dr C_od 50k + Dr A 150k / Cr Income 200k` (`200k=200k`) | `R_od 0`, `U +150k` (`Op=500k, U=150k -> L=650k`, `C_od=0`) | `ΔL=+150k`, `ΔP=+150k == ΔL`, `ΔNW=+200k` |
| **`V-B06-01d`** *(Partial deposit < `C_od`)* | `B=500k, A=-50k (L=500k)`, `Op=450k, R_od=50k, D=0`, `C_od=50k` | `F16b`: Income `30k` into `A` | `Dr C_od 30k / Cr Income 30k` (`30k=30k`) | `R_od -30k -> 20k`, `U +30k` (`C_od=20k, R_od=20k, L=500k`) | `ΔL=0`, `ΔP=-30k+30k=0 == ΔL`, `ΔNW=+30k` |
| **`V-B06-01e`** *(`F16c` actual sufficient `Op`)* | `B=100k, A=-50k (L=100k)`, `Op=80k, R_od=20k, D=0`, `C_od=50k` | `F16c_ACTUAL`: Transfer `100k` `B -> A` (`Op`) | `Dr C_od 50k + Dr A 50k / Cr B 100k` (`100k=100k`) | `R_od -20k -> 0`, `Op -30k -> 50k` (`B=0, A=+50k -> L=50k`) | `ΔL=-50k`, `ΔP=-20k-30k=-50k == ΔL`, `ΔNW=0` |
| **`V-B06-01f`** *(`F16c` planned reject)* | `B=130k, A=-50k (L=130k)`, `Op=10k, Vault=100k, R_od=20k, D=0`, `C_od=50k` | `F16c_PLANNED`: Transfer `50k` from `Op` (short) OR unconsented `Vault` | `none` (atomic rejection) | Rejected: `422 INSUFFICIENT_SOURCE_POCKET` (`Op=10k < 30k`); `403 PROTECTED_POCKET_CONSENT_REQUIRED` (`Vault`) | Zero negative pocket; `Vault` protected; zero mutation |
| **`V-B06-01g`** *(`F16c` actual involuntary split)* | `B=130k, A=-50k (L=130k)`, `Op=10k, Vault=100k, R_od=20k, D=0`, `C_od=50k` | `F16c_ACTUAL`: Involuntary transfer `50k` (`Op` designated) | `Dr C_od 50k / Cr B 50k` (`50k=50k`) | `R_od -20k -> 0`, `Op -10k -> 0`, `D -20k -> -20k`, `Vault=100k` untouched (`L=80k`) | `Op >= 0`, `ΔP+ΔD=-30k-20k=-50k == ΔL`, `P+D=80k == L` |
| **`V-B06-01h`** *(`F16c` actual w/ preexisting `D`)* | `B=100k, A=-50k (L=100k)`, `Op=10k, Vault=110k, R_od=20k, D=-40k`, `C_od=50k` | `F16c_ACTUAL`: Involuntary transfer `50k` (`Op` designated) | `Dr C_od 50k / Cr B 50k` (`50k=50k`) | `R_od -20k -> 0`, `Op -10k -> 0`, `D -20k -> -60k`, `Vault=110k` untouched (`L=50k`) | `P+D=110k-60k=50k == L`; preexisting `D` preserved |
| **`V-B06-01i`** *(`F16c` actual protected `Vault` boundary)* | `B=130k, A=-50k (L=130k)`, `Op=10k, Vault=100k, R_od=20k, D=0`, `C_od=50k` | `F16c_ACTUAL`: `50k` targeting `Vault` (`consent=false` vs `consent=true`) | `Dr C_od 50k / Cr B 50k` (`50k=50k`) | `consent=false`: `Vault=100k` untouched, `R_od=0, D=-30k`; `consent=true`: `Vault=70k, R_od=0, D=0` | Protected `Vault` NEVER silently debited; `P+D=80k == L` in both |

---

## Group 2 — Component-Aware Card Refund Waterfall (`4` Vectors — Thread `4881212175`, `FND-05 / F25b / F26 / F26b / F27`)

**Rules:** `p_app = min(X, C_c_principal)`, `a_app = min(X - p_app, C_c_accrued)`, `ic = X - p_app - a_app` for refunds/cashback (`F25b`, `F26`, `F27`). Interest/fee waiver (`F26b`) debits `C_c_accrued` first. Never deduct `R_c` during refund; user may explicitly release up to `max(R_c - C_c_principal_new, 0)` afterward.

| Vector ID | Pre-State | Event | Journal (`Dr = Cr`) | Post-State | Invariant Check |
|---|---|---|---|---|---|
| **`V-B06-02a`** *(Mixed principal + accrued refund)* | `C_c_prin=50k, C_c_accr=100k` (`C_c_tot=150k`), `R_c=50k, IssuerCredit=0` | `F26`: Merchant refund `100k` on Card `c` | `Dr C_c_prin 50k + Dr C_c_accr 50k / Cr Exp 100k` (`100k=100k`) | `C_c_prin=0`, `C_c_accr=50k`, `R_c=50k` (`50k` releasable via `F06`), `IssuerCredit=0` | `C_c_prin >= 0`, `C_c_accr >= 0`, `ΔL=0`, `ΔNW=+100k` |
| **`V-B06-02b`** *(Refund exceeding total liability)* | `C_c_prin=50k, C_c_accr=100k` (`C_c_tot=150k`), `R_c=50k, IssuerCredit=0` | `F27`: Merchant refund `180k` on Card `c` | `Dr C_c_prin 50k + Dr C_c_accr 100k + Dr IssuerCredit_c 30k / Cr Exp 180k` (`180k=180k`) | `C_c_prin=0, C_c_accr=0, IssuerCredit_c=30k`, `R_c=50k` (`50k` releasable via `F06`) | `C_c >= 0`, `IssuerCredit_c` excluded from `L`, `ΔNW=+180k` |
| **`V-B06-02c`** *(Interest/fee waiver)* | `C_c_prin=120k, C_c_accr=40k, R_c=100k` | `F26b`: Issuer fee waiver `50k` | `Dr C_c_accr 40k + Dr C_c_prin 10k / Cr Exp:Int 50k` (`50k=50k`) | `C_c_accr=0, C_c_prin=110k` (`max(100k - 110k, 0) = 0` releasable from `R_c`) | Accrued cleared first; `C_c >= 0`, `R_c <= C_c_prin` release cap preserved |
| **`V-B06-02d`** *(Statement cashback)* | `C_c_prin=5k, C_c_accr=20k, R_c=5k` | `F25b`: Statement cashback `10k` | `Dr C_c_prin 5k + Dr C_c_accr 5k / Cr Inc:CB 10k` (`10k=10k`) | `C_c_prin=0, C_c_accr=15k, R_c=5k` (`5k` releasable via `F06`) | `C_c >= 0`, `ΔL=0`, `ΔNW=+10k` |

---

## Group 3 — Open-Cycle Uniqueness & Derived `DUE_TODAY` (`3` Vectors — Thread `4881212181`, `FND-15 / F38`)

**Rules:** DB `financial_cycles.status` enum contains ONLY `{'DRAFT', 'ACTIVE', 'OVERTIME', 'CLOSED'}` with partial unique index `WHERE status NOT IN ('DRAFT', 'CLOSED')`. `DUE_TODAY` is derived deterministically at read time.

| Vector ID | Pre-State | Event / Query | Expected DB / API Result | Invariant Check |
|---|---|---|---|---|
| **`V-B06-03a`** *(Anchor day `DUE_TODAY`)* | Cycle `cyc_1` (`ANCHOR_PAYDAY`, `persisted_status='ACTIVE'`, `target_end_date='2026-12-25'`); second open cycle `cyc_2` attempted on `2026-12-25` | 1. `GET /v1/snapshot?as_of=2026-12-25` <br> 2. `POST /v1/cycles` (`status='ACTIVE'`) | 1. Snapshot returns `persisted_status: "ACTIVE"`, **`display_status: "DUE_TODAY"`**, `overtime_days: 0` (zero DB update needed). <br> 2. Second open cycle rejected **`409 OPEN_CYCLE_EXISTS`** by `uq_one_open_cycle_per_scope`. | Zero concurrent open cycles allowed on anchor date |
| **`V-B06-03b`** *(Next-day `OVERTIME` transition)* | `cyc_1` remains `persisted_status='ACTIVE'`, `target_end_date='2026-12-25'` (unclosed) | 1. Day rolls to `2026-12-26` (`ACTIVE -> OVERTIME` transition) <br> 2. Concurrent `POST /v1/cycles` (`ACTIVE`) | 1. `cyc_1` updates in-place to `persisted_status='OVERTIME'`, `overtime_days=1` without constraint self-conflict. <br> 2. New cycle fails **`409 OPEN_CYCLE_EXISTS`**. | Continuous single-open-cycle uniqueness across `ACTIVE` -> `OVERTIME` |
| **`V-B06-03c`** *(Guided close & next cycle)* | `cyc_1` (`OVERTIME`) closed atomically (`status='CLOSED'`) | 1. `POST /v1/cycles/close` (`cyc_1`) <br> 2. `POST /v1/cycles` (`cyc_2`, `'ACTIVE'`) | `cyc_1` becomes immutable `CLOSED` snapshot; `cyc_2` opens `ACTIVE` (`201 Created`) cleanly. | Closed cycle immutable; clean open cycle slot transfer |

---

## Group 4 — `Recovery XP` Per-Trigger Residual, Idempotency, Cross-Cycle Clawback & Refinancing (`6` Vectors — Thread `4881212193`, `FND-16 / D16 / D43`, `#7608051335`)

**Rules:** Each deficit trigger `i` tracks `trigger_residual_i = max(0, trigger_deficit_minor_i - linked_reversal_refund_minor_i)`, and `net_unrefunded_trigger_deficit_minor = min(episode_peak_deficit_minor, sum_i trigger_residual_i)`. `Recovery XP` (`+25 XP`) requires `D == 0 AND net_unrefunded_trigger_deficit_minor > 0` (`max 1/cycle`) OR verified net debt reduction (`total_debt_start - total_debt_end > 0`). Grant & reversal keys are idempotent (`sum(revoked) <= original_granted`), and post-close clawbacks append negative `reward_events` in the active cycle without mutating closed snapshots.

| Vector ID | Step Sequence | Post-Sequence Balances & Episode State | Expected XP & Level Delta | Invariant Check |
|---|---|---|---|---|
| **`V-B06-04a`** *(Adversarial Round-Trip `F04 -> F24 -> F07`)* | Start `L=200k, Op=100k, Vault=100k, D=0, XP=100`: `tx_1` (`F04 200k`) -> `tx_2` (`F24 200k` on `tx_1`) -> `tx_3` (`F07 100k Op->D`) | `L=200k, Op=100k, Vault=100k, D=0`, episode `RESOLVED`, `net_unrefunded=0` | **`Recovery XP = 0`**; `XP=100` | Blocks infinite `F04->F24->F07` farming (`0 XP`) |
| **`V-B06-04b`** *(Post-`F07` Clawback + Duplicate Reversal Idempotency)* | Start `XP=100`: `tx_1` (`F04 200k`) -> `tx_2` (`F07 100k`, `+25 XP`) -> `tx_3` (`F24 200k` on `tx_1`, key `rev_1`) -> duplicate retry (`rev_1`) | `D=0, L=200k`, single `-25 XP` compensating event (`duplicate_clawbacks=0`) | `XP = 100 + 25 - 25 = 100` (`revoked=25 <= granted=25`) | Reversal idempotency prevents double revocation |
| **`V-B06-04c`** *(Genuine Recovery + Cycle Cap)* | Start `XP=100` in `cyc_1`: genuine `F04 200k` -> `F02 +500k` -> `F07 100k` -> second genuine `F04 300k` -> `F07 300k` | Episode 1 `+25 XP`; Episode 2 `0 XP` (cycle cap) | `XP = 125` (`+25` once per cycle) | Genuine unrefunded recovery capped `1/cycle` |
| **`V-B06-04d`** *(Multi-Trigger Isolation + Partial Refund)* | Start `XP=100`: `tx_1` (`F04` creates `100k` deficit) + `tx_2` (`F04` creates `50k` deficit) -> `tx_3` (`F24 200k` on `tx_1`) -> `tx_4` (`F24 20k` partial on `tx_2`) -> `tx_5` (`F07` clears `D=0`) | `trigger_residual_1 = max(0, 100k - 200k) = 0`; `trigger_residual_2 = 50k - 20k = 30k`; `net_unrefunded = 30k > 0` | **`+25 Recovery XP`** (`XP=125`) | `tx_1` over-refund NEVER consumes unrelated `tx_2` deficit |
| **`V-B06-04e`** *(Cross-Cycle Clawback + Level Recompute)* | Start `XP=80` (Level 1, threshold `100`): in `cyc_1`, `F04 200k` -> `F07 100k` (`+25 XP -> XP=105`, Level 2) -> `cyc_1 CLOSED` -> in `cyc_2`, late `F24/F31 200k` on `tx_1` | `cyc_1` `closed_snapshot` stays immutable (`xp=105, level=2`); `cyc_2` appends `-25 XP` `reward_event` | `XP = 80`, **`Level recomputed 2 -> 1`** (`OD-05d`) | Closed snapshot immutable; cross-cycle append-only clawback |
| **`V-B06-04f`** *(Refinancing / Borrow-Repay Churn)* | Start `A=500k, C_loan=500k, XP=100`: `tx_1` (`F14` borrow `500k` -> debt `1m`) -> `tx_2` (`F15` repay `500k` -> debt `500k`) (and reverse order within window) | `total_debt_start = 500k`, `total_debt_end = 500k`, `net_debt_reduction = 0` | **`Recovery XP = 0`** (`XP=100`) | Borrow-repay / refinancing churn earns zero debt-reduction XP |

---

## Group 5 — Restricted & Off-Budget Cash Net Worth Parity (`6` Vectors — Thread `4881212202`, `FND-12`, `#7608051335`)

**Formula:** `NW = L + Restricted_Cash + OffBudget_Assets_Valuation + Active_Receivables + IssuerCredit - Actual_Liabilities` (`nw_incomplete = true` when any item has `UNKNOWN` valuation). `F32` / `F32b` mutate **only** `Restricted_Cash`; `F32c` mutates **only** `OffBudget_Assets_Valuation` (never `Restricted_Cash`).

| Vector ID | Pre-State | Event | Journal (`Dr = Cr`) | Post-State | NW Check (`ΔNW`) |
|---|---|---|---|---|---|
| **`V-B06-05a`** *(Voluntary `F32b` freeze)* | `L=2m (Op=1m, Vault=1m)`, `Rest=0, OffBudget=0`, `NW=2m` | `F32b`: Freeze `1m` `A_elig -> A_restr` (`Op`) | `Dr A_restr 1m / Cr A_elig 1m` | `L=1m (Op=0, Vault=1m)`, `Rest=1m, OffBudget=0`, `NW=2m` | **`ΔNW = 0`** (`ΔL=-1m, ΔRest=+1m`) |
| **`V-B06-05b`** *(Involuntary `F32b` freeze -> `D`)* | `L=2m (Op=0, Vault=2m)`, `Rest=0, OffBudget=0`, `NW=2m` | `F32b`: Involuntary freeze `1m` (`Vault` protected) | `Dr A_restr 1m / Cr A_elig 1m` | `L=1m (Vault=2m, D=-1m)`, `Rest=1m, OffBudget=0`, `NW=2m` | **`ΔNW = 0`** (`P+D=1m == L`) |
| **`V-B06-05c`** *(`F32` Restricted release ONLY)* | `L=1m, Rest=1m, OffBudget=0`, `NW=2m` | `F32`: Release `1m` `A_restr -> A_elig` | `Dr A_elig 1m / Cr A_restr 1m` | `L=2m (U +1m)`, `Rest=0, OffBudget=0`, `NW=2m` | **`ΔNW = 0`** (`ΔL=+1m, ΔRest=-1m`) |
| **`V-B06-05d`** *(`F32c` Off-budget principal `5m`, `Rest=0`)* | `L=1m, Rest=0, OffBudget=5m (carrying=5m)`, `NW=6m` | `F32c`: Convert `5m` off-budget principal -> `A_elig` | `Dr A_elig 5m / Cr Account:OffBudget 5m` | `L=6m (U +5m)`, **`Rest=0` unchanged**, `OffBudget=0`, `NW=6m` | **`ΔNW = 0`** (`ΔRest=0, ΔOffBudget=-5m, ΔL=+5m`) |
| **`V-B06-05e`** *(`F32c` Carrying vs Val vs Proceeds + Fee/Gain)* | `L=1m, Rest=0, OffBudget=5.2m (carrying=5m)`, `NW=6.2m` | `F32c`: Convert gross `5.5m`, fee `50k`, net `5.45m` | `Dr A_elig 5.45m + Dr Fee 50k / Cr OffBudget 5m + Cr RealizedGain 500k` (`5.5m=5.5m`) | `L=6.45m (U +5.45m)`, **`Rest=0`**, `OffBudget=0`, `NW=6.45m` | **`ΔNW = +250k`** (`+5.45m - 5.2m`; zero double count) |
| **`V-B06-05f`** *(`F32c` Prior `UNKNOWN` valuation)* | `L=1m, Rest=0, OffBudget=UNKNOWN (carrying=5m)`, `known_NW=1m, nw_incomplete=true` | `F32c`: Convert gross `5.3m`, fee `30k`, net `5.27m` *(if `carrying=UNKNOWN`: `Cr Equity:PriorUnvaluedRealization 5.3m`)* | `Dr A_elig 5.27m + Dr Fee 30k / Cr OffBudget 5m + Cr RealizedGain 300k` (`5.3m=5.3m`) | `L=6.27m (U +5.27m)`, **`Rest=0`**, `OffBudget=0`, **`nw_incomplete=false`**, `NW=6.27m` | `UNKNOWN` flag cleared cleanly; **`Rest=0`**; never treated prior `UNKNOWN` as `0` |
