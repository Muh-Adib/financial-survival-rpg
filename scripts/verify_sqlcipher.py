#!/usr/bin/env python3
"""
W1-02 & W1-05 Native SQLCipher 4.5.6 Encryption, Fail-Closed, Key-Loss Re-Bootstrap,
FIFO Outbox, and Forward/Rollback Schema Migration Verification (Synthetic Data Only).
"""
from __future__ import annotations

import os
import secrets
import subprocess
import tempfile
from pathlib import Path


def run_sqlcipher(db_path: Path, hex_key: str, sql: str) -> subprocess.CompletedProcess[str]:
    script = f"PRAGMA key = \"x'{hex_key}'\";\n{sql}\n"
    return subprocess.run(
        ["sqlcipher", str(db_path)],
        input=script,
        capture_output=True,
        text=True,
        timeout=15,
    )


def main() -> None:
    ver = subprocess.run(["sqlcipher", "--version"], capture_output=True, text=True, check=True)
    print(f"SQLCipher CLI: {ver.stdout.strip()}")

    with tempfile.TemporaryDirectory(prefix="fsr_sqlcipher_") as tmp:
        db = Path(tmp) / "fsr_local.sqlite"
        key = secrets.token_hex(32)  # 256-bit CSPRNG ThisDeviceOnly key simulation
        wrong_key = secrets.token_hex(32)

        # 1. Forward migration v1 + encrypted outbox / cached snapshot
        mig_v1 = """
        CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY);
        INSERT INTO schema_migrations(version) VALUES (1);
        CREATE TABLE outbox_commands (
          command_id TEXT PRIMARY KEY,
          depends_on_command_id TEXT,
          idempotency_key TEXT NOT NULL UNIQUE,
          payload_json TEXT NOT NULL,
          status TEXT NOT NULL CHECK (status IN ('PENDING', 'ACKED', 'NEEDS_RECONCILIATION'))
        );
        CREATE TABLE local_lkp (
          key TEXT PRIMARY KEY,
          value_json TEXT NOT NULL
        );
        INSERT INTO outbox_commands VALUES
          ('cmd-1', NULL, 'idem-1', '{"tx":"EXPENSE","amount":"125000","note":"Warteg Siang"}', 'PENDING'),
          ('cmd-2', 'cmd-1', 'idem-2', '{"tx":"REALLOCATE","amount":"300000"}', 'PENDING');
        INSERT INTO local_lkp VALUES ('smoker_budget', '{"daily_max":"25000"}');
        """
        r1 = run_sqlcipher(db, key, mig_v1)
        assert r1.returncode == 0, r1.stderr

        # 2. Verify raw file on disk contains ZERO plaintext strings (encrypted ciphertext)
        raw = db.read_bytes()
        for leak in (b"SQLite format 3", b"Warteg Siang", b"smoker_budget", b"outbox_commands"):
            assert leak not in raw, f"PLAINTEXT LEAK DETECTED: {leak!r}"

        # 3. Fail-closed verification with wrong key
        r_bad = run_sqlcipher(db, wrong_key, "SELECT count(*) FROM outbox_commands;")
        assert r_bad.returncode != 0, "SECURITY FAILURE: wrong key succeeded!"

        # 4. Correct key read + FIFO causal chain check
        r_ok = run_sqlcipher(
            db,
            key,
            "SELECT command_id, coalesce(depends_on_command_id, 'ROOT') FROM outbox_commands ORDER BY rowid;",
        )
        assert r_ok.returncode == 0 and "cmd-1|ROOT" in r_ok.stdout and "cmd-2|cmd-1" in r_ok.stdout, r_ok.stdout

        # 5. W1-05 Forward v2 migration + rollback back to v1 preserving data
        r_v2 = run_sqlcipher(
            db,
            key,
            """
            ALTER TABLE outbox_commands ADD COLUMN retry_count INTEGER NOT NULL DEFAULT 0;
            INSERT INTO schema_migrations(version) VALUES (2);
            SELECT count(*) FROM outbox_commands WHERE retry_count = 0;
            """,
        )
        assert r_v2.returncode == 0 and "2" in r_v2.stdout, r_v2.stderr

        r_rollback = run_sqlcipher(
            db,
            key,
            """
            ALTER TABLE outbox_commands DROP COLUMN retry_count;
            DELETE FROM schema_migrations WHERE version = 2;
            SELECT count(*) FROM outbox_commands;
            """,
        )
        assert r_rollback.returncode == 0 and "2" in r_rollback.stdout, r_rollback.stderr

        # 6. Passphrase-encrypted quarantine export simulation + key-loss wipe
        export_enc = Path(tmp) / "quarantine_export.enc"
        subprocess.run(
            ["openssl", "enc", "-aes-256-cbc", "-pbkdf2", "-salt", "-in", str(db), "-out", str(export_enc), "-pass", "pass:synthetic-passphrase"],
            check=True,
        )
        assert export_enc.exists() and export_enc.stat().st_size > 0

        # Simulate key loss -> fail-closed -> explicit wipe -> re-bootstrap clean DB
        db.unlink()
        new_key = secrets.token_hex(32)
        r_reboot = run_sqlcipher(db, new_key, "CREATE TABLE outbox_commands (command_id TEXT PRIMARY KEY); SELECT count(*) FROM outbox_commands;")
        assert r_reboot.returncode == 0 and r_reboot.stdout.strip().splitlines()[-1] == "0", r_reboot.stdout

        print("SQLCIPHER_VERIFICATION_OK: 256-bit encryption, 0 plaintext leaks, wrong-key fail closed, FIFO chain, v1->v2->v1 migration rollback, quarantine export & key-loss re-bootstrap passed.")


if __name__ == "__main__":
    main()
