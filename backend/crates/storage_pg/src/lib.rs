//! PostgreSQL 16 storage foundation (`W1-03`, `ADR-0004`, `ADR-0008`).
//!
//! ## Trust Boundary (`W1-03` vs `W2-01` vs `W3-01`)
//! - `set_scope_context` binds the transaction-local GUC `app.owner_scope_id` (`is_local = true`).
//!   PostgreSQL `FORCE ROW LEVEL SECURITY` proves tenant isolation under trusted server-side scope
//!   selection (preventing missing `WHERE` clauses, query bugs, and pooled connection leakage),
//!   **not** authenticated tenant identity or hostile-SQL/untrusted-DB-client isolation.
//! - Downstream **`W3-01`** MUST authenticate OIDC/session principals and derive `owner_scope_id`
//!   strictly server-side without arbitrary SQL or client-trusted scope selection.
//! - Downstream **`W2-01`** owns typed `F01–F40` command validation and deterministic derivation of
//!   `ledger_lines`/`pocket_lines` from typed domain commands. In `W1-03`, [`CommitTransactionRequest`]
//!   hashes ALL authoritative command inputs alongside `payload_canonical` internally so no caller
//!   can reuse an `idempotency_key` with altered postings or cycle metadata.

use chrono::{DateTime, NaiveDate, Utc};
use domain_ledger::{
    checked_add_i64, parse_pg_numeric_sum_to_i64, validate_balanced_atomic_commit,
    validate_base_currency_p0, AccountClass, AccountRefType, CycleStatus, CycleType, DomainError,
    LedgerPostingInput, OwnerType, PocketPostingInput, PocketTarget, PocketType,
};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use sqlx::{PgPool, Postgres, Row, Transaction};
use std::collections::HashMap;
use thiserror::Error;
use uuid::Uuid;

#[derive(Debug, Error)]
pub enum StorageError {
    #[error("domain invariant failed: {0}")]
    Domain(#[from] DomainError),
    #[error("scope lock timed out")]
    LockTimeout,
    #[error("lock_timeout_ms must be greater than zero")]
    InvalidLockTimeout,
    #[error("idempotency payload mismatch")]
    IdempotencyPayloadMismatch,
    #[error("open cycle already exists for owner scope")]
    OpenCycleExists,
    #[error("draft cycle cannot accept financial postings or close directly")]
    CycleDraftNotOpen,
    #[error("cycle is closed and immutable")]
    CycleClosed,
    #[error("stale cycle snapshot: expected ledger_version={expected}, actual={actual}")]
    StaleCycleSnapshot { expected: i64, actual: i64 },
    #[error("cross-scope or RLS policy violation")]
    UnauthorizedOrCrossScope,
    #[error("append-only mutation denied")]
    AppendOnlyViolation,
    #[error("not found")]
    NotFound,
    #[error("database error: {0}")]
    Database(#[from] sqlx::Error),
    #[error("migration error: {0}")]
    Migration(#[from] sqlx::migrate::MigrateError),
}

/// Low-level W1-03 foundation transaction input (internal server boundary; never exposed as raw
/// HTTP DTO). In `W2-01`+, typed command handlers derive `ledger_lines` and `pocket_lines`
/// deterministically from validated `F01–F40` payloads.
#[derive(Debug, Clone)]
pub struct CommitTransactionRequest {
    pub owner_scope_id: Uuid,
    pub cycle_id: Uuid,
    pub command_id: Uuid,
    pub idempotency_key: String,
    pub command_type: String,
    pub tx_type: String,
    pub damage_type: String,
    /// Optional command metadata JSON; hashed together with all authoritative command fields below.
    pub payload_canonical: serde_json::Value,
    pub effective_at: DateTime<Utc>,
    pub recorded_at: DateTime<Utc>,
    pub ledger_lines: Vec<LedgerPostingInput>,
    pub pocket_lines: Vec<PocketPostingInput>,
    pub lock_timeout_ms: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CommitTransactionAck {
    pub transaction_id: Uuid,
    pub command_id: Uuid,
    pub ledger_version: i64,
    pub feed_sequence: i64,
    pub idempotent_replay: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CloseCycleAck {
    pub cycle_id: Uuid,
    pub committed_ledger_version: i64,
    pub feed_sequence: i64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ScopeSummary {
    pub owner_scope_id: Uuid,
    pub owner_type: String,
    pub base_currency: String,
    pub ledger_version: i64,
    pub feed_sequence: i64,
    pub unfunded_deficit_minor: i64,
    pub transaction_count: i64,
}

#[derive(Debug, Clone)]
pub struct PgLedgerFoundationStore {
    pool: PgPool,
}

fn write_canonical_json(value: &serde_json::Value, out: &mut String) {
    match value {
        serde_json::Value::Null => out.push_str("null"),
        serde_json::Value::Bool(b) => out.push_str(if *b { "true" } else { "false" }),
        serde_json::Value::Number(n) => out.push_str(&n.to_string()),
        serde_json::Value::String(s) => {
            out.push_str(&serde_json::to_string(s).unwrap_or_default());
        }
        serde_json::Value::Array(items) => {
            out.push('[');
            for (idx, item) in items.iter().enumerate() {
                if idx > 0 {
                    out.push(',');
                }
                write_canonical_json(item, out);
            }
            out.push(']');
        }
        serde_json::Value::Object(map) => {
            let mut entries: Vec<(&String, &serde_json::Value)> = map.iter().collect();
            entries.sort_by_key(|(a, _)| *a);
            out.push('{');
            for (idx, (k, v)) in entries.iter().enumerate() {
                if idx > 0 {
                    out.push(',');
                }
                out.push_str(&serde_json::to_string(k).unwrap_or_default());
                out.push(':');
                write_canonical_json(v, out);
            }
            out.push('}');
        }
    }
}

fn hash_canonical_json(value: &serde_json::Value) -> String {
    let mut serialized = String::new();
    write_canonical_json(value, &mut serialized);
    let mut hasher = Sha256::new();
    hasher.update(serialized.as_bytes());
    hex::encode(hasher.finalize())
}

/// Non-bypassable canonical hash binding ALL authoritative command fields (scope, cycle, command_id,
/// command/tx/damage types, effective_at, ledger_lines, pocket_lines incl. explicit_consent, and
/// caller metadata) so an identical idempotency_key with any altered posting or target rejects 409.
/// Excludes retry-ephemeral `recorded_at` and `lock_timeout_ms` to preserve legitimate retries.
fn hash_authoritative_command(req: &CommitTransactionRequest) -> String {
    let ledger_json: Vec<serde_json::Value> = req
        .ledger_lines
        .iter()
        .map(|line| {
            serde_json::json!({
                "owner_scope_id": line.owner_scope_id.to_string(),
                "account_ref_type": line.account_ref_type.as_str(),
                "account_ref_id": &line.account_ref_id,
                "financial_account_id": line.financial_account_id.map(|id| id.to_string()),
                "direction": line.direction.as_str(),
                "amount_minor": line.amount_minor.to_string(),
                "currency_code": &line.currency_code,
            })
        })
        .collect();

    let pocket_json: Vec<serde_json::Value> = req
        .pocket_lines
        .iter()
        .map(|pline| match pline.target {
            PocketTarget::VirtualPocket {
                pocket_id,
                explicit_consent,
                ..
            } => serde_json::json!({
                "owner_scope_id": pline.owner_scope_id.to_string(),
                "target_type": "VIRTUAL_POCKET",
                "pocket_id": pocket_id.to_string(),
                "explicit_consent": explicit_consent,
                "delta_minor": pline.delta_minor.to_string(),
            }),
            PocketTarget::UnfundedDeficit => serde_json::json!({
                "owner_scope_id": pline.owner_scope_id.to_string(),
                "target_type": "UNFUNDED_DEFICIT",
                "pocket_id": serde_json::Value::Null,
                "explicit_consent": false,
                "delta_minor": pline.delta_minor.to_string(),
            }),
        })
        .collect();

    let authoritative_payload = serde_json::json!({
        "owner_scope_id": req.owner_scope_id.to_string(),
        "cycle_id": req.cycle_id.to_string(),
        "command_id": req.command_id.to_string(),
        "command_type": &req.command_type,
        "tx_type": &req.tx_type,
        "damage_type": &req.damage_type,
        "effective_at_ns": req.effective_at.timestamp_nanos_opt(),
        "effective_at_rfc3339": req.effective_at.to_rfc3339(),
        "ledger_lines": ledger_json,
        "pocket_lines": pocket_json,
        "payload_canonical": &req.payload_canonical,
    });
    hash_canonical_json(&authoritative_payload)
}

fn map_pg_error(err: sqlx::Error) -> StorageError {
    if let Some(db_err) = err.as_database_error() {
        let code_cow = db_err.code();
        let code = code_cow.as_deref().unwrap_or("");
        let msg = db_err.message();
        let detail = db_err
            .try_downcast_ref::<sqlx::postgres::PgDatabaseError>()
            .and_then(|pg| pg.detail())
            .unwrap_or("");
        match code {
            "55P03" => return StorageError::LockTimeout,
            "42501" => {
                if msg.contains("append-only") {
                    return StorageError::AppendOnlyViolation;
                }
                return StorageError::UnauthorizedOrCrossScope;
            }
            "23505" => {
                if db_err.constraint() == Some("uq_one_open_cycle_per_scope") {
                    return StorageError::OpenCycleExists;
                }
                if db_err.constraint() == Some("command_requests_pkey") {
                    return StorageError::IdempotencyPayloadMismatch;
                }
            }
            "P0001" if detail == "CYCLE_CLOSED" || msg.contains("closed cycle") => {
                return StorageError::CycleClosed;
            }
            "P0001" if detail == "CYCLE_DRAFT_NOT_OPEN" || msg.contains("draft cycle") => {
                return StorageError::CycleDraftNotOpen;
            }
            _ => {}
        }
    }
    StorageError::Database(err)
}

/// Sets the transaction-local scope GUC (`is_local = true`).
/// Trust boundary: must only be called server-side for an authenticated/authorized `owner_scope_id`
/// (bound by `W3-01` principal verification); PostgreSQL automatically resets it at COMMIT/ROLLBACK.
async fn set_scope_context(
    tx: &mut Transaction<'_, Postgres>,
    owner_scope_id: Uuid,
) -> Result<(), StorageError> {
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(owner_scope_id.to_string())
        .execute(&mut **tx)
        .await
        .map_err(map_pg_error)?;
    Ok(())
}

impl PgLedgerFoundationStore {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }

    pub fn pool(&self) -> &PgPool {
        &self.pool
    }

    pub fn migrator() -> sqlx::migrate::Migrator {
        sqlx::migrate!("../../migrations")
    }

    pub async fn migrate_up(pool: &PgPool) -> Result<(), StorageError> {
        Self::migrator().run(pool).await?;
        Ok(())
    }

    pub async fn migrate_down_to_zero(pool: &PgPool) -> Result<(), StorageError> {
        Self::migrator().undo(pool, 0).await?;
        Ok(())
    }

    pub async fn create_scope(
        &self,
        owner_scope_id: Uuid,
        owner_type: OwnerType,
        timezone: &str,
    ) -> Result<(), StorageError> {
        let mut tx = self.pool.begin().await?;
        set_scope_context(&mut tx, owner_scope_id).await?;
        sqlx::query(
            "INSERT INTO fsr_core.owner_scopes (id, owner_type, base_currency, timezone) \
             VALUES ($1, $2, 'IDR', $3)",
        )
        .bind(owner_scope_id)
        .bind(owner_type.as_str())
        .bind(timezone)
        .execute(&mut *tx)
        .await
        .map_err(map_pg_error)?;
        tx.commit().await.map_err(map_pg_error)?;
        Ok(())
    }

    pub async fn create_account(
        &self,
        owner_scope_id: Uuid,
        account_id: Uuid,
        class: AccountClass,
        subtype: &str,
    ) -> Result<(), StorageError> {
        let mut tx = self.pool.begin().await?;
        set_scope_context(&mut tx, owner_scope_id).await?;
        sqlx::query(
            "INSERT INTO fsr_core.financial_accounts \
             (owner_scope_id, id, account_class, account_subtype, currency_code) \
             VALUES ($1, $2, $3, $4, 'IDR')",
        )
        .bind(owner_scope_id)
        .bind(account_id)
        .bind(class.as_str())
        .bind(subtype)
        .execute(&mut *tx)
        .await
        .map_err(map_pg_error)?;
        tx.commit().await.map_err(map_pg_error)?;
        Ok(())
    }

    pub async fn create_pocket(
        &self,
        owner_scope_id: Uuid,
        pocket_id: Uuid,
        pocket_type: PocketType,
        name: &str,
    ) -> Result<(), StorageError> {
        let mut tx = self.pool.begin().await?;
        set_scope_context(&mut tx, owner_scope_id).await?;
        sqlx::query(
            "INSERT INTO fsr_core.virtual_pockets \
             (owner_scope_id, id, pocket_type, name, balance_minor) \
             VALUES ($1, $2, $3, $4, 0)",
        )
        .bind(owner_scope_id)
        .bind(pocket_id)
        .bind(pocket_type.as_str())
        .bind(name)
        .execute(&mut *tx)
        .await
        .map_err(map_pg_error)?;
        tx.commit().await.map_err(map_pg_error)?;
        Ok(())
    }

    pub async fn create_cycle(
        &self,
        owner_scope_id: Uuid,
        cycle_id: Uuid,
        cycle_type: CycleType,
        status: CycleStatus,
        start_date: NaiveDate,
        target_end_date: NaiveDate,
    ) -> Result<(), StorageError> {
        let mut tx = self.pool.begin().await?;
        set_scope_context(&mut tx, owner_scope_id).await?;
        sqlx::query(
            "INSERT INTO fsr_core.financial_cycles \
             (owner_scope_id, id, cycle_type, status, start_date, target_end_date) \
             VALUES ($1, $2, $3, $4, $5, $6)",
        )
        .bind(owner_scope_id)
        .bind(cycle_id)
        .bind(cycle_type.as_str())
        .bind(status.as_str())
        .bind(start_date)
        .bind(target_end_date)
        .execute(&mut *tx)
        .await
        .map_err(map_pg_error)?;
        tx.commit().await.map_err(map_pg_error)?;
        Ok(())
    }

    /// Constrained foundation cycle close (`F38`, `ADR-0008`; full cycle lifecycle remains `W2-06` gated):
    /// Shares the deterministic `owner_scopes FOR UPDATE` lock + `lock_timeout` with
    /// [`commit_atomic_transaction`], rejects `DRAFT`/`CLOSED` cycles, and rejects stale
    /// `expected_ledger_version` so concurrent posts/closes can never produce a stale closed snapshot.
    pub async fn close_cycle(
        &self,
        owner_scope_id: Uuid,
        cycle_id: Uuid,
        expected_ledger_version: i64,
        snapshot_json: serde_json::Value,
        lock_timeout_ms: u64,
    ) -> Result<CloseCycleAck, StorageError> {
        if lock_timeout_ms == 0 {
            return Err(StorageError::InvalidLockTimeout);
        }
        let mut tx = self.pool.begin().await?;
        sqlx::query("SELECT set_config('lock_timeout', $1, true)")
            .bind(format!("{}ms", lock_timeout_ms))
            .execute(&mut *tx)
            .await
            .map_err(map_pg_error)?;
        set_scope_context(&mut tx, owner_scope_id).await?;

        // Step 1: Acquire shared ADR-0008 scope lock first
        let scope_row = sqlx::query(
            "SELECT ledger_version, feed_sequence \
             FROM fsr_core.owner_scopes \
             WHERE id = $1 FOR UPDATE",
        )
        .bind(owner_scope_id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(map_pg_error)?;
        let Some(scope_row) = scope_row else {
            return Err(StorageError::NotFound);
        };
        let ledger_version: i64 = scope_row.get("ledger_version");
        let feed_sequence: i64 = scope_row.get("feed_sequence");

        // Step 2: Lock target cycle row in same scope
        let cycle_status: Option<String> = sqlx::query_scalar(
            "SELECT status FROM fsr_core.financial_cycles \
             WHERE owner_scope_id = $1 AND id = $2 FOR UPDATE",
        )
        .bind(owner_scope_id)
        .bind(cycle_id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        match cycle_status.as_deref() {
            None => return Err(StorageError::UnauthorizedOrCrossScope),
            Some("CLOSED") => return Err(StorageError::CycleClosed),
            Some("DRAFT") => return Err(StorageError::CycleDraftNotOpen),
            Some("ACTIVE") | Some("OVERTIME") => {}
            Some(_) => return Err(StorageError::UnauthorizedOrCrossScope),
        }

        // Step 3: Reject stale snapshot close if scope advanced concurrently
        if ledger_version != expected_ledger_version {
            return Err(StorageError::StaleCycleSnapshot {
                expected: expected_ledger_version,
                actual: ledger_version,
            });
        }

        let mut persisted_snapshot = match snapshot_json {
            serde_json::Value::Object(map) => map,
            other => {
                let mut map = serde_json::Map::new();
                map.insert("payload".to_string(), other);
                map
            }
        };
        if let Some(existing_ver) = persisted_snapshot.get("committed_ledger_version") {
            if existing_ver.as_i64() != Some(ledger_version) {
                return Err(StorageError::StaleCycleSnapshot {
                    expected: existing_ver.as_i64().unwrap_or(-1),
                    actual: ledger_version,
                });
            }
        }
        persisted_snapshot.insert(
            "committed_ledger_version".to_string(),
            serde_json::json!(ledger_version),
        );

        let new_feed_sequence = checked_add_i64(feed_sequence, 1)?;
        sqlx::query(
            "UPDATE fsr_core.financial_cycles \
             SET status = 'CLOSED', closed_snapshot_json = $3 \
             WHERE owner_scope_id = $1 AND id = $2",
        )
        .bind(owner_scope_id)
        .bind(cycle_id)
        .bind(serde_json::Value::Object(persisted_snapshot))
        .execute(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        sqlx::query(
            "UPDATE fsr_core.owner_scopes \
             SET feed_sequence = $2 \
             WHERE id = $1",
        )
        .bind(owner_scope_id)
        .bind(new_feed_sequence)
        .execute(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        tx.commit().await.map_err(map_pg_error)?;
        Ok(CloseCycleAck {
            cycle_id,
            committed_ledger_version: ledger_version,
            feed_sequence: new_feed_sequence,
        })
    }

    /// Deterministic ADR-0008 lock order:
    /// 1) SET LOCAL lock_timeout & SET LOCAL app.owner_scope_id -> SELECT ... FROM owner_scopes FOR UPDATE
    /// 2) Check permanent idempotency in command_requests against canonical authoritative inputs (never before scope lock)
    /// 3) Verify cycle is open (`ACTIVE` or `OVERTIME`, rejecting `DRAFT` and `CLOSED`) & hydrate live DB state
    /// 4) Insert command_requests + transactions + ledger_postings + pocket_postings + update balances/versions
    /// 5) Verify PG NUMERIC SUM(DEBIT) == SUM(CREDIT) via checked i128 before atomic COMMIT
    pub async fn commit_atomic_transaction(
        &self,
        req: CommitTransactionRequest,
    ) -> Result<CommitTransactionAck, StorageError> {
        if req.lock_timeout_ms == 0 {
            return Err(StorageError::InvalidLockTimeout);
        }
        let mut tx = self.pool.begin().await?;

        sqlx::query("SELECT set_config('lock_timeout', $1, true)")
            .bind(format!("{}ms", req.lock_timeout_ms))
            .execute(&mut *tx)
            .await
            .map_err(map_pg_error)?;
        set_scope_context(&mut tx, req.owner_scope_id).await?;

        // Step 1: Lock owner_scopes row first (deadlock prevention + contention serialization)
        let scope_row = sqlx::query(
            "SELECT base_currency, ledger_version, feed_sequence, unfunded_deficit_minor \
             FROM fsr_core.owner_scopes \
             WHERE id = $1 FOR UPDATE",
        )
        .bind(req.owner_scope_id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        let Some(scope_row) = scope_row else {
            return Err(StorageError::NotFound);
        };
        let base_currency: String = scope_row
            .get::<String, _>("base_currency")
            .trim()
            .to_string();
        validate_base_currency_p0(&base_currency)?;
        let ledger_version: i64 = scope_row.get("ledger_version");
        let feed_sequence: i64 = scope_row.get("feed_sequence");
        let unfunded_deficit_minor: i64 = scope_row.get("unfunded_deficit_minor");

        // Step 2: Check permanent idempotency key after acquiring scope lock
        let payload_sha = hash_authoritative_command(&req);
        let existing_cmd = sqlx::query(
            "SELECT payload_sha256, response_body_json \
             FROM fsr_core.command_requests \
             WHERE owner_scope_id = $1 AND idempotency_key = $2",
        )
        .bind(req.owner_scope_id)
        .bind(&req.idempotency_key)
        .fetch_optional(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        if let Some(row) = existing_cmd {
            let stored_sha: String = row.get("payload_sha256");
            if stored_sha != payload_sha {
                return Err(StorageError::IdempotencyPayloadMismatch);
            }
            let ack_json: serde_json::Value = row.get("response_body_json");
            let mut ack: CommitTransactionAck = serde_json::from_value(ack_json)
                .map_err(|e| StorageError::Database(sqlx::Error::Decode(Box::new(e))))?;
            ack.idempotent_replay = true;
            tx.rollback().await.map_err(map_pg_error)?;
            return Ok(ack);
        }

        // Step 3: Validate cycle exists in this scope and is open (`ACTIVE` or `OVERTIME`)
        let cycle_status: Option<String> = sqlx::query_scalar(
            "SELECT status FROM fsr_core.financial_cycles \
             WHERE owner_scope_id = $1 AND id = $2 FOR UPDATE",
        )
        .bind(req.owner_scope_id)
        .bind(req.cycle_id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        match cycle_status.as_deref() {
            None => return Err(StorageError::UnauthorizedOrCrossScope),
            Some("ACTIVE") | Some("OVERTIME") => {}
            Some("DRAFT") => return Err(StorageError::CycleDraftNotOpen),
            Some("CLOSED") => return Err(StorageError::CycleClosed),
            Some(_) => return Err(StorageError::UnauthorizedOrCrossScope),
        }

        // Hydrate live account classes for FINANCIAL_ACCOUNT postings (no trusting caller state)
        let mut hydrated_ledger = Vec::with_capacity(req.ledger_lines.len());
        for line in &req.ledger_lines {
            let mut hydrated = line.clone();
            if line.account_ref_type == AccountRefType::FinancialAccount {
                let acc_id = line.financial_account_id.ok_or_else(|| {
                    DomainError::InvalidPostingAccountRef("missing financial_account_id".into())
                })?;
                let class_str: Option<String> = sqlx::query_scalar(
                    "SELECT account_class FROM fsr_core.financial_accounts \
                     WHERE owner_scope_id = $1 AND id = $2",
                )
                .bind(req.owner_scope_id)
                .bind(acc_id)
                .fetch_optional(&mut *tx)
                .await
                .map_err(map_pg_error)?;
                let class_str = class_str.ok_or(StorageError::UnauthorizedOrCrossScope)?;
                hydrated.account_class = Some(AccountClass::from_db_str(&class_str)?);
            }
            hydrated_ledger.push(hydrated);
        }

        // Hydrate live virtual pocket types & balances FOR UPDATE
        let mut live_pockets: HashMap<Uuid, (PocketType, i64)> = HashMap::new();
        let mut hydrated_pockets = Vec::with_capacity(req.pocket_lines.len());
        for pline in &req.pocket_lines {
            let mut hydrated = pline.clone();
            if let PocketTarget::VirtualPocket {
                pocket_id,
                explicit_consent,
                ..
            } = pline.target
            {
                let (p_type, bal) = *match live_pockets.entry(pocket_id) {
                    std::collections::hash_map::Entry::Occupied(entry) => entry.into_mut(),
                    std::collections::hash_map::Entry::Vacant(entry) => {
                        let row = sqlx::query(
                            "SELECT pocket_type, balance_minor FROM fsr_core.virtual_pockets \
                             WHERE owner_scope_id = $1 AND id = $2 FOR UPDATE",
                        )
                        .bind(req.owner_scope_id)
                        .bind(pocket_id)
                        .fetch_optional(&mut *tx)
                        .await
                        .map_err(map_pg_error)?;
                        let row = row.ok_or(StorageError::UnauthorizedOrCrossScope)?;
                        let p_type = PocketType::from_db_str(row.get::<&str, _>("pocket_type"))?;
                        let bal: i64 = row.get("balance_minor");
                        entry.insert((p_type, bal))
                    }
                };
                hydrated.target = PocketTarget::VirtualPocket {
                    pocket_id,
                    pocket_type: p_type,
                    current_balance_minor: bal,
                    explicit_consent,
                };
            }
            hydrated_pockets.push(hydrated);
        }

        // Step 4: Pure domain validation
        let validated = validate_balanced_atomic_commit(
            req.owner_scope_id,
            &base_currency,
            unfunded_deficit_minor,
            &hydrated_ledger,
            &hydrated_pockets,
        )?;

        let new_ledger_version = checked_add_i64(ledger_version, 1)?;
        let new_feed_sequence = checked_add_i64(feed_sequence, 1)?;
        let tx_id = Uuid::new_v4();

        let ack = CommitTransactionAck {
            transaction_id: tx_id,
            command_id: req.command_id,
            ledger_version: new_ledger_version,
            feed_sequence: new_feed_sequence,
            idempotent_replay: false,
        };
        let ack_json = serde_json::to_value(&ack)
            .map_err(|e| StorageError::Database(sqlx::Error::Encode(Box::new(e))))?;

        // Step 5: Atomic persistence
        sqlx::query(
            "INSERT INTO fsr_core.command_requests \
             (owner_scope_id, idempotency_key, command_id, command_type, payload_sha256, response_status, response_body_json) \
             VALUES ($1, $2, $3, $4, $5, 200, $6)",
        )
        .bind(req.owner_scope_id)
        .bind(&req.idempotency_key)
        .bind(req.command_id)
        .bind(&req.command_type)
        .bind(&payload_sha)
        .bind(&ack_json)
        .execute(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        sqlx::query(
            "INSERT INTO fsr_core.transactions \
             (owner_scope_id, id, cycle_id, command_id, tx_type, idempotency_key, effective_at, recorded_at, damage_type) \
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)",
        )
        .bind(req.owner_scope_id)
        .bind(tx_id)
        .bind(req.cycle_id)
        .bind(req.command_id)
        .bind(&req.tx_type)
        .bind(&req.idempotency_key)
        .bind(req.effective_at)
        .bind(req.recorded_at)
        .bind(&req.damage_type)
        .execute(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        for (idx, line) in hydrated_ledger.iter().enumerate() {
            sqlx::query(
                "INSERT INTO fsr_core.ledger_postings \
                 (owner_scope_id, transaction_id, line_no, account_ref_type, account_ref_id, financial_account_id, direction, amount_minor, currency_code) \
                 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)",
            )
            .bind(req.owner_scope_id)
            .bind(tx_id)
            .bind((idx + 1) as i32)
            .bind(line.account_ref_type.as_str())
            .bind(&line.account_ref_id)
            .bind(line.financial_account_id)
            .bind(line.direction.as_str())
            .bind(line.amount_minor)
            .bind(&line.currency_code)
            .execute(&mut *tx)
            .await
            .map_err(map_pg_error)?;
        }

        let mut aggregated_pocket_updates: HashMap<Uuid, i128> = HashMap::new();
        for (idx, pline) in hydrated_pockets.iter().enumerate() {
            let (target_type, pocket_id_opt) = match pline.target {
                PocketTarget::VirtualPocket { pocket_id, .. } => {
                    let entry = aggregated_pocket_updates.entry(pocket_id).or_insert(0);
                    *entry = entry
                        .checked_add(pline.delta_minor as i128)
                        .ok_or(DomainError::ArithmeticOverflow)?;
                    ("VIRTUAL_POCKET", Some(pocket_id))
                }
                PocketTarget::UnfundedDeficit => ("UNFUNDED_DEFICIT", None),
            };
            sqlx::query(
                "INSERT INTO fsr_core.pocket_postings \
                 (owner_scope_id, transaction_id, line_no, target_type, pocket_id, delta_minor) \
                 VALUES ($1, $2, $3, $4, $5, $6)",
            )
            .bind(req.owner_scope_id)
            .bind(tx_id)
            .bind((idx + 1) as i32)
            .bind(target_type)
            .bind(pocket_id_opt)
            .bind(pline.delta_minor)
            .execute(&mut *tx)
            .await
            .map_err(map_pg_error)?;
        }

        for (pocket_id, delta_i128) in aggregated_pocket_updates {
            let (_, current_bal) = live_pockets
                .get(&pocket_id)
                .copied()
                .unwrap_or((PocketType::Operational, 0));
            let next_bal_i128 = (current_bal as i128)
                .checked_add(delta_i128)
                .ok_or(DomainError::ArithmeticOverflow)?;
            let next_bal =
                i64::try_from(next_bal_i128).map_err(|_| DomainError::ArithmeticOverflow)?;
            sqlx::query(
                "UPDATE fsr_core.virtual_pockets SET balance_minor = $3 \
                 WHERE owner_scope_id = $1 AND id = $2",
            )
            .bind(req.owner_scope_id)
            .bind(pocket_id)
            .bind(next_bal)
            .execute(&mut *tx)
            .await
            .map_err(map_pg_error)?;
        }

        sqlx::query(
            "UPDATE fsr_core.owner_scopes \
             SET ledger_version = $2, feed_sequence = $3, unfunded_deficit_minor = $4 \
             WHERE id = $1",
        )
        .bind(req.owner_scope_id)
        .bind(new_ledger_version)
        .bind(new_feed_sequence)
        .bind(validated.new_unfunded_deficit_minor)
        .execute(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        // Verify PostgreSQL NUMERIC SUM(BIGINT) sums parsed via checked i128
        let sum_row = sqlx::query(
            "SELECT \
               COALESCE(SUM(CASE WHEN direction = 'DEBIT' THEN amount_minor ELSE 0 END), 0)::text AS dr_sum, \
               COALESCE(SUM(CASE WHEN direction = 'CREDIT' THEN amount_minor ELSE 0 END), 0)::text AS cr_sum \
             FROM fsr_core.ledger_postings \
             WHERE owner_scope_id = $1 AND transaction_id = $2",
        )
        .bind(req.owner_scope_id)
        .bind(tx_id)
        .fetch_one(&mut *tx)
        .await
        .map_err(map_pg_error)?;

        let dr_i64 = parse_pg_numeric_sum_to_i64(sum_row.get::<&str, _>("dr_sum"))?;
        let cr_i64 = parse_pg_numeric_sum_to_i64(sum_row.get::<&str, _>("cr_sum"))?;
        if dr_i64 != cr_i64 || dr_i64 != validated.total_debit_minor {
            return Err(StorageError::Domain(DomainError::UnbalancedJournal {
                debit: dr_i64 as i128,
                credit: cr_i64 as i128,
            }));
        }

        tx.commit().await.map_err(map_pg_error)?;
        Ok(ack)
    }

    pub async fn get_scope_summary(
        &self,
        owner_scope_id: Uuid,
    ) -> Result<Option<ScopeSummary>, StorageError> {
        let mut tx = self.pool.begin().await?;
        set_scope_context(&mut tx, owner_scope_id).await?;
        let row = sqlx::query(
            "SELECT s.id, s.owner_type, s.base_currency, s.ledger_version, s.feed_sequence, s.unfunded_deficit_minor, \
                    (SELECT COUNT(*) FROM fsr_core.transactions t WHERE t.owner_scope_id = s.id) AS tx_count \
             FROM fsr_core.owner_scopes s \
             WHERE s.id = $1",
        )
        .bind(owner_scope_id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(map_pg_error)?;
        tx.rollback().await.map_err(map_pg_error)?;

        Ok(row.map(|r| ScopeSummary {
            owner_scope_id: r.get("id"),
            owner_type: r.get("owner_type"),
            base_currency: r.get::<String, _>("base_currency").trim().to_string(),
            ledger_version: r.get("ledger_version"),
            feed_sequence: r.get("feed_sequence"),
            unfunded_deficit_minor: r.get("unfunded_deficit_minor"),
            transaction_count: r.get("tx_count"),
        }))
    }

    pub async fn list_scope_transactions(
        &self,
        owner_scope_id: Uuid,
    ) -> Result<Vec<Uuid>, StorageError> {
        let mut tx = self.pool.begin().await?;
        set_scope_context(&mut tx, owner_scope_id).await?;
        let ids: Vec<Uuid> = sqlx::query_scalar(
            "SELECT id FROM fsr_core.transactions \
             WHERE owner_scope_id = $1 \
             ORDER BY committed_at ASC, id ASC",
        )
        .bind(owner_scope_id)
        .fetch_all(&mut *tx)
        .await
        .map_err(map_pg_error)?;
        tx.rollback().await.map_err(map_pg_error)?;
        Ok(ids)
    }
}
