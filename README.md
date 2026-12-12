# Financial Survival RPG

**Current gate:** [Wave 1 decision](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7627234644) clears B06 for Wave 1 only against PR #15 at `e418a19a8bb07d505558272df80bb4164251f3e6`. W1-01 has [independent W1-01 verification](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7649604539); W1-02 device evidence and W1-03 PostgreSQL acceptance remain separate. Wave 2+ and release/deployment remain gated. The runnable Python example below is a historical reference; it is not the new application.

**Milestone M1-B: tested local ledger, receivables and asset valuation — not a complete MVP or production service.**

A financial survival RPG powered by a real financial ledger. The original PRD, glossary, and four accepted ADRs are preserved in `docs/` without changes.

## Run the tests

Python 3.11+ and SQLite 3.38+ (STRICT tables and JSON functions). No third-party runtime dependencies.

```sh
PYTHONPATH=src python -m unittest discover -s tests -v
```

On Windows PowerShell: `$env:PYTHONPATH='src'; python -m unittest discover -s tests -v`.

## Try the local domain API

```sh
PYTHONPATH=src python -m financial_survival.demo
```

The demo creates a disposable in-memory database and runs the PRD's capped credit card reserve and unfunded settlement scenario. Values are integer IDR.

## Architecture and decisions

- Python + SQLite local-first prototype, selected from the PRD's open implementation choices. The Python engine is a portable executable reference for the future mobile/backend implementation; the selected application architecture is Flutter and Rust/PostgreSQL, as recorded in WP0.
- All financial writes through `Engine.post`: `BEGIN IMMEDIATE` serializes writers database-wide (stronger, less concurrent than per-scope locking). Both journals and recovery event creation are committed atomically; invariant failures roll back. Financial and budget postings are independently append-only, with scope-aware keys.
- Ledger balances are derived, not separately mutable caches. The budget deficit uses a reserved system target that is not a normal Virtual Pocket. No automatic debits to Vault/Bills. Direct protected-pocket use requires explicit approval.
- One base currency per scope; this reference implements IDR only. `PARTY` is reserved in schema, not enabled in the API.
- Idempotency keys are unique per Owner Scope; changed payloads on retry are rejected. Effective timestamps must include a timezone.
- No network access, external integrations, dependencies, CI runner, or deployment are required for the test suite.

## Supported scope (0.1)

Opening balances, income, cash expense, internal transfer with fee, pocket reallocation, capped CC accrual, CC settlement including deficit fallback, PayLater principal/interest posting, bank fee deficit, explicit deficit recovery, payday deficit recovery consent, basic HP calculations and cash-plus-receivables-plus-asset-valuation-minus-debt projection. Receivable origination, partial/full repayment, and full outstanding write-off are supported. Asset purchases from Investment Pocket and append-only manual valuation updates are supported. Recovery event generation is partial. The tests cover pooled liquidity, CC paths, fee deficit, PayLater, idempotency, append-only triggers, explicit approval, isolation, concurrency and HP arithmetic.

## Known gaps / release blockers

- This is an embedded trusted-local domain API, **not** an authentication/authorization boundary. Do not expose it directly as an HTTP service. DB file access is trusted; raw SQL inserts can bypass service invariants. Add authenticated scope resolution, migration/versioning, and DB-level posting integrity before production.
- Schema has a closed-cycle immutability guard, but financial cycle transitions, append-only reversal/replacement and closed-cycle adjustment workflows are not implemented. No retrospective correction is supported yet.
- HP is one combined operational pool, not configurable persisted pools; no scheduled carry-forward/sweep, XP/streak, or timezone/day-close workflow. Recovery events do not yet have a resolution lifecycle; not all HP-depletion cases are detected.
- General off-budget accounts, asset sales, realized gains/losses, cash yields, refunds, import, inbox, recurring bill schedules, onboarding, mobile UI and offline sync are not implemented. Net worth covers liquid balances plus outstanding receivables plus current asset valuations minus liabilities. Asset acquisition cost is derived from a linked internal ledger account, while current valuation is derived from the latest accepted noncash valuation event (or initial cost). Quantity is stored as exact decimal text. Each purchase creates a separate holding; cost-basis allocation, partial sales and yield are deferred. Receivables use immutable metadata and a scoped internal linked ledger account (not a physical account), with status and outstanding balance derived from postings. Only Operational Pocket origination and full outstanding write-off are currently supported; repayment returns funds to the original pocket. Partial write-off and broader funding policy are deferred. CC reserve is aggregated across cards per scope, not attributed per card.
- Unfunded ordinary cash expenses are currently rejected; the PRD's non-blocking reality principle requires a separately defined approved reconciliation path (the explicit deficit sources in ADRs are narrower). Actual cash overdrafts may appear as negative account balances; ordinary manual spending policy needs a decision. Repeated OPENING commands with distinct keys are not restricted yet. Do not use this prototype for real financial records.

See `docs/IMPLEMENTATION_PLAN.md` for the next milestones and open questions. Original specifications remain authoritative.
