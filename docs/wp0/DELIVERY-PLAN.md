# Master backlog, dependency graph and acceptance gates
D20/D32/D57–D60. 42 planned work items, not assigned tasks, estimates, running agents or actual GitHub Issues. No coding authorized. WP0 author-side consolidation candidate; independent review/owner gate pending. IDs stable; priorities conditional scope reconciliation. G0 = separate owner implementation GO after reviewed WP0. B01–B05 refer REVIEW blockers; for tasks marked blocker, resolve relevant item(s) before that slice. Every task inherits security, regression, exact-SHA and independent review requirements. P1/P2 work cannot delay P0 unless owner approves mandatory scope change.

## Dependency graph
```mermaid
flowchart TD
  G0[Reviewed WP0 and explicit implementation GO] --> W1[W1 foundation and feasibility]
  W1 --> W2[W2 financial domain]
  W1 --> W3[W3 identity and sync]
  W2 --> W3
  W1 --> W4[W4 Flutter UX and flows]
  W2 --> W4
  W3 --> W4
  W2 --> W5[W5 RPG and evidence]
  W4 --> W5
  W2 --> W6[W6 Companion]
  W5 --> W6
  W3 --> W6
  W4 --> W8[W8 integrated QA]
  W6 --> W8
  W8 --> W9[W9 gated pilot and early access]
  W6 --> W7[W7 gated integrations P1]
  W9 --> W10[W10 conditional P2 expansion]
  W7 --> W10
```
Graph is wave-level overview; individual task dependencies below authoritative candidate. Identity and mobile feasibility can progress parallel with independent financial harness after G0. No automatic concurrency count, runner/model budget or schedule. Lead allocates disjoint bounded branches; serialize overlapping schema/domain writes. Each task estimate after actual environment/spike; no invented dates/cost.

| ID | Priority | Proposed role | Dependencies | Work | Specific acceptance gate |
|---|---|---|---|---|---|
| W1-01 | P0 | Lead | G0 | Reference baseline inventory and revalidate Python fixtures | Exact SHA commands, original vs revised expected cases; no prototype exposed |
| W1-02 | P0 | Mobile | G0 | Flutter native feasibility and dependency lock | Real device build, encrypted store, wrong-key fail, offline durable draft; ADR5–7 gate |
| W1-03 | P0 | Backend | G0 | Rust/PG modular foundation, reproducible toolchain | Isolated real PG, typed boundaries, build/test evidence, no paid service |
| W1-04 | P0 | QA | W1-01,W1-03 | Golden corpus and test harness | F01–F40 reviewed vectors, property/overflow/scope and failure fixtures |
| W2-01 | P0 | Financial | W1-03,W1-04,B01 | Scope, accounts, opening, exact money and journals | F01–F03,F39, append-only/scope/atomic invariant real PG |
| W2-02 | P0 | Financial | W2-01 | Pockets, transfer, fee, protected allocations | F04–F08, no silent Vault/Bills, stale consent tests |
| W2-03 | P0 | Financial | W2-02,B01 | Credit card and debt/PayLater/overdraft | F09–F17,F27,F40, per-card shortage and no duplicate principal |
| W2-04 | P0 | Financial | W2-02,B01 | Asset/receivable/restricted valuation lifecycle | F18–F23,F32,F33; cost/value, partial, unknown, no duplicate |
| W2-05 | P0 | Financial | W2-03,W2-04,B01 | Corrections/refunds/reconciliation and source resolution | F24–F31,F34,F39, unresolved actual and immutable history |
| W2-06 | P0 | Financial | W2-05,B02 | HP pools, recovery, financial timezone/cycle | F07,F38, multi-pool/holds/overtime and close concurrency |
| W2-07 | P0 | Financial | W2-06 | Commitments, income, payday, goals | F02,F35–F38, partial payment/recurrence and funded vs complete |
| W2-08 | P0 | Backend | W2-07 | Reports and export projections | Rebuild parity, actual/estimated/pending, CSV/JSON checkpoint |
| W3-01 | P0 | Security | W1-03,B03 | Provider-neutral identity and scoped access | Verified identity, anti-enumeration/linking, device revoke, negative cross-owner tests |
| W3-02 | P0 | Backend | W2-01,W3-01 | Typed REST/command envelope and durable ack | Schema, hash/idempotency/version, 401/403/409/422, concurrent retry |
| W3-03 | P0 | Backend | W3-02,W2-05 | Cursor/feed/snapshot and conflict protocol | Atomic ack/feed; stale plan vs actual, expiry/bootstrap |
| W3-04 | P0 | Mobile | W1-02,W3-03 | Encrypted local replica/outbox, offline recovery | Crash/ack lost/account switch/revoked device; pending not canonical |
| W3-05 | P0 | Security | W3-01,W3-04,B03 | Privacy, export/deletion, key recovery and audit | Wrong key, logs redacted, step-up, retention policy, recovery boundaries |
| W4-01 | P0 | UX | W1-02 | Design system and navigation | Accessible text scaling, non-color status, privacy/reduced motion |
| W4-02 | P0 | Mobile | W4-01,W3-04,W2-02 | Onboarding, Today, account/pocket UX | Confirmed opening, unknown, sync health, actual/effective distinction |
| W4-03 | P0 | Mobile | W4-02,W2-05 | Quick Log, Smart Repeat, basic import/inbox | Atomic split, dedup, catch-up, preserve failed actual |
| W4-04 | P0 | Mobile | W4-03,W2-07 | Finance workflows, debts, assets, bills, goals, cycle | End-to-end real-life synthetic journeys and consented recovery |
| W4-05 | P0 | Mobile | W4-04,W2-08,W3-05 | Reporting, export, settings/privacy | Correct totals/freshness, safe share, accessible error states |
| W4-06 | P0 | UX | G0 | Playable prologue and reviewed handoff | Fictional/optional inputs, useful result before CTA, no auto upload |
| W5-01 | P0 | Game | W2-07,B02 | Versioned reward/skill evidence | Idempotency, caps, no debt/wealth XP, correction and hardship preservation |
| W5-02 | P0 | Game | W5-01 | Quest/goal/achievement/chronicle lifecycle | Curated offline quests, evidence class, no automatic command |
| W5-03 | P0 | Game | W4-01,W5-02,B04 | Modular avatar/world/asset registry | License and cache, actual vs cosmetic, accessible reduced motion |
| W5-04 | P0 | Mobile | W4-05,W5-03 | Integrated Journey and Today status | No game gating, real vs earned vs cosmetic, valid XP persists |
| W6-01 | P0 | Companion | W2-08,W5-02 | Deterministic insight/context/what-if | Snapshot/assumptions, math parity, no simulated ledger/achievement |
| W6-02 | P0 | Companion | W6-01,W3-05 | Portable approved context and skills | Consent preview, source/freshness, export/deletion, no raw default |
| W6-03 | P0 | Mobile | W6-02,W5-04 | Companion UI and recovery next actions | Offline fallback, feasible alternatives, no shaming or fake opportunities |
| W7-01 | P1 | Mobile | W4-03,B03 | Native OCR/Android notifications/iOS share | Physical device granted/denied/revoked, OTP excluded, no auto-post |
| W7-02 | P1 | Security | W6-02,B03 | Scoped MCP and compatible clients | OAuth/scopes/injection/revoke, no ledger mutation, provider proof |
| W7-03 | P1 | Companion | W7-02 | Verified opportunity/opt-in automation proposals | Provenance, dates, no external action, separate activation approval |
| W7-04 | P1 | Game | W5-04,W6-03 | Richer content/reports/alternate life path | Evidence and rights, performance, no speculative promise |
| W8-01 | P0 | QA | W4-06,W6-03,W3-05 | Integrated E2E and adversarial regression | All mandatory P0 flow tests at exact SHA; no critical open issue |
| W8-02 | P0 | Security | W8-01 | Independent security/domain audit | Threat matrix, supply chain, restore, evidence traceability |
| W8-03 | P0 | QA | W8-01 | UX/device/performance and accessibility evidence | Human synthetic tasks, low-end device/offline, thresholds predeclared |
| W9-01 | P0 | Infra | W8-01,B05 | Lean hosting plan and capacity/load/restore rehearsal | Measured headroom, RPO/RTO agreed and tested; separate provisioning permission |
| W9-02 | P0 | Lead | W8-02,W8-03,W9-01,B05 | Pilot and Early Access go/no-go | Full cycle pilot as approved; no critical defects, rollback, owner release GO |
| W10-01 | P2 | Lead | W9-02,B04 | Party/shared scope exploration | Separate scope/role/transfer policy and consent; not enabled by default |
| W10-02 | P2 | Financial | W9-02,B04 | Full multi-currency/banking exploration | FX accounting, provider/legal/security and explicit scope |
| W10-03 | P2 | Lead | W9-02,B04 | Business/investment/desktop/cosmetics/licensing | Separate product/feasibility/financial/entitlement approval |

## Workflow states and issue contract
PLANNED -> READY only after dependency, policy, authorization and acceptance approved -> IN_PROGRESS (one assigned worker, base SHA) -> IN_REVIEW (PR exact SHA, test evidence) -> VERIFIED (independent reviewer, exact SHA) -> DONE only owner-approved merge where required. BLOCKED any time with blocker ID, owner, affected task, next action, resume condition. Reopen if evidence stale/changed SHA. One control issue and scoped child issues after approval; use GitHub PR/Issues/commits as source of truth; no automation active. Issue template: ID, linked requirement & D/ADR/F, scope/non-goals, dependency status, acceptance tests, negative cases, data sensitivity, owner, branch/base, evidence command/result, PR SHA, reviewer verdict, blocker/action. PR template: risk, changed files, exact-SHA commands/results, baseline failures and regressions, migration/rollback, security/data impact, screenshots synthetic if UX, outstanding blockers. No self-review as final independent approval.
 
## Gate matrix
| Gate | Must-pass evidence | No-go |
|---|---|---|
| G0 specification | reviewed ADR/PRD, traceability, posting cases and blockers classified, owner approves allowed wave | material rule unresolved for affected task; absent separate authorization |
| G1 foundation | reproducible toolchain/version locks, actual native feasibility, PG isolated test, reference fixture audit | no real device proof where necessary, plaintext fallback, reference exposed |
| G2 finance | all applicable F cases and baseline PRD §9; property-based scope/invariants, checked arithmetic, actual PG concurrency/rollback/idempotency | any discrepancy, duplicate, leakage, unauthorized protected debit or data loss |
| G3 sync/security | API contract and isolation, stale/actual/retry/ack lost/cursor crash, encryption actual files, revoke/recovery, malicious import/MCP | any critical auth/ledger/data integrity risk |
| G4 experience | widget/unit/golden/integration and accessible human synthetic tasks; reports match ledger; reward/Companion rubrics | core finance gated by RPG/AI; wrong math/unsupported claims; critical a11y flow |
| G5 performance/ops | predefined test profile, real measured latency/error/locks/memory/IO; actual encrypted backup restore, runbooks | capacity unknown for intended user cohort, restore not proven, no incident owner |
| G6 pilot/release | separately authorized cohort/privacy consent, >=one complete financial cycle validation hypothesis, 100% mandatory scenario pass; independent exact candidate review, rollback and explicit owner release GO | unresolved critical finance/security/data-loss defects, missing mandatory P0 or owner approval |

Critical = monetary invariant/corruption, unauthorized disclosure/access, unapproved financial/AI write, irreversible silent data loss, inability to recover intended acknowledged data; block even if tests green. P1/P2 individual gates include permission, platform and provider proof. Proposed UX targets first insight <=60s, Quick Log <=10s; empirical targets in PRODUCT, report distributions and sample rather than cherry-pick. Define latency/error/device budgets before load test; no fabricated benchmarks. Pilot synthetic internal before real-data cohort; no actual recruitment or real-data onboarding authorized.
 
## Coverage
R01 W4-06; R02 W2-01 W4-02 W3-01; R03 W2-01–05 W4-04; R04 W4-03 W3-04; R05 W2-06 W4-02 W4-04; R06 W2-03 W2-07 W4-04; R07 W2-04 W4-04; R08 W2-05 W4-03; R09 W2-07 W4-04 W5-02; R10 W3-01–05; R11 W2-08 W4-05; R12 W5-01–04; R13 W6-01–03; R14 W4-01–05 W5-03; R15 W3-05 W8-02 W9-01; R16 W1-04 W8-01–03 W9-02; R17 W6-02 W7-02/03 conditional; R18 W2-01 W2-04 W10-01/02 conditional. All P0 end-to-end tests W8-01. Requirements and tests are planned, not executed.
