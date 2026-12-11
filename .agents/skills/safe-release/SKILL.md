---
name: safe-release
description: Pre-commit, pre-merge, and G0–G6c gate verification enforcing exact-SHA evidence, independent review, security invariants, and zero unapproved deployments.
---
# Safe Release Gate (D20 / D32 / D57–D60 / ADR-0013)
- **Trigger:** Before committing, marking a task `VERIFIED`/`DONE`, requesting PR merge, or evaluating gates `G0`–`G6c`.
- **Mandatory Checks:**
  1. **Clean Base & Exact SHA:** Verify base branch, clean working tree, zero unrelated edits or force-pushes, and trace every test/review artifact to the **exact candidate commit SHA** (new commits invalidate prior sign-off for changed risk).
  2. **Security & Data Hygiene:** Zero secrets, tokens, real financial records, or unredacted sensitive logs in Git/CI/artifacts; verify `FORCE RLS`, dependency lockfiles, and backup restore proof (`G5`) before production steps.
  3. **Independent Review & Gate Discipline:** Authors NEVER self-approve final release gates (`D20`). Enforce separated `G6a` (synthetic full-cycle soak), `G6b` (consented closed pilot), and `G6c` (public Early Access GO), preserving `D57 B` zero-drop traceability.
- **Stop Condition:** If any critical financial, security, sync, accessibility, or restore gate is unverified or failing, keep PR `DRAFT`, record blockers and exact resume condition on Control Issue `#7`, and stop. Never merge, provision, or deploy without explicit Owner authorization.
