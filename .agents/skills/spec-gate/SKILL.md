---
name: spec-gate
description: Resolve conflicting or missing financial, architecture, or scope rules against D01–D60 and WP0 before implementation; stop at unresolved owner gates.
---
# Spec Gate (WP0 Reconciled)
- **Trigger:** Any conflicting rule, missing requirement, or unapproved policy encountered during planning or authorized implementation.
- **Inputs:** `docs/wp0/README.md`, `PRODUCT-REQUIREMENTS.md`, `DOMAIN-AND-POSTING.md`, `ARCHITECTURE-SECURITY.md`, `OWNER-DECISION-PACKET.md` (`OD-01`–`OD-10`), `TRACEABILITY-MATRIX.md`, `ADR-AMENDMENTS.md`, and `docs/adr/adr_0001..0013`.
- **Procedure:**
  1. Check existing `D01`–`D60` decisions and WP0 specs before asking anything; do NOT reopen or re-grill `D01`–`D60`.
  2. List explicit contract, affected `D`/`R`/`F`/`ADR` IDs, and impacted work items.
  3. Escalate ONLY genuinely unresolved material policy choices (or `OD-01`–`OD-10`) with concise options, trade-offs, and a recommended default. Never guess protected-funds, overdraft, reconciliation, or scope deletion policy.
- **Output / Stop Condition:** Small acceptance spec with golden vectors and negative cases. If blocked by an unresolved `OD`/`B01–B07` gate or missing `G0`, mark `BLOCKED`, record exact resume condition on GitHub `#7`, and stop or pivot to an independent ready task.
