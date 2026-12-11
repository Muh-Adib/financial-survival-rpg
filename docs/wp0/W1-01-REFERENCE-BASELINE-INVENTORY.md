# W1-01 Reference Baseline Inventory & Frozen Python Parity Deltas

- **Work Item:** `W1-01` (`P0`, Wave 1) | **Approved Spec Base:** PR `#15` (`e418a19a8bb07d505558272df80bb4164251f3e6`)
- **Frozen Reference Baseline:** `M1-B` (`a45fdf6`, merged PR `#3` `03d029b`, unchanged on `main` `3e624ac`)
- **Machine-Checked Artifacts:** [`tests/fixtures/w1_01_baseline_parity_matrix.v1.json`](../../tests/fixtures/w1_01_baseline_parity_matrix.v1.json) and [`tests/test_w1_01_reference_parity.py`](../../tests/test_w1_01_reference_parity.py)
- **Boundary Contract:** `src/financial_survival/` remains strictly frozen (`0` edits) and local-only (`Engine` docstring: `"Trusted local domain API, not an authentication boundary"`; AST verification confirms zero HTTP/socket/network imports; prototype is never exposed publicly).

## 1. Frozen Baseline File Inventory (SHA-256 Verified)

| Path | Role | SHA-256 |
|---|---|---|
| `pyproject.toml` | Package metadata (`requires-python >= 3.11`, zero external deps) | `84bcc13f8a463f3014f73e4cee9dce49dc41f6bb460d0c32febeaa8f918ac09d` |
| `src/financial_survival/__init__.py` | Exports `Engine`, `DomainError` | `188a01bb7c6cb1032b9519f57a73338d4e697842ad4e48ceaadecca34dce7d51` |
| `src/financial_survival/engine.py` | Frozen SQLite ledger engine (275 lines, 16 `post()` tx types) | `60a52bcc7c91efac2b52075536da0446bbeb537d7937d048a704096c43cc28db` |
| `src/financial_survival/schema.sql` | Frozen SQLite DDL & append-only triggers (103 lines) | `7de9a50a97f312acfec42c6f63ccff4b914716d33ad689da78cb6c04d58ac3ae` |
| `src/financial_survival/demo.py` | Synthetic CLI walkthrough (never exposed over HTTP) | `9bd74013cf42d1beee387c8d895fe58fb86b8b6c9a971918856276c1f58dc23d` |
| `tests/test_engine.py` | Original M0-A/M1-B core ledger tests (16 tests) | `d1394337d61fb99bb32bc58b367cf0e7cfa2ba9f7560c7580973971de7e876d9` |
| `tests/test_receivable.py` | Original M1-A receivable tests (6 tests) | `397db27abca783ff618bd5b2e54cb952b339382c27d72c141b898df2d5d9b468` |
| `tests/test_assets.py` | Original M1-B asset acquisition & valuation tests (7 tests) | `ae0a6cf95f1af91c78c2fc18410fb9e5d745d99e7028eb62d1d2464cb3ddfa37` |

## 2. Original (`M1-B`) vs Revised (`WP0` `D13–D56`) Policy Deltas

| Delta ID | Frozen `M1-B` Location & Behavior | Revised `WP0` Target Behavior (Tested in `W1-04`+) |
|---|---|---|
| `DELTA-01` | `src/financial_survival/engine.py:148-149`: `Engine.hp()` computes `days = max((target_end_date - as_of).days, 1)` (exclusive end date, e.g. `2026-11-21` to `2026-12-01` = `10`) and still emits `daily_limit = remaining // 1` during `OVERTIME`. | `FIXED_HORIZON` uses inclusive `(target_end_date - as_of).days + 1` (`11` days on `[2026-11-21, 2026-12-01]`); `ANCHOR_PAYDAY` projects derived `DUE_TODAY` on `target_end_date`; `OVERTIME` suppresses denominator-1 safe daily limit (`DOMAIN-AND-POSTING.md:94-95`, `GAME-UX-COMPANION.md`). |
| `DELTA-02` | `engine.py:158-162, 197-200, 241, 260`: `EXPENSE` (`F04`), `RECEIVABLE_ORIGINATE` (`F21`), and `PAYLATER_PAYMENT` (`F13`) call `_source()` and reject overspend with `DomainError`; only `BANK_FEE`, `TRANSFER` fee, and `CC_SETTLEMENT` fall back to `D`. | Reality-first confirmed actual outflows (`F04`, `F13`, `F15`, `F21`) drain eligible source pocket to `0` and route shortfall to `D <= 0` while keeping `Vault`/`Bills` protected (`D46`, `ADR-0001`). |
| `DELTA-03` | `engine.py:147`: `Engine.hp()` computes `sum(OPERATIONAL) - pending_holds` without adding `unfunded_deficit` (`D <= 0`). | Conservative effective capacity = `max(0, P_i + D) - holds_i` (`D46`, `CP02`). |
| `DELTA-04` | `engine.py:67, 121, 160, 214-223`; `schema.sql:18`: single pooled `'cc-reserve'` across all cards (`unfunded_cc_debt = max(sum(cc) - cc-reserve, 0)`), `CC_CHARGE` restricted to `OPERATIONAL`, `R_c` release blocked, overpayment (`IssuerCredit_c`) rejected. | Per-card `R_c`, `C_c_principal` vs `C_c_accrued`, release cap `<= max(R_c - C_c_principal, 0)`, `IssuerCredit_c`, and component-aware `F25b/F26/F26b/F27/F27c` waterfalls (`V-B06-02a..02d`). |
| `DELTA-05` | `engine.py:72-73, 155-156, 190-200`: no `OVERDRAFT` subtype or overdraft reserve mechanics. | `OD-01(A)` capped `OverdraftReserve` (`F16`), closed-form deposit sweep (`F16b`), and planned-reject vs actual pocket-first transfer sweep (`F16c`, `V-B06-01a..01m`). |
| `DELTA-06` | `schema.sql:22, 26`; `engine.py:69, 99-100`: cycle status lacks `'DRAFT'`, partial index covers `('ACTIVE','OVERTIME')`, no `close_cycle()` or `DUE_TODAY` projection. | Persisted `{DRAFT, ACTIVE, OVERTIME, CLOSED}` with `uq_one_open_cycle_per_scope WHERE status NOT IN ('DRAFT','CLOSED')`, derived `DUE_TODAY`, and immutable snapshot close (`F38`, `V-B06-03a..03c`). |
| `DELTA-07` | `schema.sql:48-53`; `engine.py:189, 219, 273-274`: appends one `OPEN` `recovery_events` row per trigger and never resolves rows when `D == 0`; single-pocket `OPERATIONAL_HP_DEPLETED`; zero RPG XP. | Aggregate `LIQUIDITY_ALLOCATION_DEFICIT` per scope resolving at `D == 0`, pool-level `OPERATIONAL_HP_DEPLETED`, and per-trigger `Recovery XP` + cross-cycle clawback + anti-refinancing (`V-B06-04a..04f`). |
| `DELTA-08` | `engine.py:190-261`; `schema.sql:7-41`: 16 `post()` kinds only; lacks `RESTRICTED` accounts, `UNKNOWN` valuations (`nw_incomplete`), `F01b-d`, `F05b`, `F14/F15`, `F17` inbox, `F18b`, `F20`, `F22b/F23b`, `F24`, `F28-F36`, `F40`, second-`OPENING` guard, and `command_requests`. | Full `F01–F40` + 15 subcases (`55` rules) implemented in Rust/PG16 with `V-B06-05a..05g` NW parity and permanent `command_requests`. |
| `DELTA-09` | `engine.py:33-42`; `schema.sql:1-103`: trusted-local SQLite single-writer reference (`owner_scope_id` SQL filters, SQLite triggers, zero auth/RLS). | Server-authoritative Rust/Axum + PostgreSQL 16 `fsr_app` non-superuser `FORCE ROW LEVEL SECURITY`, `REVOKE UPDATE/DELETE`, composite FKs, OIDC auth, and checked `i128` (`ADR-0008`, `W1-03`). |

## 3. Coverage & `W1-04` Handoff Summary
- **Canonical Posting Rules (`55/55` mapped in `tests/fixtures/w1_01_baseline_parity_matrix.v1.json`):** `5` `EXACT_PARITY` (`F03, F05, F08, F22, F37`), `14` `PARTIAL_PARITY_WITH_DELTA` (`F01, F02, F06, F07, F09, F10, F12, F13, F18, F19, F21, F23, F25, F39`), `2` `INTENTIONAL_POLICY_DELTA` (`F04, F11`), `34` `UNSUPPORTED_IN_FROZEN_M1B`.
- **`B06` Vectors (`33/33` mapped):** `1` `PARTIAL_PARITY_WITH_DELTA` (`V-B06-03a`), `32` `UNSUPPORTED_IN_FROZEN_M1B` (`Group 1`, `Group 2`, `Group 3b/c`, `Group 4`, `Group 5`) — establishing explicit non-regression boundaries before promoting the shared JSON golden corpus in `W1-04`.
