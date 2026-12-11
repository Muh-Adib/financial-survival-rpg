---
name: spec-gate
description: Resolve conflicting or missing financial, architecture, or scope rules against D01–D60 and WP0 before implementation; stop at unresolved owner gates.
---
# Spec Gate (WP0 Reconciled)
- **Trigger:** Any conflicting rule, missing requirement, or unapproved policy encountered during planning or authorized implementation.
- **Inputs (All Present at Current SHA):** `docs/wp0/README.md`, `PRODUCT-REQUIREMENTS.md`, `DOMAIN-AND-POSTING.md`, `ARCHITECTURE-SECURITY.md`, `OPEN-CONTRACT-PROPOSALS.md`, `OWNER-DECISION-PACKET.md` (`OD-01`–`OD-10`), `REVIEW-AND-BLOCKERS.md`, `TRACEABILITY-MATRIX.md`, `W0-01-B06-REVIEWED-VECTORS.md`, `ADR-AMENDMENTS.md`, `docs/ROADMAP.md`, `VERSIONING.md`, and `docs/adr/adr_0001..0013`.
- **Procedure:**
  1. Check existing `D01`–`D60` decisions (`docs/discovery/PRODUCT-DISCOVERY.md`) and reconciled WP0 specs above before asking anything; do NOT reopen or re-grill `D01`–`D60`.
  2. List explicit contract, affected `D`/`R`/`F`/`ADR` IDs, and impacted milestone/work items.
  3. Escalate ONLY genuinely unresolved material policy choices with concise options, trade-offs, and a recommended default. Never guess protected-funds, overdraft, reconciliation, or scope deletion policy.
- **Output / Stop Condition:** Small acceptance spec with golden vectors and negative cases. If blocked by an unresolved `B06`/`G0`/`B05` gate, mark `BLOCKED`, record exact resume condition on GitHub `#7`, and stop or pivot to an independent ready task.
