# Development queue — mobile-first

One vertical slice per run. Accepted PRD, glossary and ADRs remain authoritative. Python M1-B is the reference baseline, not a second product engine. Historical evidence appears below. New features go to Dart.

| ID | Task | Acceptance gate | Status |
|---|---|---|---|
| MOB-0 | Flutter app shell and design foundation | SDK-generated Android/iOS runners, flutter analyze and widget tests; Android debug build | Draft source scaffold; SDK unavailable |
| MOB-1 | Dart money, Owner Scope, SQLite migration and transaction service | Integer amounts, exact balanced postings, atomic rollback, scoped idempotency and concurrent write tests | After MOB-0 |
| MOB-2 | Quick Setup + Quick Log, first vertical slice | Offline opening, funding, expense, transfer and persistence; PRD parity | After MOB-1 |
| MOB-3 | Credit card, PayLater, fees, recovery | PRD reserve/deficit examples, protected pockets and no double HP damage | After MOB-2 |
| MOB-4 | Financial Cycle, HP Pool, Adaptive/Disciplined | DRAFT/ACTIVE/OVERTIME/CLOSED, immutable snapshots, daily limit and configurable pools | After MOB-2; domain questions remain |
| MOB-5 | Character Sheet, receivables, asset valuation | Port M1-A/B, exact parity; complete off-budget, sale, refund, yield and correction only with settled rules | After MOB-2 |
| MOB-6 | Transaction Inbox, recovery lifecycle, XP/streak | Confirmation gate, manual/basic import, explicit recovery, essential spending safeguards | After relevant engine slices |
| MOB-7 | Production readiness | Device QA, migration, secure storage, backup/restore, accessibility, offline/retry, Android APK and iOS build evidence | After all required v1 features |

## Decision queue
Retain the questions in docs/IMPLEMENTATION_PLAN.md, except mobile stack is selected. Server/sync topology, privacy and multi-device conflict behavior remain undecided; define interfaces, do not silently ship cloud sync. Phase 2 notification parsing and Apple Shortcuts are deferred, not v1.

## Prior reference history
M0-A: merge 892d67e verified by reconstruction from local Git bundle and PR patch, with runtime and test blob SHAs matched against GitHub. Baseline 16/16 passed.

M1-A: six new tests failed before implementation (unsupported transaction type); after implementation, `PYTHONPATH=src python -m unittest discover -s tests -v` passed 22/22. The receivable slice supports operational funding, repayment to original pocket, and full outstanding write-off; partial write-off and other source pockets are deferred. Internal linked ledger accounts are excluded from physical accounts and counted once via the receivables projection. Opening/overdraft policy and production migration/auth remain unresolved. Next: M1-B. No CI or deployment.

M1-B: baseline b15dbff 22/22 passed (runtime/test blob SHAs matched). Seven asset tests on baseline failed (6 errors, 1 failure); exact candidate full regression `PYTHONPATH=src python -m unittest discover -s tests -v` passed 29/29. Verified balanced acquisition journal, Investment Pocket funding, HP neutrality, noncash valuation, immutable history, stale valuation rejection, scoped idempotency, rollback, precision and concurrent purchase protection. Asset quantity is exact decimal text (up to 12 integer and 8 fractional digits); each purchase is a separate holding. Sale, realized gain/loss, yield, correction and general off-budget accounts are deferred. Next: M1-C for an unambiguous full holding sale, using PRD scenario 5 and current valuation vs cost; defer partial sales/cost-basis and refund cases that require decisions. No CI/deployment.


The above historical next actions are superseded by MOB-0 through MOB-7. Do not continue Python feature expansion. Current runner has no Flutter/Dart SDK and direct git clone fails DNS. Keep mobile candidate draft until actual Flutter tests/build evidence exists.
