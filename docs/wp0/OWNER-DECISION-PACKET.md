# Consolidated Owner Decision Packet (`OD-01`–`OD-10`)

- **Purpose:** Resolve the remaining material policy, scope, platform, and operational decisions identified by the independent WP0 review of SHA `db3eaf29b169fe85bf25b1827f9508c4157efdad` (PR #6) **without reopening D01–D60** or duplicating technical specs.
- **Status:** `WP0_BASELINE_ADOPTED / B06_REVIEW_REQUIRED` — Owner general execution GO ([`#7#issuecomment-7605515228`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7605515228) `"go dan jalankan"`) and Supervisor relay of Owner direction ([`#7#issuecomment-7607571582`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7607571582): Adaptive Roadmap starting `v0.0.1`, full `D01`–`D60` + 15 scope, native `:20 WIB` automation in principle) establish the general mandate without waiving `B06` or separately enumerating each `OD` on GitHub. Accordingly, Option A / Recommended defaults for `OD-01`–`OD-08` are adopted as the WP0 baseline subject to independent exact-SHA review (`B06` / Gate `G0`) prior to application implementation (`v0.0.1` code / `v0.0.2+`).
- **Cross-References:** WP0 `B06` defect resolutions & reviewed balanced vectors live in `DOMAIN-AND-POSTING.md`, `GAME-UX-COMPANION.md`, and [`W0-01-B06-REVIEWED-VECTORS.md`](W0-01-B06-REVIEWED-VECTORS.md). PR `#13` (`5b6f0c36`) is retained solely as an archived prototype candidate, NOT an approved release.

---

## Summary Index

| ID | Blocker | Findings | Topic | Recommended Default | Impacted Tasks |
|---|---|---|---|---|---|
| `OD-01` | `B01` | `FND-03` | Confirmed overdraft (`F16`) allocation model | **Option A:** Capped Overdraft Reserve (same as CC, immediate HP reduction) | `W1-04`, `W2-03`, `W2-05` |
| `OD-02` | `B01` | `FND-07` | Active-cycle reversal of funds already moved to `Vault`/`Bills` | **Option A:** Hold as `PENDING_CORRECTION` until explicit user release/funding | `W1-04`, `W2-05`, `W4-03` |
| `OD-03` | `B01` | `FND-06` | Positive unexplained reconciliation (`F29`) spendability & adjustment cap | **Option A:** Route to non-spendable `UNCLASSIFIED_REVIEW` hold (or explicit warning) + soft threshold review | `W1-04`, `W2-05`, `W4-03` |
| `OD-04` | `B01` | `FND-01`, `FND-05`, `FND-13` | Asset acquisition fee basis, `R_c` release bound, and `payday_deficit_recovery_opt_in` | **04a:** Expense directly; **04b:** Strict `<= max(R_c - C_c_principal, 0)`; **04c:** Keep opt-in flag ONLY as pre-filled Payday Preview default requiring confirmation | `W1-04`, `W2-03`, `W2-04`, `W2-07` |
| `OD-05` | `B02` | `FND-15`, `FND-16` | Closed-cycle late unseen actual, `Life Rhythm` formal definition, `Carry-Forward` reset, & D16 P0 baseline | **05a:** `F31` Linked Late Entry (`U`/`D`, protect new cycle HP); **05b:** Weekly meaningful-action cadence (`>=3/7` days, grace without punishment); **05c:** Carry-forward resets at cycle close while pocket balance carries; **05d:** Approve D16 curve as P0 baseline + deterministic level recompute on invalid XP | `W1-04`, `W2-05`, `W2-06`, `W5-01` |
| `OD-06` | `B04` | `FND-11` | `D11` ↔ `D19 B`/`D21 A` economic reconciliation (free sync vs paid tier) | **Option A:** Basic cloud account + server-authoritative sync included in free core (bounded early-access device/cohort cap); optional paid tiers cover cosmetics/advanced scenarios only | `W9-01`, `W9-02a/b/c`, `W10-03` |
| `OD-07` | `B04` | `FND-18`, `FND-20`, `FND-23` | P0 platform target, internal P0 milestone staging, `W4-06` prologue gate, & asset rights/budget | **07a:** Android P0 first (`API 26+` / 3GB RAM target), iOS staged once macOS/device + Apple 4.8 verified; **07b:** Internal P0-Core -> P0-EarlyAccess milestones (no v1 drops); **07c:** `W4-06` non-blocking for mobile internal soak (`G6a`), required before public launch (`G6c`); **07d:** Original + CC0 Kenney-referenced 2.5D pipeline (`$0` initial spend) | `W1-02`, `W4-06`, `W5-03`, `W8-03`, `W9-02a/b/c` |
| `OD-08` | `B03` | `FND-14` | Identity provider, offline auth/cache TTL, UU PDP retention/erasure window, & `W1-02` spike boundary | **08a:** Google OIDC + Email OTP/Magic Link (+ Sign in with Apple when iOS enabled); **08b:** 30-day offline token read/draft cache before forced re-auth; **08c:** Crypto-shredding/hard-delete + 30-day backup expiry disclosure under UU PDP; **08d:** Authorize synthetic `W1-02` native spike at `G0` | `W1-02`, `W3-01`, `W3-04`, `W3-05`, `W9-00` |
| `OD-09` | `B05` | `FND-11`, `FND-14`, `FND-23` | Hosting, budget ceiling (`D59 B`), encrypted backup target/key custody, RPO/RTO & incident owner | Confirm concrete lean VPS/self-hosted target, monthly spend ceiling, off-host encrypted backup destination + key custody, `RPO<=15m / RTO<=4h` target for production, and named incident owner before `W9` provisioning | `W9-01`, `W9-02b`, `W9-02c` |
| `OD-10` | `B07` | Gate `G0` | Scoped Engineering GO authorization (Wave 1 / Wave 2+) | After independent re-review of updated WP0 PR passes, authorize **Wave 1 (`W1-01..W1-05`)** + `W0-01` closure only (keep merge/deploy/infra/real-data separate) | `W1-01`–`W1-05` |

---

## Detailed Decision Briefs

### `OD-01` — Confirmed Overdraft (`F16`) Allocation Semantics (`B01` / `FND-03`)
- **Context:** When Bank A has Rp100k, Bank B has Rp500k (`L = 600k`), `Operational = 200k`, `Vault = 400k`, and user confirms an actual Rp150k payment via Bank A (`100k` cash + `50k` confirmed bank overdraft liability): consuming only `100k` from `Operational` leaves `100k` phantom operational HP even though `150k` was spent and `50k` overdraft debt was incurred.
- **Options:**
  - **Option A (Recommended — Overdraft Capped Reserve):** Mirror ADR-0003 CC accrual. Cash portion (`100k`) consumes `Operational` (`-100k`, or `D` if short). Overdraft portion (`50k`) moves `min(overdraft, remaining_Op)` (`-50k`) into an account-linked `OVERDRAFT_RESERVE` (or `CC_PAYMENT_RESERVE` generalized per liability) so HP immediately drops the full `150k` (`Op = 50k`, `Vault = 400k`, `OverdraftReserve = 50k`, `L = 500k == 500k`). Subsequent deposit into Bank A automatically sweeps `Overdraft` liability and consumes `OverdraftReserve` (`F16b`).
  - **Option B (Unreserved Liability — PayLater style):** Consume only up to `100k` cash from `Operational`; `50k` overdraft stays unreserved (`HP = 100k` remaining) and hits `Bills`/`D` only when repaid.
- **Impact:** Prevents phantom HP spending after bank overdraft; requires one additional reserve target check in `W2-03` and `F16b` auto-sweep vector in `W1-04`.
- **Acceptance Criteria:** Golden vectors `F16` (`Op > cash`, `Op < cash`) and `F16b` (subsequent deposit auto-sweep) preserve `SUM(Dr)=SUM(Cr)` and `L = P + D` without double HP deduction.

### `OD-02` — Active-Cycle Reversal of Already-Protected Funds (`F30` / `B01` / `FND-07`)
- **Context:** User receives `500k` income -> reallocates `400k` to `Vault` -> discovers error and corrects income to `50k` in the **same active cycle** while overall eligible cash `L >= 450k` (so physical cash isn't negative, only `U = 0` and `Vault` holds `400k`).
- **Options:**
  - **Option A (Recommended — Strict Protection / Pending Correction):** Preserve PRD §3.2 strictly. Do NOT create `Unfunded Deficit` for an active-cycle reversal when `U` is insufficient and funds sit in `Vault`/`Bills`. Park correction as `PENDING_CORRECTION`, display exact shortfall (`450k` needed), and require explicit user release from `Vault`/`Bills` or eligible pockets to execute atomically.
  - **Option B (Controlled Deficit Extension):** Extend PRD §3.2 explicitly to allow active-cycle income/transfer reversals to route unbacked pocket shortfall into `Unfunded Deficit` (`D -450k`) with explicit user confirmation on preview.
- **Impact:** Option A guarantees `Vault` protection and prevents arbitrary `D` creation; Option B allows faster one-step correction at the cost of expanding `D` causes.
- **Acceptance Criteria:** Golden vector `F30b` (income -> Vault -> active reversal to `50k`) tests chosen behavior cleanly and passes `L = P + D`.

### `OD-03` — Positive Unexplained Reconciliation (`F29`) Spendability & Limits (`B01` / `FND-06`)
- **Context:** User confirms bank statement is `+500k` higher than ledger, source unknown (`F29`).
- **Options:**
  - **Option A (Recommended — Quarantined Unclassified Allocation):** Credit `Dr A 500k / Cr ReconciliationGain 500k` and allocate `+500k` to a system-labeled non-spendable sub-pocket `UNCLASSIFIED_REVIEW` (or block HP inclusion until reclassified/confirmed), preventing accidental spending of money that might belong to an unlogged loan or another account transfer. Pair with soft warning / audit step-up above a threshold (e.g., `>= Rp1,000,000` or `>20%` of `L`).
  - **Option B (Immediate Spendable `U`):** Credit `U +500k` immediately with a UI warning banner; if later reclassified as `Loan` or `Transfer from B`, consume `U` or route shortfall to `D` with consent.
- **Impact:** Option A prevents accidental overspending on misrecorded transfers/loans while keeping `L = P + D` balanced; Option B reduces friction for small positive cash discoveries.
- **Acceptance Criteria:** `F29` and subsequent reclassification (`F29b` to income, `F29c` to transfer from B, `F29d` to loan) verified across both positive and `U < X` cases.

### `OD-04` — Three Targeted Financial Accounting Rules (`B01` / `FND-01`, `FND-05`, `FND-13`)
- **`OD-04a` Asset Acquisition Fee Basis (`F18`):**
  - *Option A (Recommended):* Acquisition brokerage/admin fees are recorded as immediate `Dr Expense:TransactionFee` (`Op`/`Friction`/`Investment` allocation outflow) while `H` holds pure asset cost (`quantity * unit_price`), matching `CP04` disposal fee transparency.
  - *Option B:* Capitalize acquisition fees into `H` historical acquisition cost basis.
- **`OD-04b` Per-Card Reserve Release Bound (`CP03` / `F09–F11`):**
  - *Option A (Recommended):* Strictly cap voluntary release from `R_c` to `U`/source pocket at `release_amount <= max(R_c - C_c_principal, 0)`. Users cannot raid active card reserves to inflate HP while leaving card principal unfunded.
  - *Option B:* Allow releasing active `R_c` below `C_c_principal` with explicit Debt-Unfunding consent warning.
- **`OD-04c` `payday_deficit_recovery_opt_in` Scope Flag (`PRD §4.1, §9` vs `D37/D45`):**
  - *Option A (Recommended):* Keep `payday_deficit_recovery_opt_in` **only** as a UI pre-fill toggle on the Payday Distribution Preview screen; every Payday commit requires explicit preview confirmation of the exact `r <= -D` recovery deduction before posting.
  - *Option B:* Keep automatic deduction on `PAYDAY` command when flag is `true`, even without per-event UI confirmation (higher surprise risk).
  - *Option C:* Deprecate the scope-level flag completely in `ADR-0001/0002` amendment.

### `OD-05` — Timeline, `Life Rhythm`, Carry-Forward & D16 Baseline (`B02` / `FND-15`, `FND-16`)
- **`OD-05a` Closed-Cycle Late Unseen Actual (`CP05`):**
  - *Option A (Recommended):* Post late discovered receipts whose `effective_at` belongs to a `CLOSED` cycle via `F31` **Linked Late Entry** in the active cycle using `U`/`D` (leaving current cycle `Operational` HP intact and storing original `effective_at` for date-based analytics).
  - *Option B:* Debit current cycle `Operational` pocket for prior-cycle forgotten receipts.
- **`OD-05b` Formal Definition of `Life Rhythm` (Replacing `Survival Streak` in PRD §6.2 / ADR-0002):**
  - *Option A (Recommended):* `Life Rhythm` = weekly meaningful engagement rhythm (`active_days_in_financial_week >= 3`, where a meaningful day has `>=1` confirmed log, reconciliation, review, or non-financial reflection; includes 1 missed-week grace/recovery badge without ever resetting total XP or punishing absence/hardship; snapshot stores `rhythm_score_weeks` and `last_rhythm_week` instead of `streak`).
  - *Option B:* Flexible rolling 7-day counter without weekly milestone threshold.
- **`OD-05c` Disciplined Mode `Carry-Forward` Boundary:**
  - *Option A (Recommended):* Accumulated daily quota carry-forward resets to `0` at confirmed `Financial Cycle` close (actual unspent money in the `Operational Pocket` remains untouched in the pocket and carries forward normally).
  - *Option B:* Carry-forward quota balance persists indefinitely across cycle closures.
- **`OD-05d` D16 Prototype XP Curve & De-Leveling on Invalid XP Reversal (`D43`):**
  - *Option A (Recommended):* Approve D16 formula (`next_level = 100 + 25*(L-1)`, Discipline +10/d, Survival +10/d, Responsibility +20/bill cap 40/wk, Shield +20 sustained + net debt <= 0, Recovery +25, Achievement +40) as **P0 Initial Baseline** (with post-pilot tuning only via new `rule_version`), and use **deterministic level recomputation** when compensating invalid-evidence revocations drop valid XP below a level threshold (preserving paid/independent items and showing transparent notice).
  - *Option B:* Keep character level frozen (`0/N` deficit) when invalid XP is revoked.

### `OD-06` — Economic Reconciliation of `D11` ↔ `D19 B` / `D21 A` (`B04` / `FND-11`)
- **Context:** `D11` assumed cloud sync/backup could be a paid add-on while free core stayed offline-local. `D19 B` + `D21 A` mandated cloud account + server-authoritative ledger for all users, imposing baseline hosting/DB/auth/backup cost from user #1 under `D59 B` (*Minimum Cost First*).
- **Options:**
  - **Option A (Recommended):** Formally amend `D11` scope: mandatory account, server-authoritative sync, and basic multi-device recovery are part of the **free core foundation**, bounded during gated Early Access by a soft cohort/device cap (e.g., max active devices per user and invited cohort cap aligned with `B05` monthly budget ceiling). Future optional paid offerings remain strictly additive (deterministic cosmetic packs, expanded Living World themes, optional advanced simulation packs — never financial correctness or basic sync).
  - **Option B:** Revisit `D21 A` (would reopen D19/D21 and require local-authority conflict rewrite — NOT recommended).
- **Acceptance Criteria:** `PRODUCT-REQUIREMENTS.md` and `ADR-AMENDMENTS.md` reflect Option A; `W9` launch gates tie free cohort cap directly to measured host headroom and `B05` budget ceiling.

### `OD-07` — P0 Platform Target, Staging, `W4-06` Gate & Asset Rights (`B04` / `FND-18`, `FND-20`, `FND-23`)
- **`OD-07a` P0 Mobile Platform Target:**
  - *Option A (Recommended):* Target **Android P0 first** (`Android 8.0+ / API 26+`, minimum test tier `3GB RAM`), verifiable directly in local/cloud Android build pipeline; promote **iOS** to `P0-iOS` / `P1` once macOS runner, physical iPhone, and mandatory Sign in with Apple (Guideline 4.8) are available.
  - *Option B:* Require simultaneous Android + iOS parity for first Early Access (requires immediate macOS/Xcode runner and iOS hardware availability).
- **`OD-07b` Internal P0 Milestone Staging (`D57 B` / `D58 C`):**
  - *Option A (Recommended):* Keep all mandatory P0 requirements (`R01–R16, R18, R17 fallback`), staged cleanly as `P0-M1` (Authoritative Rust/PG Engine + Sync + Core Financial Mobile UX + Avatar 2D) -> `P0-M2` (2.5D Living World, Disciplined Mode, Companion/BYOA Portable Export, Prologue, Full Security/QA Gates) prior to `G6c` Public Early Access. Zero features dropped.
  - *Option B:* Strictly flat 35-task single gate before any internal end-to-end milestone validation.
- **`OD-07c` Browser Playable Prologue (`W4-06`) Release Gate:**
  - *Option A (Recommended):* Keep `W4-06` mandatory for `G6c` Public Early Access (acquisition promise `D06`), while **decoupling** it from blocking `G6a` (internal synthetic soak) and `G6b` (closed pilot).
  - *Option B:* Require `W4-06` before `G6a`/`G6b` internal/closed validation.
- **`OD-07d` Asset Production Rights & Budget (`W5-03` / `#8`):**
  - *Option A (Recommended):* Approve **original in-house 2D/2.5D creation + Kenney CC0 prototype references** (`$0` licensing budget, explicit license & provenance manifest for every asset, Blender open-source pipeline once authorized).

### `OD-08` — Identity, Offline Auth TTL, UU PDP Retention & `W1-02` Spike Scope (`B03` / `FND-14`)
- **`OD-08a` Identity Methods:** *Recommended:* **Google OIDC + Verified Email OTP / Magic Link** (provider-neutral internal UUID + `owner_scope_id`; add Sign in with Apple automatically if `OD-07a` selects iOS at P0).
- **`OD-08b` Offline Auth/Cache TTL:** *Recommended:* **30 days** max offline read & local pending-draft creation before requiring online session refresh/re-auth (drafts preserved safely on expiry, never deleted; revoked devices quarantined immediately on next connect).
- **`OD-08c` UU PDP Erasure & Backup Retention:** *Recommended:* On verified user deletion request (with step-up auth), hard-delete/crypto-shred active PostgreSQL owner data immediately and disclose bounded encrypted backup rotation window (**max 30 days** before physical purge from off-host backups, complying with UU No. 27/2022).
- **`OD-08d` `W1-02` Synthetic Native Feasibility Authorization:** *Recommended:* Explicitly authorize `W1-02` (Flutter SQLCipher / Keystore-Keychain / offline outbox proof using synthetic data only) as part of Wave 1 under `OD-10`.

### `OD-09` — Operations, Cost Ceiling, Backup Custody & RPO/RTO (`B05` / `FND-11`, `FND-14`, `FND-23`)
*(Required prior to `W9-01` infrastructure provisioning; not blocking `W1` synthetic local dev)*
- **Required Owner Inputs:**
  1. **Staging / Early Access Host & Region:** e.g., single lean self-hosted VPS (`Indonesia / Singapore` region for low latency & UU PDP localization clarity).
  2. **Monthly Operating Cost Ceiling (`D59 B`):** e.g., target ceiling in IDR/USD per month for staging + initial cohort.
  3. **Independent Encrypted Backup Target & Key Custody:** off-host encrypted storage location & KMS/passphrase custody holder.
  4. **Target RPO / RTO:** *Recommended:* Staging best-effort; Early Access Production `RPO <= 15 min` (WAL archiving/frequent dump), `RTO <= 4 hours`.
  5. **Incident & Release Owner:** named accountable owner for break-glass, security patches, and restore verification.

### `OD-10` — Scoped Implementation Authorization (`B07` / Gate `G0`)
- **Rule:** Even after approving `OD-01`–`OD-08`, coding MUST NOT start until independent reviewer verifies the updated WP0 specification SHA and grants `APPROVE SPECIFICATION` (or `APPROVE WITH EXPLICIT CONDITIONS` for `B05`).
- **Recommended Wave 1 Scope upon `G0` Pass:** Authorize **Wave 1 (`W1-01`–`W1-05`)** ONLY (Python reference fixture audit, Flutter native/SQLCipher synthetic feasibility, Rust/PG isolated foundation + RLS schema, golden test corpus, DB migration harness). Keep Wave 2+, merges to `main`, deployments, provisioning, and real-data pilots gated separately.

---

## Owner Policy Baseline & Gate Status (`2026-12-11`)

```text
[WP0 POLICY BASELINE RECONCILED — REQUIRES INDEPENDENT B06 CLEARANCE BEFORE APP IMPLEMENTATION]
Verifiable GitHub Control Issue Records:
- Owner General GO Intent: https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7605515228 ("go dan jalankan")
- Supervisor Relay of Owner Direction (v0.0.1 Adaptive Roadmap & :20 WIB Automation in Principle): https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7607571582
(Note: No separate per-OD GitHub comment exists; Option A / Recommended defaults below serve as the reconciled WP0 specification baseline under the general mandate above without requesting redundant general GO.)
Baseline PR #6 SHA: db3eaf29b169fe85bf25b1827f9508c4157efdad | PR #10 Base SHA: ee5267b751aaeeee15eb04c89d815eae933dc4bb
- OD-01 (Overdraft F16/F16b/F16c): A adopted (OVERDRAFT_RESERVE + initial capped reserve + deposit/transfer sweep; V-B06-01a..01m)
- OD-02 (Vault Reversal F30): A adopted (PENDING_CORRECTION until explicit release)
- OD-03 (Positive Recon F29): A adopted (UNCLASSIFIED_REVIEW non-spendable hold)
- OD-04 (Acq Fee / R_c Cap / Payday Flag): 04a: A / 04b: A / 04c: A adopted
- OD-05 (Late Actual / Life Rhythm / Carry-Forward / D16 XP): 05a: A / 05b: A / 05c: A / 05d: A adopted
- OD-06 (D11 vs D19B/D21A Free Sync): A adopted (Mandatory free core sync w/ EA cohort/device cap)
- OD-07 (Platform / P0 Staging / Prologue Gate / Asset Budget): 07a: A / 07b: A / 07c: A / 07d: A adopted
- OD-08 (Identity / 30d Offline / 30d Backup Erasure / W1-02 Scope): Recommended defaults adopted
- OD-09 (Hosting/Cost/Backup/RPO-RTO for W9): Local synthetic dev only; live VPS/paid infra strictly gated on separate approval
- OD-10 / Gate Status: Adaptive Roadmap v0.0.1+ & Antigravity Native /automation (:20 WIB) authorized in principle (subject to least-privilege read-only grants);
  B06 INDEPENDENT EXACT-SHA REVIEW STILL REQUIRED BEFORE APPLICATION CODE IMPLEMENTATION.
```
