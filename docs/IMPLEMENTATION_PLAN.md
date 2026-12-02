# Mobile implementation plan

Flutter + Dart + SQLite, local-first for Android and iOS. See docs/MOBILE_ARCHITECTURE.md and docs/DEV_QUEUE.md. The four accepted ADRs and PRD are unchanged. Prior Python M0–M1-B implementation is the executable reference; no new product features in Python.

## Delivery order
- MOB-0: source shell, generated platform runners, navigation and accessibility smoke tests.
- MOB-1/2: Dart domain, versioned SQLite migrations, scoped atomic transactions, Quick Setup and Quick Log with persistent data.
- MOB-3/4: CC, PayLater, recovery and Financial Cycle/HP modes.
- MOB-5/6: Character Sheet, asset/receivable parity, Inbox, corrections, Recovery Event, XP and Streak.
- MOB-7: device builds, security, backup and restore, full PRD v1 coverage.

## Open questions (do not silently alter accepted ADRs)
1. How should already-occurred ordinary cash expenses with insufficient pocket funds be recorded without violating the narrow allowed deficit sources in PRD §3.2? Should there be an explicit approved reconciliation flow?
2. Is CC Payment Reserve aggregated across all cards or attributed to each card for UI and settlement? PRD formula supports aggregation; per-card attribution requires an explicit policy.
3. What happens when an active reversal attempts to reclaim reserve or allocations already spent by a later transaction?
4. What is the date inclusivity, timezone and day-close rule for daily limit and survival streak? Should an essential expense affect the daily limit, XP eligibility, or only messaging?
5. Which server topology, authentication and offline synchronization conflict strategy should be used? Flutter/Dart/SQLite local-first is selected; server sync remains unapproved.
6. Is a negative physical liquid account allowed for actual overdraft, and how is it represented in Net Worth and recovery?
