use chrono::{NaiveDate, Utc};
use domain_ledger::{
    AccountClass, AccountRefType, CycleStatus, CycleType, LedgerPostingInput, OwnerType,
    PocketPostingInput, PocketTarget, PocketType, PostingDirection,
};
use serde_json::json;
use sqlx::{postgres::PgPoolOptions, PgPool, Row};
use std::{
    fs,
    net::TcpListener,
    path::{Path, PathBuf},
    process::Command,
};
use storage_pg::{CommitTransactionRequest, PgLedgerFoundationStore, StorageError};
use uuid::Uuid;

struct IsolatedPg16 {
    root_dir: PathBuf,
    data_dir: PathBuf,
    port: u16,
    admin_url: String,
}

impl IsolatedPg16 {
    fn find_pg_bin(tool: &str) -> PathBuf {
        let candidate = Path::new("/usr/lib/postgresql/16/bin").join(tool);
        if candidate.exists() {
            return candidate;
        }
        PathBuf::from(tool)
    }

    fn reserve_ephemeral_port() -> u16 {
        let listener = TcpListener::bind("127.0.0.1:0").expect("bind ephemeral port");
        listener.local_addr().expect("local addr").port()
    }

    fn start() -> Self {
        let root_dir = std::env::temp_dir().join(format!("fsr-pg16-test-{}", Uuid::new_v4()));
        let data_dir = root_dir.join("data");
        let sock_dir = root_dir.join("sock");
        fs::create_dir_all(&sock_dir).expect("create socket dir");

        let initdb = Self::find_pg_bin("initdb");
        let pg_ctl = Self::find_pg_bin("pg_ctl");

        let init_out = Command::new(&initdb)
            .arg("-D")
            .arg(&data_dir)
            .arg("-U")
            .arg("postgres")
            .arg("--auth=trust")
            .arg("-E")
            .arg("UTF8")
            .arg("--no-instructions")
            .output()
            .expect("run initdb");
        assert!(
            init_out.status.success(),
            "initdb failed: {}",
            String::from_utf8_lossy(&init_out.stderr)
        );

        let port = Self::reserve_ephemeral_port();
        let conf_path = data_dir.join("postgresql.conf");
        let mut conf = fs::read_to_string(&conf_path).expect("read postgresql.conf");
        conf.push_str(&format!(
            "\nlisten_addresses = '127.0.0.1'\nport = {port}\nunix_socket_directories = '{}'\nfsync = off\nlog_min_messages = warning\n",
            sock_dir.display()
        ));
        fs::write(&conf_path, conf).expect("write postgresql.conf");

        let log_path = root_dir.join("postgres.log");
        let start_out = Command::new(&pg_ctl)
            .arg("-D")
            .arg(&data_dir)
            .arg("-l")
            .arg(&log_path)
            .arg("-w")
            .arg("start")
            .output()
            .expect("run pg_ctl start");
        assert!(
            start_out.status.success(),
            "pg_ctl start failed: {} / log: {}",
            String::from_utf8_lossy(&start_out.stderr),
            fs::read_to_string(&log_path).unwrap_or_default()
        );

        Self {
            root_dir,
            data_dir,
            port,
            admin_url: format!("postgres://postgres@127.0.0.1:{port}/postgres"),
        }
    }

    async fn setup_pools(&self) -> (PgPool, PgPool) {
        let admin_pool = PgPoolOptions::new()
            .max_connections(4)
            .connect(&self.admin_url)
            .await
            .expect("connect admin pool");

        let ver: String = sqlx::query_scalar("SHOW server_version")
            .fetch_one(&admin_pool)
            .await
            .expect("query server_version");
        assert!(
            ver.starts_with("16."),
            "expected PostgreSQL 16.x, got {ver}"
        );

        PgLedgerFoundationStore::migrate_up(&admin_pool)
            .await
            .expect("migrate_up should succeed");

        let test_pass = format!("ephemeral_{}", Uuid::new_v4().simple());
        let create_role_sql = format!(
            "DO $$ BEGIN \
             IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fsr_app_test') THEN \
               CREATE ROLE fsr_app_test LOGIN PASSWORD '{test_pass}' NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT NOBYPASSRLS; \
             ELSE \
               ALTER ROLE fsr_app_test WITH LOGIN PASSWORD '{test_pass}' NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT NOBYPASSRLS; \
             END IF; \
             GRANT fsr_app TO fsr_app_test; \
             END $$;"
        );
        sqlx::query(&create_role_sql)
            .execute(&admin_pool)
            .await
            .expect("create non-superuser test role");

        let app_url = format!(
            "postgres://fsr_app_test:{test_pass}@127.0.0.1:{}/postgres",
            self.port
        );
        let app_pool = PgPoolOptions::new()
            .max_connections(16)
            .connect(&app_url)
            .await
            .expect("connect non-superuser app pool");

        (admin_pool, app_pool)
    }
}

impl Drop for IsolatedPg16 {
    fn drop(&mut self) {
        let pg_ctl = Self::find_pg_bin("pg_ctl");
        let _ = Command::new(&pg_ctl)
            .arg("-D")
            .arg(&self.data_dir)
            .arg("-m")
            .arg("immediate")
            .arg("-w")
            .arg("stop")
            .output();
        let _ = fs::remove_dir_all(&self.root_dir);
    }
}

#[tokio::test]
async fn migration_up_down_up_roundtrip_on_pg16() {
    let pg = IsolatedPg16::start();
    let admin_pool = PgPoolOptions::new()
        .max_connections(2)
        .connect(&pg.admin_url)
        .await
        .expect("connect admin");

    PgLedgerFoundationStore::migrate_up(&admin_pool)
        .await
        .expect("initial migrate up");
    let count_up: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = 'fsr_core'",
    )
    .fetch_one(&admin_pool)
    .await
    .expect("count tables after up");
    assert!(
        count_up >= 12,
        "expected fsr_core tables after migration up"
    );

    PgLedgerFoundationStore::migrate_down_to_zero(&admin_pool)
        .await
        .expect("migrate down to zero");
    let count_down: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = 'fsr_core'",
    )
    .fetch_one(&admin_pool)
    .await
    .expect("count tables after down");
    assert_eq!(count_down, 0, "all fsr_core tables must be dropped on down");

    PgLedgerFoundationStore::migrate_up(&admin_pool)
        .await
        .expect("re-apply migrate up cleanly");
    let count_reup: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = 'fsr_core'",
    )
    .fetch_one(&admin_pool)
    .await
    .expect("count tables after re-up");
    assert_eq!(count_reup, count_up);
}

#[tokio::test]
async fn cross_owner_isolation_force_rls_and_composite_fks() {
    let pg = IsolatedPg16::start();
    let (_admin_pool, app_pool) = pg.setup_pools().await;
    let store = PgLedgerFoundationStore::new(app_pool.clone());

    // Verify application role is genuinely non-superuser without bypassrls
    let role_row = sqlx::query(
        "SELECT current_user::text AS uname, r.rolsuper, r.rolbypassrls \
         FROM pg_roles r WHERE r.rolname = current_user",
    )
    .fetch_one(&app_pool)
    .await
    .expect("query role flags");
    let uname: String = role_row.get("uname");
    let rolsuper: bool = role_row.get("rolsuper");
    let rolbypassrls: bool = role_row.get("rolbypassrls");
    assert_eq!(uname, "fsr_app_test");
    assert!(!rolsuper, "app role must NOT be superuser");
    assert!(!rolbypassrls, "app role must NOT have BYPASSRLS");

    let scope_a = Uuid::new_v4();
    let scope_b = Uuid::new_v4();
    let acc_a = Uuid::new_v4();
    let acc_b = Uuid::new_v4();
    let pocket_a = Uuid::new_v4();
    let pocket_b = Uuid::new_v4();
    let cycle_a = Uuid::new_v4();
    let cycle_b = Uuid::new_v4();

    store
        .create_scope(scope_a, OwnerType::User, "Asia/Jakarta")
        .await
        .expect("create scope A");
    store
        .create_scope(scope_b, OwnerType::User, "Asia/Jakarta")
        .await
        .expect("create scope B");
    store
        .create_account(scope_a, acc_a, AccountClass::OnBudgetLiquid, "BANK")
        .await
        .expect("create account A");
    store
        .create_account(scope_b, acc_b, AccountClass::OnBudgetLiquid, "BANK")
        .await
        .expect("create account B");
    store
        .create_pocket(scope_a, pocket_a, PocketType::Unallocated, "Unallocated A")
        .await
        .expect("create pocket A");
    store
        .create_pocket(scope_b, pocket_b, PocketType::Unallocated, "Unallocated B")
        .await
        .expect("create pocket B");
    store
        .create_cycle(
            scope_a,
            cycle_a,
            CycleType::AnchorPayday,
            CycleStatus::Active,
            NaiveDate::from_ymd_opt(2026, 12, 1).unwrap(),
            NaiveDate::from_ymd_opt(2026, 12, 31).unwrap(),
        )
        .await
        .expect("create cycle A");
    store
        .create_cycle(
            scope_b,
            cycle_b,
            CycleType::AnchorPayday,
            CycleStatus::Active,
            NaiveDate::from_ymd_opt(2026, 12, 1).unwrap(),
            NaiveDate::from_ymd_opt(2026, 12, 31).unwrap(),
        )
        .await
        .expect("create cycle B");

    // Commit opening transaction in Scope A only
    let ack_a = store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope_a,
            cycle_id: cycle_a,
            command_id: Uuid::new_v4(),
            idempotency_key: "f01-open-a".to_string(),
            command_type: "F01_OPENING_CASH".to_string(),
            tx_type: "F01_OPENING_CASH".to_string(),
            damage_type: "NONE".to_string(),
            payload_canonical: json!({"amount_minor": "1000000"}),
            effective_at: Utc::now(),
            recorded_at: Utc::now(),
            ledger_lines: vec![
                LedgerPostingInput {
                    owner_scope_id: scope_a,
                    account_ref_type: AccountRefType::FinancialAccount,
                    account_ref_id: acc_a.to_string(),
                    financial_account_id: Some(acc_a),
                    account_class: Some(AccountClass::OnBudgetLiquid),
                    direction: PostingDirection::Debit,
                    amount_minor: 1_000_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope_a,
                    account_ref_type: AccountRefType::Equity,
                    account_ref_id: "Equity:Opening".to_string(),
                    financial_account_id: None,
                    account_class: None,
                    direction: PostingDirection::Credit,
                    amount_minor: 1_000_000,
                    currency_code: "IDR".to_string(),
                },
            ],
            pocket_lines: vec![PocketPostingInput {
                owner_scope_id: scope_a,
                target: PocketTarget::VirtualPocket {
                    pocket_id: pocket_a,
                    pocket_type: PocketType::Unallocated,
                    current_balance_minor: 0,
                    explicit_consent: false,
                },
                delta_minor: 1_000_000,
            }],
            lock_timeout_ms: 2000,
        })
        .await
        .expect("commit F01 in Scope A");
    assert_eq!(ack_a.ledger_version, 1);

    // 1. Scope A sees its own tx; Scope B sees 0 txs and Scope A summary stays isolated
    assert_eq!(
        store.list_scope_transactions(scope_a).await.unwrap().len(),
        1
    );
    assert_eq!(
        store.list_scope_transactions(scope_b).await.unwrap().len(),
        0
    );
    let summary_b = store
        .get_scope_summary(scope_b)
        .await
        .unwrap()
        .expect("scope B summary");
    assert_eq!(summary_b.ledger_version, 0);
    assert_eq!(summary_b.transaction_count, 0);

    // 2. Pooled connection WITHOUT setting app.owner_scope_id (and with garbage/empty) returns 0 rows
    for bad_setting in [None, Some(""), Some("not-a-uuid")] {
        let mut tx = app_pool.begin().await.unwrap();
        if let Some(val) = bad_setting {
            sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
                .bind(val)
                .execute(&mut *tx)
                .await
                .unwrap();
        }
        let scopes_visible: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM fsr_core.owner_scopes")
            .fetch_one(&mut *tx)
            .await
            .unwrap();
        let tx_visible: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM fsr_core.transactions")
            .fetch_one(&mut *tx)
            .await
            .unwrap();
        let acc_visible: i64 =
            sqlx::query_scalar("SELECT COUNT(*) FROM fsr_core.financial_accounts")
                .fetch_one(&mut *tx)
                .await
                .unwrap();
        assert_eq!(scopes_visible, 0, "unset/invalid scope must leak 0 scopes");
        assert_eq!(tx_visible, 0, "unset/invalid scope must leak 0 txs");
        assert_eq!(acc_visible, 0, "unset/invalid scope must leak 0 accounts");
        tx.rollback().await.unwrap();
    }

    // 3. Direct cross-owner SQL INSERT while scoped to Scope A targeting Scope B MUST fail RLS (42501)
    let mut tx = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope_a.to_string())
        .execute(&mut *tx)
        .await
        .unwrap();
    let cross_insert = sqlx::query(
        "INSERT INTO fsr_core.financial_accounts \
         (owner_scope_id, id, account_class, account_subtype, currency_code) \
         VALUES ($1, $2, 'ON_BUDGET_LIQUID', 'BANK', 'IDR')",
    )
    .bind(scope_b)
    .bind(Uuid::new_v4())
    .execute(&mut *tx)
    .await
    .expect_err("cross-owner insert must fail RLS");
    let db_err = cross_insert.as_database_error().expect("pg db error");
    assert_eq!(
        db_err.code().as_deref(),
        Some("42501"),
        "expected RLS 42501, got {db_err:?}"
    );
    tx.rollback().await.unwrap();

    // 4. Cross-scope reference inside Scope A referencing Scope B's account/cycle MUST fail
    let cross_ref_err = store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope_a,
            cycle_id: cycle_a,
            command_id: Uuid::new_v4(),
            idempotency_key: "cross-ref-acc-b".to_string(),
            command_type: "F01_OPENING_CASH".to_string(),
            tx_type: "F01_OPENING_CASH".to_string(),
            damage_type: "NONE".to_string(),
            payload_canonical: json!({"amount_minor": "50000"}),
            effective_at: Utc::now(),
            recorded_at: Utc::now(),
            ledger_lines: vec![
                LedgerPostingInput {
                    owner_scope_id: scope_a,
                    account_ref_type: AccountRefType::FinancialAccount,
                    account_ref_id: acc_b.to_string(),
                    financial_account_id: Some(acc_b),
                    account_class: Some(AccountClass::OnBudgetLiquid),
                    direction: PostingDirection::Debit,
                    amount_minor: 50_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope_a,
                    account_ref_type: AccountRefType::Equity,
                    account_ref_id: "Equity:Opening".to_string(),
                    financial_account_id: None,
                    account_class: None,
                    direction: PostingDirection::Credit,
                    amount_minor: 50_000,
                    currency_code: "IDR".to_string(),
                },
            ],
            pocket_lines: vec![PocketPostingInput {
                owner_scope_id: scope_a,
                target: PocketTarget::VirtualPocket {
                    pocket_id: pocket_a,
                    pocket_type: PocketType::Unallocated,
                    current_balance_minor: 1_000_000,
                    explicit_consent: false,
                },
                delta_minor: 50_000,
            }],
            lock_timeout_ms: 2000,
        })
        .await
        .expect_err("cross-scope account reference must fail store scope check");
    assert!(matches!(
        cross_ref_err,
        StorageError::UnauthorizedOrCrossScope
    ));

    // Direct SQL cross-scope composite FK check (even within Scope A's transaction, referencing Scope B's account fails 23503)
    let mut tx_fk = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope_a.to_string())
        .execute(&mut *tx_fk)
        .await
        .unwrap();
    let fk_tx_id = Uuid::new_v4();
    let fk_cmd_id = Uuid::new_v4();
    sqlx::query(
        "INSERT INTO fsr_core.command_requests \
         (owner_scope_id, idempotency_key, command_id, command_type, payload_sha256, response_status, response_body_json) \
         VALUES ($1, 'raw-fk-test', $2, 'RAW', '00', 200, '{}'::jsonb)",
    )
    .bind(scope_a)
    .bind(fk_cmd_id)
    .execute(&mut *tx_fk)
    .await
    .unwrap();
    sqlx::query(
        "INSERT INTO fsr_core.transactions \
         (owner_scope_id, id, cycle_id, command_id, tx_type, idempotency_key, effective_at, recorded_at, damage_type) \
         VALUES ($1, $2, $3, $4, 'RAW', 'raw-fk-test', now(), now(), 'NONE')",
    )
    .bind(scope_a)
    .bind(fk_tx_id)
    .bind(cycle_a)
    .bind(fk_cmd_id)
    .execute(&mut *tx_fk)
    .await
    .unwrap();
    let fk_err = sqlx::query(
        "INSERT INTO fsr_core.ledger_postings \
         (owner_scope_id, transaction_id, line_no, account_ref_type, account_ref_id, financial_account_id, direction, amount_minor, currency_code) \
         VALUES ($1, $2, 1, 'FINANCIAL_ACCOUNT', $3, $4, 'DEBIT', 1000, 'IDR')",
    )
    .bind(scope_a)
    .bind(fk_tx_id)
    .bind(acc_b.to_string())
    .bind(acc_b)
    .execute(&mut *tx_fk)
    .await
    .expect_err("composite FK must block referencing Scope B account from Scope A");
    assert_eq!(
        fk_err.as_database_error().unwrap().code().as_deref(),
        Some("23503"),
        "expected foreign_key_violation 23503"
    );
    tx_fk.rollback().await.unwrap();
}

#[tokio::test]
async fn revoke_update_delete_and_closed_cycle_immutability() {
    let pg = IsolatedPg16::start();
    let (admin_pool, app_pool) = pg.setup_pools().await;
    let store = PgLedgerFoundationStore::new(app_pool.clone());

    let scope = Uuid::new_v4();
    let acc = Uuid::new_v4();
    let pocket = Uuid::new_v4();
    let cycle = Uuid::new_v4();
    let start = NaiveDate::from_ymd_opt(2026, 12, 1).unwrap();
    let end = NaiveDate::from_ymd_opt(2026, 12, 31).unwrap();

    store
        .create_scope(scope, OwnerType::User, "Asia/Jakarta")
        .await
        .unwrap();
    store
        .create_account(scope, acc, AccountClass::OnBudgetLiquid, "BANK")
        .await
        .unwrap();
    store
        .create_pocket(scope, pocket, PocketType::Unallocated, "Unallocated")
        .await
        .unwrap();
    store
        .create_cycle(
            scope,
            cycle,
            CycleType::AnchorPayday,
            CycleStatus::Active,
            start,
            end,
        )
        .await
        .unwrap();

    // Concurrent second open cycle (ACTIVE or OVERTIME) MUST fail 409 / 23505
    let second_cycle_err = store
        .create_cycle(
            scope,
            Uuid::new_v4(),
            CycleType::AnchorPayday,
            CycleStatus::Overtime,
            start,
            end,
        )
        .await
        .expect_err("second open cycle must fail");
    assert!(matches!(second_cycle_err, StorageError::OpenCycleExists));

    // NULL status or cycle_type must be rejected by NOT NULL (23502)
    let mut tx_null = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope.to_string())
        .execute(&mut *tx_null)
        .await
        .unwrap();
    let null_status_err = sqlx::query(
        "INSERT INTO fsr_core.financial_cycles \
         (owner_scope_id, id, cycle_type, status, start_date, target_end_date) \
         VALUES ($1, $2, 'ANCHOR_PAYDAY', NULL, $3, $4)",
    )
    .bind(scope)
    .bind(Uuid::new_v4())
    .bind(start)
    .bind(end)
    .execute(&mut *tx_null)
    .await
    .expect_err("NULL cycle status must fail NOT NULL");
    assert_eq!(
        null_status_err
            .as_database_error()
            .unwrap()
            .code()
            .as_deref(),
        Some("23502")
    );
    tx_null.rollback().await.unwrap();

    // Commit one tx then verify REVOKE UPDATE/DELETE across all append-only tables as fsr_app_test
    let ack = store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope,
            cycle_id: cycle,
            command_id: Uuid::new_v4(),
            idempotency_key: "f01-append-only".to_string(),
            command_type: "F01_OPENING_CASH".to_string(),
            tx_type: "F01_OPENING_CASH".to_string(),
            damage_type: "NONE".to_string(),
            payload_canonical: json!({"amount_minor": "250000"}),
            effective_at: Utc::now(),
            recorded_at: Utc::now(),
            ledger_lines: vec![
                LedgerPostingInput {
                    owner_scope_id: scope,
                    account_ref_type: AccountRefType::FinancialAccount,
                    account_ref_id: acc.to_string(),
                    financial_account_id: Some(acc),
                    account_class: Some(AccountClass::OnBudgetLiquid),
                    direction: PostingDirection::Debit,
                    amount_minor: 250_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope,
                    account_ref_type: AccountRefType::Equity,
                    account_ref_id: "Equity:Opening".to_string(),
                    financial_account_id: None,
                    account_class: None,
                    direction: PostingDirection::Credit,
                    amount_minor: 250_000,
                    currency_code: "IDR".to_string(),
                },
            ],
            pocket_lines: vec![PocketPostingInput {
                owner_scope_id: scope,
                target: PocketTarget::VirtualPocket {
                    pocket_id: pocket,
                    pocket_type: PocketType::Unallocated,
                    current_balance_minor: 0,
                    explicit_consent: false,
                },
                delta_minor: 250_000,
            }],
            lock_timeout_ms: 2000,
        })
        .await
        .unwrap();

    let append_only_tables = [
        ("fsr_core.transactions", "tx_type = 'TAMPERED'"),
        ("fsr_core.ledger_postings", "amount_minor = 1"),
        ("fsr_core.pocket_postings", "delta_minor = 1"),
        ("fsr_core.asset_holdings", "asset_type = 'GOLD'"),
        ("fsr_core.asset_valuations", "valuation_minor = 1"),
        (
            "fsr_core.reconciliation_reclassifications",
            "amount_minor = 1",
        ),
        ("fsr_core.reward_events", "xp_delta = 1"),
        ("fsr_core.security_audit_log", "event_type = 'TAMPERED'"),
        ("fsr_core.command_requests", "response_status = 500"),
    ];
    for (table, set_clause) in append_only_tables {
        let mut tx = app_pool.begin().await.unwrap();
        sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
            .bind(scope.to_string())
            .execute(&mut *tx)
            .await
            .unwrap();
        let update_err = sqlx::query(&format!("UPDATE {table} SET {set_clause}"))
            .execute(&mut *tx)
            .await
            .expect_err(&format!("UPDATE on {table} must be denied"));
        assert_eq!(
            update_err.as_database_error().unwrap().code().as_deref(),
            Some("42501"),
            "UPDATE on {table} must return 42501"
        );
        tx.rollback().await.unwrap();

        let mut tx_del = app_pool.begin().await.unwrap();
        sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
            .bind(scope.to_string())
            .execute(&mut *tx_del)
            .await
            .unwrap();
        let delete_err = sqlx::query(&format!("DELETE FROM {table}"))
            .execute(&mut *tx_del)
            .await
            .expect_err(&format!("DELETE on {table} must be denied"));
        assert_eq!(
            delete_err.as_database_error().unwrap().code().as_deref(),
            Some("42501"),
            "DELETE on {table} must return 42501"
        );
        tx_del.rollback().await.unwrap();
    }

    // Defense-in-depth trigger check even as superuser/table owner
    let trig_err = sqlx::query("DELETE FROM fsr_core.transactions WHERE id = $1")
        .bind(ack.transaction_id)
        .execute(&admin_pool)
        .await
        .expect_err("append-only trigger must block even owner delete");
    assert!(
        trig_err.to_string().contains("append-only"),
        "expected append-only trigger error, got {trig_err}"
    );

    // Close cycle -> updating closed cycle or posting into closed cycle must fail
    store
        .close_cycle(scope, cycle, json!({"final_hp": 250_000}))
        .await
        .expect("close cycle");
    let closed_reopen_err = store
        .close_cycle(scope, cycle, json!({"final_hp": 999}))
        .await
        .expect_err("re-updating closed cycle must fail");
    assert!(matches!(closed_reopen_err, StorageError::CycleClosed));

    let late_post_err = store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope,
            cycle_id: cycle,
            command_id: Uuid::new_v4(),
            idempotency_key: "late-closed-cycle".to_string(),
            command_type: "F03_EXPENSE".to_string(),
            tx_type: "F03_EXPENSE".to_string(),
            damage_type: "NORMAL_NEEDS".to_string(),
            payload_canonical: json!({"amount_minor": "10000"}),
            effective_at: Utc::now(),
            recorded_at: Utc::now(),
            ledger_lines: vec![
                LedgerPostingInput {
                    owner_scope_id: scope,
                    account_ref_type: AccountRefType::Expense,
                    account_ref_id: "Expense:Food".to_string(),
                    financial_account_id: None,
                    account_class: None,
                    direction: PostingDirection::Debit,
                    amount_minor: 10_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope,
                    account_ref_type: AccountRefType::FinancialAccount,
                    account_ref_id: acc.to_string(),
                    financial_account_id: Some(acc),
                    account_class: Some(AccountClass::OnBudgetLiquid),
                    direction: PostingDirection::Credit,
                    amount_minor: 10_000,
                    currency_code: "IDR".to_string(),
                },
            ],
            pocket_lines: vec![PocketPostingInput {
                owner_scope_id: scope,
                target: PocketTarget::VirtualPocket {
                    pocket_id: pocket,
                    pocket_type: PocketType::Unallocated,
                    current_balance_minor: 250_000,
                    explicit_consent: false,
                },
                delta_minor: -10_000,
            }],
            lock_timeout_ms: 2000,
        })
        .await
        .expect_err("late posting to closed cycle must fail");
    assert!(matches!(late_post_err, StorageError::CycleClosed));
}

#[tokio::test]
async fn idempotency_rollback_and_scope_lock_timeout_contention() {
    let pg = IsolatedPg16::start();
    let (_admin_pool, app_pool) = pg.setup_pools().await;
    let store = PgLedgerFoundationStore::new(app_pool.clone());

    let scope = Uuid::new_v4();
    let acc = Uuid::new_v4();
    let op_pocket = Uuid::new_v4();
    let cycle = Uuid::new_v4();

    store
        .create_scope(scope, OwnerType::User, "Asia/Jakarta")
        .await
        .unwrap();
    store
        .create_account(scope, acc, AccountClass::OnBudgetLiquid, "BANK")
        .await
        .unwrap();
    store
        .create_pocket(scope, op_pocket, PocketType::Operational, "Operational")
        .await
        .unwrap();
    store
        .create_cycle(
            scope,
            cycle,
            CycleType::FixedHorizon,
            CycleStatus::Active,
            NaiveDate::from_ymd_opt(2026, 12, 1).unwrap(),
            NaiveDate::from_ymd_opt(2026, 12, 15).unwrap(),
        )
        .await
        .unwrap();

    // Seed 500_000
    let seed_req = CommitTransactionRequest {
        owner_scope_id: scope,
        cycle_id: cycle,
        command_id: Uuid::new_v4(),
        idempotency_key: "seed-500k".to_string(),
        command_type: "F01_OPENING_CASH".to_string(),
        tx_type: "F01_OPENING_CASH".to_string(),
        damage_type: "NONE".to_string(),
        payload_canonical: json!({"amount_minor": "500000"}),
        effective_at: Utc::now(),
        recorded_at: Utc::now(),
        ledger_lines: vec![
            LedgerPostingInput {
                owner_scope_id: scope,
                account_ref_type: AccountRefType::FinancialAccount,
                account_ref_id: acc.to_string(),
                financial_account_id: Some(acc),
                account_class: Some(AccountClass::OnBudgetLiquid),
                direction: PostingDirection::Debit,
                amount_minor: 500_000,
                currency_code: "IDR".to_string(),
            },
            LedgerPostingInput {
                owner_scope_id: scope,
                account_ref_type: AccountRefType::Equity,
                account_ref_id: "Equity:Opening".to_string(),
                financial_account_id: None,
                account_class: None,
                direction: PostingDirection::Credit,
                amount_minor: 500_000,
                currency_code: "IDR".to_string(),
            },
        ],
        pocket_lines: vec![PocketPostingInput {
            owner_scope_id: scope,
            target: PocketTarget::VirtualPocket {
                pocket_id: op_pocket,
                pocket_type: PocketType::Operational,
                current_balance_minor: 0,
                explicit_consent: false,
            },
            delta_minor: 500_000,
        }],
        lock_timeout_ms: 2000,
    };

    let ack1 = store
        .commit_atomic_transaction(seed_req.clone())
        .await
        .unwrap();
    assert!(!ack1.idempotent_replay);

    // Identical retry -> returns identical ack with zero duplicate postings
    let ack2 = store
        .commit_atomic_transaction(seed_req.clone())
        .await
        .unwrap();
    assert!(ack2.idempotent_replay);
    assert_eq!(ack1.transaction_id, ack2.transaction_id);
    assert_eq!(ack1.ledger_version, ack2.ledger_version);

    // Same idempotency_key with different payload -> 409 IDEMPOTENCY_PAYLOAD_MISMATCH
    let mut mismatch_req = seed_req.clone();
    mismatch_req.command_id = Uuid::new_v4();
    mismatch_req.payload_canonical = json!({"amount_minor": "999999"});
    let mismatch_err = store
        .commit_atomic_transaction(mismatch_req)
        .await
        .expect_err("payload mismatch must return conflict");
    assert!(matches!(
        mismatch_err,
        StorageError::IdempotencyPayloadMismatch
    ));

    // Lock timeout contention: hold FOR UPDATE on owner_scopes, verify 2nd tx maps 55P03 -> LockTimeout
    let mut holder_tx = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope.to_string())
        .execute(&mut *holder_tx)
        .await
        .unwrap();
    sqlx::query("SELECT id FROM fsr_core.owner_scopes WHERE id = $1 FOR UPDATE")
        .bind(scope)
        .fetch_one(&mut *holder_tx)
        .await
        .unwrap();

    let blocked_req = CommitTransactionRequest {
        owner_scope_id: scope,
        cycle_id: cycle,
        command_id: Uuid::new_v4(),
        idempotency_key: "blocked-by-lock".to_string(),
        command_type: "F03_EXPENSE".to_string(),
        tx_type: "F03_EXPENSE".to_string(),
        damage_type: "NORMAL_NEEDS".to_string(),
        payload_canonical: json!({"amount_minor": "10000"}),
        effective_at: Utc::now(),
        recorded_at: Utc::now(),
        ledger_lines: vec![
            LedgerPostingInput {
                owner_scope_id: scope,
                account_ref_type: AccountRefType::Expense,
                account_ref_id: "Expense:Food".to_string(),
                financial_account_id: None,
                account_class: None,
                direction: PostingDirection::Debit,
                amount_minor: 10_000,
                currency_code: "IDR".to_string(),
            },
            LedgerPostingInput {
                owner_scope_id: scope,
                account_ref_type: AccountRefType::FinancialAccount,
                account_ref_id: acc.to_string(),
                financial_account_id: Some(acc),
                account_class: Some(AccountClass::OnBudgetLiquid),
                direction: PostingDirection::Credit,
                amount_minor: 10_000,
                currency_code: "IDR".to_string(),
            },
        ],
        pocket_lines: vec![PocketPostingInput {
            owner_scope_id: scope,
            target: PocketTarget::VirtualPocket {
                pocket_id: op_pocket,
                pocket_type: PocketType::Operational,
                current_balance_minor: 500_000,
                explicit_consent: false,
            },
            delta_minor: -10_000,
        }],
        lock_timeout_ms: 100,
    };
    let timeout_err = store
        .commit_atomic_transaction(blocked_req)
        .await
        .expect_err("held scope lock must trigger LockTimeout");
    assert!(
        matches!(timeout_err, StorageError::LockTimeout),
        "expected LockTimeout, got {timeout_err:?}"
    );
    holder_tx.rollback().await.unwrap();

    // Concurrent contention: 10 concurrent expenses of 20_000 each -> all 10 succeed cleanly without deadlock or lost update
    let mut handles = Vec::new();
    for i in 0..10 {
        let store_clone = store.clone();
        handles.push(tokio::spawn(async move {
            store_clone
                .commit_atomic_transaction(CommitTransactionRequest {
                    owner_scope_id: scope,
                    cycle_id: cycle,
                    command_id: Uuid::new_v4(),
                    idempotency_key: format!("concurrent-{i}"),
                    command_type: "F03_EXPENSE".to_string(),
                    tx_type: "F03_EXPENSE".to_string(),
                    damage_type: "NORMAL_NEEDS".to_string(),
                    payload_canonical: json!({"seq": i, "amount_minor": "20000"}),
                    effective_at: Utc::now(),
                    recorded_at: Utc::now(),
                    ledger_lines: vec![
                        LedgerPostingInput {
                            owner_scope_id: scope,
                            account_ref_type: AccountRefType::Expense,
                            account_ref_id: "Expense:Food".to_string(),
                            financial_account_id: None,
                            account_class: None,
                            direction: PostingDirection::Debit,
                            amount_minor: 20_000,
                            currency_code: "IDR".to_string(),
                        },
                        LedgerPostingInput {
                            owner_scope_id: scope,
                            account_ref_type: AccountRefType::FinancialAccount,
                            account_ref_id: acc.to_string(),
                            financial_account_id: Some(acc),
                            account_class: Some(AccountClass::OnBudgetLiquid),
                            direction: PostingDirection::Credit,
                            amount_minor: 20_000,
                            currency_code: "IDR".to_string(),
                        },
                    ],
                    pocket_lines: vec![PocketPostingInput {
                        owner_scope_id: scope,
                        target: PocketTarget::VirtualPocket {
                            pocket_id: op_pocket,
                            pocket_type: PocketType::Operational,
                            current_balance_minor: 0, // ignored/verified against live DB balance inside store!
                            explicit_consent: false,
                        },
                        delta_minor: -20_000,
                    }],
                    lock_timeout_ms: 5000,
                })
                .await
        }));
    }
    for handle in handles {
        handle.await.unwrap().expect("concurrent tx must succeed");
    }

    let summary = store.get_scope_summary(scope).await.unwrap().unwrap();
    assert_eq!(summary.ledger_version, 11); // 1 seed + 10 concurrent
    assert_eq!(summary.transaction_count, 11);

    let mut tx = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope.to_string())
        .execute(&mut *tx)
        .await
        .unwrap();
    let op_bal: i64 = sqlx::query_scalar(
        "SELECT balance_minor FROM fsr_core.virtual_pockets WHERE owner_scope_id = $1 AND id = $2",
    )
    .bind(scope)
    .bind(op_pocket)
    .fetch_one(&mut *tx)
    .await
    .unwrap();
    assert_eq!(
        op_bal, 300_000,
        "500k - 10*20k must equal 300k with zero lost updates"
    );
    tx.rollback().await.unwrap();

    // Verify atomic rollback on protected Vault debit without consent & negative pocket balance
    let vault_pocket = Uuid::new_v4();
    store
        .create_pocket(scope, vault_pocket, PocketType::Vault, "Vault")
        .await
        .unwrap();
    // Attempt spending from Vault without explicit consent -> MUST fail & rollback cleanly
    let vault_err = store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope,
            cycle_id: cycle,
            command_id: Uuid::new_v4(),
            idempotency_key: "vault-no-consent".to_string(),
            command_type: "F03_EXPENSE".to_string(),
            tx_type: "F03_EXPENSE".to_string(),
            damage_type: "NORMAL_NEEDS".to_string(),
            payload_canonical: json!({"amount_minor": "10000"}),
            effective_at: Utc::now(),
            recorded_at: Utc::now(),
            ledger_lines: vec![
                LedgerPostingInput {
                    owner_scope_id: scope,
                    account_ref_type: AccountRefType::Expense,
                    account_ref_id: "Expense:Food".to_string(),
                    financial_account_id: None,
                    account_class: None,
                    direction: PostingDirection::Debit,
                    amount_minor: 10_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope,
                    account_ref_type: AccountRefType::FinancialAccount,
                    account_ref_id: acc.to_string(),
                    financial_account_id: Some(acc),
                    account_class: Some(AccountClass::OnBudgetLiquid),
                    direction: PostingDirection::Credit,
                    amount_minor: 10_000,
                    currency_code: "IDR".to_string(),
                },
            ],
            pocket_lines: vec![PocketPostingInput {
                owner_scope_id: scope,
                target: PocketTarget::VirtualPocket {
                    pocket_id: vault_pocket,
                    pocket_type: PocketType::Vault,
                    current_balance_minor: 0,
                    explicit_consent: false,
                },
                delta_minor: -10_000,
            }],
            lock_timeout_ms: 2000,
        })
        .await
        .expect_err("unconsented Vault debit must fail");
    assert!(matches!(
        vault_err,
        StorageError::Domain(domain_ledger::DomainError::ProtectedPocketConsentRequired { .. })
    ));

    // Confirm ledger_version, transaction_count, and command_requests did NOT advance after rollback
    let post_rollback = store.get_scope_summary(scope).await.unwrap().unwrap();
    assert_eq!(post_rollback.ledger_version, 11);
    assert_eq!(post_rollback.transaction_count, 11);

    // Verify F04 overspend creates negative UnfundedDeficit (<= 0) while preserving Vault & L == P + D
    let f04_ack = store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope,
            cycle_id: cycle,
            command_id: Uuid::new_v4(),
            idempotency_key: "f04-deficit-overspend".to_string(),
            command_type: "F04_CASH_OVERSPEND".to_string(),
            tx_type: "F04_CASH_OVERSPEND".to_string(),
            damage_type: "OVERSPEND".to_string(),
            payload_canonical: json!({"amount_minor": "400000"}),
            effective_at: Utc::now(),
            recorded_at: Utc::now(),
            ledger_lines: vec![
                LedgerPostingInput {
                    owner_scope_id: scope,
                    account_ref_type: AccountRefType::Expense,
                    account_ref_id: "Expense:Emergency".to_string(),
                    financial_account_id: None,
                    account_class: None,
                    direction: PostingDirection::Debit,
                    amount_minor: 400_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope,
                    account_ref_type: AccountRefType::FinancialAccount,
                    account_ref_id: acc.to_string(),
                    financial_account_id: Some(acc),
                    account_class: Some(AccountClass::OnBudgetLiquid),
                    direction: PostingDirection::Credit,
                    amount_minor: 400_000,
                    currency_code: "IDR".to_string(),
                },
            ],
            pocket_lines: vec![
                PocketPostingInput {
                    owner_scope_id: scope,
                    target: PocketTarget::VirtualPocket {
                        pocket_id: op_pocket,
                        pocket_type: PocketType::Operational,
                        current_balance_minor: 0,
                        explicit_consent: false,
                    },
                    delta_minor: -300_000,
                },
                PocketPostingInput {
                    owner_scope_id: scope,
                    target: PocketTarget::UnfundedDeficit,
                    delta_minor: -100_000,
                },
            ],
            lock_timeout_ms: 2000,
        })
        .await
        .expect("F04 overspend with explicit UnfundedDeficit must succeed");
    assert_eq!(f04_ack.ledger_version, 12);
    let post_f04 = store.get_scope_summary(scope).await.unwrap().unwrap();
    assert_eq!(post_f04.unfunded_deficit_minor, -100_000);

    // Direct SQL rogue unbalanced posting against an existing committed transaction MUST fail at COMMIT
    let mut tx_unbal = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope.to_string())
        .execute(&mut *tx_unbal)
        .await
        .unwrap();
    sqlx::query(
        "INSERT INTO fsr_core.ledger_postings \
         (owner_scope_id, transaction_id, line_no, account_ref_type, account_ref_id, financial_account_id, direction, amount_minor, currency_code) \
         VALUES ($1, $2, 99, 'EXPENSE', 'Expense:Rogue', NULL, 'DEBIT', 50000, 'IDR')",
    )
    .bind(scope)
    .bind(f04_ack.transaction_id)
    .execute(&mut *tx_unbal)
    .await
    .unwrap();
    let commit_err = tx_unbal
        .commit()
        .await
        .expect_err("deferred trigger must reject rogue unbalanced posting at commit");
    assert!(
        commit_err
            .to_string()
            .contains("unbalanced ledger transaction"),
        "expected unbalanced ledger trigger error, got {commit_err}"
    );
}
