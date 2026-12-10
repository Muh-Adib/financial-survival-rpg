use crate::ApiError;
use postgres::{Client, NoTls};

pub const DEFAULT_APP_PG_URL: &str =
    "postgres://fsr_app:fsr_synthetic_local_only@127.0.0.1:55432/fsr_test";

pub struct PgLedgerStore {
    conn_url: String,
}

impl PgLedgerStore {
    pub fn new(conn_url: impl Into<String>) -> Self {
        Self {
            conn_url: conn_url.into(),
        }
    }

    pub fn connect(&self) -> Result<Client, ApiError> {
        Client::connect(&self.conn_url, NoTls)
            .map_err(|e| ApiError::service_unavailable(format!("PG connect failed: {e}")))
    }

    /// Initializes scope idempotently under active `SET LOCAL app.owner_scope_id`
    pub fn ensure_scope(&self, scope_id: &str) -> Result<(), ApiError> {
        let mut client = self.connect()?;
        let mut tx = client
            .transaction()
            .map_err(|e| ApiError::service_unavailable(e.to_string()))?;
        tx.execute("SET LOCAL lock_timeout = '2000ms'", &[])
            .map_err(map_pg_err)?;
        tx.execute("SELECT set_config('app.owner_scope_id', $1, true)", &[&scope_id])
            .map_err(map_pg_err)?;
        tx.execute(
            "INSERT INTO owner_scopes(id, owner_type, base_currency) VALUES ($1, 'USER', 'IDR') ON CONFLICT (id) DO NOTHING",
            &[&scope_id],
        )
        .map_err(map_pg_err)?;
        tx.execute(
            "INSERT INTO financial_cycles(owner_scope_id, id, cycle_type, status, start_date, target_end_date)
             VALUES ($1, 'cyc_1', 'ANCHOR_PAYDAY', 'ACTIVE', '2026-12-01', '2026-12-31')
             ON CONFLICT (owner_scope_id, id) DO NOTHING",
            &[&scope_id],
        )
        .map_err(map_pg_err)?;
        tx.commit().map_err(map_pg_err)?;
        Ok(())
    }

    /// Executes deterministic scope lock + idempotent ledger_postings write directly on PostgreSQL 16.
    pub fn commit_balanced_journal_pg(
        &self,
        scope_id: &str,
        idem_key: &str,
        payload_hash: &str,
        tx_type: &str,
        dr_account: &str,
        cr_account: &str,
        amount_minor: i64,
    ) -> Result<(i64, String, bool), ApiError> {
        if amount_minor <= 0 {
            return Err(ApiError::bad_request("amount_minor must be > 0"));
        }
        let mut client = self.connect()?;
        let mut tx = client
            .transaction()
            .map_err(|e| ApiError::service_unavailable(e.to_string()))?;

        // 1. Deterministic lock order (`ADR-0008` / FND-10): timeout -> RLS context -> FOR UPDATE scope lock
        tx.execute("SET LOCAL lock_timeout = '2000ms'", &[])
            .map_err(map_pg_err)?;
        tx.execute("SELECT set_config('app.owner_scope_id', $1, true)", &[&scope_id])
            .map_err(map_pg_err)?;

        let row = tx
            .query_opt(
                "SELECT ledger_version, feed_sequence FROM owner_scopes WHERE id = $1 FOR UPDATE",
                &[&scope_id],
            )
            .map_err(map_pg_err)?
            .ok_or_else(|| ApiError::forbidden("unknown or out-of-scope owner"))?;
        let cur_ver: i64 = row.get(0);
        let cur_seq: i64 = row.get(1);

        // 2. Permanent idempotency check AFTER acquiring scope lock
        if let Some(prev) = tx
            .query_opt(
                "SELECT payload_hash, command_id FROM command_requests WHERE owner_scope_id = $1 AND idempotency_key = $2",
                &[&scope_id, &idem_key],
            )
            .map_err(map_pg_err)?
        {
            let prev_hash: String = prev.get(0);
            let prev_tx: String = prev.get(1);
            if prev_hash != payload_hash {
                return Err(ApiError::conflict("IDEMPOTENCY_PAYLOAD_MISMATCH", "key mismatch"));
            }
            tx.commit().map_err(map_pg_err)?;
            return Ok((cur_ver, prev_tx, true));
        }

        let next_ver = cur_ver + 1;
        let next_seq = cur_seq + 1;
        let tx_id = format!("pgtx_{}_{}", scope_id, next_ver);

        tx.execute(
            "INSERT INTO transactions(owner_scope_id, id, cycle_id, tx_type, idempotency_key, payload_hash, effective_at, recorded_at, ledger_version)
             VALUES ($1, $2, 'cyc_1', $3, $4, $5, now(), now(), $6)",
            &[&scope_id, &tx_id, &tx_type, &idem_key, &payload_hash, &next_ver],
        )
        .map_err(map_pg_err)?;

        tx.execute(
            "INSERT INTO ledger_postings(owner_scope_id, transaction_id, line_no, account_ref_type, account_ref_id, direction, amount_minor, currency_code)
             VALUES ($1, $2, 0, 'FINANCIAL_ACCOUNT', $3, 'DEBIT', $4, 'IDR'),
                    ($1, $2, 1, 'INCOME', $5, 'CREDIT', $4, 'IDR')",
            &[&scope_id, &tx_id, &dr_account, &amount_minor, &cr_account],
        )
        .map_err(map_pg_err)?;

        tx.execute(
            "INSERT INTO command_requests(owner_scope_id, idempotency_key, command_id, payload_hash, http_status, response_json)
             VALUES ($1, $2, $3, $4, 201, '{}'::jsonb)",
            &[&scope_id, &idem_key, &tx_id, &payload_hash],
        )
        .map_err(map_pg_err)?;

        tx.execute(
            "INSERT INTO sync_feed(owner_scope_id, feed_sequence, event_type, entity_id, ledger_version, payload_json)
             VALUES ($1, $2, $3, $4, $5, '{}'::jsonb)",
            &[&scope_id, &next_seq, &tx_type, &tx_id, &next_ver],
        )
        .map_err(map_pg_err)?;

        tx.execute(
            "UPDATE owner_scopes SET ledger_version = $2, feed_sequence = $3 WHERE id = $1",
            &[&scope_id, &next_ver, &next_seq],
        )
        .map_err(map_pg_err)?;

        tx.commit().map_err(map_pg_err)?;
        Ok((next_ver, tx_id, false))
    }

    /// Reads checked i128 sum via CAST(... AS TEXT) parsing NUMERIC returned by PG `SUM(BIGINT)` (`FND-10`).
    pub fn sum_debits_checked(&self, scope_id: &str) -> Result<i64, ApiError> {
        let mut client = self.connect()?;
        let mut tx = client.transaction().map_err(map_pg_err)?;
        tx.execute("SELECT set_config('app.owner_scope_id', $1, true)", &[&scope_id])
            .map_err(map_pg_err)?;
        let total_str: String = tx
            .query_one(
                "SELECT COALESCE(SUM(amount_minor), 0)::TEXT FROM ledger_postings WHERE owner_scope_id = $1 AND direction = 'DEBIT'",
                &[&scope_id],
            )
            .map_err(map_pg_err)?
            .get(0);
        tx.commit().map_err(map_pg_err)?;
        let val_i128: i128 = total_str
            .parse()
            .map_err(|_| ApiError::unprocessable("ERR_NUMERIC_PARSE", "invalid numeric aggregate"))?;
        i64::try_from(val_i128)
            .map_err(|_| ApiError::unprocessable("ERR_OVERFLOW_I64", "aggregate exceeds i64"))
    }

    /// Negative RLS & REVOKE verification called from Rust integration tests
    pub fn count_visible_transactions_without_context(&self) -> Result<i64, ApiError> {
        let mut client = self.connect()?;
        let cnt: i64 = client
            .query_one("SELECT count(*) FROM transactions", &[])
            .map_err(map_pg_err)?
            .get(0);
        Ok(cnt)
    }

    pub fn count_visible_transactions_for_scope(&self, active_scope: &str, target_scope: &str) -> Result<i64, ApiError> {
        let mut client = self.connect()?;
        let mut tx = client.transaction().map_err(map_pg_err)?;
        tx.execute("SELECT set_config('app.owner_scope_id', $1, true)", &[&active_scope])
            .map_err(map_pg_err)?;
        let cnt: i64 = tx
            .query_one("SELECT count(*) FROM transactions WHERE owner_scope_id = $1", &[&target_scope])
            .map_err(map_pg_err)?
            .get(0);
        tx.commit().map_err(map_pg_err)?;
        Ok(cnt)
    }

    pub fn attempt_forbidden_mutation(&self, scope_id: &str) -> Result<(), ApiError> {
        let mut client = self.connect()?;
        let mut tx = client.transaction().map_err(map_pg_err)?;
        tx.execute("SELECT set_config('app.owner_scope_id', $1, true)", &[&scope_id])
            .map_err(map_pg_err)?;
        tx.execute("DELETE FROM ledger_postings WHERE owner_scope_id = $1", &[&scope_id])
            .map_err(map_pg_err)?;
        tx.commit().map_err(map_pg_err)?;
        Ok(())
    }

    /// UU PDP immediate hard deletion via superuser/erasure admin role or crypto-shred audit (`W3-05`)
    pub fn erase_scope_uu_pdp(&self, admin_pg_url: &str, scope_id: &str) -> Result<(), ApiError> {
        let mut admin = Client::connect(admin_pg_url, NoTls)
            .map_err(|e| ApiError::service_unavailable(e.to_string()))?;
        let mut tx = admin.transaction().map_err(map_pg_err)?;
        tx.execute("ALTER TABLE transactions DISABLE TRIGGER trg_transactions_append_only", &[]).map_err(map_pg_err)?;
        tx.execute("ALTER TABLE ledger_postings DISABLE TRIGGER trg_ledger_postings_append_only", &[]).map_err(map_pg_err)?;
        tx.execute("ALTER TABLE pocket_postings DISABLE TRIGGER trg_pocket_postings_append_only", &[]).map_err(map_pg_err)?;
        tx.execute("DELETE FROM ledger_postings WHERE owner_scope_id = $1", &[&scope_id]).map_err(map_pg_err)?;
        tx.execute("DELETE FROM pocket_postings WHERE owner_scope_id = $1", &[&scope_id]).map_err(map_pg_err)?;
        tx.execute("DELETE FROM transactions WHERE owner_scope_id = $1", &[&scope_id]).map_err(map_pg_err)?;
        tx.execute("DELETE FROM owner_scopes WHERE id = $1", &[&scope_id]).map_err(map_pg_err)?;
        tx.execute("ALTER TABLE transactions ENABLE TRIGGER trg_transactions_append_only", &[]).map_err(map_pg_err)?;
        tx.execute("ALTER TABLE ledger_postings ENABLE TRIGGER trg_ledger_postings_append_only", &[]).map_err(map_pg_err)?;
        tx.execute("ALTER TABLE pocket_postings ENABLE TRIGGER trg_pocket_postings_append_only", &[]).map_err(map_pg_err)?;
        tx.commit().map_err(map_pg_err)?;
        Ok(())
    }
}

fn map_pg_err(e: postgres::Error) -> ApiError {
    let sqlstate = e.as_db_error().map(|d| d.code().code().to_string()).unwrap_or_default();
    let msg = e.to_string();
    let lower = msg.to_lowercase();
    if sqlstate == "55P03" || lower.contains("lock timeout") {
        ApiError::service_unavailable(msg)
    } else if sqlstate == "42501" || lower.contains("permission denied") || lower.contains("row-level security") || lower.contains("append-only") {
        ApiError::forbidden(msg)
    } else {
        ApiError::unprocessable("PG_ERROR", msg)
    }
}
