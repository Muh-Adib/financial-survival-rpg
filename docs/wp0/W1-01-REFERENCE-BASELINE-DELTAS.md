# W1-01 — Reference Baseline Inventory & Intentional Policy Deltas

- **Verified Baseline Command:** `PYTHONPATH=src pytest -q` -> **`29 passed in 7.95s`** (executed cleanly against untouched Python M1-B reference [`src/financial_survival/`](../../src/financial_survival/engine.py)).
- **Baseline Authority Role:** Frozen deterministic test oracle only (`AGENTS.md`); zero public API, zero SQLite production authority.

## Intentional Policy Deltas (`engine.py` vs Authoritative WP0 Spec)

| # | Area | Historical `engine.py` Reference Behavior | Authoritative WP0 Contract (`docs/wp0/*` & `ADR-0008..0013`) | Acceptance Vector |
|---|---|---|---|---|
| 1 | `FIXED_HORIZON` Remaining Days | `engine.py:148` computes `(target_end_date - as_of).days` (clamped `>= 1`) | Inclusive `[start_date, target_end_date]`: `(target_end_date - as_of).days + 1` (`OD-05` / `FND-15`) | `FIXED_HORIZON_INCLUSIVE` |
| 2 | `ANCHOR_PAYDAY` End Date | No explicit `DUE_TODAY` state | `as_of == target_end_date` displays `DUE_TODAY` (Day 0 conditional survival); `OVERTIME +1` begins strictly `as_of > target_end_date` | `ANCHOR_DUE_TODAY_VS_OVERTIME` |
| 3 | Credit Card Reserve | Single pooled `cc-reserve` (`engine.py:67`) | Independent per-card `R_c` + `C_c_principal` vs `C_c_accrued_interest_fee` + `OD-04b` cap `release <= max(R_c - C_c_principal, 0)` + `IssuerCredit_c` (`F27`, `F27c`) | `F09`, `F10`, `F11`, `F25b`, `F27`, `F27c` |
| 4 | Confirmed Overdraft | Not supported (`liquid` check rejects non-liquid; negative cash unreserved) | `OD-01 A` Capped `OVERDRAFT_RESERVE` + `F16b` deposit auto-sweep | `F16`, `F16b` |
| 5 | `F18–F20` Asset Model A | `ASSET_VALUATION` parsed from tx `request_json`; no disposal or acquisition fee split | Immutable `asset_valuations` subledger (`UNKNOWN` allowed), `OD-04a A` expensed acquisition fee, compound net-proceeds disposal, remainder-exact partial lot floor rounding | `F18`, `F18b`, `F19`, `F20`, `PARTIAL_LOT_DISPOSAL` |
| 6 | Active Reversal & Positive Recon | Not implemented in M1-B `engine.py` | `OD-02 A` parks Vault-blocked active income reversal as `PENDING_CORRECTION`; `OD-03 A` routes positive `F29` into non-spendable `UNCLASSIFIED_REVIEW` | `F29`, `F30` |
| 7 | `Payday` Deficit Recovery | `engine.py:194` auto-sweeps when `payday_deficit_recovery_opt_in=1` | `OD-04c A` uses opt-in flag strictly as Payday Preview UI pre-fill requiring explicit confirmation | `F02` |
| 8 | Multi-Pool HP & `RecoveryEvent` | Single `OPERATIONAL` sum; per-tx `recovery_events` | Conservative `max(0, max(0, P_i + D) - holds_i)` (`CP02`), pool-level depletion, single aggregate `LIQUIDITY_ALLOCATION_DEFICIT` | `CP02_MULTI_POOL_CAPACITY`, `F04`, `F07` |
| 9 | Persistence & Multi-Tenant Isolation | Local SQLite prototype without `FORCE RLS` | Authoritative Rust + PostgreSQL (`FORCE ROW LEVEL SECURITY`, non-superuser `fsr_app`, `REVOKE UPDATE/DELETE`, checked `i128`) + encrypted SQLCipher outbox | `W1-03`, `W1-02`, `OVERFLOW_CHECKED_I128` |
