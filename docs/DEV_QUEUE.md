# Development queue

One vertical slice per run. Status is evidence-based; do not mark complete before tests and review. The PRD and accepted ADRs override this queue.

| ID | Task | Acceptance gate | Status |
|---|---|---|---|
| M0-A | Revalidate baseline, audit opening/idempotency/timestamp/rollback and scope integrity; add noncontroversial adversarial regressions | Existing suite plus targeted tests; no policy change | Draft: scope/currency and closed-cycle insert guards; pending regression |
| M1-A | Receivable origination, repayment and write-off | Exact double entry; write-off leaves pockets unchanged; no double counting; owner isolation | Ready after M0-A |
| M1-B | Asset purchase and manual valuation | Cost versus valuation, exact minor units and dated valuation; investment cash allocated once | Ready after M0-A |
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
Current baseline: M0 reference implementation, 12 previous local tests. Re-run before any new change; no CI or deployment claim. Keep the latest evidence in the corresponding PR, and update the queue after verification.

M0-A candidate: four new regression cases cover scoped references/currency, late closed-cycle inserts, injected rollback, and scoped idempotency/timestamps. Opening balance policy remains undecided. Local clone failed DNS; exact candidate tests must run before merge.
