# Implementation plan and outstanding Grill Me decisions

**HISTORICAL / PAUSED.** [WP0 index](wp0/README.md) and [master backlog](wp0/DELIVERY-PLAN.md) consolidate D01–D60; this plan records the older prototype only.

## M0 — Ledger foundation (current)
- [x] Preserve PRD, glossary, and ADRs.
- [x] Implement basic financial and budget journals, atomic writes, idempotency, scope isolation and integer money.
- [x] Implement capped CC reserve, deficit fallback, explicit deficit recovery and representative tests.
- [ ] Full accounting scenario coverage and production DB constraints.

## M1 — Complete transaction engine
- Implement reversal/replacement and closed-cycle adjustment, immutable snapshots, duplicate correction protection; define handling if reversal conflicts with later pocket movements.
- Add AssetHolding and Receivable journals; manual valuation timestamp, quantity decimals, gains, yields and Off-Budget Account valuation. Ensure no double counting.
- Add refund linkage, transfer reconciliation and actual spending exception path; finalize account overdraft policy, opening balance restrictions and credit card reserve attribution.
- Resolve Recovery Event lifecycle and per-account friction override; add property-based and concurrency/failure-injection tests.

## M2 — Cycle and HP engine
- Financial Cycle DRAFT/ACTIVE/OVERTIME/CLOSED, immutable snapshots; user-local date/time and payday distribution.
- Configurable HP Pool membership; Pending Holds; Adaptive and Disciplined mode; carry-forward, authorized shield sweep, XP/streak with essential-spending safeguards.

## M3 — Application experience
- Confirm Flutter versus React Native and server topology (local-only or synchronized).
- Authenticated Owner Scope binding if server is introduced, migrations, backup/export, offline retry and conflict rules.
- Quick Setup, Quick Log, transaction inbox + basic imports, Combat Layer, Character Sheet, credit card reserve and recovery UI.
- Test full PRD section 9, accessibility and data recovery before release.

## Open questions (do not silently alter accepted ADRs)
1. How should already-occurred ordinary cash expenses with insufficient pocket funds be recorded without violating the narrow allowed deficit sources in PRD §3.2? Should there be an explicit approved reconciliation flow?
2. Is CC Payment Reserve aggregated across all cards or attributed to each card for UI and settlement? PRD formula supports aggregation; per-card attribution requires an explicit policy.
3. What happens when an active reversal attempts to reclaim reserve or allocations already spent by a later transaction?
4. What is the date inclusivity, timezone and day-close rule for daily limit and survival streak? Should an essential expense affect the daily limit, XP eligibility, or only messaging?
5. Which mobile/backend stack and offline synchronization conflict strategy should be used? Python + SQLite is a testable reference only.
6. Is a negative physical liquid account allowed for actual overdraft, and how is it represented in Net Worth and recovery?

No Phase 2/3 UI/integration is included in M0.
