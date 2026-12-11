-- W1-03 PostgreSQL 16 Foundation Migration (ADR-0004, ADR-0008, FND-10, FND-15)
-- Isolated schema fsr_core + non-superuser fsr_app role + FORCE ROW LEVEL SECURITY + append-only guards.
--
-- TRUST BOUNDARY (W1-03 vs W3-01):
--   app.owner_scope_id is a transaction-local (SET LOCAL / set_config(..., true)) GUC set by the
--   trusted server-side storage_pg boundary. FORCE ROW LEVEL SECURITY proves defense-in-depth scope
--   isolation under trusted scope selection (guarding against missing WHERE clauses, ORM bugs, and
--   pooled connection bleed), NOT authenticated tenant identity or hostile-SQL/untrusted-DB-client
--   isolation. Downstream W3-01 binds verified OIDC/session principals to server-derived owner_scope_id.

-- Fail closed if fsr_app already exists with unsafe attributes, inherited/granted role memberships,
-- or schema/object creation privileges. Never silently accept or alter pre-existing cluster roles.
DO $$
DECLARE
    v_role RECORD;
    v_member_roles TEXT;
BEGIN
    SELECT
        oid,
        rolsuper,
        rolinherit,
        rolcreaterole,
        rolcreatedb,
        rolreplication,
        rolbypassrls
    INTO v_role
    FROM pg_catalog.pg_roles
    WHERE rolname = 'fsr_app';

    IF NOT FOUND THEN
        CREATE ROLE fsr_app NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS;
    ELSE
        IF v_role.rolsuper
            OR v_role.rolbypassrls
            OR v_role.rolcreatedb
            OR v_role.rolcreaterole
            OR v_role.rolreplication
            OR v_role.rolinherit
        THEN
            RAISE EXCEPTION
                'pre-existing role fsr_app fails least-privilege attributes (super=%, bypassrls=%, createdb=%, createrole=%, replication=%, inherit=%)',
                v_role.rolsuper,
                v_role.rolbypassrls,
                v_role.rolcreatedb,
                v_role.rolcreaterole,
                v_role.rolreplication,
                v_role.rolinherit
                USING ERRCODE = '42501';
        END IF;

        WITH RECURSIVE role_graph AS (
            SELECT m.roleid
            FROM pg_catalog.pg_auth_members m
            WHERE m.member = v_role.oid
            UNION
            SELECT m.roleid
            FROM pg_catalog.pg_auth_members m
            JOIN role_graph rg ON rg.roleid = m.member
        )
        SELECT pg_catalog.string_agg(r.rolname, ', ' ORDER BY r.rolname)
        INTO v_member_roles
        FROM role_graph rg
        JOIN pg_catalog.pg_roles r ON r.oid = rg.roleid;

        IF v_member_roles IS NOT NULL THEN
            RAISE EXCEPTION
                'pre-existing role fsr_app holds unsafe role memberships: %',
                v_member_roles
                USING ERRCODE = '42501';
        END IF;

        IF pg_catalog.has_database_privilege(v_role.oid, pg_catalog.current_database(), 'CREATE') THEN
            RAISE EXCEPTION
                'pre-existing role fsr_app must not hold CREATE privilege on database %',
                pg_catalog.current_database()
                USING ERRCODE = '42501';
        END IF;
    END IF;
END
$$;

CREATE SCHEMA fsr_core;

REVOKE ALL ON SCHEMA fsr_core FROM PUBLIC;
GRANT USAGE ON SCHEMA fsr_core TO fsr_app;

-- Safe transaction-scoped owner_scope_id parser: empty, unset, or malformed values return NULL (fail closed).
-- Must ONLY be driven by trusted server-side SET LOCAL app.owner_scope_id inside storage_pg transactions.
CREATE OR REPLACE FUNCTION fsr_core.fn_current_owner_scope_id()
RETURNS UUID
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    raw_val TEXT;
BEGIN
    raw_val := NULLIF(pg_catalog.btrim(pg_catalog.current_setting('app.owner_scope_id', true)), '');
    IF raw_val IS NULL THEN
        RETURN NULL;
    END IF;
    RETURN raw_val::uuid;
EXCEPTION
    WHEN invalid_text_representation THEN
        RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION fsr_core.fn_current_owner_scope_id() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION fsr_core.fn_current_owner_scope_id() TO fsr_app;

CREATE TABLE fsr_core.owner_scopes (
    id UUID PRIMARY KEY,
    owner_type TEXT NOT NULL CHECK (owner_type IN ('USER', 'PARTY')),
    base_currency CHAR(3) NOT NULL CHECK (base_currency = 'IDR'),
    timezone TEXT NOT NULL DEFAULT 'Asia/Jakarta',
    ledger_version BIGINT NOT NULL DEFAULT 0 CHECK (ledger_version >= 0),
    feed_sequence BIGINT NOT NULL DEFAULT 0 CHECK (feed_sequence >= 0),
    unfunded_deficit_minor BIGINT NOT NULL DEFAULT 0 CHECK (unfunded_deficit_minor <= 0),
    default_friction_pocket_id UUID NULL,
    payday_deficit_recovery_opt_in BOOLEAN NOT NULL DEFAULT FALSE,
    nw_incomplete BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
    CONSTRAINT uq_owner_scopes_currency UNIQUE (id, base_currency)
);

CREATE TABLE fsr_core.financial_accounts (
    owner_scope_id UUID NOT NULL REFERENCES fsr_core.owner_scopes(id),
    id UUID NOT NULL,
    account_class TEXT NOT NULL CHECK (account_class IN (
        'ON_BUDGET_LIQUID',
        'RESTRICTED',
        'OFF_BUDGET',
        'LIABILITY',
        'RECEIVABLE',
        'ISSUER_CREDIT'
    )),
    account_subtype TEXT NOT NULL,
    currency_code CHAR(3) NOT NULL,
    PRIMARY KEY (owner_scope_id, id),
    CONSTRAINT fk_accounts_scope_currency
        FOREIGN KEY (owner_scope_id, currency_code)
        REFERENCES fsr_core.owner_scopes(id, base_currency)
);

CREATE TABLE fsr_core.virtual_pockets (
    owner_scope_id UUID NOT NULL REFERENCES fsr_core.owner_scopes(id),
    id UUID NOT NULL,
    pocket_type TEXT NOT NULL CHECK (pocket_type IN (
        'OPERATIONAL',
        'BILLS',
        'VAULT',
        'INVESTMENT',
        'UNALLOCATED',
        'GOAL',
        'CC_PAYMENT_RESERVE',
        'OVERDRAFT_RESERVE',
        'UNCLASSIFIED_REVIEW'
    )),
    name TEXT NOT NULL,
    balance_minor BIGINT NOT NULL DEFAULT 0 CHECK (balance_minor >= 0),
    linked_liability_account_id UUID NULL,
    PRIMARY KEY (owner_scope_id, id),
    CONSTRAINT fk_pockets_linked_liability
        FOREIGN KEY (owner_scope_id, linked_liability_account_id)
        REFERENCES fsr_core.financial_accounts(owner_scope_id, id)
);

CREATE UNIQUE INDEX uq_singleton_unallocated_pocket
    ON fsr_core.virtual_pockets (owner_scope_id)
    WHERE pocket_type = 'UNALLOCATED';

ALTER TABLE fsr_core.owner_scopes
    ADD CONSTRAINT fk_owner_scopes_default_friction_pocket
    FOREIGN KEY (id, default_friction_pocket_id)
    REFERENCES fsr_core.virtual_pockets(owner_scope_id, id)
    DEFERRABLE INITIALLY DEFERRED;

CREATE TABLE fsr_core.financial_cycles (
    owner_scope_id UUID NOT NULL REFERENCES fsr_core.owner_scopes(id),
    id UUID NOT NULL,
    cycle_type TEXT NOT NULL CHECK (cycle_type IN ('ANCHOR_PAYDAY', 'FIXED_HORIZON')),
    status TEXT NOT NULL CHECK (status IN ('DRAFT', 'ACTIVE', 'OVERTIME', 'CLOSED')),
    start_date DATE NOT NULL,
    target_end_date DATE NOT NULL,
    closed_snapshot_json JSONB NULL,
    PRIMARY KEY (owner_scope_id, id),
    CONSTRAINT chk_cycle_dates CHECK (target_end_date >= start_date)
);

-- Single open cycle uniqueness covering ACTIVE, OVERTIME, or any non-DRAFT/non-CLOSED status.
CREATE UNIQUE INDEX uq_one_open_cycle_per_scope
    ON fsr_core.financial_cycles (owner_scope_id)
    WHERE status NOT IN ('DRAFT', 'CLOSED');

CREATE TABLE fsr_core.command_requests (
    owner_scope_id UUID NOT NULL REFERENCES fsr_core.owner_scopes(id),
    idempotency_key TEXT NOT NULL,
    command_id UUID NOT NULL,
    command_type TEXT NOT NULL,
    payload_sha256 TEXT NOT NULL,
    response_status INTEGER NOT NULL,
    response_body_json JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
    PRIMARY KEY (owner_scope_id, idempotency_key),
    CONSTRAINT uq_command_requests_command_id UNIQUE (owner_scope_id, command_id)
);

CREATE TABLE fsr_core.transactions (
    owner_scope_id UUID NOT NULL,
    id UUID NOT NULL,
    cycle_id UUID NOT NULL,
    command_id UUID NOT NULL,
    tx_type TEXT NOT NULL,
    idempotency_key TEXT NOT NULL,
    effective_at TIMESTAMPTZ NOT NULL,
    recorded_at TIMESTAMPTZ NOT NULL,
    committed_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
    damage_type TEXT NOT NULL,
    PRIMARY KEY (owner_scope_id, id),
    CONSTRAINT uq_transactions_idempotency UNIQUE (owner_scope_id, idempotency_key),
    CONSTRAINT fk_transactions_cycle
        FOREIGN KEY (owner_scope_id, cycle_id)
        REFERENCES fsr_core.financial_cycles(owner_scope_id, id),
    CONSTRAINT fk_transactions_command_request
        FOREIGN KEY (owner_scope_id, idempotency_key)
        REFERENCES fsr_core.command_requests(owner_scope_id, idempotency_key)
);

CREATE TABLE fsr_core.ledger_postings (
    owner_scope_id UUID NOT NULL,
    transaction_id UUID NOT NULL,
    line_no INTEGER NOT NULL CHECK (line_no > 0),
    account_ref_type TEXT NOT NULL CHECK (account_ref_type IN ('FINANCIAL_ACCOUNT', 'EXPENSE', 'INCOME', 'EQUITY')),
    account_ref_id TEXT NOT NULL,
    financial_account_id UUID NULL,
    direction TEXT NOT NULL CHECK (direction IN ('DEBIT', 'CREDIT')),
    amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
    currency_code CHAR(3) NOT NULL,
    PRIMARY KEY (owner_scope_id, transaction_id, line_no),
    CONSTRAINT fk_ledger_postings_tx
        FOREIGN KEY (owner_scope_id, transaction_id)
        REFERENCES fsr_core.transactions(owner_scope_id, id),
    CONSTRAINT fk_ledger_postings_account
        FOREIGN KEY (owner_scope_id, financial_account_id)
        REFERENCES fsr_core.financial_accounts(owner_scope_id, id),
    CONSTRAINT fk_ledger_postings_currency
        FOREIGN KEY (owner_scope_id, currency_code)
        REFERENCES fsr_core.owner_scopes(id, base_currency),
    CONSTRAINT chk_ledger_account_ref_consistency CHECK (
        (account_ref_type = 'FINANCIAL_ACCOUNT' AND financial_account_id IS NOT NULL AND account_ref_id = financial_account_id::text)
        OR (account_ref_type <> 'FINANCIAL_ACCOUNT' AND financial_account_id IS NULL)
    )
);

CREATE TABLE fsr_core.pocket_postings (
    owner_scope_id UUID NOT NULL,
    transaction_id UUID NOT NULL,
    line_no INTEGER NOT NULL CHECK (line_no > 0),
    target_type TEXT NOT NULL CHECK (target_type IN ('VIRTUAL_POCKET', 'UNFUNDED_DEFICIT')),
    pocket_id UUID NULL,
    delta_minor BIGINT NOT NULL CHECK (delta_minor <> 0),
    PRIMARY KEY (owner_scope_id, transaction_id, line_no),
    CONSTRAINT fk_pocket_postings_tx
        FOREIGN KEY (owner_scope_id, transaction_id)
        REFERENCES fsr_core.transactions(owner_scope_id, id),
    CONSTRAINT fk_pocket_postings_pocket
        FOREIGN KEY (owner_scope_id, pocket_id)
        REFERENCES fsr_core.virtual_pockets(owner_scope_id, id),
    CONSTRAINT chk_pocket_target_consistency CHECK (
        (target_type = 'VIRTUAL_POCKET' AND pocket_id IS NOT NULL)
        OR (target_type = 'UNFUNDED_DEFICIT' AND pocket_id IS NULL)
    )
);

CREATE TABLE fsr_core.asset_holdings (
    owner_scope_id UUID NOT NULL,
    id UUID NOT NULL,
    linked_account_id UUID NOT NULL,
    asset_type TEXT NOT NULL CHECK (asset_type IN ('GOLD', 'STOCK', 'MUTUAL_FUND', 'DEPOSITO', 'PROPERTY', 'VEHICLE', 'FX')),
    quantity NUMERIC(20, 8) NOT NULL CHECK (quantity > 0),
    acquisition_cost_minor BIGINT NULL CHECK (acquisition_cost_minor IS NULL OR acquisition_cost_minor >= 0),
    acquired_at TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (owner_scope_id, id),
    CONSTRAINT uq_asset_holdings_account UNIQUE (owner_scope_id, linked_account_id),
    CONSTRAINT fk_asset_holdings_account
        FOREIGN KEY (owner_scope_id, linked_account_id)
        REFERENCES fsr_core.financial_accounts(owner_scope_id, id)
);

CREATE TABLE fsr_core.asset_valuations (
    owner_scope_id UUID NOT NULL,
    id UUID NOT NULL,
    asset_holding_id UUID NOT NULL,
    valuation_minor BIGINT NULL CHECK (valuation_minor IS NULL OR valuation_minor >= 0),
    is_unknown BOOLEAN NOT NULL DEFAULT FALSE,
    valued_at TIMESTAMPTZ NOT NULL,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
    PRIMARY KEY (owner_scope_id, id),
    CONSTRAINT fk_asset_valuations_holding
        FOREIGN KEY (owner_scope_id, asset_holding_id)
        REFERENCES fsr_core.asset_holdings(owner_scope_id, id),
    CONSTRAINT chk_asset_valuation_unknown CHECK (
        (is_unknown AND valuation_minor IS NULL)
        OR (NOT is_unknown AND valuation_minor IS NOT NULL)
    )
);

CREATE TABLE fsr_core.reconciliation_reclassifications (
    owner_scope_id UUID NOT NULL,
    id UUID NOT NULL,
    source_transaction_id UUID NOT NULL,
    reclassification_kind TEXT NOT NULL,
    amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
    PRIMARY KEY (owner_scope_id, id),
    CONSTRAINT fk_reclass_tx
        FOREIGN KEY (owner_scope_id, source_transaction_id)
        REFERENCES fsr_core.transactions(owner_scope_id, id)
);

CREATE TABLE fsr_core.reward_events (
    owner_scope_id UUID NOT NULL,
    id UUID NOT NULL,
    cycle_id UUID NOT NULL,
    event_key TEXT NOT NULL,
    category TEXT NOT NULL,
    xp_delta BIGINT NOT NULL CHECK (xp_delta <> 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
    PRIMARY KEY (owner_scope_id, id),
    CONSTRAINT uq_reward_events_key UNIQUE (owner_scope_id, event_key),
    CONSTRAINT fk_reward_events_cycle
        FOREIGN KEY (owner_scope_id, cycle_id)
        REFERENCES fsr_core.financial_cycles(owner_scope_id, id)
);

CREATE TABLE fsr_core.security_audit_log (
    owner_scope_id UUID NOT NULL REFERENCES fsr_core.owner_scopes(id),
    id UUID NOT NULL,
    event_type TEXT NOT NULL,
    detail_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
    PRIMARY KEY (owner_scope_id, id)
);

-- Defense-in-depth triggers: append-only, closed-cycle immutability, and deferred journal balance check.
CREATE OR REPLACE FUNCTION fsr_core.fn_reject_append_only_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION 'append-only table %.% cannot be modified via %', TG_TABLE_SCHEMA, TG_TABLE_NAME, TG_OP
        USING ERRCODE = '42501';
END;
$$;

CREATE OR REPLACE FUNCTION fsr_core.fn_guard_closed_cycle_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.status = 'CLOSED' THEN
        RAISE EXCEPTION 'closed cycle % is immutable', OLD.id
            USING ERRCODE = 'P0001', DETAIL = 'CYCLE_CLOSED';
    END IF;
    IF TG_OP = 'UPDATE' AND OLD.status = 'DRAFT' AND NEW.status = 'CLOSED' THEN
        RAISE EXCEPTION 'draft cycle % cannot transition directly to CLOSED', OLD.id
            USING ERRCODE = 'P0001', DETAIL = 'CYCLE_DRAFT_NOT_OPEN';
    END IF;
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION fsr_core.fn_guard_closed_cycle_tx_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    cyc_status TEXT;
    target_cycle_id UUID;
BEGIN
    IF TG_TABLE_NAME = 'transactions' THEN
        target_cycle_id := NEW.cycle_id;
    ELSE
        SELECT t.cycle_id INTO target_cycle_id
        FROM fsr_core.transactions t
        WHERE t.owner_scope_id = NEW.owner_scope_id
          AND t.id = NEW.transaction_id;
    END IF;

    SELECT c.status INTO cyc_status
    FROM fsr_core.financial_cycles c
    WHERE c.owner_scope_id = NEW.owner_scope_id
      AND c.id = target_cycle_id;

    IF cyc_status = 'CLOSED' THEN
        RAISE EXCEPTION 'closed cycle % cannot accept postings', target_cycle_id
            USING ERRCODE = 'P0001', DETAIL = 'CYCLE_CLOSED';
    ELSIF cyc_status = 'DRAFT' THEN
        RAISE EXCEPTION 'draft cycle % cannot accept financial postings', target_cycle_id
            USING ERRCODE = 'P0001', DETAIL = 'CYCLE_DRAFT_NOT_OPEN';
    ELSIF cyc_status IS NULL OR cyc_status NOT IN ('ACTIVE', 'OVERTIME') THEN
        RAISE EXCEPTION 'cycle % is not open for postings (status=%)', target_cycle_id, cyc_status
            USING ERRCODE = 'P0001', DETAIL = 'CYCLE_NOT_OPEN';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION fsr_core.fn_guard_default_friction_pocket()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    p_type TEXT;
BEGIN
    IF NEW.default_friction_pocket_id IS NOT NULL THEN
        SELECT pocket_type INTO p_type
        FROM fsr_core.virtual_pockets
        WHERE owner_scope_id = NEW.id
          AND id = NEW.default_friction_pocket_id;
        IF p_type IN ('VAULT', 'BILLS') THEN
            RAISE EXCEPTION 'protected pocket cannot be default_friction_pocket_id'
                USING ERRCODE = 'P0001', DETAIL = 'PROTECTED_FRICTION_POCKET';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION fsr_core.fn_verify_balanced_transaction_deferred()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    target_tx_id UUID;
    dr_sum NUMERIC;
    cr_sum NUMERIC;
BEGIN
    IF TG_TABLE_NAME = 'transactions' THEN
        target_tx_id := NEW.id;
    ELSE
        target_tx_id := NEW.transaction_id;
    END IF;

    SELECT
        COALESCE(SUM(CASE WHEN direction = 'DEBIT' THEN amount_minor ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN direction = 'CREDIT' THEN amount_minor ELSE 0 END), 0)
    INTO dr_sum, cr_sum
    FROM fsr_core.ledger_postings
    WHERE owner_scope_id = NEW.owner_scope_id
      AND transaction_id = target_tx_id;

    IF dr_sum <= 0 OR dr_sum <> cr_sum THEN
        RAISE EXCEPTION 'unbalanced ledger transaction % (dr=%, cr=%)', target_tx_id, dr_sum, cr_sum
            USING ERRCODE = 'P0001', DETAIL = 'UNBALANCED_JOURNAL';
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_closed_cycle_immutable
    BEFORE UPDATE OR DELETE ON fsr_core.financial_cycles
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_guard_closed_cycle_mutation();

CREATE TRIGGER trg_transactions_no_closed_insert
    BEFORE INSERT ON fsr_core.transactions
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_guard_closed_cycle_tx_insert();

CREATE TRIGGER trg_ledger_postings_no_closed_insert
    BEFORE INSERT ON fsr_core.ledger_postings
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_guard_closed_cycle_tx_insert();

CREATE TRIGGER trg_pocket_postings_no_closed_insert
    BEFORE INSERT ON fsr_core.pocket_postings
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_guard_closed_cycle_tx_insert();

CREATE CONSTRAINT TRIGGER trg_owner_scopes_friction_guard
    AFTER INSERT OR UPDATE OF default_friction_pocket_id ON fsr_core.owner_scopes
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_guard_default_friction_pocket();

CREATE CONSTRAINT TRIGGER trg_tx_balanced_journal
    AFTER INSERT ON fsr_core.transactions
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_verify_balanced_transaction_deferred();

CREATE CONSTRAINT TRIGGER trg_ledger_postings_balanced_journal
    AFTER INSERT ON fsr_core.ledger_postings
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_verify_balanced_transaction_deferred();

-- Append-only BEFORE UPDATE OR DELETE triggers on all immutable tables
CREATE TRIGGER trg_command_requests_append_only
    BEFORE UPDATE OR DELETE ON fsr_core.command_requests
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_reject_append_only_mutation();

CREATE TRIGGER trg_transactions_append_only
    BEFORE UPDATE OR DELETE ON fsr_core.transactions
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_reject_append_only_mutation();

CREATE TRIGGER trg_ledger_postings_append_only
    BEFORE UPDATE OR DELETE ON fsr_core.ledger_postings
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_reject_append_only_mutation();

CREATE TRIGGER trg_pocket_postings_append_only
    BEFORE UPDATE OR DELETE ON fsr_core.pocket_postings
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_reject_append_only_mutation();

CREATE TRIGGER trg_asset_holdings_append_only
    BEFORE UPDATE OR DELETE ON fsr_core.asset_holdings
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_reject_append_only_mutation();

CREATE TRIGGER trg_asset_valuations_append_only
    BEFORE UPDATE OR DELETE ON fsr_core.asset_valuations
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_reject_append_only_mutation();

CREATE TRIGGER trg_reconciliation_reclassifications_append_only
    BEFORE UPDATE OR DELETE ON fsr_core.reconciliation_reclassifications
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_reject_append_only_mutation();

CREATE TRIGGER trg_reward_events_append_only
    BEFORE UPDATE OR DELETE ON fsr_core.reward_events
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_reject_append_only_mutation();

CREATE TRIGGER trg_security_audit_log_append_only
    BEFORE UPDATE OR DELETE ON fsr_core.security_audit_log
    FOR EACH ROW EXECUTE FUNCTION fsr_core.fn_reject_append_only_mutation();

-- Strict FORCE ROW LEVEL SECURITY on all 13 tenant-scoped tables
ALTER TABLE fsr_core.owner_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.owner_scopes FORCE ROW LEVEL SECURITY;
CREATE POLICY p_owner_scopes_isolation ON fsr_core.owner_scopes
    USING (id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.financial_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.financial_accounts FORCE ROW LEVEL SECURITY;
CREATE POLICY p_financial_accounts_isolation ON fsr_core.financial_accounts
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.virtual_pockets ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.virtual_pockets FORCE ROW LEVEL SECURITY;
CREATE POLICY p_virtual_pockets_isolation ON fsr_core.virtual_pockets
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.financial_cycles ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.financial_cycles FORCE ROW LEVEL SECURITY;
CREATE POLICY p_financial_cycles_isolation ON fsr_core.financial_cycles
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.command_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.command_requests FORCE ROW LEVEL SECURITY;
CREATE POLICY p_command_requests_isolation ON fsr_core.command_requests
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.transactions FORCE ROW LEVEL SECURITY;
CREATE POLICY p_transactions_isolation ON fsr_core.transactions
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.ledger_postings ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.ledger_postings FORCE ROW LEVEL SECURITY;
CREATE POLICY p_ledger_postings_isolation ON fsr_core.ledger_postings
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.pocket_postings ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.pocket_postings FORCE ROW LEVEL SECURITY;
CREATE POLICY p_pocket_postings_isolation ON fsr_core.pocket_postings
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.asset_holdings ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.asset_holdings FORCE ROW LEVEL SECURITY;
CREATE POLICY p_asset_holdings_isolation ON fsr_core.asset_holdings
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.asset_valuations ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.asset_valuations FORCE ROW LEVEL SECURITY;
CREATE POLICY p_asset_valuations_isolation ON fsr_core.asset_valuations
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.reconciliation_reclassifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.reconciliation_reclassifications FORCE ROW LEVEL SECURITY;
CREATE POLICY p_reconciliation_reclassifications_isolation ON fsr_core.reconciliation_reclassifications
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.reward_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.reward_events FORCE ROW LEVEL SECURITY;
CREATE POLICY p_reward_events_isolation ON fsr_core.reward_events
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

ALTER TABLE fsr_core.security_audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE fsr_core.security_audit_log FORCE ROW LEVEL SECURITY;
CREATE POLICY p_security_audit_log_isolation ON fsr_core.security_audit_log
    USING (owner_scope_id = fsr_core.fn_current_owner_scope_id())
    WITH CHECK (owner_scope_id = fsr_core.fn_current_owner_scope_id());

-- Least-privilege non-superuser role grants & explicit REVOKE UPDATE, DELETE on append-only tables
REVOKE ALL ON ALL TABLES IN SCHEMA fsr_core FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA fsr_core FROM fsr_app;

GRANT SELECT, INSERT ON
    fsr_core.owner_scopes,
    fsr_core.financial_accounts,
    fsr_core.virtual_pockets,
    fsr_core.financial_cycles,
    fsr_core.command_requests,
    fsr_core.transactions,
    fsr_core.ledger_postings,
    fsr_core.pocket_postings,
    fsr_core.asset_holdings,
    fsr_core.asset_valuations,
    fsr_core.reconciliation_reclassifications,
    fsr_core.reward_events,
    fsr_core.security_audit_log
TO fsr_app;

GRANT UPDATE (
    ledger_version,
    feed_sequence,
    unfunded_deficit_minor,
    default_friction_pocket_id,
    payday_deficit_recovery_opt_in,
    nw_incomplete
) ON fsr_core.owner_scopes TO fsr_app;

GRANT UPDATE (balance_minor) ON fsr_core.virtual_pockets TO fsr_app;
GRANT UPDATE (status, closed_snapshot_json) ON fsr_core.financial_cycles TO fsr_app;

REVOKE UPDATE, DELETE ON
    fsr_core.command_requests,
    fsr_core.transactions,
    fsr_core.ledger_postings,
    fsr_core.pocket_postings,
    fsr_core.asset_holdings,
    fsr_core.asset_valuations,
    fsr_core.reconciliation_reclassifications,
    fsr_core.reward_events,
    fsr_core.security_audit_log
FROM fsr_app;
