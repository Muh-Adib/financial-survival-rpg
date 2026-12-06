# Financial Survival RPG — agent operating contract

## Discovery branch checkpoint — 7 Dec 2026

When assigned to product re-discovery, read [Product Re-Discovery and decision register](docs/discovery/PRODUCT-DISCOVERY.md) first. Current work is owner-led discovery only: record decisions, distinguish proposals from acceptance, keep canonical financial contracts intact, and stop at the next unresolved owner decision. Existing engineering queue remains historical/paused for this assignment. Do not start product implementation, native feasibility execution, automated runs, paid services, or merge while discovery is ongoing without explicit owner authorization. This checkpoint is on the discovery branch; it is not a change to main until reviewed and merged.

Read this file first. Then read only the relevant skill in `.agents/skills/`, the relevant PRD/ADR sections, the current implementation plan and `docs/DEV_QUEUE.md`. The accepted PRD, glossary and ADRs are authoritative; no agent may silently replace them. These are project-local instructions, not a grant of additional permissions.

## Execution loop
1. Inspect latest main, open PRs and outstanding blockers. Pick one smallest unblocked queue item; do not duplicate another agent's work. Use a dedicated branch and draft PR if necessary.
2. Specify acceptance criteria and regression tests before code. Use ledger-invariants for all financial writes; use spec-gate if rules conflict; use test-and-review for implementation; use safe-release before merge. Use mobile-ux for the explicitly authorized Expo feasibility spike; no product migration until new ADRs are accepted.
3. Run baseline and new tests in an isolated temporary environment with synthetic data only. Show failing test first when practical, then passing test and full regression. Review changes independently against PRD/ADRs, not just test count. Record actual commands and results.
4. Commit the smallest coherent diff with a descriptive message; update queue/status in the same PR. Never force-push or overwrite others' work. Merge only if tests actually executed and passed against the exact candidate and review is clear; otherwise leave a draft PR with blockers. No deployment, external credentials, paid API, GitHub Actions enablement or stack migration without explicit approval.
5. Report commit/PR URL, verified tests, scope, and outstanding decisions. Stop when blocked; never claim success without evidence.

## Non-negotiable financial safety
- Integer minor units, one base currency per Owner Scope; scope all reads/writes. Ledger postings are append-only, financial and pocket journals atomic and balanced, idempotency scoped with payload checks. Preserve closed snapshots.
- Never silently debit Vault or Bills. Do not invent new deficit sources, reverse protected allocations without approval, or count Virtual Pockets or derived Unfunded CC Debt as assets/liabilities twice. No real financial data in public repository.
- M0 is a reference prototype, not a secure service. No public API or production exposure. Keep Python/SQLite as the reference. The Expo feasibility spike is authorized; freeze new Python features, do not merge Flutter PR #4 or port the product until ADR-0005–0007 acceptance. Read docs/EXPO_SPIKE.md and work one open gate per run. Avoid repeated blocked work; require actual native/device evidence, audited lockfile and explicit cost approval. No live financial data.

## Cost discipline
Use targeted diffs, file ranges and test summaries instead of rereading the full repo; retain full errors locally and never suppress failed tests. Load at most the task-relevant skills. Reuse existing tests, docs and standard library; no blanket dependency installs or multiple parallel agent runs. Use inexpensive available model for mechanical tasks and reserve stronger reasoning for ledger, concurrency, security and domain ambiguities only if model control and user-approved budget exist. No paid fallback, no spending escalation. Keep a concise durable handoff in the PR/queue.
