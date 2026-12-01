---
name: ledger-invariants
description: Implement or review financial transactions, accounting, money precision, owner isolation, protected allocations and recovery.
---
# Ledger invariant checklist
- Map each operation to a balanced debit/credit journal and pocket delta equal to on-budget liquid delta. Pure reallocations do not invent financial postings.
- Validate integer minor units, amounts, ISO currency, references and effective timestamp; reject bool/float values. Confirm scope-bound references, transactional isolation, idempotency payload consistency and rollback.
- Recompute liquidity = managed pockets + deficit; deficit <= 0; managed pockets nonnegative. Only authorized deficit paths. Vault/Bills explicit consent; no automatic transfers.
- Net Worth is actual assets less actual liabilities, not pockets or derived debt. Credit card settlement must not cause second HP damage. Receivable write-off does not change HP.
- Add adversarial cases for cross-scope IDs, double-submit, insufficient allocation, concurrency, rounding/overflow, rollback and protected funds as relevant. Preserve closed snapshots and append-only audit trail.
- Security review: no raw arbitrary journal endpoint, credentials, real financial records or claims of production-grade auth.
