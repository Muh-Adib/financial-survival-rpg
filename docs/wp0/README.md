# WP0 master specification — review candidate
Date: 2026-12-08 | Owner authorization: D60 C | Source decision checkpoint: 0d361b545e20878cd4a7d10627aad67adfec02eb
Status: DOCUMENTATION CANDIDATE / ENGINEERING NO-GO until independent review and explicit owner approval.

This package consolidates accepted decisions, not implemented software. Start here. [Owner decisions](../discovery/PRODUCT-DISCOVERY.md) retain the complete history. [Initial handoff](../discovery/WP0-SPECIFICATION-HANDOFF.md) is a historical seed. [PRD v1](../prd_technical_blueprint_v1.md), [glossary](../GLOSSARY.md), ADR0001–0007, README, IMPLEMENTATION_PLAN and DEV_QUEUE are retained as historical source evidence. Do not follow their superseded instructions. Decisions override conflicting clauses only; unchanged baseline requirements remain. No document silently authorizes scope cuts or technology changes.

| File | Responsibility |
|---|---|
| [PRODUCT-REQUIREMENTS](PRODUCT-REQUIREMENTS.md) | Product contract, scope, requirements and UX |
| [DOMAIN-AND-POSTING](DOMAIN-AND-POSTING.md) | Financial invariants, command/posting matrix, lifecycles, examples and domain blockers |
| [ARCHITECTURE-SECURITY](ARCHITECTURE-SECURITY.md) | Architecture, conceptual schema, API/sync, threat model, MCP and operational contracts |
| [GAME-UX-COMPANION](GAME-UX-COMPANION.md) | GDD, design system, UX journeys, deterministic intelligence, skills and BYOA |
| [ADR-AMENDMENTS](ADR-AMENDMENTS.md) | Explicit clause replacements and historical ADR status; draft consolidated amendments |
| [DELIVERY-PLAN](DELIVERY-PLAN.md) | Master backlog, dependencies, acceptance criteria, release/validation gates |
| [REVIEW-AND-BLOCKERS](REVIEW-AND-BLOCKERS.md) | Traceability, author-side review findings, open blockers and owner gates |
| [OPEN-CONTRACT-PROPOSALS](OPEN-CONTRACT-PROPOSALS.md) | Concrete candidate resolutions for outstanding policy/engineering boundaries |
| [LOCAL-AGENT-HANDOFF](LOCAL-AGENT-HANDOFF.md) | Copyable master prompt and evidence workflow |

Status terms: ACCEPTED = explicitly selected owner policy; SPEC = derived requirement consistent with decisions; PROPOSED = engineering choice/threshold needing review or evidence; BLOCKED = unresolved material policy/permission/feasibility, no affected implementation; VERIFIED = actual evidence at exact SHA. Document presence is not implementation evidence. No runtimes executed, no market-fit claim, no sizing promise.

D57 B complete-product target remains; D58 C changes timing to gated early access of an agreed P0; D59 B minimum-cost-first initial host, no waiver of production gates. Conditional P1/P2 candidates are not unconditional release promises. D60 permits documentation and review only. No implementation, merge, deployments, infrastructure, paid services, automation, external participant recruitment or real financial data use. Independent specification review is a separate gate and cannot be certified by the document author.