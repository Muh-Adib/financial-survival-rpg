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

    // Verify both fsr_app and effective runtime user (fsr_app_test) are genuinely least-privilege
    let role_row = sqlx::query(
        "SELECT current_user::text AS uname, session_user::text AS sname, \
                r.rolsuper, r.rolbypassrls, r.rolcreatedb, r.rolcreaterole, r.rolreplication, \
                has_schema_privilege(current_user, 'fsr_core', 'CREATE') AS can_create_schema, \
                has_database_privilege(current_user, current_database(), 'CREATE') AS can_create_db \
         FROM pg_roles r WHERE r.rolname = current_user",
    )
    .fetch_one(&app_pool)
    .await
    .expect("query effective runtime role flags");
    assert_eq!(role_row.get::<String, _>("uname"), "fsr_app_test");
    assert_eq!(role_row.get::<String, _>("sname"), "fsr_app_test");
    assert!(
        !role_row.get::<bool, _>("rolsuper"),
        "runtime role must NOT be superuser"
    );
    assert!(
        !role_row.get::<bool, _>("rolbypassrls"),
        "runtime role must NOT have BYPASSRLS"
    );
    assert!(
        !role_row.get::<bool, _>("rolcreatedb"),
        "runtime role must NOT have CREATEDB"
    );
    assert!(
        !role_row.get::<bool, _>("rolcreaterole"),
        "runtime role must NOT have CREATEROLE"
    );
    assert!(
        !role_row.get::<bool, _>("rolreplication"),
        "runtime role must NOT have REPLICATION"
    );
    assert!(
        !role_row.get::<bool, _>("can_create_schema"),
        "runtime role must NOT hold CREATE on fsr_core"
    );
    assert!(
        !role_row.get::<bool, _>("can_create_db"),
        "runtime role must NOT hold CREATE on database"
    );

    let fsr_app_row = sqlx::query(
        "SELECT r.rolsuper, r.rolbypassrls, r.rolcreatedb, r.rolcreaterole, r.rolreplication, r.rolinherit, \
                (SELECT COUNT(*) FROM pg_auth_members m WHERE m.member = r.oid) AS parent_count \
         FROM pg_roles r WHERE r.rolname = 'fsr_app'",
    )
    .fetch_one(&app_pool)
    .await
    .expect("query fsr_app attributes");
    assert!(!fsr_app_row.get::<bool, _>("rolsuper"));
    assert!(!fsr_app_row.get::<bool, _>("rolbypassrls"));
    assert!(!fsr_app_row.get::<bool, _>("rolcreatedb"));
    assert!(!fsr_app_row.get::<bool, _>("rolcreaterole"));
    assert!(!fsr_app_row.get::<bool, _>("rolreplication"));
    assert!(!fsr_app_row.get::<bool, _>("rolinherit"));
    assert_eq!(fsr_app_row.get::<i64, _>("parent_count"), 0);

    let runtime_memberships: Vec<String> = sqlx::query_scalar(
        "WITH RECURSIVE rg AS ( \
           SELECT m.roleid FROM pg_auth_members m JOIN pg_roles u ON u.oid = m.member WHERE u.rolname = current_user \
           UNION \
           SELECT m.roleid FROM pg_auth_members m JOIN rg ON rg.roleid = m.member \
         ) \
         SELECT r.rolname::text FROM rg JOIN pg_roles r ON r.oid = rg.roleid ORDER BY r.rolname",
    )
    .fetch_all(&app_pool)
    .await
    .expect("query transitive runtime role memberships");
    assert_eq!(
        runtime_memberships,
        vec!["fsr_app".to_string()],
        "runtime role must only inherit fsr_app and zero privileged roles"
    );

    for tbl in [
        "fsr_core.command_requests",
        "fsr_core.transactions",
        "fsr_core.ledger_postings",
        "fsr_core.pocket_postings",
        "fsr_core.asset_holdings",
        "fsr_core.asset_valuations",
        "fsr_core.reconciliation_reclassifications",
        "fsr_core.reward_events",
        "fsr_core.security_audit_log",
    ] {
        let priv_row = sqlx::query(
            "SELECT has_table_privilege(current_user, $1, 'UPDATE') AS can_u, \
                    has_table_privilege(current_user, $1, 'DELETE') AS can_d, \
                    has_table_privilege(current_user, $1, 'TRUNCATE') AS can_t",
        )
        .bind(tbl)
        .fetch_one(&app_pool)
        .await
        .unwrap();
        assert!(
            !priv_row.get::<bool, _>("can_u"),
            "{tbl} UPDATE must be false"
        );
        assert!(
            !priv_row.get::<bool, _>("can_d"),
            "{tbl} DELETE must be false"
        );
        assert!(
            !priv_row.get::<bool, _>("can_t"),
            "{tbl} TRUNCATE must be false"
        );
    }

    // Attempting SET LOCAL row_security = off as runtime role MUST fail closed (42501) on RLS tables
    let mut tx_rls_off = app_pool.begin().await.unwrap();
    sqlx::query("SET LOCAL row_security = off")
        .execute(&mut *tx_rls_off)
        .await
        .unwrap();
    let rls_off_err = sqlx::query_scalar::<_, i64>("SELECT COUNT(*) FROM fsr_core.transactions")
        .fetch_one(&mut *tx_rls_off)
        .await
        .expect_err("runtime role must NOT bypass RLS with row_security = off");
    assert_eq!(
        rls_off_err
            .as_database_error()
            .and_then(|e| e.code())
            .as_deref(),
        Some("42501"),
        "expected 42501 when runtime role attempts row_security = off"
    );
    tx_rls_off.rollback().await.unwrap();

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
    let close_ack = store
        .close_cycle(scope, cycle, 1, json!({"final_hp": 250_000}), 2000)
        .await
        .expect("close cycle");
    assert_eq!(close_ack.committed_ledger_version, 1);
    let closed_reopen_err = store
        .close_cycle(scope, cycle, 1, json!({"final_hp": 999}), 2000)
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

#[tokio::test]
async fn rejects_preexisting_unsafe_fsr_app_role_without_modifying_cluster_roles() {
    for (label, role_setup_sql, expect_super, expect_bypass, expect_inherit) in [
        (
            "superuser",
            "CREATE ROLE fsr_app NOLOGIN SUPERUSER;",
            true,
            false,
            true,
        ),
        (
            "bypassrls",
            "CREATE ROLE fsr_app NOLOGIN NOSUPERUSER BYPASSRLS;",
            false,
            true,
            true,
        ),
        (
            "inherited_pg_read_all_data",
            "CREATE ROLE fsr_app NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT NOBYPASSRLS; \
             GRANT pg_read_all_data TO fsr_app;",
            false,
            false,
            true,
        ),
        (
            "non_inherit_privileged_membership",
            "CREATE ROLE fsr_app NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS; \
             GRANT pg_read_all_data TO fsr_app;",
            false,
            false,
            false,
        ),
    ] {
        let pg = IsolatedPg16::start();
        let admin_pool = PgPoolOptions::new()
            .max_connections(2)
            .connect(&pg.admin_url)
            .await
            .expect("connect admin");

        sqlx::query("CREATE ROLE unrelated_cluster_role NOLOGIN NOSUPERUSER CREATEDB;")
            .execute(&admin_pool)
            .await
            .expect("create unrelated role");
        sqlx::raw_sql(role_setup_sql)
            .execute(&admin_pool)
            .await
            .expect("setup preexisting unsafe fsr_app");

        let err = PgLedgerFoundationStore::migrate_up(&admin_pool)
            .await
            .expect_err(&format!(
                "migration MUST fail closed for unsafe preexisting fsr_app ({label})"
            ));
        assert!(
            err.to_string().contains("fsr_app"),
            "error should mention fsr_app for {label}, got {err}"
        );

        let schema_exists: bool = sqlx::query_scalar(
            "SELECT EXISTS (SELECT 1 FROM information_schema.schemata WHERE schema_name = 'fsr_core')",
        )
        .fetch_one(&admin_pool)
        .await
        .unwrap();
        assert!(
            !schema_exists,
            "failed migration ({label}) must roll back without creating fsr_core"
        );

        let fsr_app_attrs = sqlx::query(
            "SELECT rolsuper, rolbypassrls, rolinherit FROM pg_roles WHERE rolname = 'fsr_app'",
        )
        .fetch_one(&admin_pool)
        .await
        .unwrap();
        assert_eq!(fsr_app_attrs.get::<bool, _>("rolsuper"), expect_super);
        assert_eq!(fsr_app_attrs.get::<bool, _>("rolbypassrls"), expect_bypass);
        assert_eq!(fsr_app_attrs.get::<bool, _>("rolinherit"), expect_inherit);

        let unrelated_createdb: bool = sqlx::query_scalar(
            "SELECT rolcreatedb FROM pg_roles WHERE rolname = 'unrelated_cluster_role'",
        )
        .fetch_one(&admin_pool)
        .await
        .unwrap();
        assert!(
            unrelated_createdb,
            "migration must not modify unrelated cluster roles"
        );
    }
}

#[tokio::test]
async fn idempotency_rejects_unchanged_json_with_altered_actual_postings() {
    let pg = IsolatedPg16::start();
    let (_admin_pool, app_pool) = pg.setup_pools().await;
    let store = PgLedgerFoundationStore::new(app_pool.clone());

    let scope = Uuid::new_v4();
    let acc1 = Uuid::new_v4();
    let acc2 = Uuid::new_v4();
    let op_pocket = Uuid::new_v4();
    let other_pocket = Uuid::new_v4();
    let cycle1 = Uuid::new_v4();
    let start = NaiveDate::from_ymd_opt(2026, 12, 1).unwrap();
    let end = NaiveDate::from_ymd_opt(2026, 12, 31).unwrap();

    store
        .create_scope(scope, OwnerType::User, "Asia/Jakarta")
        .await
        .unwrap();
    store
        .create_account(scope, acc1, AccountClass::OnBudgetLiquid, "BANK")
        .await
        .unwrap();
    store
        .create_account(scope, acc2, AccountClass::OnBudgetLiquid, "CASH")
        .await
        .unwrap();
    store
        .create_pocket(scope, op_pocket, PocketType::Operational, "Operational")
        .await
        .unwrap();
    store
        .create_pocket(scope, other_pocket, PocketType::Goal, "Goal")
        .await
        .unwrap();
    store
        .create_cycle(
            scope,
            cycle1,
            CycleType::FixedHorizon,
            CycleStatus::Active,
            start,
            end,
        )
        .await
        .unwrap();

    let fixed_effective_at = Utc::now();
    let base_req = CommitTransactionRequest {
        owner_scope_id: scope,
        cycle_id: cycle1,
        command_id: Uuid::new_v4(),
        idempotency_key: "idem-binding-key-1".to_string(),
        command_type: "F01_OPENING_CASH".to_string(),
        tx_type: "F01_OPENING_CASH".to_string(),
        damage_type: "NONE".to_string(),
        payload_canonical: json!({"client_note": "same-supplied-json", "amount_minor": "500000"}),
        effective_at: fixed_effective_at,
        recorded_at: fixed_effective_at,
        ledger_lines: vec![
            LedgerPostingInput {
                owner_scope_id: scope,
                account_ref_type: AccountRefType::FinancialAccount,
                account_ref_id: acc1.to_string(),
                financial_account_id: Some(acc1),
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
        .commit_atomic_transaction(base_req.clone())
        .await
        .unwrap();
    assert!(!ack1.idempotent_replay);

    // Same idempotency_key + identical supplied JSON, but altered ledger_lines/pocket_lines amount -> MUST fail 409
    let mut altered_amount = base_req.clone();
    altered_amount.ledger_lines[0].amount_minor = 900_000;
    altered_amount.ledger_lines[1].amount_minor = 900_000;
    altered_amount.pocket_lines[0].delta_minor = 900_000;
    let err_amount = store
        .commit_atomic_transaction(altered_amount)
        .await
        .expect_err("same key + same JSON + altered amount MUST reject");
    assert!(matches!(
        err_amount,
        StorageError::IdempotencyPayloadMismatch
    ));

    // Same key + identical JSON + altered tx_type -> MUST fail 409
    let mut altered_tx_type = base_req.clone();
    altered_tx_type.tx_type = "F02_INCOME".to_string();
    let err_tx_type = store
        .commit_atomic_transaction(altered_tx_type)
        .await
        .expect_err("same key + same JSON + altered tx_type MUST reject");
    assert!(matches!(
        err_tx_type,
        StorageError::IdempotencyPayloadMismatch
    ));

    // Same key + identical JSON + altered target account/pocket -> MUST fail 409
    let mut altered_target = base_req.clone();
    altered_target.ledger_lines[0].financial_account_id = Some(acc2);
    altered_target.ledger_lines[0].account_ref_id = acc2.to_string();
    altered_target.pocket_lines[0].target = PocketTarget::VirtualPocket {
        pocket_id: other_pocket,
        pocket_type: PocketType::Goal,
        current_balance_minor: 0,
        explicit_consent: false,
    };
    let err_target = store
        .commit_atomic_transaction(altered_target)
        .await
        .expect_err("same key + same JSON + altered target account/pocket MUST reject");
    assert!(matches!(
        err_target,
        StorageError::IdempotencyPayloadMismatch
    ));

    // Same key + identical JSON + altered cycle_id -> MUST fail 409
    let mut altered_cycle = base_req.clone();
    altered_cycle.cycle_id = Uuid::new_v4();
    let err_cycle = store
        .commit_atomic_transaction(altered_cycle)
        .await
        .expect_err("same key + same JSON + altered cycle_id MUST reject");
    assert!(matches!(
        err_cycle,
        StorageError::IdempotencyPayloadMismatch
    ));

    // Same key + identical JSON + altered command_id / command_type / effective_at / explicit_consent -> MUST fail 409
    let mut altered_cmd_id = base_req.clone();
    altered_cmd_id.command_id = Uuid::new_v4();
    assert!(matches!(
        store.commit_atomic_transaction(altered_cmd_id).await,
        Err(StorageError::IdempotencyPayloadMismatch)
    ));

    let mut altered_cmd_type = base_req.clone();
    altered_cmd_type.command_type = "F02_INCOME".to_string();
    assert!(matches!(
        store.commit_atomic_transaction(altered_cmd_type).await,
        Err(StorageError::IdempotencyPayloadMismatch)
    ));

    let mut altered_effective_at = base_req.clone();
    altered_effective_at.effective_at = fixed_effective_at + chrono::Duration::seconds(60);
    assert!(matches!(
        store.commit_atomic_transaction(altered_effective_at).await,
        Err(StorageError::IdempotencyPayloadMismatch)
    ));

    let mut altered_consent = base_req.clone();
    altered_consent.pocket_lines[0].target = PocketTarget::VirtualPocket {
        pocket_id: op_pocket,
        pocket_type: PocketType::Operational,
        current_balance_minor: 0,
        explicit_consent: true,
    };
    assert!(matches!(
        store.commit_atomic_transaction(altered_consent).await,
        Err(StorageError::IdempotencyPayloadMismatch)
    ));

    // Verify zero state changes occurred
    let summary = store.get_scope_summary(scope).await.unwrap().unwrap();
    assert_eq!(summary.ledger_version, 1);
    assert_eq!(summary.transaction_count, 1);
    let mut tx_chk = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope.to_string())
        .execute(&mut *tx_chk)
        .await
        .unwrap();
    let op_bal: i64 = sqlx::query_scalar(
        "SELECT balance_minor FROM fsr_core.virtual_pockets WHERE owner_scope_id = $1 AND id = $2",
    )
    .bind(scope)
    .bind(op_pocket)
    .fetch_one(&mut *tx_chk)
    .await
    .unwrap();
    assert_eq!(op_bal, 500_000);
    let cmd_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM fsr_core.command_requests WHERE owner_scope_id = $1",
    )
    .bind(scope)
    .fetch_one(&mut *tx_chk)
    .await
    .unwrap();
    assert_eq!(cmd_count, 1);
    tx_chk.rollback().await.unwrap();

    // Legitimate retry (including refreshed recorded_at / lock_timeout_ms) MUST still replay original ack
    let mut legit_retry = base_req.clone();
    legit_retry.recorded_at = fixed_effective_at + chrono::Duration::seconds(5);
    legit_retry.lock_timeout_ms = 5000;
    let ack_retry = store
        .commit_atomic_transaction(legit_retry)
        .await
        .expect("legitimate retry must preserve ack replay");
    assert!(ack_retry.idempotent_replay);
    assert_eq!(ack_retry.transaction_id, ack1.transaction_id);
    assert_eq!(ack_retry.ledger_version, ack1.ledger_version);
}

#[tokio::test]
async fn draft_cycle_rejects_financial_postings() {
    let pg = IsolatedPg16::start();
    let (_admin_pool, app_pool) = pg.setup_pools().await;
    let store = PgLedgerFoundationStore::new(app_pool.clone());

    let scope = Uuid::new_v4();
    let acc = Uuid::new_v4();
    let op_pocket = Uuid::new_v4();
    let draft_cycle = Uuid::new_v4();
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
        .create_pocket(scope, op_pocket, PocketType::Operational, "Operational")
        .await
        .unwrap();
    store
        .create_cycle(
            scope,
            draft_cycle,
            CycleType::FixedHorizon,
            CycleStatus::Draft,
            start,
            end,
        )
        .await
        .unwrap();

    let draft_err = store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope,
            cycle_id: draft_cycle,
            command_id: Uuid::new_v4(),
            idempotency_key: "draft-cycle-post".to_string(),
            command_type: "F01_OPENING_CASH".to_string(),
            tx_type: "F01_OPENING_CASH".to_string(),
            damage_type: "NONE".to_string(),
            payload_canonical: json!({"amount_minor": "100000"}),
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
                    amount_minor: 100_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope,
                    account_ref_type: AccountRefType::Equity,
                    account_ref_id: "Equity:Opening".to_string(),
                    financial_account_id: None,
                    account_class: None,
                    direction: PostingDirection::Credit,
                    amount_minor: 100_000,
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
                delta_minor: 100_000,
            }],
            lock_timeout_ms: 2000,
        })
        .await
        .expect_err("DRAFT cycle must reject financial posting");
    assert!(
        matches!(draft_err, StorageError::CycleDraftNotOpen),
        "expected CycleDraftNotOpen, got {draft_err}"
    );

    let draft_close_err = store
        .close_cycle(scope, draft_cycle, 0, json!({"final_hp": 0}), 2000)
        .await
        .expect_err("closing a DRAFT cycle directly must fail");
    assert!(
        matches!(draft_close_err, StorageError::CycleDraftNotOpen),
        "expected CycleDraftNotOpen on close_cycle(DRAFT), got {draft_close_err}"
    );

    // Direct SQL INSERT into transactions for a DRAFT cycle must ALSO fail via DB trigger
    let mut tx_sql = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope.to_string())
        .execute(&mut *tx_sql)
        .await
        .unwrap();
    let cmd_id = Uuid::new_v4();
    sqlx::query(
        "INSERT INTO fsr_core.command_requests \
         (owner_scope_id, idempotency_key, command_id, command_type, payload_sha256, response_status, response_body_json) \
         VALUES ($1, 'draft-sql-bypass', $2, 'RAW', '00', 200, '{}'::jsonb)",
    )
    .bind(scope)
    .bind(cmd_id)
    .execute(&mut *tx_sql)
    .await
    .unwrap();
    let sql_draft_err = sqlx::query(
        "INSERT INTO fsr_core.transactions \
         (owner_scope_id, id, cycle_id, command_id, tx_type, idempotency_key, effective_at, recorded_at, damage_type) \
         VALUES ($1, $2, $3, $4, 'RAW', 'draft-sql-bypass', now(), now(), 'NONE')",
    )
    .bind(scope)
    .bind(Uuid::new_v4())
    .bind(draft_cycle)
    .bind(cmd_id)
    .execute(&mut *tx_sql)
    .await
    .expect_err("DB trigger must reject direct SQL insert into DRAFT cycle");
    assert!(
        sql_draft_err.to_string().contains("draft cycle"),
        "expected DRAFT cycle trigger rejection, got {sql_draft_err}"
    );
    tx_sql.rollback().await.unwrap();

    // Direct SQL UPDATE transitioning DRAFT -> CLOSED must ALSO fail via DB trigger
    let mut tx_close_sql = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope.to_string())
        .execute(&mut *tx_close_sql)
        .await
        .unwrap();
    let sql_draft_close_err = sqlx::query(
        "UPDATE fsr_core.financial_cycles SET status = 'CLOSED', closed_snapshot_json = '{}'::jsonb \
         WHERE owner_scope_id = $1 AND id = $2",
    )
    .bind(scope)
    .bind(draft_cycle)
    .execute(&mut *tx_close_sql)
    .await
    .expect_err("DB trigger must reject direct SQL DRAFT -> CLOSED update");
    assert!(
        sql_draft_close_err.to_string().contains("draft cycle"),
        "expected DRAFT -> CLOSED trigger rejection, got {sql_draft_close_err}"
    );
    tx_close_sql.rollback().await.unwrap();
}

#[tokio::test]
async fn concurrent_cycle_close_and_post_prevent_stale_snapshot() {
    let pg = IsolatedPg16::start();
    let (_admin_pool, app_pool) = pg.setup_pools().await;
    let store = PgLedgerFoundationStore::new(app_pool.clone());

    let scope = Uuid::new_v4();
    let acc = Uuid::new_v4();
    let op_pocket = Uuid::new_v4();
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
        .create_pocket(scope, op_pocket, PocketType::Operational, "Operational")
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

    // Seed version 1
    store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope,
            cycle_id: cycle,
            command_id: Uuid::new_v4(),
            idempotency_key: "close-race-seed".to_string(),
            command_type: "F01_OPENING_CASH".to_string(),
            tx_type: "F01_OPENING_CASH".to_string(),
            damage_type: "NONE".to_string(),
            payload_canonical: json!({"amount_minor": "1000000"}),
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
                    amount_minor: 1_000_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope,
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
                owner_scope_id: scope,
                target: PocketTarget::VirtualPocket {
                    pocket_id: op_pocket,
                    pocket_type: PocketType::Operational,
                    current_balance_minor: 0,
                    explicit_consent: false,
                },
                delta_minor: 1_000_000,
            }],
            lock_timeout_ms: 2000,
        })
        .await
        .unwrap();

    // 1. close_cycle respects ADR-0008 owner_scopes FOR UPDATE lock timeout (55P03 -> LockTimeout)
    let mut lock_tx = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope.to_string())
        .execute(&mut *lock_tx)
        .await
        .unwrap();
    sqlx::query("SELECT id FROM fsr_core.owner_scopes WHERE id = $1 FOR UPDATE")
        .bind(scope)
        .fetch_one(&mut *lock_tx)
        .await
        .unwrap();
    let close_timeout_err = store
        .close_cycle(scope, cycle, 1, json!({"final_hp": 1_000_000}), 100)
        .await
        .expect_err("close_cycle must block on shared owner_scopes lock and time out");
    assert!(matches!(close_timeout_err, StorageError::LockTimeout));
    lock_tx.rollback().await.unwrap();

    // 2. Concurrent post + close race using tokio::join!:
    //    One task commits an expense (1 -> 2), the other attempts to close at stale expected_ledger_version = 1.
    //    Either close wins first (post rejects CycleClosed) OR post wins first (close rejects StaleCycleSnapshot).
    //    In ALL interleavings, a closed cycle NEVER has a snapshot ledger_version smaller than committed tx count.
    let expense_req = CommitTransactionRequest {
        owner_scope_id: scope,
        cycle_id: cycle,
        command_id: Uuid::new_v4(),
        idempotency_key: "close-race-expense".to_string(),
        command_type: "F03_EXPENSE".to_string(),
        tx_type: "F03_EXPENSE".to_string(),
        damage_type: "NORMAL_NEEDS".to_string(),
        payload_canonical: json!({"amount_minor": "50000"}),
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
                amount_minor: 50_000,
                currency_code: "IDR".to_string(),
            },
            LedgerPostingInput {
                owner_scope_id: scope,
                account_ref_type: AccountRefType::FinancialAccount,
                account_ref_id: acc.to_string(),
                financial_account_id: Some(acc),
                account_class: Some(AccountClass::OnBudgetLiquid),
                direction: PostingDirection::Credit,
                amount_minor: 50_000,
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
            delta_minor: -50_000,
        }],
        lock_timeout_ms: 5000,
    };

    let store_post = store.clone();
    let store_close = store.clone();
    let (post_res, close_res) = tokio::join!(
        tokio::spawn(async move { store_post.commit_atomic_transaction(expense_req).await }),
        tokio::spawn(async move {
            store_close
                .close_cycle(scope, cycle, 1, json!({"final_hp": 1_000_000}), 5000)
                .await
        })
    );
    let post_res = post_res.unwrap();
    let close_res = close_res.unwrap();
    match (&post_res, &close_res) {
        (
            Ok(_),
            Err(StorageError::StaleCycleSnapshot {
                expected: 1,
                actual: 2,
            }),
        ) => {
            // Post committed first; stale close rejected and cycle stays ACTIVE until re-preview at v=2.
            let summary = store.get_scope_summary(scope).await.unwrap().unwrap();
            assert_eq!(summary.ledger_version, 2);
            assert_eq!(summary.transaction_count, 2);
            let close_v2 = store
                .close_cycle(scope, cycle, 2, json!({"final_hp": 950_000}), 5000)
                .await
                .expect("fresh close at v=2 must succeed");
            assert_eq!(close_v2.committed_ledger_version, 2);
        }
        (Err(StorageError::CycleClosed), Ok(close_ack)) => {
            // Close committed first at v=1; late concurrent post rejected CycleClosed.
            assert_eq!(close_ack.committed_ledger_version, 1);
            let summary = store.get_scope_summary(scope).await.unwrap().unwrap();
            assert_eq!(summary.ledger_version, 1);
            assert_eq!(summary.transaction_count, 1);
        }
        other => panic!("unexpected concurrent close/post outcome: {other:?}"),
    }

    // 3. Deterministic proof that an in-flight post waiting behind NO stale race still blocks stale close:
    //    Create a fresh scope & cycle, hold scope lock while verifying deterministic serialization & snapshot consistency.
    let scope2 = Uuid::new_v4();
    let acc2 = Uuid::new_v4();
    let pocket2 = Uuid::new_v4();
    let cycle2 = Uuid::new_v4();
    store
        .create_scope(scope2, OwnerType::User, "Asia/Jakarta")
        .await
        .unwrap();
    store
        .create_account(scope2, acc2, AccountClass::OnBudgetLiquid, "BANK")
        .await
        .unwrap();
    store
        .create_pocket(scope2, pocket2, PocketType::Operational, "Operational")
        .await
        .unwrap();
    store
        .create_cycle(
            scope2,
            cycle2,
            CycleType::FixedHorizon,
            CycleStatus::Active,
            start,
            end,
        )
        .await
        .unwrap();

    // Commit tx at v=1, then explicitly test stale close expected=0 -> rejected StaleCycleSnapshot
    store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope2,
            cycle_id: cycle2,
            command_id: Uuid::new_v4(),
            idempotency_key: "scope2-seed".to_string(),
            command_type: "F01_OPENING_CASH".to_string(),
            tx_type: "F01_OPENING_CASH".to_string(),
            damage_type: "NONE".to_string(),
            payload_canonical: json!({"amount_minor": "200000"}),
            effective_at: Utc::now(),
            recorded_at: Utc::now(),
            ledger_lines: vec![
                LedgerPostingInput {
                    owner_scope_id: scope2,
                    account_ref_type: AccountRefType::FinancialAccount,
                    account_ref_id: acc2.to_string(),
                    financial_account_id: Some(acc2),
                    account_class: Some(AccountClass::OnBudgetLiquid),
                    direction: PostingDirection::Debit,
                    amount_minor: 200_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope2,
                    account_ref_type: AccountRefType::Equity,
                    account_ref_id: "Equity:Opening".to_string(),
                    financial_account_id: None,
                    account_class: None,
                    direction: PostingDirection::Credit,
                    amount_minor: 200_000,
                    currency_code: "IDR".to_string(),
                },
            ],
            pocket_lines: vec![PocketPostingInput {
                owner_scope_id: scope2,
                target: PocketTarget::VirtualPocket {
                    pocket_id: pocket2,
                    pocket_type: PocketType::Operational,
                    current_balance_minor: 0,
                    explicit_consent: false,
                },
                delta_minor: 200_000,
            }],
            lock_timeout_ms: 2000,
        })
        .await
        .unwrap();

    let stale_err = store
        .close_cycle(scope2, cycle2, 0, json!({"final_hp": 0}), 2000)
        .await
        .expect_err("stale expected_ledger_version=0 must reject");
    assert!(matches!(
        stale_err,
        StorageError::StaleCycleSnapshot {
            expected: 0,
            actual: 1
        }
    ));

    // Confirm snapshot persisted in DB matches committed_ledger_version == scope.ledger_version
    let close_ok = store
        .close_cycle(scope2, cycle2, 1, json!({"final_hp": 200_000}), 2000)
        .await
        .unwrap();
    assert_eq!(close_ok.committed_ledger_version, 1);

    let mut tx_verify = app_pool.begin().await.unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope2.to_string())
        .execute(&mut *tx_verify)
        .await
        .unwrap();
    let row = sqlx::query(
        "SELECT status, closed_snapshot_json FROM fsr_core.financial_cycles \
         WHERE owner_scope_id = $1 AND id = $2",
    )
    .bind(scope2)
    .bind(cycle2)
    .fetch_one(&mut *tx_verify)
    .await
    .unwrap();
    assert_eq!(row.get::<String, _>("status"), "CLOSED");
    let snap: serde_json::Value = row.get("closed_snapshot_json");
    assert_eq!(snap["committed_ledger_version"], json!(1));
    tx_verify.rollback().await.unwrap();
}

#[tokio::test]
async fn pooled_connection_reuse_resets_transaction_local_scope_context() {
    let pg = IsolatedPg16::start();
    let (admin_pool, app_pool) = pg.setup_pools().await;
    let store = PgLedgerFoundationStore::new(app_pool.clone());

    let scope_a = Uuid::new_v4();
    let scope_b = Uuid::new_v4();
    let acc_a = Uuid::new_v4();
    let acc_b = Uuid::new_v4();
    let pocket_a = Uuid::new_v4();
    let cycle_a = Uuid::new_v4();
    let start = NaiveDate::from_ymd_opt(2026, 12, 1).unwrap();
    let end = NaiveDate::from_ymd_opt(2026, 12, 31).unwrap();

    store
        .create_scope(scope_a, OwnerType::User, "Asia/Jakarta")
        .await
        .unwrap();
    store
        .create_scope(scope_b, OwnerType::User, "Asia/Jakarta")
        .await
        .unwrap();
    store
        .create_account(scope_a, acc_a, AccountClass::OnBudgetLiquid, "BANK")
        .await
        .unwrap();
    store
        .create_account(scope_b, acc_b, AccountClass::OnBudgetLiquid, "CASH")
        .await
        .unwrap();
    store
        .create_pocket(scope_a, pocket_a, PocketType::Operational, "OpA")
        .await
        .unwrap();
    store
        .create_cycle(
            scope_a,
            cycle_a,
            CycleType::FixedHorizon,
            CycleStatus::Active,
            start,
            end,
        )
        .await
        .unwrap();
    store
        .commit_atomic_transaction(CommitTransactionRequest {
            owner_scope_id: scope_a,
            cycle_id: cycle_a,
            command_id: Uuid::new_v4(),
            idempotency_key: "pool-reuse-seed".to_string(),
            command_type: "F01_OPENING_CASH".to_string(),
            tx_type: "F01_OPENING_CASH".to_string(),
            damage_type: "NONE".to_string(),
            payload_canonical: json!({"amount_minor": "75000"}),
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
                    amount_minor: 75_000,
                    currency_code: "IDR".to_string(),
                },
                LedgerPostingInput {
                    owner_scope_id: scope_a,
                    account_ref_type: AccountRefType::Equity,
                    account_ref_id: "Equity:Opening".to_string(),
                    financial_account_id: None,
                    account_class: None,
                    direction: PostingDirection::Credit,
                    amount_minor: 75_000,
                    currency_code: "IDR".to_string(),
                },
            ],
            pocket_lines: vec![PocketPostingInput {
                owner_scope_id: scope_a,
                target: PocketTarget::VirtualPocket {
                    pocket_id: pocket_a,
                    pocket_type: PocketType::Operational,
                    current_balance_minor: 0,
                    explicit_consent: false,
                },
                delta_minor: 75_000,
            }],
            lock_timeout_ms: 2000,
        })
        .await
        .unwrap();

    // Force single-connection pool reuse so every transaction runs on the exact same pg_backend_pid()
    let pass = format!("reuse_{}", Uuid::new_v4().simple());
    sqlx::raw_sql(&format!(
        "CREATE ROLE fsr_reuse_test LOGIN PASSWORD '{pass}' NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT NOBYPASSRLS; \
         GRANT fsr_app TO fsr_reuse_test;"
    ))
    .execute(&admin_pool)
    .await
    .unwrap();
    let single_url = format!(
        "postgres://fsr_reuse_test:{pass}@127.0.0.1:{}/postgres",
        pg.port
    );
    let single_pool = PgPoolOptions::new()
        .max_connections(1)
        .min_connections(1)
        .connect(&single_url)
        .await
        .unwrap();

    // Tx 1: Scope A + COMMIT
    let mut tx1 = single_pool.begin().await.unwrap();
    let pid1: i32 = sqlx::query_scalar("SELECT pg_backend_pid()")
        .fetch_one(&mut *tx1)
        .await
        .unwrap();
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope_a.to_string())
        .execute(&mut *tx1)
        .await
        .unwrap();
    let tx1_count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM fsr_core.transactions")
        .fetch_one(&mut *tx1)
        .await
        .unwrap();
    assert_eq!(tx1_count, 1);
    tx1.commit().await.unwrap();

    // Tx 2: Reused physical backend connection WITHOUT setting scope -> GUC MUST be cleared after COMMIT
    let mut tx2 = single_pool.begin().await.unwrap();
    let pid2: i32 = sqlx::query_scalar("SELECT pg_backend_pid()")
        .fetch_one(&mut *tx2)
        .await
        .unwrap();
    assert_eq!(pid1, pid2, "must reuse the exact same PG backend process");
    let raw_guc2: Option<String> =
        sqlx::query_scalar("SELECT NULLIF(current_setting('app.owner_scope_id', true), '')")
            .fetch_one(&mut *tx2)
            .await
            .unwrap();
    let fn_guc2: Option<Uuid> = sqlx::query_scalar("SELECT fsr_core.fn_current_owner_scope_id()")
        .fetch_one(&mut *tx2)
        .await
        .unwrap();
    assert_eq!(raw_guc2, None, "GUC must reset to NULL after COMMIT");
    assert_eq!(fn_guc2, None);
    let scopes2: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM fsr_core.owner_scopes")
        .fetch_one(&mut *tx2)
        .await
        .unwrap();
    let txs2: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM fsr_core.transactions")
        .fetch_one(&mut *tx2)
        .await
        .unwrap();
    assert_eq!(scopes2, 0);
    assert_eq!(txs2, 0);
    tx2.rollback().await.unwrap();

    // Tx 3: Scope A + ROLLBACK
    let mut tx3 = single_pool.begin().await.unwrap();
    let pid3: i32 = sqlx::query_scalar("SELECT pg_backend_pid()")
        .fetch_one(&mut *tx3)
        .await
        .unwrap();
    assert_eq!(pid1, pid3);
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope_a.to_string())
        .execute(&mut *tx3)
        .await
        .unwrap();
    let accs3: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM fsr_core.financial_accounts")
        .fetch_one(&mut *tx3)
        .await
        .unwrap();
    assert_eq!(accs3, 1);
    tx3.rollback().await.unwrap();

    // Tx 4: Reused physical backend connection WITHOUT setting scope -> GUC MUST be cleared after ROLLBACK
    let mut tx4 = single_pool.begin().await.unwrap();
    let pid4: i32 = sqlx::query_scalar("SELECT pg_backend_pid()")
        .fetch_one(&mut *tx4)
        .await
        .unwrap();
    assert_eq!(pid1, pid4);
    let fn_guc4: Option<Uuid> = sqlx::query_scalar("SELECT fsr_core.fn_current_owner_scope_id()")
        .fetch_one(&mut *tx4)
        .await
        .unwrap();
    assert_eq!(fn_guc4, None, "GUC must reset to NULL after ROLLBACK");
    let accs4: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM fsr_core.financial_accounts")
        .fetch_one(&mut *tx4)
        .await
        .unwrap();
    assert_eq!(accs4, 0);
    tx4.rollback().await.unwrap();

    // Tx 5: Reused connection switched to Scope B -> sees ONLY Scope B's account (0 from Scope A)
    let mut tx5 = single_pool.begin().await.unwrap();
    let pid5: i32 = sqlx::query_scalar("SELECT pg_backend_pid()")
        .fetch_one(&mut *tx5)
        .await
        .unwrap();
    assert_eq!(pid1, pid5);
    sqlx::query("SELECT set_config('app.owner_scope_id', $1, true)")
        .bind(scope_b.to_string())
        .execute(&mut *tx5)
        .await
        .unwrap();
    let visible_accs_b: Vec<Uuid> =
        sqlx::query_scalar("SELECT id FROM fsr_core.financial_accounts")
            .fetch_all(&mut *tx5)
            .await
            .unwrap();
    assert_eq!(visible_accs_b, vec![acc_b]);
    let visible_txs_b: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM fsr_core.transactions")
        .fetch_one(&mut *tx5)
        .await
        .unwrap();
    assert_eq!(visible_txs_b, 0);
    tx5.commit().await.unwrap();
}
