# Development queue

**HISTORICAL / PAUSED.** Use [WP0 delivery plan](wp0/DELIVERY-PLAN.md) for proposed new tasks. No work item below is active until explicit engineering GO. Preserve historical evidence.

One vertical slice per run. Status is evidence-based; do not mark complete before tests and review. The PRD and accepted ADRs override this queue.

| ID | Task | Acceptance gate | Status |
|---|---|---|---|
| M0-A | Revalidate baseline, audit opening/idempotency/timestamp/rollback and scope integrity; add noncontroversial adversarial regressions | Existing suite plus targeted tests; no policy change | Complete for scoped M0-A slice: 16/16 verified after merge; opening policy remains undecided |
| M1-A | Receivable origination, repayment and write-off | Exact double entry; write-off leaves pockets unchanged; no double counting; owner isolation | Complete: 6 new tests; 22/22 total |
| M1-B | Asset purchase and manual valuation | Cost versus valuation, exact minor units and dated valuation; investment cash allocated once | Complete for purchase/manual valuation: 7 new tests; 29/29 total |
| M1-C | Asset sale/refund handling | Balanced journals, provenance, correct gain/loss; resolve valuation and refund edge cases first | Needs specification where ambiguous |
| M1-D | Reversal/replacement and closed-cycle adjustments | Atomic correction, immutable closed history, no duplicate reversal; decisions below | Blocked on domain decisions |
| M1-E | Recovery Event lifecycle | Linked triggers and explicit resolution; no silent protected transfer | Ready after M0-A; do not invent policy |
| M2-A | Financial Cycle lifecycle and immutable snapshots | Legal transitions, closed history; timezone/day boundary decision required | After M1; partially blocked |
| M2-B | Configurable HP, XP/streak and disciplined mode | Derived HP, no overlapping active membership, consented sweep, essential spending guard | After M2-A |
| M3 | Mobile application and API | Explicit stack decision, onboarding, Quick Log, Inbox, Character Sheet, authenticated scope | Blocked until M2 and stack decision |
| M4 | Production readiness | Migration, backup/restore, security, E2E and release verification | Blocked until M3 |

## Decision queue — Grill Me
Refer to docs/IMPLEMENTATION_PLAN.md. Ask only when next slice genuinely depends on the decision. Continue other independent items meanwhile. Do not assume policy for unfunded ordinary cash expenses, per-card versus pooled reserve, reversal of already-spent allocations, negative physical account balances, timezone/day-close, or mobile/offline stack. Do not amend accepted ADRs without explicit approval.

## Handoff
M0-A: merge 892d67e verified by reconstruction from local Git bundle and PR patch, with runtime and test blob SHAs matched against GitHub. Baseline 16/16 passed.

M1-A: six new tests failed before implementation (unsupported transaction type); after implementation, `PYTHONPATH=src python -m unittest discover -s tests -v` passed 22/22. The receivable slice supports operational funding, repayment to original pocket, and full outstanding write-off; partial write-off and other source pockets are deferred. Internal linked ledger accounts are excluded from physical accounts and counted once via the receivables projection. Opening/overdraft policy and production migration/auth remain unresolved. Next: M1-B. No CI or deployment.

M1-B: baseline b15dbff 22/22 passed (runtime/test blob SHAs matched). Seven asset tests on baseline failed (6 errors, 1 failure); exact candidate full regression `PYTHONPATH=src python -m unittest discover -s tests -v` passed 29/29. Verified balanced acquisition journal, Investment Pocket funding, HP neutrality, noncash valuation, immutable history, stale valuation rejection, scoped idempotency, rollback, precision and concurrent purchase protection. Asset quantity is exact decimal text (up to 12 integer and 8 fractional digits); each purchase is a separate holding. Sale, realized gain/loss, yield, correction and general off-budget accounts are deferred. Next: M1-C for an unambiguous full holding sale, using PRD scenario 5 and current valuation vs cost; defer partial sales/cost-basis and refund cases that require decisions. No CI/deployment.

## Active mobile feasibility gate (proposed, 2026-12-02)
Owner authorized Expo SDK 58 feasibility spike. Prioritize S1–S8 in docs/EXPO_SPIKE.md; S0 passed 2/2 headless only. Freeze new Python product features and do not advance Flutter draft PR #4 or port all domain rules until ADR-0005–0007 are accepted. Next: audited locked dependencies on verified networked runner, Android offline APK and native tests. Preserve previous milestone evidence and decision queue. Do not claim hardware or encryption success from source alone.
