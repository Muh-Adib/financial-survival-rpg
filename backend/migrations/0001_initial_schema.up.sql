-- Financial Survival RPG — Authoritative PostgreSQL 16 Schema (W1-03 / W1-05 / ADR-0008..0013)
-- Enforces FORCE ROW LEVEL SECURITY, non-superuser role fsr_app, REVOKE UPDATE/DELETE on append-only ledgers,
-- and checked BIGINT minor units (IDR / multi-currency lots W10-02).

CREATE OR REPLACE FUNCTION fsr_current_scope() RETURNS TEXT
LANGUAGE SQL STABLE AS $$
  SELECT NULLIF(current_setting('app.owner_scope_id', true), '');
$$;

CREATE OR REPLACE FUNCTION fsr_abort_append_only() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'append-only ledger violation on %', TG_TABLE_NAME;
END;
$$;

CREATE OR REPLACE FUNCTION fsr_guard_closed_cycle_mutation() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.status = 'CLOSED' THEN
    RAISE EXCEPTION 'closed cycle % is immutable', OLD.id;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION fsr_guard_closed_cycle_tx() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE c_status TEXT;
BEGIN
  SELECT status INTO c_status FROM financial_cycles
   WHERE owner_scope_id = NEW.owner_scope_id AND id = NEW.cycle_id;
  IF c_status IS NULL OR c_status = 'CLOSED' THEN
    RAISE EXCEPTION 'cannot post into missing or closed cycle %', NEW.cycle_id;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TABLE users (
  id TEXT PRIMARY KEY,
  primary_email TEXT NOT NULL UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE owner_scopes (
  id TEXT PRIMARY KEY,
  owner_type TEXT NOT NULL CHECK (owner_type IN ('USER', 'PARTY', 'BUSINESS')),
  base_currency CHAR(3) NOT NULL CHECK (char_length(base_currency) = 3),
  timezone_iana TEXT NOT NULL DEFAULT 'Asia/Jakarta',
  default_friction_pocket_id TEXT,
  payday_deficit_recovery_opt_in BOOLEAN NOT NULL DEFAULT FALSE,
  ledger_version BIGINT NOT NULL DEFAULT 0 CHECK (ledger_version >= 0),
  feed_sequence BIGINT NOT NULL DEFAULT 0 CHECK (feed_sequence >= 0),
  erased_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE auth_identities (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  provider TEXT NOT NULL CHECK (provider IN ('GOOGLE_OIDC', 'EMAIL_OTP', 'APPLE_OIDC')),
  provider_subject TEXT NOT NULL,
  verified_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (owner_scope_id, id),
  UNIQUE (provider, provider_subject)
);

CREATE TABLE refresh_token_families (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  family_id TEXT NOT NULL,
  current_token_hash TEXT NOT NULL,
  prior_token_hash TEXT,
  revoked BOOLEAN NOT NULL DEFAULT FALSE,
  offline_expires_at TIMESTAMPTZ NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_scope_id, family_id)
);

CREATE TABLE devices (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  device_name TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('ACTIVE', 'REVOKED')),
  last_sync_at TIMESTAMPTZ,
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE party_memberships (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  member_scope_id TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('LEADER', 'MEMBER', 'CHILD')),
  approval_limit_minor BIGINT NOT NULL DEFAULT 0 CHECK (approval_limit_minor >= 0),
  consent_granted BOOLEAN NOT NULL DEFAULT TRUE,
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE financial_accounts (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  account_class TEXT NOT NULL CHECK (account_class IN ('ON_BUDGET_LIQUID', 'RESTRICTED', 'OFF_BUDGET', 'LIABILITY')),
  account_subtype TEXT NOT NULL,
  currency_code CHAR(3) NOT NULL,
  linked_parent_account_id TEXT,
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE virtual_pockets (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  pocket_type TEXT NOT NULL CHECK (
    pocket_type IN ('OPERATIONAL', 'BILLS', 'VAULT', 'INVESTMENT', 'UNALLOCATED', 'GOAL', 'CC_PAYMENT_RESERVE', 'OVERDRAFT_RESERVE', 'UNCLASSIFIED_REVIEW')
  ),
  pool_group TEXT NOT NULL DEFAULT 'DEFAULT',
  linked_account_id TEXT,
  PRIMARY KEY (owner_scope_id, id)
);
CREATE UNIQUE INDEX idx_singleton_unallocated ON virtual_pockets (owner_scope_id, pocket_type)
  WHERE pocket_type IN ('UNALLOCATED', 'UNCLASSIFIED_REVIEW');

CREATE TABLE financial_cycles (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  cycle_type TEXT NOT NULL CHECK (cycle_type IN ('ANCHOR_PAYDAY', 'FIXED_HORIZON')),
  status TEXT NOT NULL CHECK (status IN ('DRAFT', 'ACTIVE', 'DUE_TODAY', 'OVERTIME', 'CLOSED')),
  start_date DATE NOT NULL,
  target_end_date DATE NOT NULL,
  disciplined_quota_minor BIGINT CHECK (disciplined_quota_minor IS NULL OR disciplined_quota_minor >= 0),
  carry_forward_minor BIGINT NOT NULL DEFAULT 0 CHECK (carry_forward_minor >= 0),
  closed_snapshot_json JSONB,
  committed_ledger_version BIGINT,
  PRIMARY KEY (owner_scope_id, id)
);
CREATE UNIQUE INDEX idx_one_active_cycle ON financial_cycles (owner_scope_id)
  WHERE status IN ('ACTIVE', 'DUE_TODAY', 'OVERTIME');

CREATE TABLE transactions (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  cycle_id TEXT NOT NULL,
  tx_type TEXT NOT NULL,
  idempotency_key TEXT NOT NULL,
  payload_hash TEXT NOT NULL,
  effective_at TIMESTAMPTZ NOT NULL,
  recorded_at TIMESTAMPTZ NOT NULL,
  committed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  ledger_version BIGINT NOT NULL,
  prior_cycle_tag TEXT,
  parent_tx_id TEXT,
  metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  PRIMARY KEY (owner_scope_id, id),
  UNIQUE (owner_scope_id, idempotency_key),
  FOREIGN KEY (owner_scope_id, cycle_id) REFERENCES financial_cycles (owner_scope_id, id)
);

CREATE TABLE ledger_postings (
  owner_scope_id TEXT NOT NULL,
  transaction_id TEXT NOT NULL,
  line_no INTEGER NOT NULL CHECK (line_no >= 0),
  account_ref_type TEXT NOT NULL CHECK (account_ref_type IN ('FINANCIAL_ACCOUNT', 'EXPENSE', 'INCOME', 'EQUITY')),
  account_ref_id TEXT NOT NULL,
  direction TEXT NOT NULL CHECK (direction IN ('DEBIT', 'CREDIT')),
  amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
  currency_code CHAR(3) NOT NULL,
  PRIMARY KEY (owner_scope_id, transaction_id, line_no),
  FOREIGN KEY (owner_scope_id, transaction_id) REFERENCES transactions (owner_scope_id, id)
);

CREATE TABLE pocket_postings (
  owner_scope_id TEXT NOT NULL,
  transaction_id TEXT NOT NULL,
  line_no INTEGER NOT NULL CHECK (line_no >= 0),
  target_id TEXT NOT NULL,
  delta_minor BIGINT NOT NULL CHECK (delta_minor <> 0),
  PRIMARY KEY (owner_scope_id, transaction_id, line_no),
  FOREIGN KEY (owner_scope_id, transaction_id) REFERENCES transactions (owner_scope_id, id)
);

CREATE TABLE asset_holdings (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  linked_account_id TEXT NOT NULL,
  asset_type TEXT NOT NULL CHECK (asset_type IN ('GOLD', 'STOCK', 'MUTUAL_FUND', 'DEPOSITO', 'PROPERTY', 'VEHICLE', 'FX', 'EQUIPMENT')),
  initial_qty NUMERIC(20, 8) NOT NULL CHECK (initial_qty > 0),
  remaining_qty NUMERIC(20, 8) NOT NULL CHECK (remaining_qty >= 0),
  remaining_cost_minor BIGINT NOT NULL CHECK (remaining_cost_minor >= 0),
  acquired_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (owner_scope_id, id),
  UNIQUE (owner_scope_id, linked_account_id)
);

CREATE TABLE asset_valuations (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  asset_id TEXT NOT NULL,
  valuation_minor BIGINT CHECK (valuation_minor IS NULL OR valuation_minor >= 0),
  valuation_status TEXT NOT NULL CHECK (valuation_status IN ('KNOWN', 'UNKNOWN', 'STALE', 'RETIRED')),
  effective_at TIMESTAMPTZ NOT NULL,
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_scope_id, id),
  FOREIGN KEY (owner_scope_id, asset_id) REFERENCES asset_holdings (owner_scope_id, id)
);

CREATE TABLE fx_lots (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  currency_code CHAR(3) NOT NULL,
  remaining_foreign_minor BIGINT NOT NULL CHECK (remaining_foreign_minor >= 0),
  remaining_base_cost_minor BIGINT NOT NULL CHECK (remaining_base_cost_minor >= 0),
  acquired_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE receivables (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  linked_account_id TEXT NOT NULL,
  source_pocket_id TEXT NOT NULL,
  principal_minor BIGINT NOT NULL CHECK (principal_minor > 0),
  written_off_minor BIGINT NOT NULL DEFAULT 0 CHECK (written_off_minor >= 0),
  PRIMARY KEY (owner_scope_id, id),
  UNIQUE (owner_scope_id, linked_account_id)
);

CREATE TABLE commitments (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  title TEXT NOT NULL,
  amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
  due_date DATE NOT NULL,
  funding_state TEXT NOT NULL CHECK (funding_state IN ('UNFUNDED', 'FUNDED', 'PARTIALLY_FUNDED')),
  settlement_state TEXT NOT NULL CHECK (settlement_state IN ('UNPAID', 'PARTIAL', 'PAID')),
  priority TEXT NOT NULL DEFAULT 'ESSENTIAL',
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE commitment_settlement_links (
  owner_scope_id TEXT NOT NULL,
  id TEXT NOT NULL,
  commitment_id TEXT NOT NULL,
  transaction_id TEXT NOT NULL,
  applied_minor BIGINT NOT NULL CHECK (applied_minor > 0),
  PRIMARY KEY (owner_scope_id, id),
  FOREIGN KEY (owner_scope_id, commitment_id) REFERENCES commitments (owner_scope_id, id),
  FOREIGN KEY (owner_scope_id, transaction_id) REFERENCES transactions (owner_scope_id, id)
);

CREATE TABLE goals (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  title TEXT NOT NULL,
  target_minor BIGINT NOT NULL CHECK (target_minor >= 0),
  dedicated_pocket_id TEXT,
  status TEXT NOT NULL CHECK (status IN ('ACTIVE', 'PAUSED', 'COMPLETED', 'CANCELLED')),
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE pending_holds (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  pool_id TEXT NOT NULL,
  amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
  expires_at TIMESTAMPTZ,
  status TEXT NOT NULL CHECK (status IN ('ACTIVE', 'RELEASED', 'EXPIRED')),
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE recovery_events (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  subtype TEXT NOT NULL CHECK (subtype IN ('OPERATIONAL_HP_DEPLETED', 'LIQUIDITY_ALLOCATION_DEFICIT')),
  pool_id TEXT,
  amount_minor BIGINT NOT NULL CHECK (amount_minor >= 0),
  status TEXT NOT NULL CHECK (status IN ('OPEN', 'RESOLVED')),
  trigger_tx_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
  recovery_tx_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE reconciliation_reclassifications (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  source_tx_id TEXT NOT NULL,
  reclass_tx_id TEXT NOT NULL,
  amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
  prior_cycle_reclassification BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_scope_id, id),
  FOREIGN KEY (owner_scope_id, source_tx_id) REFERENCES transactions (owner_scope_id, id),
  FOREIGN KEY (owner_scope_id, reclass_tx_id) REFERENCES transactions (owner_scope_id, id)
);

CREATE TABLE inbox_items (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  state TEXT NOT NULL CHECK (state IN ('CAPTURED', 'NEEDS_REVIEW', 'CONFIRMED', 'PENDING_SYNC', 'POSTED', 'NEEDS_RECONCILIATION', 'PENDING_CORRECTION', 'DISMISSED_DUPLICATE_OR_NON_EVENT')),
  payload_json JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE command_requests (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  idempotency_key TEXT NOT NULL,
  command_id TEXT NOT NULL,
  payload_hash TEXT NOT NULL,
  http_status INTEGER NOT NULL,
  response_json JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_scope_id, idempotency_key)
);

CREATE TABLE sync_feed (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  feed_sequence BIGINT NOT NULL,
  event_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  ledger_version BIGINT NOT NULL,
  payload_json JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_scope_id, feed_sequence)
);

CREATE TABLE reward_events (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  rule_version TEXT NOT NULL,
  evidence_source_id TEXT NOT NULL,
  action_type TEXT NOT NULL,
  window_key TEXT NOT NULL,
  evidence_kind TEXT NOT NULL CHECK (evidence_kind IN ('LEDGER_BACKED', 'LEARNING_PRACTICE', 'SELF_REPORT')),
  xp_delta INTEGER NOT NULL,
  reverses_event_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_scope_id, id),
  UNIQUE (owner_scope_id, rule_version, evidence_source_id, action_type, window_key)
);

CREATE TABLE quests (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  title TEXT NOT NULL,
  origin TEXT NOT NULL CHECK (origin IN ('CURATED', 'USER', 'AI_DRAFT')),
  status TEXT NOT NULL CHECK (status IN ('SUGGESTED', 'ACCEPTED', 'IN_PROGRESS', 'EVIDENCE_REVIEW', 'COMPLETED', 'REFLECTION', 'SKIPPED')),
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE skill_progress (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  domain_id TEXT NOT NULL,
  mastery_points INTEGER NOT NULL DEFAULT 0 CHECK (mastery_points >= 0),
  tier TEXT NOT NULL CHECK (tier IN ('EXPLORER', 'PRACTITIONER', 'BUILDER', 'GUARDIAN', 'MASTER')),
  PRIMARY KEY (owner_scope_id, domain_id)
);

CREATE TABLE life_rhythm_snapshots (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  week_key TEXT NOT NULL,
  active_days INTEGER NOT NULL CHECK (active_days >= 0 AND active_days <= 7),
  rhythm_score_weeks INTEGER NOT NULL CHECK (rhythm_score_weeks >= 0),
  grace_used BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (owner_scope_id, week_key)
);

CREATE TABLE mcp_drafts (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  draft_kind TEXT NOT NULL CHECK (draft_kind IN ('RECOVERY_PLAN', 'QUEST', 'WEEK_REVIEW', 'SCHEDULE', 'OPPORTUNITY_RESEARCH')),
  client_label TEXT NOT NULL,
  provenance_banner TEXT NOT NULL,
  sanitized_text TEXT NOT NULL,
  source_urls JSONB NOT NULL DEFAULT '[]'::jsonb,
  status TEXT NOT NULL CHECK (status IN ('UNVERIFIED_DRAFT', 'USER_ACCEPTED', 'DISMISSED')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_scope_id, id)
);

CREATE TABLE security_audit_log (
  owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  actor TEXT NOT NULL,
  event_kind TEXT NOT NULL,
  detail_json JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_scope_id, id)
);

-- Append-only triggers & closed-cycle triggers
CREATE TRIGGER trg_transactions_append_only BEFORE UPDATE OR DELETE ON transactions FOR EACH ROW EXECUTE FUNCTION fsr_abort_append_only();
CREATE TRIGGER trg_ledger_postings_append_only BEFORE UPDATE OR DELETE ON ledger_postings FOR EACH ROW EXECUTE FUNCTION fsr_abort_append_only();
CREATE TRIGGER trg_pocket_postings_append_only BEFORE UPDATE OR DELETE ON pocket_postings FOR EACH ROW EXECUTE FUNCTION fsr_abort_append_only();
CREATE TRIGGER trg_asset_valuations_append_only BEFORE UPDATE OR DELETE ON asset_valuations FOR EACH ROW EXECUTE FUNCTION fsr_abort_append_only();
CREATE TRIGGER trg_recon_reclass_append_only BEFORE UPDATE OR DELETE ON reconciliation_reclassifications FOR EACH ROW EXECUTE FUNCTION fsr_abort_append_only();
CREATE TRIGGER trg_reward_events_append_only BEFORE UPDATE OR DELETE ON reward_events FOR EACH ROW EXECUTE FUNCTION fsr_abort_append_only();
CREATE TRIGGER trg_security_audit_append_only BEFORE UPDATE OR DELETE ON security_audit_log FOR EACH ROW EXECUTE FUNCTION fsr_abort_append_only();
CREATE TRIGGER trg_closed_cycle_immutable BEFORE UPDATE OR DELETE ON financial_cycles FOR EACH ROW EXECUTE FUNCTION fsr_guard_closed_cycle_mutation();
CREATE TRIGGER trg_closed_cycle_no_tx BEFORE INSERT ON transactions FOR EACH ROW EXECUTE FUNCTION fsr_guard_closed_cycle_tx();

-- Enable + FORCE ROW LEVEL SECURITY across every owner_scope-bound table
DO $$
DECLARE tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'auth_identities', 'refresh_token_families', 'devices', 'party_memberships',
    'financial_accounts', 'virtual_pockets', 'financial_cycles', 'transactions',
    'ledger_postings', 'pocket_postings', 'asset_holdings', 'asset_valuations',
    'fx_lots', 'receivables', 'commitments', 'commitment_settlement_links', 'goals',
    'pending_holds', 'recovery_events', 'reconciliation_reclassifications', 'inbox_items',
    'command_requests', 'sync_feed', 'reward_events', 'quests', 'skill_progress',
    'life_rhythm_snapshots', 'mcp_drafts', 'security_audit_log'
  ]
  LOOP
    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', tbl);
    EXECUTE format('ALTER TABLE %I FORCE ROW LEVEL SECURITY', tbl);
    EXECUTE format(
      'CREATE POLICY scope_isolation_%I ON %I USING (owner_scope_id = fsr_current_scope()) WITH CHECK (owner_scope_id = fsr_current_scope())',
      tbl, tbl
    );
  END LOOP;
END;
$$;

ALTER TABLE owner_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE owner_scopes FORCE ROW LEVEL SECURITY;
CREATE POLICY scope_isolation_owner_scopes ON owner_scopes
  USING (id = fsr_current_scope()) WITH CHECK (id = fsr_current_scope());

-- Non-superuser runtime role fsr_app
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fsr_app') THEN
    CREATE ROLE fsr_app LOGIN PASSWORD 'fsr_synthetic_local_only' NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS;
  END IF;
END;
$$;

GRANT USAGE ON SCHEMA public TO fsr_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO fsr_app;

-- Hard revoke mutating privileges on append-only tables from non-superuser runtime role
REVOKE UPDATE, DELETE ON
  transactions, ledger_postings, pocket_postings, asset_valuations,
  reconciliation_reclassifications, reward_events, security_audit_log
FROM fsr_app;
