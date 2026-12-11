# Game Design, UX System and Companion — WP0 Closure Update
Sources: `D01–D11, D16–D17, D26.3–4, D27–D31, D33, D35, D37, D39–D43`; formalized in [ADR-0011](../adr/adr_0011_deterministic_progression_and_simulation.md) & [ADR-0012](../adr/adr_0012_consent_scoped_companion_and_mcp.md). Resolves `FND-16`, `FND-22`, and `FND-21` UX items; open calibration/policy choices sit in `OD-05` & `OD-07`. Finance remains 100% usable without RPG or external AI.

## GDD & Reward Integrity (`FND-16`, `OD-05`)
- **Core Loop:** `Discover -> Decide -> Act -> Confirm -> Progress -> Reflect`. Actual ledger truth stays cleanly isolated from plans and simulations.
- **Dual Progression:** `My Avatar Today` displays current readiness/data trust (zero moral grade); `Character Progression` (Level, XP, 10 Skill Mastery tracks, Permanent Achievements) and optional `Living World` persist across hardship. Declared pre-existing assets confer zero retroactive XP. Real-Life Inventory stays separate from cosmetic entitlements.
- **Deterministic Idempotent Rewards:**
  - Unique grant key: `(owner_scope_id, rule_version, evidence_source_id, action_type, window_key)`.
  - Evidence separation: `LEDGER_BACKED`, `LEARNING_PRACTICE`, and `SELF_REPORT` (with separate weekly XP cap on `SELF_REPORT`).
  - **Anti-Farming Rules (`FND-16`):**
    - `Shield XP`: requires Vault growth sustained for minimum window (`>= N` days / cycle closure) **AND** `net_total_liability_delta <= 0` over that window (blocks borrow-to-Vault farming).
    - `Recovery XP`: triggers ONLY when `D == 0` **AND** the resolved `LIQUIDITY_ALLOCATION_DEFICIT` episode retains `net_unrefunded_trigger_deficit_minor > 0`, bounded at **max 1 deficit-recovery XP grant per Financial Cycle** (or verified net reduction of aggregate scope debt without refinancing churn). Specifically, `net_unrefunded_trigger_deficit_minor = max(0, sum(deficit_created_by_triggers) - sum(linked_F24_refunds_and_F30_reversals_on_triggers))` (clamped `<= episode_peak_deficit`). A synthetic round-trip (`F04 -> F24 -> F07`) yields `net_unrefunded_trigger_deficit_minor == 0`, so `F07` clears `D = 0` financially with **`0 Recovery XP`**. If a subsequent `F24`/`F30` reverses a trigger after `F07` already granted `Recovery XP` and drops `net_unrefunded_trigger_deficit_minor` to `0`, the ledger posts an append-only compensating negative `reward_event` (`revoked_xp = original_granted_xp <= granted`, deterministic level recompute per `OD-05d`).
    - Zero XP for borrowing, transfer counts, skipped essentials, raw drafts, or account wealth size.
  - **Append-Only Invalid Reward Reversal (`D43`):** Closed cycle snapshots remain immutable. Invalid historical grants (including post-`F07` trigger reversals) post compensating negative `reward_events` bounded strictly by `revoked_xp <= original_granted_xp`. Paid/independent cosmetics remain protected; invalid equipped items revert gracefully to free defaults with clear explanation. Owner approved (`OD-05d = A`, `#7#issuecomment-7605515228` / `7607571582`): D16 curve (`next_level = 100 + 25*(L-1)`) as `P0` baseline + deterministic level recomputation on XP revocation, subject to `B06` independent review of vectors (`W0-01-B06-REVIEWED-VECTORS.md`).
  - **`Life Rhythm` (`OD-05b`):** Replaces punitive `Survival Streak`. Candidate definition: weekly meaningful engagement cadence (`>=3/7` days in financial week with confirmed log, reconciliation, review, or non-financial reflection, plus 1 missed-week grace/recovery badge, never resetting XP on hardship or absence).
- **Quests & Skills:** Versioned curated templates + user personal quests + AI draft-only (`SUGGESTED -> ACCEPTED -> IN_PROGRESS -> EVIDENCE_REVIEW -> COMPLETED -> REFLECTION`). 10 Skill domains (`Explorer..Master` mastery distinct from XP; zero professional certification claims).
- **Assets & Rendering (`D10.1`, `D31`):** Zero spendable virtual currency MVP; direct unlock/equip; crafting deferred (`W10-03`). Layered 2D avatar + modular prerendered orthographic 2:1 `2.5D` Living World (Flutter UI independent; Flame/custom canvas evaluated on real devices in `W5-03`/`W8-03`). Core assets bundled offline; lazy load + bounded LRU texture cache; offscreen animation paused; mandatory reduced-motion static fallback. Detailed specs in [ART-DIRECTION-BIBLE](../assets/ART-DIRECTION-BIBLE.md) (Asset PR).

## UI/UX, Accessibility & Bahasa Indonesia Localization (`FND-22`, `FND-21`)
- **Accessibility Baseline (`WCAG 2.1 AA`):**
  - Minimum color contrast **`4.5:1`** (normal text) and **`3.0:1`** (large text / non-text UI indicators) verified across Light, Dark, and High-Contrast themes.
  - Full **`200%` text scaling** without truncation, clipping, or overlapping controls.
  - Touch targets **`>= 48x48` logical px**; full keyboard & screen-reader (`TalkBack` / `VoiceOver`) traversal.
  - **2.5D Canvas Semantic Parity:** Because Flame/canvas graphics cannot expose native semantic nodes automatically, `Journey` / `Living World` MUST provide an integrated Flutter `Semantics` overlay AND a synchronized accessible list/summary mode exposing every zone, state, and milestone cleanly.
  - Semantic color + icon + text labels (never red-only shame). Tabular figures (`fontFeature: tnum`) for IDR amounts.
- **Bahasa Indonesia-First (`l10n`) & Plain-Language Glossary (`FND-22`):**
  - Primary copy uses supportive, non-technical Indonesian (e.g., mapping `Unfunded Deficit` -> *"Selisih Alokasi Belum Tertutup"*, `CC Payment Reserve` -> *"Cadangan Bayar Kartu Kredit"*, `Life Rhythm` -> *"Ritme Bertahan"*), keeping canonical domain IDs under the hood.
- **Shield Distinction (`FND-21`):** `Today` and `Finance` visually separate **`Liquid Shield`** (`Vault` pocket inside `L`, spendable on Break-Shield consent) from **`Illiquid Emergency Reserve`** (off-budget Deposito/Gold valuations outside `L`).

| Flow | Core Steps | Edge, Error & Accessibility Acceptance |
|---|---|---|
| Playable prologue | Fictional/voluntary local scenario -> choice -> consequence -> share/handoff | Static lightweight TS/`BigInt`; value before CTA; zero PII upload; reviewed local handoff |
| Setup | Verified auth -> origin/context -> opening (`F01a–d`) -> templates -> preview -> first insight | No duplicate opening, unknown != 0, cancel saves draft; offline after initial auth |
| Today | Avatar + freshness + effective vs nominal HP + runway + `Liquid Shield` vs `Reserve` + due items | Pending, stale, underbacked, overdue & `DUE_TODAY` vs `OVERTIME +1` clear; no false safe limit |
| Quick Log | Amount/source/type/pocket/date -> optional split (`F34`) / fee -> preview -> FIFO outbox | Cash-first split deterministic; unpostable actuals kept `NEEDS_RECONCILIATION`; stale plan re-previews |
| Inbox / Catch-up | Import/manual -> dedup/transfer match -> review -> confirm -> reconciliation | Mixed accounts sum `eligible + restricted`; OTP excluded; zero return penalty |
| Finance | Accounts (eligible/restricted/off-budget) / pockets -> detail -> transfer -> consent | Protected `Vault`/`Bills` explicit consent; `F32b` freeze handling |
| Bills / Debt | Commitment -> 4-state badges -> principal/interest split -> linked payment (`F36`) | Per-card `R_c`, release cap (`OD-04b`), `F16` overdraft (`OD-01`), `IssuerCredit` (`F27c`) |
| Assets / Receivables | Register -> dated valuation (`UNKNOWN` allowed) / collection / disposal (`Model A`) / write-off | Net-proceeds compound disposal, partial lot rounding, bad-debt recovery (`F23b`) |
| Recovery | Pool depletion / aggregate deficit -> alternatives -> simulation -> consented action | Non-shaming copy; zero auto Vault break; `LIQUIDITY_ALLOCATION_DEFICIT` single aggregate state |
| Payday / Cycle | Confirmed receipt -> Payday Preview (`OD-04c` pre-fill) -> atomic close/open -> snapshot | Pending preserved; `Carry-Forward` reset (`OD-05c`); late actual via `F31` (`OD-05a`) |
| Goals | Target/priority -> projected contribution -> dedicated pocket (`F18b`) -> milestone | Funded != completed; cancel/pause moves zero funds automatically |
| Journey | 2D Avatar + 2.5D Living World (with semantic list mode) -> skills/quests -> chronicle | Valid XP survives hardship; `Life Rhythm` grace; reduced motion |
| Companion | Evidence -> conditional impact -> options -> what-if sim -> user choice -> reflection | 100% offline deterministic fallback; OJK/medical abstention; LKP export/loss warning |
| Connections / Settings | Scope/consent preview -> revoke, export, UU PDP deletion, local lock & recovery | Revoke stops future access; key-loss re-bootstrap flow; `200%` text scaling |

## Companion Functional Design, LKP & Guardrails (`FND-22`, `ADR-0012`)
- **Deterministic Offline Core:** Reads acknowledged snapshot + freshness; separates descriptive facts, conditional scenarios, and feasible options across 7 independent indicators (never a moral wealth score).
- **Life Knowledge Profile (LKP) Portability & Loss Warning (`FND-22`):** LKP stays encrypted local-by-default; UI explicitly discloses that LKP is NOT server-backed unless explicitly exported, and provides an encrypted local LKP export/re-import bundle alongside financial backup education.
- **Output & Regulatory Guardrail (`D17` / `FND-22`):** Output contract (`insightId, policyVersion, snapshotSeq/asOf, evidenceRefs, assumptions/unknowns, observedFacts, conditionalImpact, feasibleOptions, nextAction, researchProvenance, reviewCriterion, limitations`). Hard abstention on regulated personalized **OJK investment/credit product advice** and **medical diagnosis** (directing users to licensed professionals/support). Rejects unverified job listings, gambling, or high-risk debt referrals.
- **Acceptance Testing:** Parity against `W1-04` JSON goldens, missing/stale/unknown abstention, low-income smoker essential protection (`D17`), OJK/medical adversarial prompts, disabled AI fallback, prompt injection, and human review rubric.
