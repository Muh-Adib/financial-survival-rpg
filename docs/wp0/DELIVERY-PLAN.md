# Master Backlog, Dependency Graph and Acceptance Gates — WP0 Closure Update
Sources: `D20, D32, D57–D60`; resolves `FND-19` (Mermaid/task graph sync, `W0-01`, `W1-05` migrations, `W9-00` UU PDP/store readiness, `G6a/b/c` separation, full `Coverage`, `B03a/b` & `B06/B07` wiring) and `FND-23` (device/perf metric dimensions). `47` planned work items (`40 P0 / 4 P1 / 3 P2`). `G0` requires passing `W0-01`, independent re-review (`B06`), and explicit Owner Engineering GO (`B07`/`OD-10`). `P1/P2` cannot delay `P0` unless owner approves.

## Wave Dependency Graph (100% Synchronized with Task Table)
```mermaid
flowchart TD
  W0[W0 WP0 Closure & ADRs] --> G0[G0 Independent Review & Owner GO]
  G0 --> W1[W1 Foundation, Migrations & Native Feasibility]
  W1 --> W2[W2 Authoritative Financial Domain]
  W1 --> W3[W3 Identity, Sync & Security]
  W2 --> W3
  W1 --> W4[W4 Flutter UX & Static Prologue]
  W2 --> W4
  W3 --> W4
  W2 --> W5[W5 RPG, Progression & 2.5D Assets]
  W4 --> W5
  W2 --> W6[W6 Companion & Portable Context]
  W3 --> W6
  W5 --> W6
  W4 --> W7[W7 Gated Capture P1]
  W5 --> W7
  W6 --> W7
  W3 --> W8[W8 Integrated QA, Security & Perf]
  W4 --> W8
  W6 --> W8
  W3 --> W9[W9 Privacy, Lean Hosting & G6a/b/c Gates]
  W4 --> W9
  W8 --> W9
  W9 --> W10[W10 Conditional P2 Full-Product Expansion]
```
Wave diagram matches exact cross-wave edges derived from the work-item table below. Parallelize ONLY disjoint tasks; serialize shared schema/domain edits.

| ID | Priority | Proposed Role | Dependencies | Work | Specific Acceptance Gate |
|---|---|---|---|---|---|
| `W0-01` | `P0` | Lead | `B01,B02,B03a,B04,B06` | WP0 closure (`FND-01..24`), formalized `ADR-0008..13`, reconciled skills (`#9`), asset brief (`#8`), `OD-01..10` sign-off | Zero critical/high unresolved spec contradictions; 75-decision traceability verified; independent re-review passes (`G0`) |
| `W1-01` | `P0` | Lead | `G0` | Reference baseline inventory and revalidate Python fixtures | Exact SHA commands, original vs revised policy deltas (incl. Fixed Horizon `+1` vs `engine.py:148`); prototype never exposed |
| `W1-02` | `P0` | Mobile | `G0,B03a` | Flutter native feasibility, dependency lock, SQLCipher & Keystore proof | Real Android device build (`API 26+` / 3GB RAM target), encrypted store, wrong-key fail closed, `ThisDeviceOnly` key, offline durable draft; unblocks `B03b` |
| `W1-03` | `P0` | Backend | `G0` | Rust/Axum/SQLx/PG modular foundation, non-superuser RLS & reproducible toolchain | Isolated real PG `FORCE ROW LEVEL SECURITY` + `REVOKE UPDATE/DELETE` negative tests, checked `i128`, Cargo build/test evidence |
| `W1-04` | `P0` | QA | `W1-01,W1-03` | Single shared JSON golden corpus (`F01–F40` + sub-cases) & property harness | Reviewed vectors covering `F01a–d, F05b, F16b/c, F18b, F22b, F23b, F25b, F27c, F32/F32b/F32c, F33b, F34` split, partial disposal, DST/TZ & overflow |
| `W1-05` | `P0` | Backend | `W1-02,W1-03` | PostgreSQL & local SQLCipher schema migration + rollback harness | Forward/rollback migration tests on real PG + SQLCipher without data/key loss (`FND-19`) |
| `W2-01` | `P0` | Financial | `W1-03,W1-04,W1-05,B01` | Scope, accounts (`eligible/restricted/off-budget`), `F01a–d` openings, money & journals | `F01–F03,F39`, deterministic lock order (`owner_scopes FOR UPDATE`), permanent idempotency, real PG invariants |
| `W2-02` | `P0` | Financial | `W2-01` | Pockets, `F05/F05b` transfers, friction guard, protected allocations & `RecoveryEvent` base | `F04–F08`, zero silent Vault/Bills debit, stale consent rejection, non-protected friction check |
| `W2-03` | `P0` | Financial | `W2-02,B01` | Credit card per-card `R_c`, sub-balances (`principal/accrued`), PayLater & `F16/F16b` overdraft | `F09–F17,F27,F27c,F40`, release cap `<= max(R_c - C_c_principal, 0)`, per-card shortage, zero duplicate principal |
| `W2-04` | `P0` | Financial | `W2-02,B01` | Model A asset lifecycle, `F18–F20`, receivables (`F21–F23b`), `F32/F32b/F32c` & FX metadata (`F33/F33b`) | Historical cost ledger + valuation subledger (`UNKNOWN` allowed), net-proceeds compound disposal, partial lot rounding, bad-debt recovery |
| `W2-05` | `P0` | Financial | `W2-03,W2-04,B01` | Corrections (`F30/F31`), refunds (`F24/F26`), bounded `F28/F29` & deterministic `F34` split | `unreclassified_minor` invariant, `PriorCycleAdjustment`/`Reclassification`, anti-double-recovery `F24`, durable `F17` |
| `W2-06` | `P0` | Financial | `W2-05,B02` | Multi-pool effective HP, `PendingHold`, `RecoveryEvent` aggregation, financial TZ & cycle close | `F07,F38`, `CP02` bound `sum <= L`, Anchor `DUE_TODAY` vs `OVERTIME +1`, DST 23/25h & close concurrency |
| `W2-07` | `P0` | Financial | `W2-06` | Commitments (4 dimensions, `F36` 1-to-many), income/payday (`OD-04c`) & goals (`F35`) | Partial payment/recurrence dedup, `F18b` goal asset buy, funded != completed, zero auto-sweep |
| `W2-08` | `P0` | Backend | `W2-07` | Reports, `Liquid Shield` vs `Illiquid Reserve`, and lossless export projections | Rebuild parity vs ledger, `PriorCycle` P&L isolation, CSV/JSON checkpoint & freshness flags |
| `W3-01` | `P0` | Security | `W1-03,B03a` | Provider-neutral OIDC/Email OTP auth, step-up & scoped access | Verified OIDC, refresh-token family reuse revocation, anti-enum/linking takeover, cross-owner PG/API reject |
| `W3-02` | `P0` | Backend | `W2-01,W3-01,B03a` | Typed REST `/v1/commands` envelope, dual staleness (`baseScopeVersion` vs `409`) & durable ack | Schema check, `POSTED` vs `202 NEEDS_RECONCILIATION`, permanent idempotency, `503` lock timeout retry |
| `W3-03` | `P0` | Backend | `W3-02,W2-05,B03a` | Dual sequence (`ledgerVersion` vs `feedSequence`), cursor feed & snapshot bootstrap | Atomic ack+feed, `409 STALE_PREVIEW` -> new `commandId`, cursor expiry snapshot keeping outbox |
| `W3-04` | `P0` | Mobile | `W1-02,W1-05,W3-03,B03b` | SQLCipher local replica, FIFO outbox (`dependsOnCommandId`) & offline recovery | Crash/ack-loss/90d retry non-dup, key-loss re-bootstrap UX, account switch & revoked quarantine |
| `W3-05` | `P0` | Security | `W3-01,W3-04,B03a` | Privacy controls, encrypted backup/export, UU PDP erasure, quarantine export & audit | Wrong-key fail, redacted logs, step-up erasure/export, revoked-device quarantine export tested |
| `W4-01` | `P0` | UX | `W1-02` | Flutter design system, Bahasa Indonesia `l10n` & accessibility foundation | WCAG 2.1 AA (`4.5:1`/`3.0:1`), `200%` text scaling, `>=48px` targets, non-color cues, reduced motion |
| `W4-02` | `P0` | Mobile | `W4-01,W3-04,W2-02` | Progressive onboarding (incl. prologue handoff review), Today & account/pocket UX | `F01a–d` opening, unknown != 0, sync health, `Liquid Shield` vs `Reserve`, effective vs nominal HP |
| `W4-03` | `P0` | Mobile | `W4-02,W2-05` | Quick Log, Smart Repeat, reviewed Inbox/basic import & Catch-Up UX | Cash-first split `F34`, dedup, catch-up without penalty, durable `NEEDS_RECONCILIATION` review |
| `W4-04` | `P0` | Mobile | `W4-03,W2-07` | Full financial workflows: debts/CC/overdraft, assets/receivables, bills, goals, recovery & cycle | End-to-end synthetic personal journeys, `F16/F16b`, Model A sale, `F23b`, explicit Break-Shield consent |
| `W4-05` | `P0` | Mobile | `W4-04,W2-08,W3-05` | Reports, CSV/JSON export, privacy mode, UU PDP erasure & device settings | Correct totals/freshness, safe share, accessible error/offline/conflict states |
| `W4-06` | `P0` | UX | `W1-04,W4-01,W4-02` | Lightweight static TS/`BigInt` Browser Playable Prologue & reviewed local handoff | Zero PII network upload, shared `W1-04` golden parity, useful output before CTA (`OD-07c` before `G6c`) |
| `W5-01` | `P0` | Game | `W2-07,B02` | Versioned reward, anti-farming & `Life Rhythm` evidence engine | Idempotency, weekly self-report cap, `Shield` net-debt guard, `Recovery` net-debt, `OD-05d` reversal & hardship preservation |
| `W5-02` | `P0` | Game | `W5-01` | Quest, skill mastery (`Explorer..Master`), achievement & chronicle lifecycle | Offline curated quests, evidence separation, skip-without-penalty, zero auto ledger command |
| `W5-03` | `P0` | Game | `W4-01,W5-02,B04` | Modular 2D avatar, 2.5D orthographic Living World, asset manifest & `#8` binaries | Real source/PNG manifest (`asset_manifest.v1.json`), license check, bounded cache, reduced motion, semantic list view |
| `W5-04` | `P0` | Mobile | `W4-05,W5-03` | Integrated Journey, Today avatar & semantic 2.5D accessibility integration | Zero game gating on finance, TalkBack/VoiceOver parity on Living World, valid XP survives hardship |
| `W6-01` | `P0` | Companion | `W2-08,W5-02` | Offline deterministic insight engine, 7 health indicators & isolated what-if simulator | Parity with `W1-04` goldens, missing/stale abstention, OJK/medical abstention, zero ledger/XP mutation |
| `W6-02` | `P0` | Companion | `W6-01,W3-05` | Local Life Knowledge Profile (LKP), portable context/skills export & backup warning | Consent preview, provenance/freshness, explicit device-loss disclosure, LKP encrypted export/re-import |
| `W6-03` | `P0` | Mobile | `W6-02,W5-04` | Companion UI, feasible non-shaming recovery options & portable handoff flow | Offline deterministic fallback, D17 smoker persona tone rubric, zero fabricated opportunities |
| `W7-01` | `P1` | Mobile | `W4-03,B03a` | Native receipt OCR, Android `NotificationListenerService` & iOS Share/Shortcuts | Physical devices granted/denied/revoked, OTP/failed payments dropped, zero auto-post |
| `W7-02` | `P1` | Security | `W6-02,B03a` | Scoped hybrid MCP Gateway (RFC 8707 `aud=mcp-gateway`) & compatible clients | Token audience isolation reject on `/v1/commands`, read-only default, sanitized `draft:write`, revoke test |
| `W7-03` | `P1` | Companion | `W7-02` | Verified opportunity research & opt-in automation draft proposals | Source provenance/dates, scam check, zero external submission, separate activation approval |
| `W7-04` | `P1` | Game | `W5-04,W6-03` | Richer world zones (`A04`), Alternate Life Paths & advanced analytics | Verified asset licenses, isolated simulation parity, low-end perf parity |
| `W8-01` | `P0` | QA | `W3-05,W4-05,W6-03` | Integrated mobile+backend E2E & adversarial financial regression | Full mandatory P0 flows (`F01–F40`, sync, RPG, Companion) at exact SHA; zero critical defects |
| `W8-02` | `P0` | Security | `W8-01` | Independent security, PG RLS, dependency supply-chain & domain audit | Full threat matrix verification, zero leaked secrets/amounts, dependency audit clean |
| `W8-03` | `P0` | QA | `W8-01` | Synthetic human UX, low-end device performance & WCAG 2.1 AA evidence | Predeclared device/perf metrics measured (`3GB RAM` Android target), TalkBack/VoiceOver, offline stress |
| `W9-00` | `P0` | Security | `W3-05,B03a,B05` | UU PDP legal/erasure readiness, privacy policy & Google/Apple Store compliance | Erasure/30d-backup disclosure audit, store data-safety & Guideline 4.8 compliance (`FND-14`, `FND-19`) |
| `W9-01` | `P0` | Infra | `W8-01,B05` | Lean self-hosted staging/prod plan, `1..100` load ramp & encrypted restore drill | Measured headroom, `RPO/RTO` verified against real PG backup restore (`D59 B`), separate provisioning approval |
| `W9-02a` | `P0` | QA | `W8-01,W8-02,W8-03,W9-01` | `G6a` Synthetic Full-Cycle Soak & Chaos Verification (0 real user data) | >=1 simulated full financial cycle incl. offline/crash/ack-loss/restore; zero critical issues |
| `W9-02b` | `P0` | Lead | `W9-00,W9-02a,B05` | `G6b` Consented Closed Pilot (`>=1` real-life cycle, invited cohort) | Explicit participant consent, 0 critical financial/security/data-loss defects, rollback verified |
| `W9-02c` | `P0` | Lead | `W4-06,W9-02b,B04,B05` | `G6c` Public Early Access GO (`D58 C`), bounded cohort cap & rollback ready | Browser prologue `W4-06` live, cohort cap bound to `B05` cost ceiling, independent sign-off & Owner Release GO |
| `W10-01` | `P2` | Lead | `W9-02c,B04` | `PARTY` shared family scope (`LEADER/MEMBER/CHILD`, approval limits, gift vs loan) | Cross-scope permissions, member funds transfer ownership & consent invariants |
| `W10-02` | `P2` | Financial | `W9-02c,B04` | Full multi-currency FX ledger & regulated bank/provider connections | FX lots/realized-unrealized rules, provider/legal/security audit & explicit scope |
| `W10-03` | `P2` | Lead | `W9-02c,B04` | Business/investment extensions, desktop, optional deterministic cosmetics/crafting, B2B | Separate product, entitlement, non-P2W, and licensing approval |

## Mandatory Performance & Target-Device Metric Dimensions (`FND-23`)
Thresholds are predeclared prior to `W8-03` / `W9-01` execution (never invented retroactively or cherry-picked):
- **Minimum Target Device Baseline (`OD-07a`):** Android `API 26+` (`8.0+`), `3 GB RAM` class physical device (plus iOS baseline if `OD-07a` includes iOS).
- **Client Latency & Responsiveness:** App cold start `p50/p95`, Quick Log local encrypted outbox save `p50/p95`, Today & Finance screen render latency.
- **2.5D Render & Memory Budget:** Frame pacing / jank `%` on `Journey` 2.5D Living World, peak RSS memory (MB), sprite atlas VRAM/cache size (MB), offline bundle APK delta (MB).
- **Backend & PostgreSQL Contention (`1/10/50/100` concurrent ramp):** `POST /v1/commands` & `GET /v1/changes` `p50/p95/p99` latency, PG `owner_scopes FOR UPDATE` lock-wait `p99` & `503` timeout rate, CPU/RSS/disk IOPS under backup load.
- **Recovery Drill Metric:** Actual measured end-to-end PG restore duration (`RTO` verification) and WAL/dump point-in-time data-loss window (`RPO` verification).

## Gate Matrix (`G0`–`G6c`)

| Gate | Must-Pass Evidence | Hard No-Go |
|---|---|---|
| `G0` Specification | `W0-01` complete; `FND-01..24` resolved; `ADR-0001..13` formalized; `OD-01..08` decided; independent exact-SHA sign-off (`B06`) + explicit Owner Wave GO (`B07`/`OD-10`) | Unresolved material financial/security conflict or missing Owner GO |
| `G1` Foundation | Toolchain locks (`W1-01..05`), real device SQLCipher wrong-key fail (`W1-02`), PG `FORCE RLS` & `REVOKE` fail (`W1-03`), migration rollback (`W1-05`) | Missing physical device encryption proof or plaintext fallback |
| `G2` Finance | 100% `F01–F40` + sub-cases pass shared JSON corpus (`W1-04`), property tests, checked `i128`, real PG concurrency/rollback/idempotency (`W2-01..08`) | Any balance mismatch, duplicate, leakage, silent protected debit, or lost observation |
| `G3` Sync & Security | Dual staleness (`baseScopeVersion` vs `409`), FIFO outbox, 90d idempotency, cursor expiry bootstrap, token reuse revoke, UU PDP erasure (`W3-01..05`) | Any critical auth, ledger, sync loss, or key-recovery integrity gap |
| `G4` Experience | Widget/integration/golden tests, WCAG 2.1 AA (`4.5:1`/`200%`/2.5D semantics), Bahasa ID l10n, Companion OJK/medical abstention, `#8` asset manifest (`W4-01..05, W5, W6`) | Core finance gated behind RPG/AI, wrong math, missing binary source/license |
| `G5` Ops & Compliance | Predeclared perf/load metrics measured (`W8-03`), UU PDP & store audit (`W9-00`), real encrypted PG backup restore drill (`W9-01`) | Unknown cohort capacity, unproven restore, missing incident owner (`B05`) |
| `G6a` Synthetic Soak | Full-cycle synthetic soak + chaos/ack-loss/network failure (`W9-02a`, 0 real data) | Any critical defect or stale-SHA evidence |
| `G6b` Closed Pilot | Consented closed cohort (`>=1` actual Financial Cycle, `W9-02b`), zero critical defects, rollback verified | Missing privacy consent or unresolved critical/high defect |
| `G6c` Early Access | `W4-06` Browser Prologue verified, cohort cap matched to `B05` cost ceiling, independent exact-SHA audit & explicit Owner Release GO (`W9-02c`) | Missing mandatory P0 capability or absent Owner release sign-off |

## Full Requirement & Work-Item Coverage (100% — All 47 Tasks Mapped)
- **Foundations & Closure:** `W0-01` (`R16`), `W1-01` (`R16`), `W1-02` (`R10, R14, R15`), `W1-03` (`R10, R15, R18`), `W1-04` (`R16`), `W1-05` (`R10, R15`).
- **Requirements `R01–R18`:** `R01` `W4-06`; `R02` `W2-01, W3-01, W4-02`; `R03` `W2-01, W2-02, W2-03, W2-04, W2-05, W4-04`; `R04` `W3-04, W4-03, W7-01(P1)`; `R05` `W2-06, W4-02, W4-04`; `R06` `W2-03, W2-07, W4-04`; `R07` `W2-04, W4-04, W7-04(P1)`; `R08` `W2-05, W4-03`; `R09` `W2-07, W4-04, W5-02`; `R10` `W3-01, W3-02, W3-03, W3-04, W3-05`; `R11` `W2-08, W4-05, W7-04(P1)`; `R12` `W5-01, W5-02, W5-03, W5-04, W7-04(P1)`; `R13` `W6-01, W6-02, W6-03`; `R14` `W4-01, W4-02, W4-03, W4-04, W4-05, W5-03`; `R15` `W1-02, W1-03, W1-05, W3-05, W8-02, W9-00, W9-01`; `R16` `W0-01, W1-01, W1-04, W8-01, W8-02, W8-03, W9-02a, W9-02b, W9-02c`; `R17` `W6-02, W7-02(P1), W7-03(P1)`; `R18` `W2-01, W2-04, W10-01(P2), W10-02(P2)`.
- **P2 Complete-Product Expansion:** `W10-01` (`R18` Party), `W10-02` (`R18` Multi-FX/Bank), `W10-03` (`R07, R11, R12` Business/Desktop/Cosmetics/Licensing).
