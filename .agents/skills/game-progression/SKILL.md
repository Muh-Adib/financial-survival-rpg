---
name: game-progression
description: Idempotent evidence-based XP, Life Rhythm, anti-farming Shield/Recovery invariants, append-only invalid reward reversals, and quest lifecycle.
---
# Deterministic Game Progression & Economy (`ADR-0011` / `D08` / `D16` / `D41–D43`)
- **Trigger:** Tasks `W5-01`, `W5-02`, `W5-04`, `W7-04` (after `G0` + dependencies).
- **Inputs:** `docs/wp0/GAME-UX-COMPANION.md`, `OWNER-DECISION-PACKET.md` (`OD-05`), `docs/adr/adr_0011_deterministic_progression_and_simulation.md`.
- **Mandatory Rules:**
  1. **Idempotent Grants:** Unique `(owner_scope_id, rule_version, evidence_source_id, action_type, window_key)`. Separate `LEDGER_BACKED`, `LEARNING_PRACTICE`, and `SELF_REPORT` (distinct weekly cap).
  2. **Anti-Farming (`FND-16`):** `Shield XP` requires sustained Vault growth across window AND `net_total_liability_delta <= 0`. `Recovery XP` requires verified net reduction in total scope debt or `F07` recovery. Zero XP for wealth size, borrowing, transfer churning, skipped essentials, or raw inbox drafts.
  3. **Corrections & Hardship (`D43`):** Hardship NEVER revokes valid XP or earned items. Invalid awards post compensating negative `reward_events` (`revoked_xp <= original_granted_xp`) without mutating closed cycle snapshots; paid/independent items remain protected; invalid equipped items fall back to free defaults.
  4. **Zero Gate / Zero Currency MVP:** No spendable game currency in P0; no core financial screen gated behind quests; `Life Rhythm` replaces punitive streaks (`OD-05b`).
- **Evidence & Stop Condition:** Replay parity tests, adversarial farming tests (borrow->Vault, refinancing churn, spam self-report), closed snapshot immutability & level-crossing reversal tests. Stop on unresolved `B02`/`OD-05`.
