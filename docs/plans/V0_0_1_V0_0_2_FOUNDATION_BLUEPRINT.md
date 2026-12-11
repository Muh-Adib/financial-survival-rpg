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

### 2.1 Core Tables, Dedicated Trusted Schemas & Structural Invariants (Migration `0001_foundation_core.up.sql`)

All monetary values use `BIGINT` (`i64` minor units in IDR, validated in Rust via checked `i128`, with PostgreSQL `SUM(BIGINT)` `NUMERIC` outputs parsed strictly through checked `i128`); quantities use `DECIMAL(20,8)`. All tenant objects live in dedicated schema `fsr_core` (owned by migration role `fsr_migrator`; `REVOKE CREATE ON SCHEMA public FROM PUBLIC, fsr_app; REVOKE CREATE ON SCHEMA fsr_core FROM PUBLIC, fsr_app;`), while internal erasure locks/attestations live in private schema `fsr_internal` (owned by dedicated `NOLOGIN NOINHERIT NOBYPASSRLS` role `fsr_erasure_owner`; `REVOKE ALL ON SCHEMA fsr_internal FROM PUBLIC, fsr_app;`). All tenant tables carry `owner_scope_id UUID NOT NULL` and composite foreign keys `(owner_scope_id, <entity_id>)` to eliminate cross-scope reference injection at the DB layer (`ADR-0008`).

1. **`fsr_core.owner_scopes`**: `id UUID PRIMARY KEY`, `owner_type TEXT NOT NULL CHECK (owner_type IN ('USER','PARTY'))` (`'USER'` enforced in P0 application guard; `'PARTY'` gated until `W10-01`), `base_currency CHAR(3) NOT NULL CHECK (base_currency = 'IDR')`, `timezone TEXT NOT NULL DEFAULT 'Asia/Jakarta'`, `default_friction_pocket_id UUID NULL` (composite FK `(id, default_friction_pocket_id) REFERENCES fsr_core.virtual_pockets(owner_scope_id, id) DEFERRABLE INITIALLY DEFERRED`, cleared before pocket deletion during erasure), `payday_deficit_recovery_opt_in BOOLEAN NOT NULL DEFAULT FALSE`, `ledger_version BIGINT NOT NULL DEFAULT 0`, `feed_sequence BIGINT NOT NULL DEFAULT 0`, `nw_incomplete BOOLEAN NOT NULL DEFAULT FALSE`, `created_at TIMESTAMPTZ NOT NULL`.
2. **`fsr_core.auth_users`, `fsr_core.auth_identities`, `fsr_core.device_registrations`, `fsr_core.auth_sessions`, `fsr_core.step_up_challenges`** (`v0.0.2` / `W3-01`): provider-neutral internal `user_id` mapped to `owner_scope_id`; `auth_identities` unique `(provider, subject)` with active proof-of-control before linking (`ADR-0010`); `device_registrations` (`PRIMARY KEY (owner_scope_id, id)`, `revoked_at`, `step_up_verified_until`); `auth_sessions` (`PRIMARY KEY (owner_scope_id, id)`, `device_id UUID NOT NULL`, `token_family_id UUID NOT NULL`, `refresh_token_hash BYTEA NOT NULL`, `expires_at TIMESTAMPTZ NOT NULL`, `revoked_at`, `reuse_detected_at`, `FOREIGN KEY (owner_scope_id, device_id) REFERENCES fsr_core.device_registrations(owner_scope_id, id)`); `step_up_challenges` (`id UUID PRIMARY KEY`, `owner_scope_id UUID NOT NULL`, `session_id UUID NOT NULL`, `device_id UUID NOT NULL`, `action_scope TEXT NOT NULL`, `verified_at TIMESTAMPTZ`, `expires_at TIMESTAMPTZ NOT NULL`, `consumed_at TIMESTAMPTZ`, `FOREIGN KEY (owner_scope_id, session_id) REFERENCES fsr_core.auth_sessions(owner_scope_id, id)`, `FOREIGN KEY (owner_scope_id, device_id) REFERENCES fsr_core.device_registrations(owner_scope_id, id)`) enforces single-use server-side step-up verification bound strictly to an authenticated, non-revoked session and device for sensitive commands and UU PDP erasure.
3. **`fsr_core.financial_accounts` & `fsr_core.liability_subbalances`**:
   - `financial_accounts`: `PRIMARY KEY (owner_scope_id, id)`, `account_class TEXT NOT NULL CHECK (account_class IN ('ELIGIBLE','RESTRICTED','OFF_BUDGET','RECEIVABLE','LIABILITY','ISSUER_CREDIT'))` (strictly matching the disjoint NW buckets in `DOMAIN-AND-POSTING.md`), `account_subtype TEXT NOT NULL`, `currency_code CHAR(3) NOT NULL CHECK (currency_code = 'IDR')` (P0 single base currency `TM-09`; `F33/F33b` foreign amounts stored as `display_currency_code`/`display_amount_minor` metadata on `transactions` until `W10-02` P2 multi-currency).
   - `liability_subbalances`: `PRIMARY KEY (owner_scope_id, account_id)` referencing `fsr_core.financial_accounts(owner_scope_id, id)`, holding `principal_minor BIGINT NOT NULL DEFAULT 0 CHECK (principal_minor >= 0)` and `accrued_interest_fee_minor BIGINT NOT NULL DEFAULT 0 CHECK (accrued_interest_fee_minor >= 0)`.
4. **`fsr_core.virtual_pockets`**: `PRIMARY KEY (owner_scope_id, id)`, `pocket_type TEXT NOT NULL CHECK (pocket_type IN ('OPERATIONAL','BILLS','VAULT','INVESTMENT','UNALLOCATED','GOAL','CC_PAYMENT_RESERVE','OVERDRAFT_RESERVE','UNCLASSIFIED_REVIEW'))`, `linked_liability_account_id UUID NULL`, `linked_goal_id UUID NULL`, `status TEXT NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE','ARCHIVED'))`, `FOREIGN KEY (owner_scope_id, linked_liability_account_id) REFERENCES fsr_core.financial_accounts(owner_scope_id, id)`, `CHECK (pocket_type <> 'CC_PAYMENT_RESERVE' OR linked_liability_account_id IS NOT NULL)` (unique per `(owner_scope_id, linked_liability_account_id)` when `pocket_type = 'CC_PAYMENT_RESERVE'`, enforcing per-card `R_c` isolation; singleton partial unique indexes on `'UNALLOCATED'`, `'OVERDRAFT_RESERVE'`, `'UNCLASSIFIED_REVIEW'`).
5. **`fsr_core.financial_cycles`**: `PRIMARY KEY (owner_scope_id, id)`, `cycle_type TEXT NOT NULL CHECK (cycle_type IN ('ANCHOR_PAYDAY','FIXED_HORIZON'))`, `status TEXT NOT NULL CHECK (status IN ('DRAFT','ACTIVE','OVERTIME','CLOSED'))`, `start_date DATE NOT NULL`, `target_end_date DATE NOT NULL`, `closed_snapshot_json JSONB`, `CHECK (start_date < target_end_date)`.
   - **Mandatory `NOT NULL` + Partial Unique Index (`4881212181` / `FND-15`):** Both `cycle_type` and `status` MUST carry explicit `NOT NULL` so `NULL status` rows can never pass `CHECK (...)` or bypass `WHERE status NOT IN ('DRAFT', 'CLOSED')`:
     ```sql
     CREATE UNIQUE INDEX uq_one_open_cycle_per_scope
       ON fsr_core.financial_cycles (owner_scope_id)
       WHERE status NOT IN ('DRAFT', 'CLOSED');
     ```
   - `DUE_TODAY` is strictly derived on read when `cycle_type = 'ANCHOR_PAYDAY' AND status = 'ACTIVE' AND as_of_local_date = target_end_date`.
6. **Append-Only Financial & Progression Core (`REVOKE UPDATE, DELETE` + Trusted-Context Triggers):**
   - `fsr_core.transactions` (`PRIMARY KEY (owner_scope_id, id)`, `cycle_id UUID NOT NULL`, `tx_type TEXT NOT NULL`, `idempotency_key TEXT NOT NULL`, `effective_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`, `committed_at TIMESTAMPTZ NOT NULL`, `prior_cycle_tag TEXT`, optional `display_currency_code CHAR(3)`, `display_amount_minor BIGINT`),
   - `fsr_core.ledger_postings` (`PRIMARY KEY (owner_scope_id, transaction_id, line)`, `account_ref_type TEXT NOT NULL`, `account_ref_id UUID NOT NULL`, `direction TEXT NOT NULL CHECK (direction IN ('DEBIT','CREDIT'))`, `amount_minor BIGINT NOT NULL CHECK (amount_minor > 0)`, `currency_code CHAR(3) NOT NULL CHECK (currency_code = 'IDR')`),
   - `fsr_core.pocket_postings` (`PRIMARY KEY (owner_scope_id, transaction_id, line)`, `target_kind TEXT NOT NULL CHECK (target_kind IN ('POCKET','UNFUNDED_DEFICIT'))`, `target_id UUID NULL`, `delta_minor BIGINT NOT NULL CHECK (delta_minor <> 0)`),
   - `fsr_core.asset_holdings`, `fsr_core.asset_valuations` (`valuation_minor BIGINT NULL`, `is_unknown BOOLEAN NOT NULL`), `fsr_core.receivables` (carrying `source_pocket_id`), `fsr_core.reconciliation_reclassifications`, `fsr_core.pending_holds`, `fsr_core.recovery_events`, `fsr_core.recovery_event_triggers`, `fsr_core.commitments`, `fsr_core.commitment_settlement_links`, `fsr_core.goals`, `fsr_core.reward_events`, `fsr_core.command_requests` (`PRIMARY KEY (owner_scope_id, idempotency_key)`, `command_id UUID NOT NULL`, `UNIQUE (owner_scope_id, command_id)`, `payload_sha256 BYTEA NOT NULL`, `response_status SMALLINT NOT NULL`, `response_body_json JSONB NOT NULL`, `created_at TIMESTAMPTZ NOT NULL` — permanently retained, never TTL-pruned), `fsr_core.change_feed` (`feed_sequence`), `fsr_core.security_audit_log`, plus private system tables `fsr_internal.active_erasure_locks` (`txid BIGINT PRIMARY KEY`, `owner_scope_id UUID NOT NULL`, `step_up_token_id UUID NOT NULL`) and non-PII `fsr_internal.erasure_attestations` (`id UUID PRIMARY KEY`, `attestation_hash BYTEA NOT NULL`, `erased_at TIMESTAMPTZ NOT NULL`, `backup_purge_due_at TIMESTAMPTZ NOT NULL`), completely inaccessible to `fsr_app`.

### 2.2 Role Separation, `FORCE ROW LEVEL SECURITY` & Lock Ordering

```sql
-- Role fsr_app is non-superuser, NOBYPASSRLS, NOINHERIT, and NOT a member of fsr_erasure_owner.
-- Role fsr_erasure_owner is NOLOGIN, NOINHERIT, NOBYPASSRLS (owns fn_erase_owner_scope + fsr_internal).
-- Safe GUC parser avoids 22P02 cast failure when app.owner_scope_id is unset/blank.
CREATE OR REPLACE FUNCTION fsr_core.fn_current_owner_scope_id() RETURNS UUID
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, pg_temp AS $$
DECLARE v TEXT := pg_catalog.nullif(pg_catalog.current_setting('app.owner_scope_id', true), '');
BEGIN
  IF v IS NULL THEN RETURN NULL; END IF;
  RETURN v::uuid;
EXCEPTION WHEN invalid_text_representation THEN
  RETURN NULL;
END;
$$;

-- owner_scopes uses PK column `id` (NOT `owner_scope_id`)
ALTER TABLE fsr_core.owner_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.owner_scopes FORCE ROW LEVEL SECURITY;
CREATE POLICY scope_isolation_owner_scopes ON fsr_core.owner_scopes
  USING (id = fsr_core.fn_current_owner_scope_id())
  WITH CHECK (id = fsr_core.fn_current_owner_scope_id());

-- Tenant-scoped child tables use `owner_scope_id`
ALTER TABLE fsr_core.financial_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.financial_accounts FORCE ROW LEVEL SECURITY;
CREATE POLICY scope_isolation_financial_accounts ON fsr_core.financial_accounts
  USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
  WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());
-- Repeated identically for every tenant-scoped child table.

-- Non-scope auth_users & private fsr_internal schema/tables are isolated from fsr_app:
REVOKE ALL ON SCHEMA fsr_internal FROM PUBLIC, fsr_app;
REVOKE ALL ON fsr_core.auth_users FROM PUBLIC, fsr_app;
REVOKE ALL ON fsr_internal.active_erasure_locks, fsr_internal.erasure_attestations FROM PUBLIC, fsr_app;

REVOKE UPDATE, DELETE ON
  fsr_core.transactions, fsr_core.ledger_postings, fsr_core.pocket_postings,
  fsr_core.asset_holdings, fsr_core.asset_valuations,
  fsr_core.reconciliation_reclassifications, fsr_core.reward_events,
  fsr_core.command_requests, fsr_core.change_feed, fsr_core.security_audit_log
FROM fsr_app;
```

**Transaction Lock Sequence (Every Authoritative Write):**
1. `BEGIN` -> `SET LOCAL lock_timeout = '2000ms'` -> `SET LOCAL app.owner_scope_id = '<verified_uuid>'` (derived strictly from verified JWT/session claim, never request body/headers).
2. `SELECT id, ledger_version, feed_sequence FROM fsr_core.owner_scopes WHERE id = $1 FOR UPDATE` (`lock_timeout` maps cleanly to HTTP `503` + `Retry-After`).
3. Lookup `(owner_scope_id, idempotency_key)` in `fsr_core.command_requests` (NEVER before Step 2): identical canonical payload hash -> return stored ack; mismatched payload hash -> `409 IDEMPOTENCY_PAYLOAD_MISMATCH`.
4. Validate version class (`baseScopeVersion` actuals -> `POSTED` or durable `202 NEEDS_RECONCILIATION`; `expectedLedgerVersion + previewHash` planned/consent -> `409 STALE_PREVIEW`), invariants (`SUM(Dr)=SUM(Cr)`, `SUM(ΔP)+ΔD=ΔL`, `L>=0`, `P_i>=0`, `D<=0`), and commit atomically with `fsr_core.change_feed` and `fsr_core.command_requests`.

### 2.3 FK-Safe & Trigger-Safe UU PDP Scope Erasure (`W3-05` / Fixing PR `#13#4881229141`)

Prototype PR `#13` failed scope erasure because append-only triggers and FK references blocked `DELETE FROM owner_scopes` whenever commitments, reclassifications, asset valuations, or closed cycles existed. Clean `W1-05`/`W3-05` design resolves this without trusting caller-settable GUCs or exposing `public` in `search_path`:
- Direct `UPDATE`/`DELETE` remains unconditionally revoked and trigger-blocked for `fsr_app`. Forging any custom GUC (e.g., `SET LOCAL app.erasure_authorized_scope = ...`) has **zero effect**: append-only and closed-cycle `BEFORE UPDATE OR DELETE` triggers permit `DELETE` **ONLY** when `pg_catalog.current_user = 'fsr_erasure_owner'` **AND** a matching `(txid = pg_catalog.txid_current(), owner_scope_id = OLD.owner_scope_id)` row exists in private `fsr_internal.active_erasure_locks` (inaccessible to `fsr_app`).
- Scope erasure executes via an audited `SECURITY DEFINER` stored procedure owned by `fsr_erasure_owner` (granted only the scoped `DELETE`, `owner_scopes.default_friction_pocket_id` `UPDATE`, `step_up_challenges.consumed_at` `UPDATE`, `auth_users` orphan `SELECT, DELETE`, and `fsr_internal.*` privileges required; never exposed to `fsr_app`):
  `fsr_core.fn_erase_owner_scope(p_owner_scope_id UUID, p_session_id UUID, p_device_id UUID, p_step_up_token_id UUID)`
  hardened with **`SET search_path = pg_catalog, fsr_core, fsr_internal, pg_temp`** (`pg_temp` explicitly last; `public` excluded), **100% explicit schema qualification**, **`REVOKE ALL ON FUNCTION fsr_core.fn_erase_owner_scope(UUID, UUID, UUID, UUID) FROM PUBLIC`**, and **`GRANT EXECUTE ... TO fsr_app`**.
- Inside one ACID transaction (`lock_timeout = '2000ms'`):
  1. Fail closed if any argument (`p_owner_scope_id`, `p_session_id`, `p_device_id`, `p_step_up_token_id`) is `NULL` or if `p_owner_scope_id IS DISTINCT FROM fsr_core.fn_current_owner_scope_id()` (which must match the server-verified JWT/session `owner_scope_id`, `session_id`, and `device_id` — never caller-supplied body IDs).
  2. Acquire `SELECT id FROM fsr_core.owner_scopes WHERE id = p_owner_scope_id FOR UPDATE` to serialize against any concurrent command/sync write.
  3. Verify active, non-revoked session and device binding (`fsr_core.auth_sessions` joined with `fsr_core.device_registrations` where `s.owner_scope_id = p_owner_scope_id AND s.id = p_session_id AND s.device_id = p_device_id AND s.revoked_at IS NULL AND s.reuse_detected_at IS NULL AND s.expires_at > pg_catalog.now() AND d.revoked_at IS NULL`), then atomically validate and consume `p_step_up_token_id` in `fsr_core.step_up_challenges`:
     `WHERE id = p_step_up_token_id AND owner_scope_id = p_owner_scope_id AND session_id = p_session_id AND device_id = p_device_id AND action_scope = 'ERASE_OWNER_SCOPE' AND verified_at IS NOT NULL AND expires_at > pg_catalog.now() AND consumed_at IS NULL`, setting `consumed_at = pg_catalog.now()`. Any missing session/device match or `0` rows updated raises `403 STEP_UP_REQUIRED` and aborts cleanly.
  4. Insert `(pg_catalog.txid_current(), p_owner_scope_id, p_step_up_token_id)` into `fsr_internal.active_erasure_locks` and clear circular reference `UPDATE fsr_core.owner_scopes SET default_friction_pocket_id = NULL WHERE id = p_owner_scope_id` before deleting pockets.
  5. Delete all scoped rows (`WHERE owner_scope_id = p_owner_scope_id` / `WHERE id = p_owner_scope_id`) in strict topological FK order:
     `commitment_settlement_links` -> `commitments` -> `goals` -> `recovery_event_triggers` -> `recovery_events` -> `reward_events` -> `reconciliation_reclassifications` -> `asset_valuations` -> `asset_holdings` -> `receivables` -> `pocket_postings` -> `ledger_postings` -> `transactions` -> `change_feed` -> `command_requests` -> `pending_holds` -> `financial_cycles` -> `virtual_pockets` -> `liability_subbalances` -> `financial_accounts` -> `step_up_challenges` -> `auth_sessions` -> `device_registrations` -> `auth_identities` -> `security_audit_log` -> `owner_scopes` -> orphaned `auth_users` (when no remaining scopes/identities exist),
     delete the row from `fsr_internal.active_erasure_locks`, and insert a zero-PII SHA-256 attestation digest into `fsr_internal.erasure_attestations` + disclose the `<=30 days` encrypted backup expiration window (`OD-08c`). Any error rolls back the entire transaction atomically.

### 2.4 `W1-05` Reversible Migration Verification Gate
Every migration pair (`NNNN_*.up.sql` / `NNNN_*.down.sql`) must pass clean isolated PG16 checks:
1. Run `up.sql` on empty PG16 database -> verify schemas, roles, tables, `NOT NULL` + `CHECK` constraints, indexes, `FORCE RLS`, and `REVOKE`.
2. Insert synthetic fixtures -> run `down.sql` -> verify clean schema removal (zero orphan indexes/functions/types).
3. Re-run `up.sql` -> verify clean idempotent re-application before `v0.0.1` acceptance.

---

## 3. `W1-04` — Shared Golden Corpus Contract (`spec/golden/financial_posting_corpus.v1.json`)

To eliminate drift across Rust (`i64`/`i128`), Python (frozen reference), Dart (`int`), and TypeScript (`BigInt` Web Prologue), `v0.0.1` introduces a single schema-versioned corpus derived directly from `docs/wp0/w0_01_b06_vectors.v1.json` (`33` `B06` vectors) plus all `F01–F40` + `15` subcases and negative/precision/boundary cases. Pre-`B06` candidate specification, full vector payload, and spec self-check validator live in:
- [`W1_04_GOLDEN_CORPUS_SPEC.md`](./W1_04_GOLDEN_CORPUS_SPEC.md)
- [`w1_04_golden_corpus_candidate.v1.json`](./w1_04_golden_corpus_candidate.v1.json) (`promotion_target: spec/golden/financial_posting_corpus.v1.json`)
- [`verify_w1_04_corpus_candidate.py`](./verify_w1_04_corpus_candidate.py)
- **Exact Wire & Lossless Integer Encoding (`FND-10` / `R18` / `TM-09`):**
  - Canonical minor-unit IDR integers MUST NEVER lose precision to IEEE-754 `Number` / float coercion across any consumer.
  - **Every amount outside the JS safe integer range (`[-9007199254740991, 9007199254740991]`, i.e., $|n| > 2^{53}-1$) — NOT merely overflow fixtures — MUST be serialized as a canonical decimal string (`^(0|-?[1-9][0-9]*)$`)** on wire payloads and corpus fixtures (API `/v1/*` DTOs serialize monetary minor units as canonical decimal strings; in the shared JSON corpus, `b06_reviewed_vectors` keeps exact structural parity with `w0_01_b06_vectors.v1.json` where all amounts are $\ll 2^{53}-1$, while ANY amount outside `[-9007199254740991, 9007199254740991]` MUST be a canonical decimal string and is rejected if present as a bare JSON integer literal).
  - Consumers parsing JSON (especially TypeScript `BigInt` Web Prologue and cross-runtime loaders) MUST either consume canonical decimal strings directly into `BigInt`/`i128` OR use a lossless raw-text JSON parser before any `Number` conversion — bare `JSON.parse` `Number` coercion on monetary fields is strictly forbidden.
  - Canonical decimal-string parsers MUST reject malformed encodings (`"100.50"`, `"1e5"`, `"+100"`, `"00100"`, `"-0"`, `" 100"`, `""`, trailing junk) with `400 INVALID_MINOR_UNITS`, and values outside `[i64::MIN, i64::MAX]` with `422 INTEGER_OVERFLOW`.
- **Mandatory Corpus Coverage (`v0.0.1` baseline -> `v0.0.4` execution):**
  1. All `33` `B06` vectors (`V-B06-01a..01m`, `02a..02d`, `03a..03c`, `04a..04f`, `05a..05g`).
  2. Complete core & lifecycle postings (`F01a–d`, `F02–F15`, `F17`, `F18–F24`, `F27c`, `F28–F31`, `F33–F40`), including Model A partial-lot rounding, `F34` deterministic cash-first split, and live non-overflow `9007199254740993` (`2^53+1`) canonical-string postings.
  3. Negative/adversarial/precision vectors: silent `Vault`/`Bills` debit (`403 PROTECTED_POCKET_CONSENT_REQUIRED`), planned insufficient source (`422 INSUFFICIENT_SOURCE_POCKET`), duplicate idempotency mismatch (`409 IDEMPOTENCY_PAYLOAD_MISMATCH`), stale consent (`409 STALE_PREVIEW`), excess `R_c` release (`422`), excess `F28/F29` reclass (`422`), excess `F36`/`F24`, `202 NEEDS_RECONCILIATION`, JS unsafe integers `9007199254740993` and `-9007199254740993` (valid exact `i64`), `i64::MAX` (`9223372036854775807`) and `i64::MIN` (`-9223372036854775808`) valid bounds, checked overflow/underflow (`422 INTEGER_OVERFLOW`), malformed canonical strings + float/bool rejection (`400 INVALID_MINOR_UNITS`), and DST/Jakarta calendar-day `engine.py:148` delta vectors.

---

## 4. `W1-02` & `v0.0.1`–`v0.0.2` Failing-First Acceptance & Negative Test Matrix

| Test ID | Milestone / Work Item | Preconditions & Synthetic Setup | Mandatory Assertions & Negative Cases | Target Runner |
|---|---|---|---|---|
| `T-W1-01` | `v0.0.1` (`W1-01`) | Frozen Python baseline checkout | `29/29` unit tests pass (`PYTHONPATH=src python3 -m unittest`); policy delta register matches `engine.py` line-for-line | Python `unittest` |
| `T-W1-02` | `v0.0.1` (`W1-03`/`W1-05`) | Fresh ephemeral PG16 container | `up -> down -> up` succeeds cleanly; non-superuser `fsr_app` query without `app.owner_scope_id` returns `0` rows; cross-scope insert rejected by `FORCE RLS`; `UPDATE`/`DELETE` on `ledger_postings` & `pocket_postings` fails with permission denied; `INSERT` into `financial_cycles` with `status = NULL` or `cycle_type = NULL` fails `NOT NULL` (`23502`); sequential + concurrent second open cycle (`ACTIVE`/`OVERTIME`) fails `uq_one_open_cycle_per_scope` (`23505` -> `409`) | `sqlx` / `psql` isolated PG16 |
| `T-W1-03` | `v0.0.1` (`W1-04`) | `spec/golden/financial_posting_corpus.v1.json` | Corpus validator verifies all `33` `B06` vectors + `55/55` `F01–F40` typed-account & full pocket-delta equality + precision round-trip (`9007199254740993`, `-9007199254740993`, `i64::MIN`/`i64::MAX`), overflow (`422`), and malformed string / float / bool (`400`) across Rust, Python, Dart, and TS `BigInt` lossless parser | Rust + Python + Dart + TS test suites |
| `T-W1-04` | `v0.0.1` / `v0.0.5` (`W1-02`) | Clean `flutter create` scaffold (`android/` + `ios/` config, `sqlcipher_flutter_libs`, `ThisDeviceOnly` CSPRNG key) | Clean `flutter build apk --debug` succeeds; wrong SQLCipher key fails closed (`DatabaseException`, zero plaintext fallback); `strings` scan on `.db` finds zero plaintext amounts/notes; synthetic offline draft survives app restart | Flutter integration + Android emulator |
| `T-W2-01` | `v0.0.2` (`W3-01`, `FSR-Q01`) | Running `fsr-backend` + PG16 with JWKS test keypair | Missing `Authorization` on `/v1/snapshot` & `/v1/commands` -> `401`; forged/expired/wrong-sig JWT -> `401`; spoofed `X-Token-Audience` / `owner_scope_id` in body ignored; `aud=mcp-gateway` token on `/v1/*` -> `403` | `cargo test` HTTP integration |
| `T-W2-02` | `v0.0.2` (`W3-01`) | Active OIDC/Email OTP session family | Replaying a rotated refresh token immediately revokes entire `token_family_id` (`401` on all child tokens); linking second provider without proof-of-control rejects `403`; unverified or mismatched-device step-up token on Break-Shield / Erasure rejects `403 STEP_UP_REQUIRED` | `cargo test` HTTP integration |
| `T-W2-03` | `v0.0.3` (`W3-02`/`W3-05`, `FSR-Q02`) | Running `fsr-backend` + PG16 under load | `50` concurrent `/v1/commands` writes for same scope: `0` deadlocks (`owner_scopes FOR UPDATE`), exact `ledger_version` serialization; process kill + restart preserves committed state; UU PDP erasure succeeds with commitments, reclassifications, valuations, friction pocket, and closed cycles (`#4881229141`); negative erasure tests reject wrong `device_id` (`403`), revoked device/session (`401/403`), replayed `p_step_up_token_id` (`403`), `NULL`/unset `owner_scope_id`, forged custom GUC (`SET LOCAL app.erasure_authorized_scope`) direct `DELETE`, forced mid-erasure rollback (zero partial delete), and cross-tenant deletion (`0` victim rows touched) | `cargo test` PG16 integration |

---

## 5. Exact Execution & Rollback Rules Upon `B06` Approval

1. **No PR `#13` Merge:** Start `v0.0.1` from a fresh branch off the approved WP0 baseline (`W1-01..W1-05` only).
2. **Failing-First Discipline:** For each slice (`v0.0.1`, `v0.0.2`, `v0.0.3`, ...), commit or demonstrate failing regression tests (`T-W1-*` / `T-W2-*`) before the implementation patch, then execute full affected suites on real PostgreSQL 16 / Flutter emulator.
3. **Rollback:** Every PR slice stays bounded to one milestone (`<1` migration pair per slice where applicable), reversible via `down.sql` and branch revert without touching `main`, tags, or live infra.
