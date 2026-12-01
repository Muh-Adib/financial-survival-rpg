---
name: spec-gate
description: Resolve conflicting or missing financial rules before implementation; use for new features, corrections, and architecture decisions.
---
# Spec gate
- Read relevant PRD sections, glossary, ADRs and existing tests. List explicit contract, open question, and affected invariants.
- Apply Grill Me only to genuine unresolved product decisions. Prefer answering questions from existing docs and code; for remaining conflict present options, trade-offs and a recommendation, one decision at a time. Never decide a protected-funds or ledger policy by guessing.
- Create a small acceptance spec with examples, failure cases and scope. Use existing PRD and ADRs rather than duplicate them.
- If blocked, record decision required and continue a separate ready slice. No edits to accepted ADRs without approval.
