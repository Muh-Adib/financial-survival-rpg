# WP0 — Specification consolidation and engineering handoff

**Historical WP0 seed.** Consolidated candidate now lives in [docs/wp0](../wp0/README.md). This seed is retained for provenance; no independent review or engineering GO yet.
Status: IN PROGRESS — documentation only. Owner decision D60 C, 2026-12-08.
Source checkpoint: 7edd3a02c759bd28d892ad9c001061d5a988b3da, draft PR #6. Numbered interview closed; specification and independent review NOT complete. No implementation, merge, deployment, infrastructure provisioning, paid service, real-user pilot, scheduled automation or deliberate CI execution authorized.

## 1. Source register and precedence
Read [PRODUCT-DISCOVERY.md](PRODUCT-DISCOVERY.md) as the accepted owner decision record, [ADVISOR-DISCOVERY.md](ADVISOR-DISCOVERY.md) as supporting discovery, [PRD v1](../prd_technical_blueprint_v1.md), [Glossary](../GLOSSARY.md), accepted ADRs, [implementation plan](../IMPLEMENTATION_PLAN.md), [development queue](../DEV_QUEUE.md), [README](../../README.md) and [agent contract](../../AGENTS.md). These were inspected at source checkpoint except individual ADR bodies, which must be retrieved before amendment. Preserve the historical baseline and evidence. Later explicit decisions supersede only conflicting clauses, not all earlier requirements. Proposed examples, formulas, libraries, service capabilities and target metrics are not verified implementation facts. WP0 must convert decisions into consistent reviewed normative contracts; no coding from this draft.

## 2. Consolidated product direction
* Real-life RPG for everyday financial adventurers. Indonesian individual users first; audience and market fit hypotheses. Playable fictional browser prologue; optional reviewed handoff; no forced disclosure.
* Today/Finance/Quick Log/Journey/Companion candidate IA. Finance remains directly accessible. Modern Cozy RPG, green-led mature visual language, layered 2D avatar and modular 2.5D world; asset licensing, rendering benchmarks and accessibility gates pending.
* Four layers: actual physical financial accounts/obligations; virtual allocation ledger; HP/cycle/recovery; net worth and distinct progression. Never equate wealth with XP. Financial health and data health distinct. Actual, pending, estimated, unknown, simulated clearly separated.
* Adaptive and disciplined pools, life goals, bills, income, independent per-card reserves, assets and receivables, recovery and correction, cash-source reconciliation and historical snapshots. Optional progressive setup, no fabricated balances. No money movement through the app.
* Deterministic contextual companion, decision simulation, skill development, curated adaptive quests and evidence-based progression. BYOA via officially supported MCP/user-owned clients is conditional, not an entitlement or guaranteed no-cost service. No first-party paid inference or shared credentials; no AI authority over ledger or reward.
* Flutter client; Rust/Axum/SQLx/PostgreSQL authoritative modular monolith; mandatory account; encrypted local cache and pending commands; typed command REST/cursor sync; private server DB. Python/SQLite remains a reference, not production service. Single base currency IDR first. Self-hosted, minimum practical initial cost; production security/restore/capacity gates remain.
* Ethical freemium, complete core financial functions and recovery/export; optional deterministic cosmetics only after approval. No pay-to-win, gambling, data sale, coercive streaks or paid AI dependency.
* D57 B complete agreed product is eventual target; D58 C supersedes public release timing, permits gated P0 early access. D59 B minimum initial cost, not waiver of production controls. P1/P2 are candidates until scope and feasibility reconciliation; no blanket approval of speculative features.

## 3. Baseline reconciliation / amendment ledger
Status for each row: required WP0 work, not completed amendment. Preserve historical documents, issue revised normative clauses with decision citations and reviewer sign-off.

| ID | Existing baseline / tension | Accepted decision basis | Required change / evidence |
|---|---|---|---|
| R01 | PRD §1.3 original phase and local prototype scope | D07.1 D12 D19 D57 D58 | Reconcile mandatory P0 with full target and gated expansions; explicitly record deferrals |
| R02 | PRD §3.2 limited deficit sources | D13 D44 D45 D53 D55 | Add actual insufficient allocation and controlled adjustment routes; no negative physical cash fallback; exact journal contract |
| R03 | PRD §3.3 pooled CC reserve and README pooled implementation | D26.1 D47 D48 | Per-card attribution and sum of positive shortfalls; settlement/refund/overpayment/release test matrix; amend relevant ADR |
| R04 | PRD §3.1/3.4 liquidity/net worth and schema | D26 D26.3 D33 D49 D50 D51 D52 | Define eligibility/restrictions, goal allocation, asset and receivable valuation, IDR and no double counting |
| R05 | PRD §5.2 active/closed correction | D15 D44 D48 D54 | Define net-effect atomic correction, later-event dependency conflicts, adjustment/actual refund distinctions, immutable snapshots |
| R06 | PRD §6.1 overtime denominator 1 and pending holds | D14 D34 D35 D45 D46 D54 | Separate nominal/effective capacity, nonmisleading overtime horizon, financial-day boundary, fixed allowance and carry-forward |
| R07 | PRD §6.2 XP for under-limit day, sweep and streak | D08 D16 D41 D42 D43 | Meaningful evidence, anti-farming, essential spending, no mandatory streak, append-only reward correction; numerical targets illustrative |
| R08 | PRD §7 lifecycle and recovery | D13 D26.2 D36 D39 D44 D45 D53 D54 | Inbox unresolved states; commitment dimensions; consented recovery; atomic cycle transition |
| R09 | PRD §8/10 local SQLite authority alternative; AGENTS Expo gate | D18 D19 D21 D23 D24.1 D24.2 D25 D56 | Flutter native feasibility; Rust/Postgres authority; scoped idempotency and cursor sync. Revise ADR0005–0007 and relevant accepted ADR clauses |
| R10 | README reference API, old DEV_QUEUE and implementation plan | D18 D20 D24.1 D32 D60 | Preserve historical M0/M1 evidence, pause old queue; approved new dependency graph and test parity plan required |
| R11 | Advisor discovery proposed tools/compatibility | D09.1 D17 D27–D28 D40 | Narrow permissions, consent, versioned skill contracts, current feasibility testing; no claim of supported provider before evidence |
| R12 | Operational assumptions not measured | D24.3 D28 D32 D58 D59 | Cost scenarios, isolated environments, capacity and restore proof, explicit host/key/budget approvals before provisioning/release |

## 4. Initial posting-matrix seed (synthetic, not approved executable schema)
All values IDR; assume identified source, sufficient physical cash where stated, scope ownership and no other changes. Delta of deficit is negative when shortfall increases. For every row assert balanced financial journals, allocation invariant (eligible on-budget liquid = sum of nominal allocations + nonpositive deficit, subject to reviewed D51 restrictions contract), no duplicated assets/liabilities, atomicity, idempotency, provenance, and no unintended progression. Complete debit/credit account codes, pending holds, reversal dependency and invalid-input tests in formal matrix; these examples do not establish unsupported journal counterpart rules.

| Case | Actual input | Expected economic/allocation result | Decisions |
|---|---|---|---|
| G01 | Cash 1m; op 100k, bills 400k, vault 500k; actual ordinary expense 250k | Cash 750k; op 0, bills 400k, vault 500k, deficit -150k; NW -250k | D13 D45 |
| G02 | Bank 100k; observed actual expense 150k, source unknown | Durable unresolved event 150k; no canonical posting or invented income | D26.2 D53 |
| G03 | G02 confirmed overdraft 50k | Cash -100k, liability +50k, NW -150k; exact allocation/overdraft journal review required | D53 D55 |
| G04 | Cards A debt 1m/reserve 800k, B debt/reserve 500k; settle A 1m | A debt/reserve 0, B unchanged, cash -1m, deficit -200k if no explicit extra funding, NW neutral for principal | D26.1 D47 |
| G05 | Actual loan installment 1m: principal 750k, interest 200k, fee 50k; bills 800k | Cash -1m, liability -750k, bills -800k, deficit -200k, NW -250k assuming interest/fee not previously accrued | D55 |
| G06 | Active cash purchase 300k then actual refund 100k | Cash and eligible original pocket +100k, net expense 200k; closed-cycle refund into current Unallocated without rewriting snapshot | D15 D48 |
| G07 | Liquid 1.85m, nominal op 500k, bills 1m, shield 800k, goal 200k | Deficit -650k; illustrative single-pool plan-preserving effective HP 0; no claim of fully backed pocket | D44–D46 |
| G08 | G07 consented op -200k, goal -50k, shield -400k | Deficit 0; op 300k, goal 150k, shield 400k, bills 1m; cash/NW unchanged | D45 D46 |
| G09 | Asset cost 8m, latest value 5m, sale 4.5m, fee 100k | Cash +4.4m, remove valuation 5m, NW -600k since prior valuation, lifetime net result -3.6m; no double loss | D49 |
| G10 | Lend 1m, collect 400k, confirmed write-off 200k | Initial cash -1m/receivable +1m; collection cash +400k/receivable -400k; write-off receivable -200k/NW -200k; remaining 400k | D50 |
| G11 | Locked deposit 5m plus bank 2m, wallet 500k, cash 300k | Eligible liquidity 2.8m; deposit separate asset; confirmed principal conversion not new income | D51 |
| G12 | Actual IDR debit 160k for foreign purchase and separate 5k fee | Cash -165k; foreign original metadata optional, no estimated FX substituted for actual | D52 |
| G13 | Op 300k, bills 500k, shield 1m, deficit -100k; confirmed cycle transition | Carry 1.7m liquidity and all allocations/deficit unchanged absent explicit posting; snapshot immutable | D54 |
| G14 | Devices A/B offline observed cash payments 300k/250k; last acknowledged cash 500k | First 300k accepted, canonical cash 200k; second preserved unresolved until source evidence; identical retry never duplicates | D56 |
| G15 | Planned allocation stale after accepted transaction | Reject/re-preview materially changed outcome; require renewed consent; no actual event discarded | D21 D25 D56 |
| G16 | Actual reward evidence invalidated vs later genuine hardship | Compensating reward adjustment only for invalid award; valid XP and independent entitlement preserved | D43 |

Expand with property-based random valid/invalid event sequences, partial/overpayment/refund boundaries, restricted source, multiple pools, closed-cycle correction, duplicate and failure injection, concurrency across and within scopes, exact numeric overflow, auth isolation, and proof of parity with approved rules rather than reproducing old bugs. No tests executed for this document.

## 5. Dependency-ordered WP0 package
IDs are proposed documentation tasks, not active engineering work or created GitHub issues. Status starts OPEN unless specifically noted.

| ID | Deliverable | Dependencies | Acceptance |
|---|---|---|---|
| WP0-A | Decision register closure and source reconciliation inventory | D60 | All numbered decisions accepted, exact SHA/readback; this handoff seed exists |
| WP0-B | Revised PRD, glossary, domain rules and ADR amendment drafts | A | Every R01–R12 mapped to specific source clause and D decision, ambiguity ledger maintained |
| WP0-C | Canonical posting matrix, lifecycle and formula contracts | B | Every accepted event and failure case mapped to exact journals/state, golden vectors; unresolved entries block affected slices |
| WP0-D | Architecture, API, sync, identity, security/privacy and MCP specs | B/C interfaces | Explicit owner scope, authorization, idempotency, wire precision, recovery, threat model, consent, capability gates |
| WP0-E | Game design, UX, design system and Companion experience | B/C semantics | Complete user journey/empty/error/offline/recovery/accessibility, reward integrity, content scope, design hypotheses |
| WP0-F | P0 early-access scope, P1/P2 full-product target, traceability and validation plan | B–E | Mandatory requirements mapped to acceptance, no silent deferrals, prototype/native feasibility and pilot gates |
| WP0-G | Master plan, agent skills/instructions, proposed work items, release and cost runbook | C–F | Dependencies and work ownership, risk gates, evidence templates, no invented estimates or automatic permission |
| WP0-H | Independent specification review and owner gate | B–G | Separate reviewer checks contradictions, completeness, financial/security risks and exact SHA; critical ambiguities resolved or explicitly deferred; owner implementation decision |

After separate implementation GO, candidate waves: reference revalidation and feasibility -> foundation -> authoritative domain/Postgres and golden parity -> identity/sync -> thin integrated Flutter experience and financial features -> progression/Companion -> gated capture/MCP -> integrated QA -> authorized early access -> complete-product expansion. Exact dependency graph, sizing and parallelism are WP0-G outputs, not fixed here. No coding before approval.

## 6. Blocker register / decision boundaries
* B01 — formal accounting: unknown adjustment counterpart/limits, restricted liquidity vs nominal allocation, multiple-pool effective spendability/pending holds, exact deficit recovery, asset/receivable partial-disposal basis, accrued vs cash interest, refund/reversal dependencies and reserve surplus/issuer credit. Domain spec and senior review; material policy ambiguity escalates.
* B02 — timing/progression: date inclusivity and DST changes, fixed allowance/holds, close cutoff and pending events, XP caps/thresholds/evidence/entitlement fallback. Candidate parameters not production promises.
* B03 — platform/security: native Flutter feasibility, local encryption/key lifecycle, auth provider and recovery, offline revocation/retention, backup destination/key/restore, MCP client/plan/region compatibility, device targets. No execution without appropriate authorization.
* B04 — scope: distinguish complete-product target from conditional candidate integrations, P0 baseline and P1/P2 explicit deferrals. D58 changes timing, not authorization to remove mandatory features. Confirm material changes before code.
* B05 — operations/human: server/domain/provider/region, cost ceiling, backup destination and credentials, account distribution, data handling/retention, actual pilot and release approval. No assumption of UDP resources or S3. RPO/RTO candidate targets, not SLA.
* B06 — evidence: reference README describes historical M1-B, no current runtime rerun. Need exact-SHA test and independent review before implementation gate. No market-fit or capacity claims.
* B07 — process: old README/DEV_QUEUE/IMPLEMENTATION_PLAN/AGENTS instructions inconsistent with new stack and permissions. Preserve historical evidence, add current checkpoint, formally reconcile in WP0-G.

## 7. Review/permission gate
D60 authorizes WP0 documentation and specification review only. This is an initial consolidation artifact authored in the same session as D60, not an independent review or WP0 completion. Review must be performed by a separate qualified reviewer with source access and traceability. Do not mark a task DONE merely because text exists. Keep draft PR open, no main merge. No implementation, test execution requiring new environment, external pilot, service provisioning, paid runner, automation or deployment granted. Record blockers and exact evidence, obtain explicit owner approval before each later action class.
