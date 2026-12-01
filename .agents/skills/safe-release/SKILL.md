---
name: safe-release
description: Review and verify the exact change before commit, merge or release claims; stop when security or test gates fail.
---
# Safe release
- Confirm clean candidate branch based on latest main; inspect existing PRs, never overwrite or force-push.
- Check diff for secrets, personal data, risky external dependencies, protected ledger rules, migrations and compatibility. Never expose trusted-local prototype via public API.
- Require actual successful regression command on exact candidate, relevant acceptance cases, review, and no unresolved critical findings before merge. If any gate unavailable, keep draft PR and explicitly list blockers.
- Record commit/PR URL, test evidence, changed files, known gaps and next item. Verify remote state after merge. No deployment claims without environment health/build evidence; deployment itself requires authorization.
