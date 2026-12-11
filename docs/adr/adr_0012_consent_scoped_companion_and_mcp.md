# ADR-0012: Consent-Scoped Personal Financial Companion & Secure Hybrid MCP

- **Status:** Adopted WP0 Baseline (Owner general GO `#7#issuecomment-7605515228` & Supervisor relay `#7#issuecomment-7607571582`; Subject to `B06` Exact-SHA Clearance)
- **Date:** 2026-12-10
- **Authority Decisions:** `D01 Addendum`, `D09`, `D09.1`, `D17`, `D27`, `D27.1`, `D27.2`

## Context
Users want actionable, context-aware insights and opportunity guidance without paying for first-party AI model inference (`D01 Addendum`), without sacrificing offline financial usefulness (`D09 C`), and without exposing ledger write authority or raw private notes to third-party AI prompts (`D27.2 C`).

## Decision
1. **Three-Tier Capability Model (`D09.1 C`):**
   - **Tier 1 (Mandatory P0 Offline):** Deterministic Companion rules, 7 independent health indicators, local Life Knowledge Profile (LKP), and local what-if simulator (`W6-01`, `W6-03`) operate 100% offline with zero AI API calls.
   - **Tier 2 (Mandatory P0 Portable):** Versioned `SKILL.md` templates and explicit user-previewed, timestamped context export packages (`W6-02`) compatible with manual pasting into user-owned assistants.
   - **Tier 3 (Optional Gated P1):** Self-hosted remote MCP gateway inside the Rust monolith (and/or local MCP bridge where supported) (`W7-02`, `W7-03`) only after provider/region/OAuth verification.
2. **MCP Security & Token Isolation (`D27.2 C` + `FND-09`):**
   - Enforce OAuth 2.1 + PKCE + **RFC 8707 Resource Indicators** with strict token audience separation (`aud = mcp-gateway`). Middleware on `/v1/commands` MUST reject any token carrying `aud = mcp-gateway`.
   - **Deny-by-default scopes:** Default MCP authorization grants read-only projections (`read_summary`, `read_debt_summary`, `read_goals`, `read_approved_context`, `read_skill_inventory`, `simulate_scenario`). `simulate_scenario` reads strictly the fields permitted by the token's approved read scopes (preventing consent bypass via simulation oracle).
   - **Sanitized Draft-Only Writes:** Optional `draft:write` scope (`draft_recovery_plan`, `draft_quest`, `draft_week_review`, `draft_schedule`) enforces plain-text strict sanitization (stripping active HTML/Markdown links, rejecting non-allowlisted URLs), bounded draft queue caps, rate limiting, and permanent UI provenance badge: *"Draft dari AI Eksternal [Client] — Belum Diverifikasi"*.
   - **Prohibited Capabilities:** MCP tools NEVER call SQL directly, NEVER mutate balances/journals/pockets/XP, NEVER read raw transaction memo dumps or freeform notes by default, and NEVER submit external job applications.
3. **Ethical & Regulatory Boundaries (`D17` + `FND-22`):**
   - Companion enforces nonjudgmental autonomy (D17 smoker example), explicit uncertainty/freshness, and **hard abstention** on regulated personalized investment advice, loan/gambling referrals, or medical diagnoses (OJK/healthcare referral boundary).

## Consequences
- **Positive:** Zero first-party LLM token burn, full offline continuity, strict protection against indirect prompt injection and confused-deputy token replay.
- **Trade-offs / Gates:** P1 MCP activation requires provider compatibility verification and adversarial security audit (`W7-02`, `W8-02`); revocation stops future access while transparently warning about already-disclosed context.
