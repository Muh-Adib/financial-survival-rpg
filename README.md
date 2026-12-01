# Financial Survival RPG

**Milestone 0.1: tested local ledger foundation — not a complete MVP or production service.**

A financial survival RPG powered by a real financial ledger. The original PRD, glossary, and four accepted ADRs are preserved in `docs/` without changes.

## Run the tests

Python 3.11+ and SQLite 3.37+ (STRICT tables). No third-party runtime dependencies.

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

- Python + SQLite local-first prototype, selected from the PRD's open implementation choices. The Python engine is a portable executable reference for the future mobile/backend implementation; no Flutter or React Native decision is locked in.
- All financial writes through `Engine.post`: `BEGIN IMMEDIATE` serializes writers database-wide (stronger, less concurrent than per-scope locking). Both journals and recovery event creation are committed atomically; invariant failures roll back. Financial and budget postings are independently append-only, with scope-aware keys.
- Ledger balances are derived, not separately mutable caches. The budget deficit uses a reserved system target that is not a normal Virtual Pocket. No automatic debits to Vault/Bills. Direct protected-pocket use requires explicit approval.
- One base currency per scope; this reference implements IDR only. `PARTY` is reserved in schema, not enabled in the API.
- Idempotency keys are unique per Owner Scope; changed payloads on retry are rejected. Effective timestamps must include a timezone.
- No network access, external integrations, dependencies, CI runner, or deployment are required for the test suite.

## Supported scope (0.1)

Opening balances, income, cash expense, internal transfer with fee, pocket reallocation, capped CC accrual, CC settlement including deficit fallback, PayLater principal/interest posting, bank fee deficit, explicit deficit recovery, payday deficit recovery consent, basic HP calculations and cash-minus-debt projection. Recovery event generation is partial. The tests cover pooled liquidity, CC paths, fee deficit, PayLater, idempotency, append-only triggers, explicit approval, isolation, concurrency and HP arithmetic.

## Known gaps / release blockers

- This is an embedded trusted-local domain API, **not** an authentication/authorization boundary. Do not expose it directly as an HTTP service. DB file access is trusted; raw SQL inserts can bypass service invariants. Add authenticated scope resolution, migration/versioning, and DB-level posting integrity before production.
- Schema has a closed-cycle immutability guard, but financial cycle transitions, append-only reversal/replacement and closed-cycle adjustment workflows are not implemented. No retrospective correction is supported yet.
- HP is one combined operational pool, not configurable persisted pools; no scheduled carry-forward/sweep, XP/streak, or timezone/day-close workflow. Recovery events do not yet have a resolution lifecycle; not all HP-depletion cases are detected.
- Off-budget accounts, asset holdings/valuation, receivables, refunds, import, inbox, recurring bill schedules, onboarding, mobile UI and offline sync are not implemented. Net worth currently covers liquid balances minus liabilities only. CC reserve is aggregated across cards per scope, not attributed per card.
- Unfunded ordinary cash expenses are currently rejected; the PRD's non-blocking reality principle requires a separately defined approved reconciliation path (the explicit deficit sources in ADRs are narrower). Actual cash overdrafts may appear as negative account balances; ordinary manual spending policy needs a decision. Repeated OPENING commands with distinct keys are not restricted yet. Do not use this prototype for real financial records.

See `docs/IMPLEMENTATION_PLAN.md` for the next milestones and open questions. Original specifications remain authoritative.
