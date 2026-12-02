PRAGMA foreign_keys=ON;
CREATE TABLE IF NOT EXISTS owner_scopes (
 id TEXT PRIMARY KEY, owner_type TEXT NOT NULL CHECK(owner_type IN ('USER','PARTY')),
 base_currency TEXT NOT NULL CHECK(length(base_currency)=3), default_friction_pocket_id TEXT,
 payday_deficit_recovery_opt_in INTEGER NOT NULL DEFAULT 0 CHECK(payday_deficit_recovery_opt_in IN (0,1))
) STRICT;
CREATE TABLE IF NOT EXISTS financial_accounts (
 owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id), id TEXT NOT NULL,
 account_class TEXT NOT NULL CHECK(account_class IN ('ON_BUDGET_LIQUID','OFF_BUDGET','LIABILITY')),
 account_subtype TEXT NOT NULL, currency_code TEXT NOT NULL,
 PRIMARY KEY(owner_scope_id,id)
) STRICT;
CREATE TABLE IF NOT EXISTS virtual_pockets (
 owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id), id TEXT NOT NULL,
 pocket_type TEXT NOT NULL CHECK(pocket_type IN ('OPERATIONAL','BILLS','VAULT','INVESTMENT','UNALLOCATED','CC_PAYMENT_RESERVE')),
 PRIMARY KEY(owner_scope_id,id)
) STRICT;
CREATE UNIQUE INDEX IF NOT EXISTS singleton_pockets ON virtual_pockets(owner_scope_id,pocket_type) WHERE pocket_type IN ('UNALLOCATED','CC_PAYMENT_RESERVE');
CREATE TABLE IF NOT EXISTS financial_cycles (
 owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id), id TEXT NOT NULL,
 cycle_type TEXT NOT NULL CHECK(cycle_type IN ('ANCHOR_PAYDAY','FIXED_HORIZON')),
 status TEXT NOT NULL CHECK(status IN ('ACTIVE','OVERTIME','CLOSED')),
 start_date TEXT NOT NULL, target_end_date TEXT NOT NULL, closed_snapshot_json TEXT,
 PRIMARY KEY(owner_scope_id,id)
) STRICT;
CREATE UNIQUE INDEX IF NOT EXISTS active_cycle ON financial_cycles(owner_scope_id) WHERE status IN ('ACTIVE','OVERTIME');
CREATE TABLE IF NOT EXISTS transactions (
 owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id), id TEXT NOT NULL, cycle_id TEXT NOT NULL,
 tx_type TEXT NOT NULL, idempotency_key TEXT NOT NULL, request_json TEXT NOT NULL,
 effective_at TEXT NOT NULL, recorded_at TEXT NOT NULL, damage_type TEXT NOT NULL,
 PRIMARY KEY(owner_scope_id,id), UNIQUE(owner_scope_id,idempotency_key),
 FOREIGN KEY(owner_scope_id,cycle_id) REFERENCES financial_cycles(owner_scope_id,id)
) STRICT;
CREATE TABLE IF NOT EXISTS ledger_postings (
 owner_scope_id TEXT NOT NULL, transaction_id TEXT NOT NULL, line INTEGER NOT NULL,
 account_ref_type TEXT NOT NULL CHECK(account_ref_type IN ('FINANCIAL_ACCOUNT','EXPENSE','INCOME','EQUITY')),
 account_ref_id TEXT NOT NULL, direction TEXT NOT NULL CHECK(direction IN ('DEBIT','CREDIT')),
 amount_minor INTEGER NOT NULL CHECK(amount_minor>0), currency_code TEXT NOT NULL,
 PRIMARY KEY(owner_scope_id,transaction_id,line),
 FOREIGN KEY(owner_scope_id,transaction_id) REFERENCES transactions(owner_scope_id,id)
) STRICT;
CREATE TABLE IF NOT EXISTS pocket_postings (
 owner_scope_id TEXT NOT NULL, transaction_id TEXT NOT NULL, line INTEGER NOT NULL,
 target_id TEXT NOT NULL, delta_minor INTEGER NOT NULL CHECK(delta_minor<>0),
 PRIMARY KEY(owner_scope_id,transaction_id,line),
 FOREIGN KEY(owner_scope_id,transaction_id) REFERENCES transactions(owner_scope_id,id)
) STRICT;
CREATE TABLE IF NOT EXISTS recovery_events (
 owner_scope_id TEXT NOT NULL, trigger_tx_id TEXT NOT NULL, subtype TEXT NOT NULL CHECK(subtype IN ('OPERATIONAL_HP_DEPLETED','LIQUIDITY_ALLOCATION_DEFICIT')),
 amount_minor INTEGER NOT NULL CHECK(amount_minor>0), status TEXT NOT NULL DEFAULT 'OPEN' CHECK(status IN ('OPEN','RESOLVED')),
 PRIMARY KEY(owner_scope_id,trigger_tx_id,subtype),
 FOREIGN KEY(owner_scope_id,trigger_tx_id) REFERENCES transactions(owner_scope_id,id)
) STRICT;
CREATE TRIGGER IF NOT EXISTS closed_cycle_immutable BEFORE UPDATE ON financial_cycles WHEN OLD.status='CLOSED' BEGIN SELECT RAISE(ABORT,'closed cycle immutable'); END;
CREATE TRIGGER IF NOT EXISTS closed_cycle_no_delete BEFORE DELETE ON financial_cycles WHEN OLD.status='CLOSED' BEGIN SELECT RAISE(ABORT,'closed cycle immutable'); END;
CREATE TRIGGER IF NOT EXISTS no_closed_post BEFORE INSERT ON transactions WHEN (SELECT status FROM financial_cycles WHERE owner_scope_id=NEW.owner_scope_id AND id=NEW.cycle_id)='CLOSED' BEGIN SELECT RAISE(ABORT,'closed cycle'); END;
CREATE TRIGGER IF NOT EXISTS transactions_no_UPDATE BEFORE UPDATE ON transactions BEGIN SELECT RAISE(ABORT,'append-only'); END;
CREATE TRIGGER IF NOT EXISTS transactions_no_DELETE BEFORE DELETE ON transactions BEGIN SELECT RAISE(ABORT,'append-only'); END;
CREATE TRIGGER IF NOT EXISTS ledger_postings_no_UPDATE BEFORE UPDATE ON ledger_postings BEGIN SELECT RAISE(ABORT,'append-only'); END;
CREATE TRIGGER IF NOT EXISTS ledger_postings_no_DELETE BEFORE DELETE ON ledger_postings BEGIN SELECT RAISE(ABORT,'append-only'); END;
CREATE TRIGGER IF NOT EXISTS pocket_postings_no_UPDATE BEFORE UPDATE ON pocket_postings BEGIN SELECT RAISE(ABORT,'append-only'); END;
CREATE TRIGGER IF NOT EXISTS pocket_postings_no_DELETE BEFORE DELETE ON pocket_postings BEGIN SELECT RAISE(ABORT,'append-only'); END;

-- Defense in depth for scoped references and immutable closed journals.
CREATE TRIGGER IF NOT EXISTS ledger_scope_guard BEFORE INSERT ON ledger_postings
WHEN NOT EXISTS (SELECT 1 FROM owner_scopes WHERE id=NEW.owner_scope_id AND base_currency=NEW.currency_code)
 OR (NEW.account_ref_type='FINANCIAL_ACCOUNT' AND NOT EXISTS (
 SELECT 1 FROM financial_accounts WHERE owner_scope_id=NEW.owner_scope_id AND id=NEW.account_ref_id AND currency_code=NEW.currency_code))
BEGIN SELECT RAISE(ABORT,'invalid ledger scope or currency'); END;
CREATE TRIGGER IF NOT EXISTS pocket_scope_guard BEFORE INSERT ON pocket_postings
WHEN NEW.target_id<>'@UNFUNDED_DEFICIT' AND NOT EXISTS (
 SELECT 1 FROM virtual_pockets WHERE owner_scope_id=NEW.owner_scope_id AND id=NEW.target_id)
BEGIN SELECT RAISE(ABORT,'invalid pocket scope'); END;
CREATE TRIGGER IF NOT EXISTS closed_ledger_insert_guard BEFORE INSERT ON ledger_postings
WHEN EXISTS (SELECT 1 FROM transactions t JOIN financial_cycles c ON c.owner_scope_id=t.owner_scope_id AND c.id=t.cycle_id
 WHERE t.owner_scope_id=NEW.owner_scope_id AND t.id=NEW.transaction_id AND c.status='CLOSED')
BEGIN SELECT RAISE(ABORT,'closed cycle'); END;
CREATE TRIGGER IF NOT EXISTS closed_pocket_insert_guard BEFORE INSERT ON pocket_postings
WHEN EXISTS (SELECT 1 FROM transactions t JOIN financial_cycles c ON c.owner_scope_id=t.owner_scope_id AND c.id=t.cycle_id
 WHERE t.owner_scope_id=NEW.owner_scope_id AND t.id=NEW.transaction_id AND c.status='CLOSED')
BEGIN SELECT RAISE(ABORT,'closed cycle'); END;

-- Receivable metadata is immutable; outstanding principal is a ledger projection.
CREATE TABLE IF NOT EXISTS receivables (
 owner_scope_id TEXT NOT NULL REFERENCES owner_scopes(id), id TEXT NOT NULL,
 linked_account_id TEXT NOT NULL, source_pocket_id TEXT NOT NULL,
 principal_minor INTEGER NOT NULL CHECK(principal_minor>0),
 PRIMARY KEY(owner_scope_id,id), UNIQUE(owner_scope_id,linked_account_id),
 FOREIGN KEY(owner_scope_id,linked_account_id) REFERENCES financial_accounts(owner_scope_id,id),
 FOREIGN KEY(owner_scope_id,source_pocket_id) REFERENCES virtual_pockets(owner_scope_id,id)
) STRICT;
CREATE TRIGGER IF NOT EXISTS receivables_no_UPDATE BEFORE UPDATE ON receivables BEGIN SELECT RAISE(ABORT,'append-only'); END;
CREATE TRIGGER IF NOT EXISTS receivables_no_DELETE BEFORE DELETE ON receivables BEGIN SELECT RAISE(ABORT,'append-only'); END;

CREATE TABLE IF NOT EXISTS asset_holdings (
 owner_scope_id TEXT NOT NULL, id TEXT NOT NULL, linked_account_id TEXT NOT NULL,
 asset_type TEXT NOT NULL CHECK(asset_type IN ('GOLD','STOCK','MUTUAL_FUND','DEPOSITO','PROPERTY','VEHICLE','FX')),
 quantity TEXT NOT NULL, acquired_at TEXT NOT NULL,
 PRIMARY KEY(owner_scope_id,id), UNIQUE(owner_scope_id,linked_account_id),
 FOREIGN KEY(owner_scope_id,linked_account_id) REFERENCES financial_accounts(owner_scope_id,id)
) STRICT;
CREATE TRIGGER IF NOT EXISTS asset_holdings_no_UPDATE BEFORE UPDATE ON asset_holdings BEGIN SELECT RAISE(ABORT,'append-only'); END;
CREATE TRIGGER IF NOT EXISTS asset_holdings_no_DELETE BEFORE DELETE ON asset_holdings BEGIN SELECT RAISE(ABORT,'append-only'); END;
