---
name: test-and-review
description: Test-first implementation, systematic debugging, small diffs and regression verification.
---
# Test and review
1. Run baseline: PYTHONPATH=src python -m unittest discover -s tests -v. Record command, exit status and count; investigate any baseline failure.
2. For behavior changes, add a precise failing regression test before implementation where possible. Make the smallest change; avoid unrelated refactors and dependencies.
3. Run targeted tests then complete suite; use temporary SQLite database, synthetic fixtures and deterministic dates. Never weaken assertions or skip failures to pass.
4. Debug root cause using actual traceback and minimal reproduction; verify failure mode, not just happy path.
5. Review diff against acceptance criteria, invariants, scope, race conditions, errors and security. Compare baseline and post-change results. If runner unavailable, mark untested and leave draft PR; no merge.
