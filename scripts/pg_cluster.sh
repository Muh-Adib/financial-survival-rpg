#!/usr/bin/env bash
set -euo pipefail

# W1-03 & W1-05 Isolated Local PostgreSQL 16 Cluster + RLS/REVOKE + Migration Verification
PG_BIN="/usr/lib/postgresql/16/bin"
PG_USER="postgres"
DATA_DIR="/tmp/fsr_pg16_data"
SOCK_DIR="/tmp/fsr_pg16_sock"
PORT="55432"
DB_NAME="fsr_test"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UP_SQL="$REPO_ROOT/backend/migrations/0001_initial_schema.up.sql"
DOWN_SQL="$REPO_ROOT/backend/migrations/0001_initial_schema.down.sql"

cmd="${1:-verify}"

init_start() {
  stop_cluster
  rm -rf "$DATA_DIR" "$SOCK_DIR"
  mkdir -p "$DATA_DIR" "$SOCK_DIR"
  "$PG_BIN/initdb" -D "$DATA_DIR" -U postgres --auth=trust --encoding=UTF8 --locale=C.UTF-8 >/dev/null
  "$PG_BIN/pg_ctl" -D "$DATA_DIR" -o "-k '$SOCK_DIR' -p $PORT -h 127.0.0.1" -l "$SOCK_DIR/pg.log" start
  psql -h 127.0.0.1 -p "$PORT" -U postgres -c "CREATE DATABASE $DB_NAME;" >/dev/null
}

stop_cluster() {
  if [ -d "$DATA_DIR" ] && [ -f "$DATA_DIR/postmaster.pid" ]; then
    "$PG_BIN/pg_ctl" -D "$DATA_DIR" -m immediate stop >/dev/null 2>&1 || true
  fi
}

verify_migrations_and_rls() {
  echo "[1/4] Applying forward migration 0001_initial_schema.up.sql..."
  psql -h 127.0.0.1 -p "$PORT" -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$UP_SQL" >/dev/null

  echo "[2/4] Verifying FORCE RLS isolation and REVOKE UPDATE/DELETE as non-superuser fsr_app..."
  PGPASSWORD=fsr_synthetic_local_only psql -h 127.0.0.1 -p "$PORT" -U fsr_app -d "$DB_NAME" -v ON_ERROR_STOP=1 <<'SQL'
BEGIN;
SET LOCAL app.owner_scope_id = 'scope_alpha';
INSERT INTO owner_scopes(id, owner_type, base_currency) VALUES ('scope_alpha', 'USER', 'IDR');
INSERT INTO financial_cycles(owner_scope_id, id, cycle_type, status, start_date, target_end_date)
VALUES ('scope_alpha', 'cyc_1', 'ANCHOR_PAYDAY', 'ACTIVE', '2026-12-01', '2026-12-31');
INSERT INTO transactions(owner_scope_id, id, cycle_id, tx_type, idempotency_key, payload_hash, effective_at, recorded_at, ledger_version)
VALUES ('scope_alpha', 'tx_1', 'cyc_1', 'OPENING_CASH', 'k1', 'h1', '2026-12-01T00:00:00+07:00', '2026-12-01T00:00:00+07:00', 1);
COMMIT;

-- Negative test 1: No context must see 0 rows (fail closed)
DO $$
DECLARE cnt INT;
BEGIN
  SELECT count(*) INTO cnt FROM owner_scopes;
  IF cnt <> 0 THEN
    RAISE EXCEPTION 'RLS leak without context: % rows', cnt;
  END IF;
END;
$$;

-- Negative test 2: Cross-scope query as scope_beta must see 0 rows of scope_alpha
BEGIN;
SET LOCAL app.owner_scope_id = 'scope_beta';
DO $$
DECLARE cnt INT;
BEGIN
  SELECT count(*) INTO cnt FROM transactions WHERE id = 'tx_1';
  IF cnt <> 0 THEN
    RAISE EXCEPTION 'Cross-scope RLS leak: % rows', cnt;
  END IF;
END;
$$;
COMMIT;

-- Negative test 3: Direct UPDATE/DELETE on append-only transactions MUST fail permission check
DO $$
BEGIN
  UPDATE transactions SET tx_type = 'TAMPERED' WHERE id = 'tx_1';
  RAISE EXCEPTION 'REVOKE UPDATE failed!';
EXCEPTION WHEN insufficient_privilege THEN
  NULL;
END;
$$;

DO $$
BEGIN
  DELETE FROM transactions WHERE id = 'tx_1';
  RAISE EXCEPTION 'REVOKE DELETE failed!';
EXCEPTION WHEN insufficient_privilege THEN
  NULL;
END;
$$;
SQL

  echo "[3/4] Testing rollback migration 0001_initial_schema.down.sql..."
  psql -h 127.0.0.1 -p "$PORT" -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$DOWN_SQL" >/dev/null
  tbl_count=$(psql -h 127.0.0.1 -p "$PORT" -U postgres -d "$DB_NAME" -tAc "SELECT count(*) FROM information_schema.tables WHERE table_schema='public';")
  if [ "$tbl_count" != "0" ]; then
    echo "Rollback left $tbl_count tables!" >&2
    exit 1
  fi

  echo "[4/4] Re-applying clean 0001_initial_schema.up.sql for runtime backend tests..."
  psql -h 127.0.0.1 -p "$PORT" -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$UP_SQL" >/dev/null
  echo "PG_MIGRATION_AND_RLS_OK (port=$PORT db=$DB_NAME)"
}

case "$cmd" in
  start) init_start ;;
  stop) stop_cluster ;;
  verify)
    init_start
    verify_migrations_and_rls
    ;;
  reset)
    psql -h 127.0.0.1 -p "$PORT" -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$DOWN_SQL" >/dev/null
    psql -h 127.0.0.1 -p "$PORT" -U postgres -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$UP_SQL" >/dev/null
    echo "PG_RESET_OK"
    ;;
  *)
    echo "Usage: $0 {start|stop|verify|reset}" >&2
    exit 1
    ;;
esac
