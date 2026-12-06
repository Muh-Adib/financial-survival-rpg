# Product Re-Discovery — Financial Survival RPG

Status: DISCOVERY / PROPOSED. 7 Dec 2026 (WIB). No production development authorized by this document.
Baseline: [main 3e624ac](https://github.com/Muh-Adib/financial-survival-rpg/commit/3e624ac4185d3ff9382b2bf5b1e84ee95fb85cd2).

## 1. Source of truth and owner intent
Owner wants to mature product concept, storytelling, commercial desirability before installation, sustained healthy engagement and real-world financial literacy before resuming development. Use SOSTAC (Situation, Objectives, Strategy, Tactics, Action, Control), BMAD and Ask-Matt, with durable Git notes as agent context. Owner likes green UI and supplies a rough visual/icon reference: [Pinterest](https://pin.it/3Yk8JW3hT). Reference is inspiration for appearance and possible icon shapes, not a specification, asset license, or final screen design. The link could not be opened during this session; visual contents NOT VERIFIED. Request screenshots or accessible pins when visual review is needed; do not infer exact palette/iconography. Green preference is explicit; shade, typography, art style, logo, character and layout are undecided.

Canonical financial contracts remain [PRD v1](../prd_technical_blueprint_v1.md), [Glossary](../GLOSSARY.md), accepted ADR-0001–0004. Preserve pooled liquidity, virtual pockets, protected Vault/Bills, integer money, scoped append-only double-entry journals, explicit consent, no double counting. Do not replace these silently. UX language may be simpler without changing domain semantics. [Implementation plan](../IMPLEMENTATION_PLAN.md), [DEV_QUEUE](../DEV_QUEUE.md) and [Expo spike](../EXPO_SPIKE.md) are engineering baseline, not permission to resume implementation. Python reference 29/29 historical tests; Expo probe 2/2 historical headless tests; PR #5 merged feasibility only; ADR-0005–0007 remain proposed; native, dependency and encryption gates unproven. No real financial data in prototypes.

## 2. Product thesis — hypotheses, not commitments
A real-life financial RPG: help people understand what their available money must cover, make informed daily decisions and see progress in actual habits. Financial literacy as an outcome of playing and reflection, not mandatory lectures. Acquisition through curiosity and play; retention through recurring usefulness and emotional progress; transformation through better real-world decisions. Candidate emotional journey: uncertainty -> clarity -> resilience -> growth. Financial hardship is not player failure. No random paid rewards, punishment for absence, forced streaks, shame for essentials, pay-to-win or lending incentives. Time spent is not a success metric. Make returning after a lapse easy.
 
## 3. SOSTAC working hypotheses
- Situation: gap between access, understanding and consistent behavior is a hypothesis to measure; no market-fit claim. Compare expense trackers, envelope budgeting, habit companions and gamified financial apps. Validate with primary interviews and sourced research.
- Objectives: first meaningful insight before installation; low-friction activation; repeat useful actions; comprehension and self-reported control; willingness to pay; privacy.
- Strategy: compare young workers, adult students, freelancers and recovery-oriented users; choose initial segment after evidence. D01 identity accepted: hybrid Real-Life Financial RPG with realistic utility; initial audience remains open.
- Tactics: short relatable content -> browser-based synthetic/optional input Financial Survival Check -> decision simulation -> voluntary beta/app CTA. No forced sign-up, bank connection or paid infrastructure. Show assumptions and uncertainty; no guaranteed safe-spend claim.
- Action: research/interviews, test messaging, paper/clickable prototype, then limited consented pilot; no production coding until owner gate. Separate prototype permission from production approval.
- Control: proposed internal hypotheses (not industry benchmarks): 20–30 interviews, 300 qualified landing visitors, 25% starts, 60% completion among starters, 15% beta intent among completers, first value <=60s, quick log <=10s, D7 >=40%, D30 >=20% among activated cohort. Define denominators, observation windows, safety/benefit measures, sample limitations; validate over one Financial Cycle. No raw balances, transaction contents, notification payloads in analytics. Targets/pricing not approved.

## 4. UX direction — initial constraints
Green as visual preference; not a finalized token system. Explore coherent modern, adult-friendly designs with clear hierarchy, legible nominal values, accessible contrast and non-color state cues. Separate visual design (DESIGN.md later) from interaction/flow (EXPERIENCE.md later). Test financial clarity before aesthetic novelty. Never hide real balances, assumptions, debts or protections behind game metaphors. Recovery supports honest correction and essential needs. Candidate core interaction: see current runway -> understand choice -> log/confirm -> see updated plan and meaningful progress. Test game-first, practical-first and hybrid presentation. No reference asset copying or implementation based solely on mood board.

## 5. Decision register — one question at a time
Use OPEN / PROPOSED / ACCEPTED / SUPERSEDED; record owner answer verbatim or faithfully summarized, rationale, affected docs, dependencies and validation. Agent recommendation is never owner acceptance. Only accepted decisions become binding after checking against existing PRD/ADRs; if conflict, propose explicit amendment and get approval. Keep historical decisions traceable.

| ID | Topic | Status |
|---|---|---|
| D01 | Primary product identity and entry promise | ACCEPTED: C hybrid, realistic; simulation as acquisition |
| D02 | Initial audience and real-life job to be done | OPEN |
| D03 | Emotional promise and narrative premise | OPEN |
| D04 | Player/character/companion and progression | OPEN: My Avatar Today preferred; wealth-to-avatar mapping undecided |
| D05 | Core game loop and balance of simulation vs real data | OPEN |
| D06 | Pre-install playable experience and conversion | OPEN |
| D07 | Onboarding, quick log, trust and permissions | OPEN |
| D08 | Healthy repeat use, recovery, XP and reward guardrails | OPEN |
| D09 | Contextual learning and measurable behavior change | OPEN: personalized practical advisor required; see D01 addendum |
| D10 | Visual identity, navigation, accessibility and icon system | OPEN |
| D11 | Monetization, free/premium boundaries and validation | OPEN |
| D12 | MVP scope, pilot metrics, domain decisions and release gate | OPEN |

### D01 — What is the primary identity?
A. Personal finance utility first, game elements motivate use.
B. Real-life RPG first, actual financial management powers the game.
C. Hybrid: compelling playable entry, genuine financial utility as daily reason to return.
D. Financial life simulator first, practice decisions before using real records.
Accepted by owner: C, more realistic, with pre-install simulation as proposed entry. Test whether first value is clear even to someone who dislikes bookkeeping or does not identify as a gamer. In C, game and financial views must be one coherent experience, not two unrelated products. No separate fictitious currency affecting actual balances.

### D01 owner decision and addendum — 7 Dec 2026
Owner explicitly agrees with C and requests realistic treatment. Owner likes the concept 'My Avatar Today'; asks how the avatar evolves as real wealth increases (exact progression mechanism unfinished, not accepted). Owner prioritizes a financial advisor that gives actionable, life-specific insight and finds attainable opportunities rather than generic advice or judgment. Example: a low-income smoker may leave if simply told to quit. Respect autonomy, do not endorse smoking or hide health risks; protect essentials, acknowledge current spending, suggest feasible choices and verified opportunities, offer optional gradual reduction/support only when appropriate. Teach attitude and financial habits indirectly through supported decisions, reflection and progress, not manipulation. User requests external AI clients (Gemini, ChatGPT, etc.) with custom MCP, skills and user automation rather than our own billed inference tokens. Record as product requirement: no first-party paid LLM inference, no shared API key or browser session scraping; optional user-owned AI integration, subject to client capabilities, plan, region, privacy and quota. Automation must be user-approved, revocable and capable of safe fallback. No guaranteed support or zero total operating cost. Core finance experience must work without external AI. See [advisor discovery](ADVISOR-DISCOVERY.md) for proposed architecture, capability evidence and open decisions. D02 initial audience remains next; avatar mapping and advisor exact permission/UX/monetization to be grilled later.

## 6. Lean BMAD + Ask-Matt workflow
Use BMAD discovery/PM/UX facilitation for product brief, PRFAQ, user research, experience and visual design, requirements and acceptance. Use Ask-Matt grill-with-docs style (grilling + domain modeling) to explore dependencies one decision at a time and record each outcome in Git. Read existing code/docs to answer facts; ask owner only decisions requiring judgment. Prototype when discussion alone cannot answer interaction questions. Avoid duplicate documentation, agents and engines; preserve existing glossary and ADRs. Add PRFAQ, GAME-DESIGN, DESIGN, EXPERIENCE and validation evidence only as decisions justify them; derive approved PRD amendments and tickets from the same record. For later authorized implementation, use vertical slice TDD, independent review and exact-SHA evidence. No skill installation, paid runners or automation in this discovery step.
References: [BMAD clarify](https://docs.bmad-method.org/plan/research-a-decision/), [BMAD existing repo](https://docs.bmad-method.org/existing-codebases/start-in-an-existing-codebase/), [BMAD design](https://docs.bmad-method.org/plan/design-ux-and-architecture/), [Ask-Matt](https://github.com/mattpocock/skills/blob/main/skills/engineering/ask-matt/SKILL.md), [Grill with docs](https://github.com/mattpocock/skills/blob/main/skills/engineering/grill-with-docs/SKILL.md). These inform the workflow; not installed or executed as agent packages.

## 7. Handoff / stop
Work on the discovery docs branch only during the interview. Update this register after each explicit owner decision; preserve unresolved choices. Keep PR draft; no merge, app implementation, Expo migration, CI trigger, infrastructure work, paid services or production data. Do not resume old DEV_QUEUE engineering items from this document. Current frontier: D02 (initial audience). D01 accepted; D04 and advisor details remain open. Product discovery complete only when identity, target, narrative, gameplay, UX, growth, healthy retention, monetization, validation and MVP boundaries are resolved or explicitly deferred with risks. Empirical validation remains necessary even after agreement; do not claim market fit. Owner must explicitly authorize next phase.
