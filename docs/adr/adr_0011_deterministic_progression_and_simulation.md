# ADR-0011: Deterministic Meaningful Progression, Life Rhythm & Isolated Simulation

- **Status:** Adopted WP0 Baseline (Owner general GO `#7#issuecomment-7605515228` & Supervisor relay `#7#issuecomment-7607571582`; Subject to `B06` Exact-SHA Clearance)
- **Date:** 2026-12-10
- **Supersedes / Extends:** PRD §6.2 & `ADR-0002` `Survival Streak` mechanics; formalizes `D08`, `D16`, `D40–D43`
- **Authority Decisions:** `D04`, `D04.1`, `D08`, `D08.1`, `D10.1`, `D16`, `D31`, `D34`, `D35`, `D40–D43`

## Context
Financial gamification must motivate healthy habits across low-income, recovery, and stable contexts without rewarding debt accumulation, balance size, transfer churning, or essential deprivation (`D08`, `D16`). Furthermore, `D43` requires invalid awards to be corrected append-only without erasing valid history or penalizing hardship, while `D08`/`D16` replace punitive daily login streaks with flexible **Life Rhythm**.

## Decision
1. **Strict Separation of Layers (`D04` / `D04.1` / `D40`):**
   - `My Avatar Today` reflects current financial/data readiness without permanent moral grading.
   - `Character Progression` (XP, Level, 10 Skill Mastery tracks, Permanent Achievements) and `Living World` cosmetics/inventory are decoupled from net worth size and never block core finance screens.
   - `Simulation Engine` runs on an isolated versioned snapshot using identical golden domain formulas (`W1-04`), never posting ledger entries or conferring real financial XP.
2. **Idempotent Evidence-Backed Reward Contract (`D16` / `FND-16`):**
   - Grant key: unique `(owner_scope_id, rule_version, evidence_source_id, action_type, window_key)`.
   - Separate evidence classes: `LEDGER_BACKED`, `LEARNING_PRACTICE`, and `SELF_REPORT` (with independent weekly cap on `SELF_REPORT`).
   - **Anti-Farming Rules (`FND-16`):**
     - `Shield XP` requires sustained Vault growth held across `>= N` days / cycle close **and** `net_total_liability_delta <= 0` over that window (prevents borrow-to-Vault farming).
     - `Recovery XP` triggers only on verified net reduction of total scope liabilities or verified recovery `F07` (prevents refinancing churn or synthetic deficit cycling).
     - Zero XP for borrowing, transfer counts, skipped essentials, or raw inbox drafts.
3. **Append-Only Corrections & `Life Rhythm` (`D43`, `OD-05`):**
   - Closed cycle snapshots (`closed_snapshot_json`) remain immutable; invalid historical awards post compensating negative `reward_events` bounded by `revoked_xp <= original_granted_xp` (`FND-16`), and notify the user transparently.
   - Paid or independently earned cosmetics remain untouched; invalid equipped rewards fall back gracefully to default free equipment.
   - `Life Rhythm` replaces `Survival Streak` (pending `OD-05b` sign-off; candidate baseline: weekly meaningful-action cadence `>=3/7` days with grace/re-entry and zero punitive XP wipe).
   - Pending `OD-05d`, D16 prototype XP thresholds (`next_level = 100 + 25*(L-1)`) serve as `P0` initial baseline with deterministic level recomputation on invalid XP reversals.

## Consequences
- **Positive:** Prevents wealth/debt gaming, protects user dignity during financial hardship, preserves auditability across closed cycles, and ensures simulation parity.
- **Trade-offs / Gates:** Requires deterministic replay parity tests and adversarial farming tests (`W5-01`, `W5-02`) before `G4`.
