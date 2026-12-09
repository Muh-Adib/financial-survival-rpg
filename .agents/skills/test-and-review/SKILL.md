---
name: test-and-review
description: TDD, systematic root-cause debugging, isolated real PostgreSQL + Flutter + shared JSON golden corpus verification, and Python frozen oracle parity.
---
# Test and Review (WP0 Stack: Rust/PostgreSQL + Flutter + Frozen Python Oracle)
- **Trigger:** Any authorized test harness, backend/mobile implementation, bug fix, or regression verification (`W1+`). (Do NOT run unapproved runtime spikes in `REVIEW_ONLY`.)
- **Mandatory Workflow:**
  1. **Baseline & Shared Golden Corpus:** Reference `src/financial_survival/` Python suite (`PYTHONPATH=src python3 -m unittest discover -s tests -v`) strictly as frozen historical oracle, documenting explicit policy deltas (`D13–D56`, e.g., Fixed Horizon `+1` vs `engine.py:148`). Validate Rust, Dart preview, and static TS Web Prologue against the single shared JSON golden corpus (`W1-04`).
  2. **Test-First & Real DB Proof:** Write failing regression test first where practical. Backend financial writes MUST run against **real isolated PostgreSQL** (testing `FORCE ROW LEVEL SECURITY`, `REVOKE UPDATE/DELETE`, concurrency lock contention, rollback, idempotency, migrations), never SQLite or mocks alone. Flutter MUST run unit, widget, golden, accessibility (`200%` scale), and integration tests.
  3. **Debugging & Integrity:** Reproduce with exact failing command/traceback; never skip, mock away, or weaken assertions to turn CI green; use synthetic data only.
- **Output:** Exact commit SHA, executed commands, exit codes, raw summary counts, and explicit untested/blocked hardware gaps.
