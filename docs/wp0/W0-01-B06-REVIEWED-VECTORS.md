# `W0-01` Reviewed Balanced Golden Vectors (`B06` Closure)

- **Purpose:** Complete, mathematically verified financial, concurrency/cycle, and anti-farming vectors resolving all **5 `B06` independent review threads** (`4881212166`, `4881212175`, `4881212181`, `4881212193`, `4881212202`) from [`#7#issuecomment-7606942091`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7606942091).
- **Mandatory Rule:** These reviewed vectors MUST be promoted verbatim into `spec/golden/financial_posting_corpus.v1.json` in milestone **`v0.0.1`** / **`W1-04`** (immediately upon `B06` clearance) and verified across Rust/PG16, Python oracle, Dart, and TypeScript `BigInt` **before** implementing `W2-03`–`W2-08` or `W5-01`.
- **Units:** All currency quantities are integer **IDR minor units** (`1 = Rp 1`).

---

## Group 1 — `F16b / F16c` Overdraft Deposit & Transfer Sweep (Thread `4881212166`, `FND-03 / OD-01 A`)

**Closed-form formula:** Given overdrawn account `A` (`C_od > 0`, `R_od >= 0`) and deposit/income `I > 0`:
- `sweep = min(I, C_od)`, `cash_delta = I - sweep` (`= ΔL >= 0`)
- `used_reserve = min(R_od, sweep)`, `unfunded_sweep = sweep - used_reserve`
- Journal: `Dr C_overdraft sweep` (+ `Dr A cash_delta` if `> 0`) / `Cr Income I` (`Dr == Cr == I`)
- Allocation: `OverdraftReserve -used_reserve`, `U +(cash_delta + used_reserve)` -> `ΔP + ΔD == cash_delta == ΔL`.

| Vector ID | Pre-State | Event | Journal (`Dr = Cr`) | Allocation Delta & Post-State | Invariant Check |
|---|---|---|---|---|---|
| **`V-B06-01a`** *(Full reserve)* | `B=500k, A=-50k (L=500k)`, `Op=450k, R_od=50k, D=0`, `C_od=50k` | `F16b`: Income `200k` into `A` | `Dr C_od 50k + Dr A 150k / Cr Income 200k` (`200k=200k`) | `R_od -50k -> 0`, `U +200k` (`Op=450k, U=200k -> L=650k`, `C_od=0`) | `ΔL=+150k`, `ΔP=-50k+200k=+150k == ΔL`, `ΔNW=+200k` |
| **`V-B06-01b`** *(Partial reserve)* | `B=500k, A=-50k (L=500k)`, `Op=480k, R_od=20k, D=0`, `C_od=50k` | `F16b`: Income `200k` into `A` | `Dr C_od 50k + Dr A 150k / Cr Income 200k` (`200k=200k`) | `R_od -20k -> 0`, `U +170k` (`Op=480k, U=170k -> L=650k`, `C_od=0`) | `ΔL=+150k`, `ΔP=-20k+170k=+150k == ΔL`, `ΔNW=+200k` |
| **`V-B06-01c`** *(Zero reserve)* | `B=500k, A=-50k (L=500k)`, `Op=500k, R_od=0, D=0`, `C_od=50k` | `F16b`: Income `200k` into `A` | `Dr C_od 50k + Dr A 150k / Cr Income 200k` (`200k=200k`) | `R_od 0`, `U +150k` (`Op=500k, U=150k -> L=650k`, `C_od=0`) | `ΔL=+150k`, `ΔP=+150k == ΔL`, `ΔNW=+200k` |
| **`V-B06-01d`** *(Partial deposit < `C_od`)* | `B=500k, A=-50k (L=500k)`, `Op=450k, R_od=50k, D=0`, `C_od=50k` | `F16b`: Income `30k` into `A` | `Dr C_od 30k / Cr Income 30k` (`30k=30k`) | `R_od -30k -> 20k`, `U +30k` (`C_od=20k, R_od=20k, L=500k`) | `ΔL=0`, `ΔP=-30k+30k=0 == ΔL`, `ΔNW=+30k` |
| **`V-B06-01e`** *(`F16c` internal transfer)* | `B=100k, A=-50k (L=100k)`, `Op=80k, R_od=20k, D=0`, `C_od=50k` | `F16c`: Transfer `100k` `B -> A` | `Dr C_od 50k + Dr A 50k / Cr B 100k` (`100k=100k`) | `R_od -20k -> 0`, `Op -30k -> 50k` (`B=0, A=+50k -> L=50k`) | `ΔL=-50k`, `ΔP=-20k-30k=-50k == ΔL`, `ΔNW=0` |

---

## Group 2 — Component-Aware Card Refund Waterfall (Thread `4881212175`, `FND-05 / F25b / F26 / F26b / F27`)

**Rules:** `p_app = min(X, C_c_principal)`, `a_app = min(X - p_app, C_c_accrued)`, `ic = X - p_app - a_app` for refunds/cashback (`F25b`, `F26`, `F27`). Interest/fee waiver (`F26b`) debits `C_c_accrued` first. Never deduct `R_c` during refund; user may explicitly release up to `max(R_c - C_c_principal_new, 0)` afterward.

| Vector ID | Pre-State | Event | Journal (`Dr = Cr`) | Post-State | Invariant Check |
|---|---|---|---|---|---|
| **`V-B06-02a`** *(Mixed principal + accrued refund)* | `C_c_prin=50k, C_c_accr=100k` (`C_c_tot=150k`), `R_c=50k, IssuerCredit=0, L=300k` | `F26`: Merchant refund `100k` on Card `c` | `Dr C_c_prin 50k + Dr C_c_accr 50k / Cr Exp 100k` (`100k=100k`) | `C_c_prin=0`, `C_c_accr=50k`, `R_c=50k` (now eligible for explicit `F06` release `<=50k`), `IssuerCredit=0` | `C_c_prin >= 0`, `C_c_accr >= 0`, `ΔL=0`, `ΔNW=+100k` |
| **`V-B06-02b`** *(Refund exceeding total liability)* | `C_c_prin=50k, C_c_accr=100k` (`C_c_tot=150k`), `R_c=50k, IssuerCredit=0` | `F27`: Merchant refund `180k` on Card `c` | `Dr C_c_prin 50k + Dr C_c_accr 100k + Dr IssuerCredit_c 30k / Cr Exp 180k` (`180k=180k`) | `C_c_prin=0, C_c_accr=0, IssuerCredit_c=30k`, `R_c=50k` (`50k` releasable via `F06`) | `C_c >= 0`, `IssuerCredit_c` excluded from `L`, `ΔNW=+180k` |
| **`V-B06-02c`** *(Interest/fee waiver)* | `C_c_prin=120k, C_c_accr=40k, R_c=100k` | `F26b`: Issuer fee waiver `50k` | `Dr C_c_accr 40k + Dr C_c_prin 10k / Cr Exp:Int 50k` (`50k=50k`) | `C_c_accr=0, C_c_prin=110k` (`max(100k - 110k, 0) = 0` releasable from `R_c`) | Accrued cleared first; `C_c >= 0`, `R_c <= C_c_prin` release cap preserved |
| **`V-B06-02d`** *(Statement cashback)* | `C_c_prin=5k, C_c_accr=20k, R_c=5k` | `F25b`: Statement cashback `10k` | `Dr C_c_prin 5k + Dr C_c_accr 5k / Cr Inc:CB 10k` (`10k=10k`) | `C_c_prin=0, C_c_accr=15k, R_c=5k` (`5k` releasable via `F06`) | `C_c >= 0`, `ΔL=0`, `ΔNW=+10k` |

---

## Group 3 — Open-Cycle Uniqueness & Derived `DUE_TODAY` (Thread `4881212181`, `FND-15 / F38`)

**Rules:** DB `financial_cycles.status` enum contains ONLY `{'DRAFT', 'ACTIVE', 'OVERTIME', 'CLOSED'}` with partial unique index `WHERE status NOT IN ('DRAFT', 'CLOSED')`. `DUE_TODAY` is derived deterministically at read time.

| Vector ID | Pre-State | Event / Query | Expected DB / API Result | Invariant Check |
|---|---|---|---|---|
| **`V-B06-03a`** *(Anchor day `DUE_TODAY`)* | Cycle `cyc_1` (`ANCHOR_PAYDAY`, `persisted_status='ACTIVE'`, `target_end_date='2026-12-25'`); second open cycle `cyc_2` attempted on `2026-12-25` | 1. `GET /v1/snapshot?as_of=2026-12-25` <br> 2. `POST /v1/cycles` (`status='ACTIVE'`) | 1. Snapshot returns `persisted_status: "ACTIVE"`, **`display_status: "DUE_TODAY"`**, `overtime_days: 0` (zero DB update needed). <br> 2. Second open cycle rejected **`409 OPEN_CYCLE_EXISTS`** by `uq_one_open_cycle_per_scope`. | Zero concurrent open cycles allowed on anchor date |
| **`V-B06-03b`** *(Next-day `OVERTIME` transition)* | `cyc_1` remains `persisted_status='ACTIVE'`, `target_end_date='2026-12-25'` (unclosed) | 1. Day rolls to `2026-12-26` (`ACTIVE -> OVERTIME` transition) <br> 2. Concurrent `POST /v1/cycles` (`ACTIVE`) | 1. `cyc_1` updates in-place to `persisted_status='OVERTIME'`, `overtime_days=1` without constraint self-conflict. <br> 2. New cycle fails **`409 OPEN_CYCLE_EXISTS`**. | Continuous single-open-cycle uniqueness across `ACTIVE` -> `OVERTIME` |
| **`V-B06-03c`** *(Guided close & next cycle)* | `cyc_1` (`OVERTIME`) closed atomically (`status='CLOSED'`) | 1. `POST /v1/cycles/close` (`cyc_1`) <br> 2. `POST /v1/cycles` (`cyc_2`, `'ACTIVE'`) | `cyc_1` becomes immutable `CLOSED` snapshot; `cyc_2` opens `ACTIVE` (`201 Created`) cleanly. | Closed cycle immutable; clean open cycle slot transfer |

---

## Group 4 — `Recovery XP` Anti-Round-Trip Farming & Reversal (Thread `4881212193`, `FND-16 / D16 / D43`)

**Rules:** Active deficit episode `LIQUIDITY_ALLOCATION_DEFICIT` tracks `net_unrefunded_trigger_deficit_minor`. `Recovery XP` (`+25 XP`) requires `D == 0 AND net_unrefunded_trigger_deficit_minor > 0` (max 1 grant/cycle).

| Vector ID | Step Sequence (Starting `L=200k, Op=100k, Vault=100k, D=0, XP=100`) | Post-Sequence Balances & Episode State | Expected XP & Level Delta | Invariant Check |
|---|---|---|---|---|
| **`V-B06-04a`** *(Adversarial Round-Trip `F04 -> F24 -> F07`)* | 1. `tx_1` (`F04`): cash spend `200k` -> `L=0, Op=0, D=-100k, peak_def=100k` <br> 2. `tx_2` (`F24` linked to `tx_1`): refund `200k` -> `Op=200k, D=-100k`, `net_unrefunded_trigger = max(0, 100k - 200k) = 0` <br> 3. `tx_3` (`F07`): recover `100k` `Op -> D` -> `Op=100k, Vault=100k, D=0` | `L=200k, Op=100k, Vault=100k, D=0`, episode `RESOLVED` | **`Recovery XP = 0`** (`net_unrefunded_trigger_deficit_minor == 0`); `XP` stays `100`. | Blocks infinite `F04->F24->F07` farming loops (`n` iterations yield `0 XP`) |
| **`V-B06-04b`** *(Post-`F07` Clawback `F04 -> F07 -> F24`)* | 1. `tx_1` (`F04`): spend `200k` -> `D=-100k, net_unrefunded=100k` <br> 2. `tx_2` (`F07`): recover `100k` (`Vault -> D` consented) -> `D=0`, grants `+25 Recovery XP` (`XP=125`) <br> 3. `tx_3` (`F24` linked to `tx_1`): refund `200k` -> drops `net_unrefunded` to `0` | `D=0, L=200k`, compensating negative `reward_event` posted (`-25 XP`) | `XP = 125 - 25 = 100` (`revoked <= granted`); level recomputed deterministically (`OD-05d`). | Append-only invalid reward reversal preserves zero free XP on trigger undo |
| **`V-B06-04c`** *(Genuine Recovery + Cycle Cap)* | 1. `tx_1` (`F04`): genuine expense `200k` (unrefunded) -> `D=-100k` <br> 2. `tx_2` (`F02`): payday `500k` -> `U +500k` <br> 3. `tx_3` (`F07`): move `100k` `U -> D` -> `D=0, net_unrefunded=100k` <br> 4. Repeat second genuine deficit+recovery in same cycle | Episode 1 `RESOLVED`; `net_unrefunded=100k > 0` on first; second capped in same cycle | **`+25 Recovery XP` once** on Episode 1 (`XP=125`); **`0 XP`** on Episode 2 in same cycle. | Genuine unrefunded recovery rewarded once/cycle |

---

## Group 5 — Restricted Cash Net Worth Neutrality (`F32 / F32b`, Thread `4881212202`, `FND-12`)

**Formula:** `NW = L + Restricted_Cash + OffBudget_Assets_Valuation + Active_Receivables + IssuerCredit - Actual_Liabilities`.

| Vector ID | Pre-State | Event | Journal (`Dr = Cr`) | Post-State | NW Check (`ΔNW`) |
|---|---|---|---|---|---|
| **`V-B06-05a`** *(Voluntary `F32b` freeze)* | `A_elig=2m, A_restr=0 -> L=2m, Rest=0`, `Op=1m, Vault=1m, D=0`, `NW=2m` | `F32b`: Move `1m` `A_elig -> A_restr` funded by `Op` | `Dr A_restr 1m / Cr A_elig 1m` | `L=1m (Op=0, Vault=1m)`, `Rest=1m`, **`NW = 1m + 1m = 2m`** | **`ΔNW = 0`** (`ΔL = -1m`, `ΔRest = +1m`) |
| **`V-B06-05b`** *(Involuntary freeze -> `D`)* | `A_elig=2m, A_restr=0 -> L=2m, Rest=0`, `Op=0, Vault=2m, D=0`, `NW=2m` | `F32b`: Bank freezes `1m` (`Vault` protected) | `Dr A_restr 1m / Cr A_elig 1m` | `L=1m (Vault=2m, D=-1m, P+D=1m)`, `Rest=1m`, **`NW = 1m + 1m = 2m`** | **`ΔNW = 0`** (`L = P + D = 1m` holds) |
| **`V-B06-05c`** *(Release `F32` back to `L`)* | `L=1m, Rest=1m, NW=2m` | `F32`: Release `1m` `A_restr -> A_elig` | `Dr A_elig 1m / Cr A_restr 1m` | `L=2m (U +1m)`, `Rest=0`, **`NW = 2m + 0 = 2m`** | **`ΔNW = 0`** (`ΔL = +1m`, `ΔRest = -1m`) |

---

## Machine-Readable Companion Block (`W0-01` Self-Check Fixtures)

```json
{
  "schema_version": "1.0.0",
  "spec_refs": ["4881212166", "4881212175", "4881212181", "4881212193", "4881212202"],
  "vectors": [
    {"id": "V-B06-01a", "pre": {"L": 500000, "R_od": 50000, "C_od": 50000, "U": 0, "Op": 450000, "D": 0}, "deposit_I": 200000, "post": {"L": 650000, "R_od": 0, "C_od": 0, "U": 200000, "Op": 450000, "D": 0}},
    {"id": "V-B06-01b", "pre": {"L": 500000, "R_od": 20000, "C_od": 50000, "U": 0, "Op": 480000, "D": 0}, "deposit_I": 200000, "post": {"L": 650000, "R_od": 0, "C_od": 0, "U": 170000, "Op": 480000, "D": 0}},
    {"id": "V-B06-01c", "pre": {"L": 500000, "R_od": 0, "C_od": 50000, "U": 0, "Op": 500000, "D": 0}, "deposit_I": 200000, "post": {"L": 650000, "R_od": 0, "C_od": 0, "U": 150000, "Op": 500000, "D": 0}},
    {"id": "V-B06-01d", "pre": {"L": 500000, "R_od": 50000, "C_od": 50000, "U": 0, "Op": 450000, "D": 0}, "deposit_I": 30000, "post": {"L": 500000, "R_od": 20000, "C_od": 20000, "U": 30000, "Op": 450000, "D": 0}},
    {"id": "V-B06-01e", "pre": {"L": 100000, "R_od": 20000, "C_od": 50000, "Op": 80000, "D": 0}, "transfer_T": 100000, "post": {"L": 50000, "R_od": 0, "C_od": 0, "Op": 50000, "D": 0}},
    {"id": "V-B06-02a", "pre": {"C_prin": 50000, "C_accr": 100000, "IC": 0, "R_c": 50000}, "refund_X": 100000, "post": {"C_prin": 0, "C_accr": 50000, "IC": 0, "R_c": 50000}},
    {"id": "V-B06-02b", "pre": {"C_prin": 50000, "C_accr": 100000, "IC": 0, "R_c": 50000}, "refund_X": 180000, "post": {"C_prin": 0, "C_accr": 0, "IC": 30000, "R_c": 50000}},
    {"id": "V-B06-02c", "pre": {"C_prin": 120000, "C_accr": 40000, "IC": 0, "R_c": 100000}, "waiver_X": 50000, "post": {"C_prin": 110000, "C_accr": 0, "IC": 0, "R_c": 100000}},
    {"id": "V-B06-02d", "pre": {"C_prin": 5000, "C_accr": 20000, "IC": 0, "R_c": 5000}, "cashback_X": 10000, "post": {"C_prin": 0, "C_accr": 15000, "IC": 0, "R_c": 5000}},
    {"id": "V-B06-05a", "pre": {"L": 2000000, "Rest": 0, "Op": 1000000, "Vault": 1000000, "D": 0, "NW": 2000000}, "freeze_F": 1000000, "post": {"L": 1000000, "Rest": 1000000, "Op": 0, "Vault": 1000000, "D": 0, "NW": 2000000}},
    {"id": "V-B06-05b", "pre": {"L": 2000000, "Rest": 0, "Op": 0, "Vault": 2000000, "D": 0, "NW": 2000000}, "freeze_F": 1000000, "post": {"L": 1000000, "Rest": 1000000, "Op": 0, "Vault": 2000000, "D": -1000000, "NW": 2000000}},
    {"id": "V-B06-05c", "pre": {"L": 1000000, "Rest": 1000000, "Op": 0, "Vault": 1000000, "D": 0, "U": 0, "NW": 2000000}, "release_R": 1000000, "post": {"L": 2000000, "Rest": 0, "Op": 0, "Vault": 1000000, "D": 0, "U": 1000000, "NW": 2000000}}
  ]
}
```
