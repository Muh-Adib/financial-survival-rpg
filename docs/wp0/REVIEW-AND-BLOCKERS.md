# Specification Review, Findings Disposition & Blocker Register

- **Independent Review Baseline (PR #6):** SHA `db3eaf29b169fe85bf25b1827f9508c4157efdad` ([Part 1](https://github.com/Muh-Adib/financial-survival-rpg/pull/6#issuecomment-7543290531), [Part 2](https://github.com/Muh-Adib/financial-survival-rpg/pull/6#issuecomment-7543293001)) — Verdict: **`WITHHOLD ENGINEERING GO`** (`24` findings: `11 Critical`, `8 High`, `4 Medium`, `1 Low`; `10` owner decisions `OD-01`–`OD-10`).
- **Current WP0 Closure Branch State:** Addresses all **engineer-resolvable** findings across `docs/wp0/*` & `docs/adr/adr_0008..0013` and isolates all material policy/scope/ops choices into [OWNER-DECISION-PACKET](OWNER-DECISION-PACKET.md) (`OD-01`–`OD-10`). Remains **`ENGINEERING NO-GO`** pending independent re-review of the new candidate SHA (`B06`), owner `OD-01..08` sign-off, and explicit Wave 1 GO (`OD-10` / `B07`).

## 1. Independent Review Findings (`FND-01`–`FND-24`) Disposition

| ID | Sev | Finding Summary | Resolution Applied in WP0 Closure Branch | Remaining Owner Gate |
|---|---|---|---|---|
| `FND-01` | Critical | Asset accounting basis (`F19/F20` MTM vs `CP04` historical cost), `Cr H 5m` bug & net-proceeds fee | Locked **Model A** (`CP04` + `DOMAIN-AND-POSTING` `F19/F20`), compound net-proceeds fee journal, partial lot formula | `OD-04a` (acquisition fee basis) |
| `FND-02` | Critical | Non-deterministic cash vs CC order in `F34` split payment | Locked deterministic cash-first, CC-reserve-second execution order in `F34` | None (resolved) |
| `FND-03` | Critical | `F16` overdraft leaves phantom HP & lacks deposit auto-sweep (`F16b`) | Added `F16b` deposit auto-sweep & specified `OD-01` options (Rec A: Capped Overdraft Reserve) | `OD-01` (`F16` model) |
| `FND-04` | Critical | Missing `F01` opening contracts for off-budget/assets/liabilities/receivables | Added `F01b`, `F01c`, `F01d` paired with `Equity:Opening` & one-time idempotency | None (resolved) |
| `FND-05` | Critical | Unbounded `R_c` release, missing `principal/accrued` split, `IssuerCredit` offset | Added `C_c_principal` vs `C_c_accrued_interest_fee`, `F27c` offset, excess fallback | `OD-04b` (`R_c` release cap) |
| `FND-06` | Critical | Unbounded `F28/F29` reclass, closed-cycle P&L leak, `F29` spendability | Added `unreclassified_minor` invariant, `PriorCycleReclassification`, non-cash reclasses | `OD-03` (`F29` spendability/cap) |
| `FND-07` | Critical | Active reversal spent-`Vault` funds (`F30`), `F31` counterpart, `F24` w/ `D`, `Q` recovery | Added `PriorCycleAdjustment` (`F31`), `F24` anti-double-recovery, `F22b`, `F23b` | `OD-02` (`Vault` reversal policy) |
| `FND-08` | Critical | Strict `expectedVersion` breaks 2nd offline actual; idempotency TTL pruning risk | Split `baseScopeVersion` actuals vs `409 STALE_PREVIEW` + new `commandId`; `ledgerVersion` vs `feedSequence`; FIFO `dependsOnCommandId`; zero idempotency pruning | None (resolved) |
| `FND-09` | Critical | MCP token confusion on `/v1/commands`, indirect prompt injection in `draft_*`, `simulate` oracle | RFC 8707 `aud=mcp-gateway` rejected on `/v1/commands`; read-only default; plain-text `draft:write` + provenance; scoped `simulate` | None (resolved) |
| `FND-10` | Critical | PG `FORCE RLS`, `REVOKE UPDATE/DELETE`, lock order deadlock, Web 53-bit precision | Added PG hardening + deterministic `owner_scopes FOR UPDATE` lock order + `lock_timeout` + `i128` + Web `BigInt` (`ADR-0008`, `ARCHITECTURE-SECURITY`) | None (resolved) |
| `FND-11` | Critical | Economic contradiction `D11` (paid sync) ↔ `D19 B`/`D21 A` (mandatory free sync) | Documented free-core basic sync reconciliation in `PRODUCT-REQUIREMENTS`, `ADR-0013` | `OD-06` (Owner confirmation) |
| `FND-12` | High | Missing `eligible -> restricted` (`F32b`), mixed statement check, `PendingHold` entity | Added `F32b`, `eligible + restricted` statement rule, formal `PendingHold` definition | None (resolved) |
| `FND-13` | High | `RecoveryEvent` pool/scope aggregation & `payday_deficit_recovery_opt_in` ambiguity | Defined pool-level `OPERATIONAL_HP_DEPLETED` & single aggregate `LIQUIDITY_ALLOCATION_DEFICIT` | `OD-04c` (`opt_in` scope flag) |
| `FND-14` | High | UU PDP erasure vs append-only, Apple Guideline 4.8, token reuse & key-loss UX | Added crypto-shred/hard-delete + 30d backup window, Guideline 4.8 condition, token-family revoke, `ThisDeviceOnly`, key-loss & quarantine UX (`ADR-0010`) | `OD-08` (`a/b/c/d` approvals) |
| `FND-15` | High | Anchor `00:00` `OVERTIME`, closed late actuals, Disciplined carry/essential, Fixed `+1` delta | Added `DUE_TODAY` vs `OVERTIME +1`, Fixed `+1` parity delta vs `engine.py:148`, `Essential` money rule | `OD-05a, OD-05c` |
| `FND-16` | High | Reward anti-farming (`Shield`/`Recovery`), de-leveling, `Life Rhythm` undefined | Added `Shield` `net_debt<=0`, `Recovery` scope debt check, `SELF_REPORT` cap, `revoked<=granted` (`ADR-0011`) | `OD-05b, OD-05d` |
| `FND-17` | High | Obsolete Expo/SQLite skills & 1-line candidate ADRs `A08–A13` | Formalized full `docs/adr/adr_0008..0013`; skills reconciled in dedicated Skill PR (`#9`) + `W0-01` | `G0` (ratification) |
| `FND-18` | High | `W4-06` Browser Prologue missing stack, hosting, handoff & dependencies | Locked static TS/`BigInt` SPA + shared `W1-04` goldens + one-way local handoff; fixed `W4-06` deps | `OD-07c` (gate placement) |
| `FND-19` | High | 5 Mermaid/table mismatches, 6 missing `Coverage` tasks, `W1-05`/`W9-00`, `G6a/b/c` | Synchronized Mermaid 100%, added `W0-01`, `W1-05`, `W9-00`, split `W9-02a/b/c`, mapped 47 tasks | None (resolved) |
| `FND-20` | Medium | P0 scope size (`35/42` tasks) under `D59 B` & 3-runtime drift risk | Single shared JSON golden corpus (`W1-04`); deferred FFI; proposed `P0-M1`/`P0-M2` staging | `OD-07b` (P0 staging) |
| `FND-21` | Medium | 8 Indonesian edge cases (`F05b`, `F18b`, `F25b`, `F33b`, `F36`, `Shield` split) + `F32` typo | Fixed `F32` typo; added all 8 edge cases to `DOMAIN-AND-POSTING` & `PRODUCT-REQUIREMENTS` | None (resolved) |
| `FND-22` | Medium | WCAG 2.1 AA, 2.5D semantics, Bahasa ID l10n, OJK/medical guardrails, LKP loss warning | Added `4.5:1`/`200%`/semantic list mode, ID plain glossary, OJK/medical abstention, LKP export/loss notice | None (resolved) |
| `FND-23` | Medium | Unspecified performance & target-device metric dimensions in `W8-03`/`G4`/`G5` | Added mandatory dimension catalog in `DELIVERY-PLAN` (`3GB RAM` Android target baseline) | `OD-07a, OD-09` |
| `FND-24` | Low | Provenance SHA / doc count drift (`9` vs `10`) & stale `D21 C` "candidate" phrasing | Fixed SHA/doc count headers across `README`, `REVIEW-AND-BLOCKERS`, `ARCHITECTURE-SECURITY` | None (resolved) |

## 2. Historical Author-Side Findings (`S01`–`S17`)
Author-side findings `S01`–`S17` from `db3eaf29b169fe85bf25b1827f9508c4157efdad` remain preserved in git history (`S01`–`S17` are subsumed cleanly into `FND-01`–`FND-24` and `B01`–`B07` above).

## 3. Active Human & Technical Blockers (`B01`–`B07`)

| ID | Owner | Remaining Blocker Scope | Blocks | Resume Condition |
|---|---|---|---|---|
| `B01` | Owner (`OD-01`–`OD-04`) + Domain Reviewer | Sign off `OD-01` (Overdraft `F16`), `OD-02` (Vault reversal `F30`), `OD-03` (`F29` spendability), `OD-04a/b/c` (acq fee / `R_c` cap / `payday_opt_in`) | `W2-01, W2-03, W2-04, W2-05` | Owner approves `OD-01..04`; golden vectors `W1-04` reviewed |
| `B02` | Owner (`OD-05`) + Game/Domain Reviewer | Sign off `OD-05a` (closed late actual), `OD-05b` (`Life Rhythm`), `OD-05c` (`Carry-Forward` reset), `OD-05d` (D16 XP baseline & recompute) | `W2-06, W5-01` | Owner approves `OD-05a..d`; deterministic timeline/XP goldens pass |
| `B03a` | Owner (`OD-08`) + Security Lead | Sign off `OD-08a` (identity providers), `OD-08b` (30d offline TTL), `OD-08c` (UU PDP erasure/30d backup), `OD-08d` (`W1-02` synthetic native scope) | `W0-01, W1-02, W3-01..05, W7-01, W7-02, W9-00` | Owner approves `OD-08`; physical device targets ready |
| `B03b` | Mobile Engineer (`W1-02`) | Actual Android device SQLCipher encryption/wrong-key-fail, `ThisDeviceOnly` keystore & durable outbox proof | `W3-04` | `W1-02` physical device evidence verified on exact SHA |
| `B04` | Owner (`OD-06`, `OD-07`) | Sign off `OD-06` (`D11 ↔ D19B/D21A` free sync), `OD-07a` (Android-first P0), `OD-07b` (`P0-M1/M2` staging), `OD-07c` (`W4-06` gate), `OD-07d` (asset budget/rights) | `W0-01, W5-03, W9-02c, W10-01..03` | Owner approves `OD-06..07` |
| `B05` | Human Owner (`OD-09`) | Hosting/region/domain, monthly spend ceiling (`D59 B`), off-host backup destination & key custody, target `RPO/RTO`, incident owner | `W9-00, W9-01, W9-02b, W9-02c` | Explicit `OD-09` operational approval & separate provisioning permission (does NOT block `W1` local dev) |
| `B06` | Independent Reviewer / QA | Independent exact-SHA re-review of updated WP0 docs (`docs/wp0/*`, `adr_0008..13`), skills PR (`#9`), and asset brief PR (`#8`) | `W0-01` -> `G0` | Independent reviewer issues `APPROVE SPECIFICATION` (or `APPROVE WITH EXPLICIT CONDITIONS` for `B05`) |
| `B07` | Human Owner (`OD-10`) | Explicit Engineering GO for Wave 1 (`W1-01..W1-05`); separate later permissions for merges, infra provisioning, pilot & release | All `W1+` | Explicit Owner `OD-10` GO recorded on `#7` after `B06` passes |

## 4. Decision Traceability Link (`75` Unique IDs)
Full 75-decision end-to-end traceability (`Decision ID -> Atomic Capabilities -> Req IDs -> Posting/ADR Refs -> Work Items -> Test Evidence -> Phase -> Status`) is maintained in **[TRACEABILITY-MATRIX](TRACEABILITY-MATRIX.md)** covering all 75 IDs: `D01, D02, D03, D04, D04.1, D05, D06, D07, D07.1, D08, D08.1, D09, D09.1, D10, D10.1, D11, D12, D13, D14, D15, D16, D17, D18, D19, D19.1, D20, D21, D22, D23, D24, D24.1, D24.2, D24.3, D25, D26, D26.1, D26.2, D26.3, D26.4, D27, D27.1, D27.2, D28, D29, D30, D31, D32, D33, D34, D35, D36, D37, D38, D39, D40, D41, D42, D43, D44, D45, D46, D47, D48, D49, D50, D51, D52, D53, D54, D55, D56, D57, D58, D59, D60`.

## 5. Static Audit Summary (WP0 Closure Candidate)
- **WP0 Files Verified (`12` documents under `docs/wp0/` + `6` new proposed ADRs `docs/adr/adr_0008..0013`):** Base SHA `db3eaf29b169fe85bf25b1827f9508c4157efdad` (`docs/product-discovery`); source decision SHA `0d361b545e20878cd4a7d10627aad67adfec02eb`.
- **Static Checks:** `75` unique Decision IDs mapped 1:1 in `TRACEABILITY-MATRIX.md`; `18` requirements (`R01–R18`) & `40` canonical posting rows (`F01–F40`) + `12` sub-cases (`F01b–d, F05b, F16b, F18b, F22b, F23b, F25b, F27c, F32b, F33b`) balanced; `47` tasks (`40 P0 / 4 P1 / 3 P2`) acyclic with `0` Mermaid-vs-table wave mismatches and `100%` coverage. No runtime tests executed in `REVIEW_ONLY` mode.