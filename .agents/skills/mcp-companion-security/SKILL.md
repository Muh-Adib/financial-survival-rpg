---
name: mcp-companion-security
description: Deterministic offline Financial Companion, LKP portability, RFC 8707 aud=mcp-gateway isolation, draft sanitization, and OJK/medical guardrails.
---
# Companion & MCP Security (`ADR-0012` / `D09.1` / `D17` / `D27.2`)
- **Trigger:** Tasks `W6-01`, `W6-02`, `W6-03`, `W7-02`, `W7-03` (after `G0` + dependencies).
- **Inputs:** `docs/wp0/GAME-UX-COMPANION.md`, `ARCHITECTURE-SECURITY.md`, `docs/adr/adr_0012_consent_scoped_companion_and_mcp.md`.
- **Mandatory Rules:**
  1. **Offline Deterministic Core:** Insights & isolated what-if simulations read acknowledged snapshots with freshness stamps, use exact `W1-04` domain formulas, and work 100% without external AI or paid inference.
  2. **Token & Scope Isolation (`FND-09`):** MCP tokens MUST enforce OAuth 2.1 + RFC 8707 `aud=mcp-gateway`; `/v1/commands` MUST reject `aud=mcp-gateway`. Default scope is read-only; `simulate_scenario` reads strictly token-consented fields.
  3. **Prompt Injection & Ethics (`FND-09`, `FND-22`):** `draft:write` strips HTML/active markdown links, rejects non-allowlisted URLs, enforces queue caps, and tags *"Draft dari AI Eksternal — Belum Diverifikasi"*. Hard abstention on regulated personalized **OJK financial/investment product advice** and **medical diagnoses**. Zero auto-ledger/XP writes; LKP stays local-encrypted by default with explicit device-loss disclosure.
- **Evidence & Stop Condition:** Token audience-confusion tests, prompt injection tests, OJK/medical abstention tests, D17 smoker persona tone rubric. Stop on any unconsented data exposure or ledger write path.
