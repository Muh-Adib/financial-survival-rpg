# Scoped Foundation Blueprint & Acceptance Test Matrix (`v0.0.1` & `v0.0.2`)

- **Gate Status:** `SPEC_READY_POST_B06` (`W0-01` / `B06` remains `IN_REVIEW / WITHHOLD` on PR `#15` `@ e418a19a8bb07d505558272df80bb4164251f3e6` — **0 application code files written here**)
- **Covered Milestones & Work Items:**
  - **`v0.0.1` (`W1-01..W1-05`):** Reproducible Clean Foundation Baseline (`D18, D24, D24.1, D24.2, D34, D52, D55`; `R10, R14, R16, R18`; `ADR-0004, A08`)
  - **`v0.0.2` (`W3-01`):** Secure Auth, Token Verification & Scope/MCP Isolation (`D22, D23, D27.2, D28`; `R10, R15, R17`; `ADR-0010, A12`; remediates `FSR-Q01`)
  - **Pre-`v0.0.3` Erasure/PG Contract (`W1-05` / `W3-05` prep):** FK/trigger-safe UU PDP scope erasure design remediating PR `#13` finding `#4881229141` (`FSR-Q02`).
- **Prototype Disposition:** PR `#13` (`5b6f0c36dfc1ba4ada9ca4eb2b67dfd544292174`) is an unreleased prototype reference ONLY; `v0.0.1` starts cleanly off the approved WP0 baseline rather than merging PR `#13`.

---

## 1. `W1-01` — Frozen Python Reference Oracle Inventory & Exact Policy Deltas

The frozen Python + SQLite baseline (`src/financial_survival/schema.sql`, `src/financial_survival/engine.py`, `29/29` passing tests in `tests/test_engine.py`, `test_receivable.py`, `test_assets.py`) remains an historical regression reference ONLY (`ADR-0008`). Every intentional policy divergence between the frozen Python M1-B oracle and authoritative WP0 (`ADR-0008..0013`) is locked below so `W1-04` and `v0.0.4` never drift silently:

| Oracle Location (Frozen Baseline) | Frozen Python Behavior | Authoritative WP0 Contract (`v0.0.1` / `v0.0.4`) | Target IDs & Vectors |
|---|---|---|---|
| `engine.py:148` | `days = max((target_end_date - as_of).days, 1)` (exclusive end) | Fixed Horizon inclusive `(target_end_date - as_of).days + 1`; Anchor `ACTIVE` on `as_of == target_end_date` derives UI `DUE_TODAY` while persisting `ACTIVE`, then transitions to `OVERTIME` (`+1`) on `as_of > target_end_date` | `FND-15`, `F38`, `V-B06-03a..03c` |
| `schema.sql:15,18`, `engine.py:67,215-223` | Single pooled `CC_PAYMENT_RESERVE` (`'cc-reserve'`); `CC_CHARGE` forces `OPERATIONAL` only; no split liability balances | **Per-card `R_c`** scoped to `linked_liability_account_id`; split `C_c_principal` vs `C_c_accrued_interest_fee`; `Unfunded_CC_c = max(C_c_total - R_c, 0)`; `OD-04b` release cap `<= max(R_c - C_c_principal, 0)`; `F25b/F26/F26b/F27/F27c` waterfall + `IssuerCredit_c` | `ADR-0003`, `FND-05`, `F09–F11`, `V-B06-02a..02d` |
| `schema.sql:7-11`, `engine.py:119-129` | Account classes `ON_BUDGET_LIQUID, OFF_BUDGET, LIABILITY`; `net_worth` ignores `Restricted_Cash`, `IssuerCredit`, and `UNKNOWN` valuation | Strictly disjoint buckets: `ELIGIBLE` (`L`), `RESTRICTED` (`Restricted_Cash`), `OFF_BUDGET`, `LIABILITY`, `ISSUER_CREDIT`; `NW_known` formula; `scope.nw_incomplete = (remaining_unknown_positions > 0)`; `F32`/`F32b`/`F32c` | `FND-01`, `FND-12`, `V-B06-05a..05g` |
| `schema.sql:15`, `engine.py:272` | 6 pocket types; negative physical liquid cash allowed without `C_overdraft` or `R_od` | Add `GOAL`, `OVERDRAFT_RESERVE` (`R_od`), `UNCLASSIFIED_REVIEW` (`OD-03 A`); `F16` (`OD-01 A` initial capped `R_od`), `F16b` deposit sweep, `F16c` planned reject vs actual involuntary split; `L >= 0` physical cash invariant (`F17 -> 202 NEEDS_RECONCILIATION`) | `FND-03`, `OD-01`, `V-B06-01a..01m` |
| `schema.sql:22,26` | Cycle status `('ACTIVE','OVERTIME','CLOSED')`; index `WHERE status IN ('ACTIVE','OVERTIME')` | Enum `('DRAFT','ACTIVE','OVERTIME','CLOSED')`; partial unique index `WHERE status NOT IN ('DRAFT','CLOSED')` (`uq_one_open_cycle_per_scope`) | `FND-15`, `4881212181`, `V-B06-03a..03c` |
| `engine.py:131-135,230-237` | Valuations stored inside `transactions.request_json`; sale/disposal unimplemented; asset `asset_id` rejects duplicate `@ASSET:` | Dedicated immutable `asset_valuations` subledger (`UNKNOWN` allowed); Model A `F20` compound net-proceeds disposal + partial lot `floor(rem_cost * sold_qty / rem_qty)`; asset lot IDs cannot overwrite prior holdings (`#4881229147`) | `CP04`, `FND-01`, `F18–F20` |
| `schema.sql:48-53`, `engine.py:273-274` | Per-transaction rows in `recovery_events`; never auto-resolved (`#4881229174` class bug) | Pool-level `OPERATIONAL_HP_DEPLETED` resolving when pool `effective_hp > 0`; single scope-aggregate `LIQUIDITY_ALLOCATION_DEFICIT` tracking per-trigger `trigger_deficit_minor` and `linked_reversal_refund_minor` (`V-B06-04a..04f`) | `FND-13`, `FND-16`, `V-B06-04a..04f` |
| `engine.py:173-176` | Idempotency keyed inside `transactions` only; no sync cursor or staleness classes | Dedicated permanent `command_requests` + `change_feed` (`ledger_version` vs `feed_sequence`); `baseScopeVersion` actuals vs `409 STALE_PREVIEW` planned (`expectedLedgerVersion + previewHash`) | `ADR-0009`, `FND-08`, `F39` |
| `engine.py:39-55` | Local SQLite `BEGIN IMMEDIATE` without auth or row-level security | PostgreSQL 16 non-superuser `fsr_app`, `FORCE ROW LEVEL SECURITY` (`SET LOCAL app.owner_scope_id`), `REVOKE UPDATE, DELETE`, deterministic `owner_scopes FOR UPDATE` (`lock_timeout = '2000ms'`) | `ADR-0008`, `FND-10`, `W1-03` |

---

## 2. `W1-03` & `W1-05` — Authoritative PostgreSQL 16 Schema & Migration Contract

### 2.1 Core Tables & Structural Invariants (Migration `0001_foundation_core.up.sql`)

All monetary values use `BIGINT` (`i64` minor units in IDR, validated in Rust via checked `i128`, with PostgreSQL `SUM(BIGINT)` `NUMERIC` outputs parsed strictly through checked `i128`); quantities use `DECIMAL(20,8)`. All tenant tables carry `owner_scope_id UUID NOT NULL` and composite foreign keys `(owner_scope_id, <entity_id>)` to eliminate cross-scope reference injection at the DB layer (`ADR-0008`).

1. **`owner_scopes`**: `id UUID PRIMARY KEY`, `owner_type TEXT CHECK (owner_type IN ('USER','PARTY'))` (`'USER'` enforced in P0 application guard; `'PARTY'` gated until `W10-01`), `base_currency CHAR(3) NOT NULL CHECK (base_currency = 'IDR')`, `timezone TEXT NOT NULL DEFAULT 'Asia/Jakarta'`, `default_friction_pocket_id UUID NULL` (composite FK `(id, default_friction_pocket_id) REFERENCES virtual_pockets(owner_scope_id, id) DEFERRABLE INITIALLY DEFERRED`, cleared before pocket deletion during erasure), `payday_deficit_recovery_opt_in BOOLEAN NOT NULL DEFAULT FALSE`, `ledger_version BIGINT NOT NULL DEFAULT 0`, `feed_sequence BIGINT NOT NULL DEFAULT 0`, `nw_incomplete BOOLEAN NOT NULL DEFAULT FALSE`, `created_at TIMESTAMPTZ NOT NULL`.
2. **`auth_users`, `auth_identities`, `auth_sessions`, `device_registrations`, `step_up_challenges`** (`v0.0.2` / `W3-01`): provider-neutral internal `user_id` mapped to `owner_scope_id`; `auth_identities` unique `(provider, subject)` with active proof-of-control before linking (`ADR-0010`); `auth_sessions` tracks `token_family_id`, `refresh_token_hash`, `revoked_at`, `reuse_detected_at`; `device_registrations` tracks `device_id`, `revoked_at`, `step_up_verified_until`; `step_up_challenges` (`id`, `owner_scope_id`, `device_id`, `action_scope`, `verified_at`, `expires_at`, `consumed_at`) enforces single-use server-side step-up verification for sensitive commands and UU PDP erasure.
3. **`financial_accounts` & `liability_subbalances`**:
   - `financial_accounts`: `PRIMARY KEY (owner_scope_id, id)`, `account_class TEXT CHECK (account_class IN ('ELIGIBLE','RESTRICTED','OFF_BUDGET','RECEIVABLE','LIABILITY','ISSUER_CREDIT'))` (strictly matching the disjoint NW buckets in `DOMAIN-AND-POSTING.md`), `account_subtype TEXT`, `currency_code CHAR(3) NOT NULL CHECK (currency_code = 'IDR')` (P0 single base currency `TM-09`; `F33/F33b` foreign amounts stored as `display_currency_code`/`display_amount_minor` metadata on `transactions` until `W10-02` P2 multi-currency).
   - `liability_subbalances`: `PRIMARY KEY (owner_scope_id, account_id)` referencing `financial_accounts(owner_scope_id, id)`, holding `principal_minor BIGINT NOT NULL DEFAULT 0 CHECK (principal_minor >= 0)` and `accrued_interest_fee_minor BIGINT NOT NULL DEFAULT 0 CHECK (accrued_interest_fee_minor >= 0)`.
4. **`virtual_pockets`**: `PRIMARY KEY (owner_scope_id, id)`, `pocket_type TEXT CHECK (pocket_type IN ('OPERATIONAL','BILLS','VAULT','INVESTMENT','UNALLOCATED','GOAL','CC_PAYMENT_RESERVE','OVERDRAFT_RESERVE','UNCLASSIFIED_REVIEW'))`, `linked_liability_account_id UUID NULL`, `linked_goal_id UUID NULL`, `status TEXT NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE','ARCHIVED'))`, `FOREIGN KEY (owner_scope_id, linked_liability_account_id) REFERENCES financial_accounts(owner_scope_id, id)`, `CHECK (pocket_type <> 'CC_PAYMENT_RESERVE' OR linked_liability_account_id IS NOT NULL)` (unique per `(owner_scope_id, linked_liability_account_id)` when `pocket_type = 'CC_PAYMENT_RESERVE'`, enforcing per-card `R_c` isolation; singleton partial unique indexes on `'UNALLOCATED'`, `'OVERDRAFT_RESERVE'`, `'UNCLASSIFIED_REVIEW'`).
5. **`financial_cycles`**: `PRIMARY KEY (owner_scope_id, id)`, `cycle_type TEXT CHECK (cycle_type IN ('ANCHOR_PAYDAY','FIXED_HORIZON'))`, `status TEXT CHECK (status IN ('DRAFT','ACTIVE','OVERTIME','CLOSED'))`, `start_date DATE NOT NULL`, `target_end_date DATE NOT NULL`, `closed_snapshot_json JSONB`, `CHECK (start_date < target_end_date)`.
   - **Mandatory Partial Unique Index (`4881212181`):**
     ```sql
     CREATE UNIQUE INDEX uq_one_open_cycle_per_scope
       ON financial_cycles (owner_scope_id)
       WHERE status NOT IN ('DRAFT', 'CLOSED');
     ```
   - `DUE_TODAY` is strictly derived on read when `cycle_type = 'ANCHOR_PAYDAY' AND status = 'ACTIVE' AND as_of_local_date = target_end_date`.
6. **Append-Only Financial & Progression Core (`REVOKE UPDATE, DELETE` + Triggers):**
   - `transactions` (`PRIMARY KEY (owner_scope_id, id)`, `cycle_id`, `tx_type`, `idempotency_key`, `effective_at TIMESTAMPTZ`, `recorded_at TIMESTAMPTZ`, `committed_at TIMESTAMPTZ`, `prior_cycle_tag TEXT`, optional `display_currency_code CHAR(3)`, `display_amount_minor BIGINT`),
   - `ledger_postings` (`PRIMARY KEY (owner_scope_id, transaction_id, line)`, `account_ref_type`, `account_ref_id`, `direction CHECK (direction IN ('DEBIT','CREDIT'))`, `amount_minor BIGINT CHECK (amount_minor > 0)`, `currency_code CHAR(3) NOT NULL CHECK (currency_code = 'IDR')`),
   - `pocket_postings` (`PRIMARY KEY (owner_scope_id, transaction_id, line)`, `target_kind CHECK (target_kind IN ('POCKET','UNFUNDED_DEFICIT'))`, `target_id UUID NULL`, `delta_minor BIGINT CHECK (delta_minor <> 0)`),
   - `asset_holdings`, `asset_valuations` (`valuation_minor BIGINT NULL`, `is_unknown BOOLEAN NOT NULL`), `receivables` (carrying `source_pocket_id`), `reconciliation_reclassifications`, `pending_holds`, `recovery_events`, `recovery_event_triggers`, `commitments`, `commitment_settlement_links`, `goals`, `reward_events`, `command_requests` (`PRIMARY KEY (owner_scope_id, idempotency_key)`, `command_id UUID NOT NULL`, `UNIQUE (owner_scope_id, command_id)`, `payload_sha256 BYTEA NOT NULL`, `response_status SMALLINT NOT NULL`, `response_body_json JSONB NOT NULL`, `created_at TIMESTAMPTZ NOT NULL` — permanently retained, never TTL-pruned), `change_feed` (`feed_sequence`), `security_audit_log`, plus non-PII system table `erasure_attestations` (`id UUID PRIMARY KEY`, `attestation_hash BYTEA NOT NULL`, `erased_at TIMESTAMPTZ NOT NULL`, `backup_purge_due_at TIMESTAMPTZ NOT NULL`, inaccessible to `fsr_app` `SELECT`).

### 2.2 Role Separation, `FORCE ROW LEVEL SECURITY` & Lock Ordering

```sql
-- Role fsr_app is non-superuser, NOBYPASSRLS, NOINHERIT.
-- Safe GUC parser avoids 22P02 cast failure when app.owner_scope_id is unset/blank.
CREATE OR REPLACE FUNCTION fn_current_owner_scope_id() RETURNS UUID
LANGUAGE plpgsql STABLE AS $$
DECLARE v TEXT := NULLIF(current_setting('app.owner_scope_id', true), '');
BEGIN
  IF v IS NULL THEN RETURN NULL; END IF;
  RETURN v::uuid;
EXCEPTION WHEN invalid_text_representation THEN
  RETURN NULL;
END;
$$;

-- owner_scopes uses PK column `id` (NOT `owner_scope_id`)
ALTER TABLE owner_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE owner_scopes FORCE ROW LEVEL SECURITY;
CREATE POLICY scope_isolation_owner_scopes ON owner_scopes
  USING (id = fn_current_owner_scope_id())
  WITH CHECK (id = fn_current_owner_scope_id());

-- Tenant-scoped child tables use `owner_scope_id`
ALTER TABLE financial_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE financial_accounts FORCE ROW LEVEL SECURITY;
CREATE POLICY scope_isolation_financial_accounts ON financial_accounts
  USING (owner_scope_id = fn_current_owner_scope_id())
  WITH CHECK (owner_scope_id = fn_current_owner_scope_id());
-- Repeated identically for every tenant-scoped child table.

-- Non-scope auth_users & erasure_attestations are isolated from direct fsr_app scans:
REVOKE ALL ON auth_users, erasure_attestations FROM fsr_app;

REVOKE UPDATE, DELETE ON
  transactions, ledger_postings, pocket_postings, asset_holdings,
  asset_valuations, reconciliation_reclassifications, reward_events,
  command_requests, change_feed, security_audit_log, erasure_attestations
FROM fsr_app;
```

**Transaction Lock Sequence (Every Authoritative Write):**
1. `BEGIN` -> `SET LOCAL lock_timeout = '2000ms'` -> `SET LOCAL app.owner_scope_id = '<verified_uuid>'` (derived strictly from verified JWT/session claim, never request body/headers).
2. `SELECT id, ledger_version, feed_sequence FROM owner_scopes WHERE id = $1 FOR UPDATE` (`lock_timeout` maps cleanly to HTTP `503` + `Retry-After`).
3. Lookup `(owner_scope_id, idempotency_key)` in `command_requests` (NEVER before Step 2): identical canonical payload hash -> return stored ack; mismatched payload hash -> `409 IDEMPOTENCY_PAYLOAD_MISMATCH`.
4. Validate version class (`baseScopeVersion` actuals -> `POSTED` or durable `202 NEEDS_RECONCILIATION`; `expectedLedgerVersion + previewHash` planned/consent -> `409 STALE_PREVIEW`), invariants (`SUM(Dr)=SUM(Cr)`, `SUM(ΔP)+ΔD=ΔL`, `L>=0`, `P_i>=0`, `D<=0`), and commit atomically with `change_feed` and `command_requests`.

### 2.3 FK-Safe & Trigger-Safe UU PDP Scope Erasure (`W3-05` / Fixing PR `#13#4881229141`)

Prototype PR `#13` failed scope erasure because append-only triggers and FK references blocked `DELETE FROM owner_scopes` whenever commitments, reclassifications, asset valuations, or closed cycles existed. Clean `W1-05`/`W3-05` design resolves this cleanly:
- Direct `UPDATE`/`DELETE` remains unconditionally revoked/blocked for `fsr_app`.
- Scope erasure executes via an audited `SECURITY DEFINER` stored procedure `fn_erase_owner_scope(p_owner_scope_id UUID, p_step_up_token_id UUID)` hardened with `SET search_path = pg_catalog, public`, `REVOKE ALL ON FUNCTION fn_erase_owner_scope(UUID, UUID) FROM PUBLIC`, and `GRANT EXECUTE ON FUNCTION fn_erase_owner_scope(UUID, UUID) TO fsr_app`.
- Inside one ACID transaction (`lock_timeout = '2000ms'`):
  1. Verify `p_owner_scope_id = fn_current_owner_scope_id()` (fail closed if caller session lacks matching `app.owner_scope_id`) and acquire `SELECT id FROM owner_scopes WHERE id = p_owner_scope_id FOR UPDATE` to serialize against any concurrent command/sync write.
  2. Validate and atomically consume `p_step_up_token_id` in `step_up_challenges` (`WHERE id = p_step_up_token_id AND owner_scope_id = p_owner_scope_id AND action_scope = 'ERASE_OWNER_SCOPE' AND verified_at IS NOT NULL AND expires_at > now() AND consumed_at IS NULL`, setting `consumed_at = now()`; `0` rows updated rejects `403 STEP_UP_REQUIRED`).
  3. Set transaction-local `SET LOCAL app.erasure_authorized_scope = '<uuid>'` (checked by append-only/closed-cycle triggers ONLY for the target `p_owner_scope_id`) and clear circular reference `UPDATE owner_scopes SET default_friction_pocket_id = NULL WHERE id = p_owner_scope_id` before deleting pockets.
  4. Delete all child records in strict topological FK order:
     `commitment_settlement_links` -> `commitments` -> `goals` -> `recovery_event_triggers` -> `recovery_events` -> `reward_events` -> `reconciliation_reclassifications` -> `asset_valuations` -> `asset_holdings` -> `receivables` -> `pocket_postings` -> `ledger_postings` -> `transactions` -> `change_feed` -> `command_requests` -> `pending_holds` -> `financial_cycles` -> `virtual_pockets` -> `liability_subbalances` -> `financial_accounts` -> `step_up_challenges` -> `device_registrations` -> `auth_sessions` -> `auth_identities` -> `security_audit_log` (scope-bound rows deleted) -> `owner_scopes` -> orphaned `auth_users` (when no remaining scopes/identities exist),
     recording a zero-PII SHA-256 attestation digest in `erasure_attestations` + disclosing the `<=30 days` encrypted backup expiration window (`OD-08c`).

### 2.4 `W1-05` Reversible Migration Verification Gate
Every migration pair (`NNNN_*.up.sql` / `NNNN_*.down.sql`) must pass clean isolated PG16 checks:
1. Run `up.sql` on empty PG16 database -> verify tables, indexes, RLS, and `REVOKE`.
2. Insert synthetic fixtures -> run `down.sql` -> verify clean schema removal (zero orphan indexes/functions/types).
3. Re-run `up.sql` -> verify clean idempotent re-application before `v0.0.1` acceptance.

---

## 3. `W1-04` — Shared Golden Corpus Contract (`spec/golden/financial_posting_corpus.v1.json`)

To eliminate drift across Rust (`i64`/`i128`), Python (frozen reference), Dart (`int`), and TypeScript (`BigInt` Web Prologue), `v0.0.1` introduces a single schema-versioned corpus derived directly from `docs/wp0/w0_01_b06_vectors.v1.json` (`33` `B06` vectors) plus all `F01–F40` + `15` subcases and negative rejections. Pre-`B06` candidate specification, full vector payload, and spec self-check validator live in:
- [`W1_04_GOLDEN_CORPUS_SPEC.md`](./W1_04_GOLDEN_CORPUS_SPEC.md)
- [`w1_04_golden_corpus_candidate.v1.json`](./w1_04_golden_corpus_candidate.v1.json) (`promotion_target: spec/golden/financial_posting_corpus.v1.json`)
- [`verify_w1_04_corpus_candidate.py`](./verify_w1_04_corpus_candidate.py)
- **Integer Wire Encoding:** All minor-unit IDR integers serialized as exact integers (with decimal-string `*_str` fields / overflow inputs where >53-bit `i64::MAX` overflow tests are exercised — JS/TS `BigInt` parses decimal strings directly, zero `Number`/float coercion).
- **Mandatory Corpus Coverage (`v0.0.1` baseline -> `v0.0.4` execution):**
  1. All `33` `B06` vectors (`V-B06-01a..01m`, `02a..02d`, `03a..03c`, `04a..04f`, `05a..05g`).
  2. Complete core & lifecycle postings (`F01a–d`, `F02–F15`, `F17`, `F18–F24`, `F27c`, `F28–F31`, `F33–F40`), including Model A partial-lot rounding and `F34` deterministic cash-first split.
  3. Negative/adversarial vectors: silent `Vault`/`Bills` debit (`403 PROTECTED_POCKET_CONSENT_REQUIRED`), planned insufficient source (`422 INSUFFICIENT_SOURCE_POCKET`), duplicate idempotency mismatch (`409 IDEMPOTENCY_PAYLOAD_MISMATCH`), stale consent (`409 STALE_PREVIEW`), excess `R_c` release (`422`), excess `F28/F29` reclass (`422`), excess `F36`/`F24`, `202 NEEDS_RECONCILIATION`, `i64::MAX` checked overflow (`422 INTEGER_OVERFLOW`), float/bool rejection (`400`), and DST/Jakarta calendar-day `engine.py:148` delta vectors.

---

## 4. `W1-02` & `v0.0.1`–`v0.0.2` Failing-First Acceptance & Negative Test Matrix

| Test ID | Milestone / Work Item | Preconditions & Synthetic Setup | Mandatory Assertions & Negative Cases | Target Runner |
|---|---|---|---|---|
| `T-W1-01` | `v0.0.1` (`W1-01`) | Frozen Python baseline checkout | `29/29` unit tests pass (`PYTHONPATH=src python3 -m unittest`); policy delta register matches `engine.py` line-for-line | Python `unittest` |
| `T-W1-02` | `v0.0.1` (`W1-03`/`W1-05`) | Fresh ephemeral PG16 container | `up -> down -> up` succeeds cleanly; non-superuser `fsr_app` query without `app.owner_scope_id` returns `0` rows; cross-scope insert rejected by `FORCE RLS`; `UPDATE`/`DELETE` on `ledger_postings` & `pocket_postings` fails with permission denied; duplicate open cycle fails unique constraint `uq_one_open_cycle_per_scope` | `sqlx` / `psql` isolated PG16 |
| `T-W1-03` | `v0.0.1` (`W1-04`) | `spec/golden/financial_posting_corpus.v1.json` | Corpus schema validator checks all `33` `B06` vectors + `F01–F40` invariants (`Dr==Cr`, `L==P+D`, `L>=0`, `C_c>=0`, `scope.nw_incomplete`) | Rust + Python + Dart + TS test suites |
| `T-W1-04` | `v0.0.1` / `v0.0.5` (`W1-02`) | Clean `flutter create` scaffold (`android/` + `ios/` config, `sqlcipher_flutter_libs`, `ThisDeviceOnly` CSPRNG key) | Clean `flutter build apk --debug` succeeds; wrong SQLCipher key fails closed (`DatabaseException`, zero plaintext fallback); `strings` scan on `.db` finds zero plaintext amounts/notes; synthetic offline draft survives app restart | Flutter integration + Android emulator |
| `T-W2-01` | `v0.0.2` (`W3-01`, `FSR-Q01`) | Running `fsr-backend` + PG16 with JWKS test keypair | Missing `Authorization` on `/v1/snapshot` & `/v1/commands` -> `401`; forged/expired/wrong-sig JWT -> `401`; spoofed `X-Token-Audience` / `owner_scope_id` in body ignored; `aud=mcp-gateway` token on `/v1/*` -> `403` | `cargo test` HTTP integration |
| `T-W2-02` | `v0.0.2` (`W3-01`) | Active OIDC/Email OTP session family | Replaying a rotated refresh token immediately revokes entire `token_family_id` (`401` on all child tokens); linking second provider without proof-of-control rejects `403`; unverified step-up token on Break-Shield / Erasure rejects `403 STEP_UP_REQUIRED` | `cargo test` HTTP integration |
| `T-W2-03` | `v0.0.3` (`W3-02`/`W3-05`, `FSR-Q02`) | Running `fsr-backend` + PG16 under load | `50` concurrent `/v1/commands` writes for same scope: `0` deadlocks (`owner_scopes FOR UPDATE`), exact `ledger_version` serialization; process kill + restart preserves committed state; UU PDP erasure succeeds with commitments, reclassifications, valuations, and closed cycles (`#4881229141`) | `cargo test` PG16 integration |

---

## 5. Exact Execution & Rollback Rules Upon `B06` Approval

1. **No PR `#13` Merge:** Start `v0.0.1` from a fresh branch off the approved WP0 baseline (`W1-01..W1-05` only).
2. **Failing-First Discipline:** For each slice (`v0.0.1`, `v0.0.2`, `v0.0.3`, ...), commit or demonstrate failing regression tests (`T-W1-*` / `T-W2-*`) before the implementation patch, then execute full affected suites on real PostgreSQL 16 / Flutter emulator.
3. **Rollback:** Every PR slice stays bounded to one milestone (`<1` migration pair per slice where applicable), reversible via `down.sql` and branch revert without touching `main`, tags, or live infra.
