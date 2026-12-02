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

## Flutter slices
Run `flutter analyze` and `flutter test` from mobile/. Record SDK version and real exit codes. For domain changes, use synthetic fixtures and compare exact journal results to the Python reference. For persistence test reopen, migration, rollback and concurrent/idempotent writes. Do not merge if Flutter tools are missing. Native platform build evidence is separate from widget tests.
