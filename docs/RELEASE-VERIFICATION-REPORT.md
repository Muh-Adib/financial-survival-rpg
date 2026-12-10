# Release Verification & Independent QA Report (`W8-01`–`W9-02a`, Gates `G0`–`G6a`)

- **Branch:** `feat/full-product-delivery` (branched from locked WP0 `docs/wp0-closure-remediation`)
- **Owner Decisions Locked (`2026-12-10`):** `OD-01`–`OD-10` Option A / Recommended approved; full `W1`–`W10` implementation executed with zero dropped capabilities.
- **External Gate Boundaries Preserved:** Live cloud VPS provisioning (`B05` / `OD-09`), physical Android/iOS USB hardware run (`ENV-DEVICE-01` / `B03b`), consented human closed pilot (`G6b` / `W9-02b`), and Public Early Access release (`G6c` / `W9-02c`) remain cleanly gated for human/hardware availability.

## 1. Cross-Runtime Financial & Security Verification Matrix

| Layer / Work Item | Tool / Environment | Verified Command & Result |
|---|---|---|
| `W1-01` Reference Oracle | Python 3.12 (untouched `src/financial_survival/`) | `PYTHONPATH=src pytest -q` -> **`29 passed in 8.26s`** (`W1-01-REFERENCE-BASELINE-DELTAS.md` logged) |
| `W1-04` Shared Golden Corpus | `spec/golden/validate_corpus.py` | **`52` canonical cases (`F01–F40` + `12` sub-cases) + `6` edge vectors** verified (`Dr==Cr`, `L==P+D`) |
| `W1-02`/`W1-05` SQLCipher | `SQLCipher 4.5.6 community` | `python3 scripts/verify_sqlcipher.py` -> **`SQLCIPHER_VERIFICATION_OK`** (256-bit key, 0 plaintext leaks, wrong-key fail closed, FIFO chain, `v1->v2->v1` rollback, `openssl` quarantine export, key-loss reboot) |
| `W1-03`/`W1-05` PostgreSQL 16 Schema | `PostgreSQL 16.16` (ephemeral cluster `:55432`) | `bash scripts/pg_cluster.sh verify` -> **`PG_MIGRATION_AND_RLS_OK`** (`30+` tables `FORCE RLS`, non-superuser `fsr_app`, `REVOKE UPDATE/DELETE`, full `down.sql` rollback & re-apply) |
| `W2`–`W7`, `W10` Rust Modular Monolith | `cargo 1.100.0` + real `PostgreSQL 16.16` | `cargo test --manifest-path backend/Cargo.toml` -> **`5 passed; 0 failed`** (all 52 corpus vectors, 1000-op property fuzz, 50-thread `FOR UPDATE` contention, negative RLS/REVOKE, UU PDP active erasure, Auth/Sync `409 STALE_PREVIEW` & `410` bootstrap, RPG anti-farming & `OD-05d` level recompute, Companion OJK/medical abstention & RFC 8707 `aud=mcp-gateway` `403` isolation, `PARTY`/`FXLot`/`CRAFT`) |
| `#8` / `W5-03` 2D & 2.5D Asset Pipeline | `Blender 4.0.2` (Cycles CPU ortho 2:1) + PIL | `blender -b -P render_isometric_assets.py && package_assets.py` -> **`ASSET_PIPELINE_OK: 29 verified assets`** (`.blend` + `.svg` sources -> centered PNGs + `1536x1536` atlas + SHA-256 `asset_manifest.v1.json`) |
| `W4-06` Browser Playable Prologue | `Node v22.23.5` (`BigInt` ES module / TS) | `node --test prologue/test/prologue.test.mjs` -> **`2 passed; 0 failed`** (`BigInt` overflow bounds, `Vault` preservation, `F34` split, `0` network uploads, checksummed handoff) |
| `W4`–`W6`, `W7-01`, `W10-03` Flutter UI | `Flutter 3.50.0` / `Dart 3.14.0` | `flutter analyze` (0 errors/warnings) & `flutter test -r expanded` (**`4 passed; 0 failed`**: 52 corpus parity, WCAG 2.1 AA `>=4.5:1` contrast, `200%` text scaling 0 overflow across all 5 tabs, `>=48px` targets, 7-zone Semantic List toggle, OTP/failed capture drop, OJK/D17 Companion, UU PDP step-up erasure) |

## 2. Measured Performance, Contention, Chaos Soak & Restore Drill (`docs/verification_metrics.v1.json`)
Executed on `2 vCPU / 7.8GiB RAM` DevBox against real `PostgreSQL 16.16` (`fsr_app`, `FORCE RLS`, `FOR UPDATE`):
- **Load Ramp (`W8-03` / `W9-01`):**
  - `1` concurrent request: `1/1 OK`, `0` errors, `p50 = 76.78 ms`
  - `10` concurrent requests: `10/10 OK`, `0` errors, `p50 = 477.95 ms`, `p95 = 602.83 ms`
  - `50` concurrent requests: `50/50 OK`, `0` errors, `p50 = 1488.47 ms`, `p95 = 2048.83 ms`, `p99 = 2077.04 ms`
  - `100` concurrent requests (`32` worker pool): `100/100 OK`, `0` errors, `p50 = 1291.24 ms`, `p95 = 1894.72 ms`, `p99 = 1970.48 ms`
- **`W9-02a` (`G6a`) 35-Day Synthetic Cycle & Chaos Verification:** `simulated_days = 35`, `cycles_traversed = 2`, `closed_snapshot_immutable_enforced = true`, `rpo_lost_transactions = 0`.
- **Real Encrypted Backup & Drop-DB Restore Drill (`W9-01` / `G5`):**
  - Pre-disaster ledger digest (`162|7415000`): `56edc657159b59e3a031acf598f9e97ec2d5083bfd03a690d1a1a2c8bc57c37e`
  - Cipher: `AES-256-CBC-PBKDF2` (`pg_dump` -> `openssl` -> `DROP DATABASE` -> `CREATE DATABASE` -> decrypt & restore)
  - Post-restore digest: `56edc657159b59e3a031acf598f9e97ec2d5083bfd03a690d1a1a2c8bc57c37e` (**100% Exact Parity**)
  - **Measured `RTO`:** **`1.89s`** | **Measured `RPO`:** **`0` lost transactions**

## 3. Gate Disposition (`G0`–`G6c`)
- **`G0`–`G6a` (Authoring, Domain, PG16, Sync, Flutter UI/A11y, 2.5D Assets, Load Ramp, Restore Drill, 35-Day Synthetic Soak):** **`VERIFIED_LOCAL`**
- **`G6b` (Physical Android `3GB RAM` USB Device + Consented Closed Cohort) & `G6c` (Live VPS Provisioning `B05` + Public Early Access):** **GATED ON EXTERNAL HARDWARE, VPS INFRASTRUCTURE & HUMAN CONSENT.**
