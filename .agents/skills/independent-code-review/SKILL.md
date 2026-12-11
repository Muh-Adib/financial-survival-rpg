---
name: independent-code-review
description: Adversarial exact-SHA independent review against WP0 contracts, invariants, security boundaries, and negative tests; forbids self-certification.
---
# Independent Code & Spec Review (`D20` / `D32` / Issue `#7`)
- **Trigger:** Any `IN_REVIEW` PR, specification candidate, or gate evaluation (`G0`–`G6c`).
- **Mandatory Protocol:**
  1. **Strict Independence:** Never issue final `VERIFIED` or release approval for code/spec you authored yourself (`D20`). Inspect exact remote commit SHA; any new commit invalidates prior approval for changed risk.
  2. **Evidence Over Counts:** Reject "green build" or test count summaries without inspecting actual diff, real PostgreSQL/device execution logs, negative/adversarial cases (cross-owner IDs, overflow, concurrency, rollback, ack loss, prompt injection, wrong-key fail), and `D/R/F/ADR` traceability.
  3. **Structured Findings:** For every defect cite `Finding ID`, `Severity (Critical/High/Medium/Low)`, exact `file:line`, `Decision/Req/F ref`, `Impact`, `Remediation`, `Affected Tasks`, and `Acceptance Criteria`.
- **Verdicts & Stop Condition:** Issue `APPROVE`, `APPROVE WITH EXPLICIT CONDITIONS`, or `WITHHOLD` (`REQUEST CHANGES`). Withhold unconditionally if any critical financial invariant, security isolation, or silent data-loss gap remains open.
