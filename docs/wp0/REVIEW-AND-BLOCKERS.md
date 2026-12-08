# Specification review and human blocker register
Review type: author-side senior specification consistency review; not independent sign-off. Source 0d361b545e20878cd4a7d10627aad67adfec02eb; candidate documents in this WP0 package. ADR0001–7, PRD, glossary, README, legacy plans, AGENTS, discovery and supporting documents inspected; no runtime or native tests, no cost quote, no provider verification. Independent reviewer must inspect candidate exact SHA and source; no implementation GO until owner approves.

## Findings and disposition
| ID | Severity | Finding | Disposition |
|---|---|---|---|
| S01 | Critical | Old local-authoritative Expo ADR5/7 conflicts D18/D21/D24.2 | Amendment draft replaces direction; preserve historical evidence; native/security proof B03 |
| S02 | Critical | PRD 3.2 limited deficit and prototype rejects actual underallocated expense / may allow negative cash | D13/D53 explicit F04/F16/F17; formal mixed sources B01 |
| S03 | Critical | Pooled CC reserve offsets one card shortage | D26.1/D47 per-card formula and F09–F11; surplus/issuer B01 |
| S04 | Critical | Closed snapshot vs invalid historical XP correction or reversal spent allocations | Snapshot remains immutable, linked current correction/reward adjustment; dependency rules B01/B02 |
| S05 | Critical | Mixed restrictions/underbacking and multi-pool independent maxima could overstate spendable | Effective capacity conservative, forbid summed maxima, exact formula B01 |
| S06 | High | Overtime denominator1 and streak/sweep create misleading spend allowance or coercion | D14/D34/D35/D46 and game rules; exact time/calibration B02 |
| S07 | Critical | Asset sale baseline cost-only example vs D49 latest valuation/lifetime result; same assets duplicated in accounts | F19/F20 and distinct identity; formal partial/valuation basis B01 |
| S08 | High | Unresolved actual source and reconciliation difference may be confused with fabricated income or rejected plan | Durable observation; separate actual/plan; F17/F28; formal counterpart B01 |
| S09 | Critical | Sync ack loss, stale commands, offline device revocation risk duplicate or loss | Proposed typed protocol, durable results and cursor, no LWW; security exact protocol B03 |
| S10 | High | D19 earlier C then B, D19.1 local commit superseded D21 | Mandatory account and server authority, offline pending only; no E2EE claim |
| S11 | High | D57 B all features before public vs D58 C Early Access, D59 B vs production controls | Release timing revised only, P0/P1/P2 distinction; scope B04, operations B05 |
| S12 | High | Historical README/DEV_QUEUE/AGENTS can trigger wrong stack or coding prematurely | New WP0 index and checkpoint, historical queue paused, no implementation |
| S13 | High | D09.1/D27.2 provider availability, native capture, cost and rights unproven | Capability gated, fallback; B03/B04/B05 |
| S14 | High | Opening distinct keys, repeated capture and reward replay previously incomplete | F01/F39, scope idempotency + observation dedup and reward evidence; tests required |
| S15 | Medium | No measured UX/perf/market validation or price/host assumption | Hypotheses explicitly marked; test and owner gates |
| S16 | Critical | Interest previously accrued or financed purchase approval could be counted twice | F12/F13/F40 actual incurred vs forecast and accrued liability, final schedule rules B01 |
| S17 | High | Initial PR #6 unexpectedly not draft at inspection | Converted to draft, no merge; verify final PR state |
 
## Blockers (no invented approvals)
Engineering resolver means can propose/review detail in WP0, not authorization to code or run external feasibility. Material policy changes escalate to owner. Human-only decisions grouped to avoid more routine Grill rounds.
| ID | Nature / owner | Unresolved decision or evidence | Blocks | Resume condition |
|---|---|---|---|---|
| B01 | Domain lead + independent financial reviewer; owner if material policy conflict | Exact journals for unknown adjustment counterpart/positive delta/reclassification, eligible mixed/restricted liquidity, multi-pool capacity/holds, partial refund/reversal spent allocations, per-card surplus/issuer credit, partial asset disposal/valuation/writeoff, interest accrual, receivable allocation, overdraft/payment source and allocation | W2 affected tasks; G0 affected scope | Reviewed formal rules, exact balanced golden vectors and owner-approved material changes/deferrals |
| B02 | Domain/game/UX reviewer; owner for material reward or day policy | Date target inclusivity, anchor day, DST, prospective timezone, fixed quota/carry, holds, cutoff and late events; XP caps/thresholds, evidence, invalid entitlement fallback | W2-06 W5-01 | Deterministic versioned rules, golden timeline and reward tests; prototype thresholds labelled |
| B03 | Security/mobile lead, human provider/device owner | Identity provider and account recovery, device access, offline authorization duration, key/storage and backup recovery, native Flutter and capture feasibility, MCP client scope and support, data retention/deletion | W1-02 W3 W7 | Separate authorized synthetic native/identity/security feasibility; approved provider/config and retention; no secrets in issue |
| B04 | Product owner + design/engineering | Final P0 acceptance list, complete product boundaries vs conditional P1/P2, asset rights/budget and exact platform targets; no silent cut of mandatory v1 | W5-03 W10; G0 and release | Approve scoped traceability/deferrals and rights; no speculative capability promised |
| B05 | HUMAN owner/infra/security | Actual host/domain/region/provider, spend ceiling, independent backup target/key custody, distribution account, retention/legal requirements, RPO/RTO, operational responsibility, pilot/deployment/automation permission | W9 and any provisioning/real data/paid action | Explicit separate approvals plus actual capacity/restore/incident evidence; no assumption UDP/S3 |
| B06 | Independent reviewer / QA | Source and candidate exact-SHA review, reference/runtime evidence not executed; no market evidence | G0 and later release | Separate reviewer signed findings; executable tests after authorized implementation, empirical validation after consent |
| B07 | HUMAN owner | Implementation GO (task/wave/permissions), merge and release approvals distinct | all W1+ | Explicit approval after reviewed WP0; no auto merge/deploy |

## Decision traceability
Every numbered decision and subdecision maps to at least one specification section and requirement/work item. Group mapping intentionally keeps historical alternatives in source; D01 addendum included.
| Decisions | Requirement(s) | Specification / work |
|---|---|---|
| D01 D02 D03 D04 D04.1 D05 D06 | R01 R12 R13 | PRODUCT vision, GAME GDD; W4-06 W5 W6 |
| D07 D07.1 | R02 R04 R10 | PRODUCT capture/UX, ARCHITECTURE; W4-02/03 W7-01 |
| D08 D08.1 D16 D41 D42 D43 | R12 | GAME reward/quest; W5-01/02/03 |
| D09 D09.1 D17 D27 D27.1 D27.2 | R13 R17 | GAME/ARCHITECTURE Companion/MCP; W6 W7 |
| D10 D10.1 D30 D31 | R14 R12 | GAME design; W4-01 W5-03 |
| D11 | R12 R16 | PRODUCT monetization, GAME entitlement; W10-03 conditional |
| D12 D20 D32 D57 D58 D59 D60 | R15 R16 | DELIVERY gates, ADR register, ARCHITECTURE ops; G0 W8 W9 |
| D13 D44 D45 D46 D53 | R03 R05 R08 | DOMAIN invariants/F04/F07/F16/F17/F28; W2-02/05/06 |
| D14 D34 D35 D54 | R05 | DOMAIN time/cycle F38; W2-06 |
| D15 D39 D48 | R04 R08 | DOMAIN F24–31; W2-05 W4-03 |
| D18 D19 D19.1 D21 D22 D23 D24 D24.1 D24.2 D24.3 D25 D28 D56 | R10 R15 R18 | ARCHITECTURE, ADR amendments; W1 W3 W9 |
| D26 D51 D52 | R02 R03 R07 R18 | DOMAIN F01–08 F32/33; W2-01/02/04 |
| D26.1 D47 | R06 | DOMAIN F09–17 F26/27/F40; W2-03 |
| D26.2 | R08 | DOMAIN F17; W2-05 |
| D26.3 D49 D50 | R07 | DOMAIN F18–23; W2-04 |
| D26.4 D33 | R09 | DOMAIN goals F35/36; W2-07 W5-02 |
| D29 | R11 R13 | PRODUCT reporting GAME Companion; W2-08 W6 |
| D36 D37 D38 D55 | R04 R06 | DOMAIN F02/F12–15/F34–40; W2-07 W4-03 |
| D40 | R13 | GAME isolated simulation; W6-01 |

## Reviewer checklist
1 Verify accepted source decisions and explicit overrides; inspect historical ADR clauses vs amendment register; no unresolved critical contradictions treated as ready.
2 Verify every posting case balanced, correct allocation sign, no duplicate asset/liability, actual/forecast separation, recovery and time semantics; reconcile F19–F32 flagged candidates, review B01/B02 exact rules before affected code. 
3 Verify data model/API/sync/MCP threat paths, native and auth feasibility boundaries; no permission leak or raw financial data. 
4 Check all R/F/decision coverage, backlog graph, test gates and mandatory v1 scope; decide explicit deferrals only with owner. 
5 Check game/UX/companion evidence and accessibility, no moral scoring, paid dependency or invalid reward. 
6 Check cost/infra/release runbook and hard stop. Publish findings with severity, evidence path/line, affected task, correction or blocker, exact reviewed SHA, verdict APPROVE/WITHHOLD. Author review disposition: WITHHOLD engineering GO until B01–B07 applicable gates resolved. Do not claim independent review completed.

## Static audit evidence (author-side, source candidate 9ae768b393fc82f919e476ee38328f800aafd70b)
Readback of 9 newly written WP0 documents matched submitted content. Extracted unique D identifiers from source headings: 75 (60 numbered plus 15 subdecisions; D01 addendum shares ID). All 75 present in explicit decision traceability table; presence does not prove semantic completeness. Parsed 42 unique work items, 35 P0/4 P1/3 P2; dependency DFS found no cycles and no unknown dependency identifiers (G0 and B01–B07 external gates). Counted 18 requirement rows and 40 posting rows. These are static document checks only; no app, native, database, CI or financial runtime tests. Further detailed candidate contract resolutions in [OPEN-CONTRACT-PROPOSALS](OPEN-CONTRACT-PROPOSALS.md); remain subject to independent review. Corrected F31 wording to specify deficit moves toward zero only with explicit recovery. Historical execution documents now carry WP0/paused banners, agent contract review-only.