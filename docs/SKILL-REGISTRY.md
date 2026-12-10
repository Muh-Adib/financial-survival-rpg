# Agent Skill Registry & Task Routing (Issue #9)

- **Audit Date:** 2026-12-09 | **Parent Control:** `#7` | **Enablement Issue:** `#9` | **Base SHA:** `db3eaf29b169fe85bf25b1827f9508c4157efdad`
- **Discovery Path:** `.agents/skills/<skill-name>/SKILL.md` (Antigravity workspace discovery per `agy-customizations`, non-executable pure Markdown only).
- **Security Policy:** Zero installation scripts (`curl|sh`, `npx`, wildcards), zero hooks, zero MCP additions, zero executables (`.sh`, `.py`, `.ts`, `.js` strictly excluded). Every vendored file scanned and SHA-256 verified with `LICENSE` + `UPSTREAM-PROVENANCE.md`.

## 1. Installed & Updated Skills Inventory (`25` Active Project Skills)

### A. Reconciled Core Project Skills (`5` Updated — Obsolete Expo/SQLite-Only Rules Removed)

| Skill | Runtime Path | Source | Status | Purpose & WP0 Change |
|---|---|---|---|---|
| `spec-gate` | `.agents/skills/spec-gate/SKILL.md` | Project-local (Updated) | `VERIFIED` / `LOADED` | Uses `docs/wp0/*`, `OD-01`–`OD-10`, `ADR-0001..0013`; stops at unresolved gates; forbids re-grilling D01–D60 |
| `ledger-invariants` | `.agents/skills/ledger-invariants/SKILL.md` | Project-local (Updated) | `VERIFIED` / `LOADED` | Enforces `FORCE RLS`, checked `i128`, per-card `R_c`, Model A assets, cash-first `F34`, permanent idempotency |
| `mobile-ux` | `.agents/skills/mobile-ux/SKILL.md` | Project-local (Updated) | `VERIFIED` / `LOADED` | **Expo directives removed**; enforces `D18 A`/`D24.2 A` Flutter-first, WCAG 2.1 AA (`200%` scale, 2.5D semantics), SQLCipher `ThisDeviceOnly` |
| `test-and-review` | `.agents/skills/test-and-review/SKILL.md` | Project-local (Updated) | `VERIFIED` / `LOADED` | **Python-only authority replaced** by isolated real PostgreSQL + Flutter + shared JSON corpus, retaining Python as frozen oracle |
| `safe-release` | `.agents/skills/safe-release/SKILL.md` | Project-local (Updated) | `VERIFIED` / `LOADED` | Exact-SHA independent verification, separated `G0–G6c`, zero self-approval, zero unapproved deploy/merge |

### B. New Domain & Architecture Project-Local Skills (`6` Authored)

| Skill | Runtime Path | Source | Status | Purpose |
|---|---|---|---|---|
| `rust-pg-ledger` | `.agents/skills/rust-pg-ledger/SKILL.md` | Project-local (`ADR-0008`) | `VERIFIED_FILE` / `SESSION_REFRESH_FOR_INDEX` | Rust/Axum/SQLx/PG domain crate, `FORCE RLS`, `REVOKE UPDATE/DELETE`, deterministic `owner_scopes FOR UPDATE` lock order |
| `offline-sync` | `.agents/skills/offline-sync/SKILL.md` | Project-local (`ADR-0009`) | `VERIFIED_FILE` / `SESSION_REFRESH_FOR_INDEX` | Dual staleness (`baseScopeVersion` vs `409 STALE_PREVIEW`), `ledgerVersion` vs `feedSequence`, FIFO `dependsOnCommandId`, bootstrap preserving outbox |
| `mcp-companion-security` | `.agents/skills/mcp-companion-security/SKILL.md` | Project-local (`ADR-0012`) | `VERIFIED_FILE` / `SESSION_REFRESH_FOR_INDEX` | Offline Companion fallback, RFC 8707 `aud=mcp-gateway` token block on `/v1/commands`, `draft:write` sanitization, OJK/medical guardrails |
| `game-progression` | `.agents/skills/game-progression/SKILL.md` | Project-local (`ADR-0011`) | `VERIFIED_FILE` / `SESSION_REFRESH_FOR_INDEX` | Idempotent XP, anti-farming `Shield`/`Recovery`, weekly self-report cap, `Life Rhythm`, append-only invalid XP correction |
| `art-isometric-pipeline` | `.agents/skills/art-isometric-pipeline/SKILL.md` | Project-local (`#8`) | `VERIFIED_FILE` / `SESSION_REFRESH_FOR_INDEX` | 2:1 isometric specs, `asset_manifest.v1.json`, license provenance, offline atlas cache, reduced-motion & parallel semantics |
| `independent-code-review` | `.agents/skills/independent-code-review/SKILL.md` | Project-local (`D20`/`D32`) | `VERIFIED_FILE` / `SESSION_REFRESH_FOR_INDEX` | Adversarial exact-SHA review rules, negative test verification, zero self-approval |

### C. Audited, Pinned, Pure-Markdown Upstream Skills (`14` Vendored)

| Skill | Upstream Repo & Pinned Commit SHA | License (SPDX) | Excluded Files | Risk Audit | Status |
|---|---|---|---|---|---|
| `flutter-apply-architecture-best-practices` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | Inert Markdown; zero scripts/hooks (`0` scan flags) | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `flutter-add-widget-test` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | Inert Markdown; zero scripts/hooks (`0` scan flags) | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `flutter-add-integration-test` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | Inert Markdown; zero scripts/hooks (`0` scan flags) | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `flutter-build-responsive-layout` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | Inert Markdown; zero scripts/hooks (`0` scan flags) | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `flutter-setup-localization` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | Inert Markdown; zero scripts/hooks (`0` scan flags) | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `dart-run-static-analysis` | `dart-lang/skills` @ `f8b0bb938461e87c0fd0bd440f9777b7febc6c76` | `BSD-3-Clause` | None | Inert Markdown; zero scripts/hooks (`0` scan flags) | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `dart-add-unit-test` | `dart-lang/skills` @ `f8b0bb938461e87c0fd0bd440f9777b7febc6c76` | `BSD-3-Clause` | None | Inert Markdown; zero scripts/hooks (`0` scan flags) | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `test-driven-development` | `obra/superpowers` @ `22f0b463e7a5e579904dd6211a5e0321035526f7` | `MIT` | None | Pure Markdown (`SKILL.md`, `writing-good-tests.md`); `0` scan flags | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `systematic-debugging` | `obra/superpowers` @ `22f0b463e7a5e579904dd6211a5e0321035526f7` | `MIT` | `find-polluter.sh`, `condition-based-waiting-example.ts`, `condition-based-waiting.md` | Excluded executable `.sh`/`.ts` files; `.md` only (`0` scan flags) | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `verification-before-completion` | `obra/superpowers` @ `22f0b463e7a5e579904dd6211a5e0321035526f7` | `MIT` | None | Inert Markdown; zero scripts/hooks (`0` scan flags) | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `differential-review` | `trailofbits/skills` @ `149d7b21f4067765b82e67029730b42d228ef4b4` | `CC-BY-SA-4.0` | `agents/openai.yaml`, `trail-of-bits-mark.svg` | Verbatim unmodified + `LICENSE`; `0` scan flags | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `sharp-edges` | `trailofbits/skills` @ `149d7b21f4067765b82e67029730b42d228ef4b4` | `CC-BY-SA-4.0` | `agents/openai.yaml`, `references/*` (C/PHP/Ruby/JS/etc.) | Verbatim unmodified + `LICENSE`; `0` scan flags on `SKILL.md` | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `property-based-testing` | `trailofbits/skills` @ `149d7b21f4067765b82e67029730b42d228ef4b4` | `CC-BY-SA-4.0` | `README.md`, `references/*`, `agents/*` | Verbatim unmodified + `LICENSE`; `0` scan flags | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |
| `spec-to-code-compliance` | `trailofbits/skills` @ `149d7b21f4067765b82e67029730b42d228ef4b4` | `CC-BY-SA-4.0` | `resources/*`, `agents/*` | Verbatim unmodified + `LICENSE`; `0` scan flags | `INSTALLED` (`SESSION_REFRESH_FOR_INDEX`) |

## 2. Evaluated & Rejected / Deferred Upstream Skills

| Candidate | Source | Disposition | Reason |
|---|---|---|---|
| `expo/skills` | `github.com/expo/skills` | `REJECTED` | Obsolete stack (`D18 A` / `D24.2 A` selected Flutter, superseding Expo) |
| `obra/superpowers`: `using-superpowers`, `subagent-driven-development`, `dispatching-parallel-agents`, `brainstorming`, `hooks/*`, `scripts/*` | `obra/superpowers` | `REJECTED` | Conflicts with `AGENTS.md` / `D20` control loop, forces brainstorming/hooks, or contains executable scripts |
| `flutter/agent-plugins`: `dart-use-ffigen`, `dart-setup-ffi-assets`, `dart-build-cli-app` | `flutter/agent-plugins` | `DEFERRED` | FFI explicitly deferred (`FND-20` / `D24.2 A`) unless drift/perf proof requires it |
| `trailofbits/skills`: blockchain scanners (`algorand/cairo/solana/ton`), `firebase-apk-scanner`, `burpsuite`, `cargo-fuzz`/`aflpp`/`static-analysis` | `trailofbits/skills` | `REJECTED / DEFERRED` | Irrelevant ecosystems or require native binary/scanner toolchains not authorized in `REVIEW_ONLY` |
| `trailofbits/skills`: `rust-review` | `trailofbits/skills` | `DEFERRED` | 44.5 KB single prompt causes heavy context overhead vs our concise `rust-pg-ledger`; reconsider in `W8-02` if needed |
| `find-polluter.sh` / `condition-based-waiting-example.ts` | `obra/superpowers` | `REJECTED` | Executable shell/TS scripts forbidden under `REVIEW_ONLY` skill enablement |

## 3. Progressive Task Routing Matrix (Max 1–3 Skills Loaded Per Task)

| Task Group | Load Only These Skills (Max 3) |
|---|---|
| `W0-01` / WP0 Closure & Spec Review | `spec-gate`, `ledger-invariants`, `independent-code-review` |
| `W1-01`, `W1-04` (Oracle & Golden Corpus) | `ledger-invariants`, `property-based-testing`, `test-and-review` |
| `W1-02` (Flutter Native/SQLCipher Spike) | `mobile-ux`, `flutter-apply-architecture-best-practices`, `verification-before-completion` |
| `W1-03`, `W1-05` (Rust/PG Foundation & Migrations) | `rust-pg-ledger`, `test-driven-development`, `sharp-edges` |
| `W2-01`–`W2-08` (Authoritative Financial Domain) | `ledger-invariants`, `rust-pg-ledger`, `property-based-testing` |
| `W3-01`–`W3-05` (Auth, Sync, Privacy & UU PDP) | `offline-sync`, `sharp-edges`, `test-driven-development` |
| `W4-01`–`W4-05` (Flutter UX, Localization & Tests) | `mobile-ux`, `flutter-build-responsive-layout`, `flutter-add-widget-test` (`flutter-setup-localization` on `W4-01`) |
| `W5-01`–`W5-02` (Rewards, `Life Rhythm`, Quests) | `game-progression`, `property-based-testing`, `test-driven-development` |
| `W5-03`–`W5-04`, Issue `#8` (2D/2.5D Assets & Journey) | `art-isometric-pipeline`, `mobile-ux`, `flutter-add-integration-test` |
| `W6-01`–`W6-03`, `W7-02`–`W7-03` (Companion & MCP) | `mcp-companion-security`, `spec-to-code-compliance`, `differential-review` |
| `W8-01`–`W8-03`, `W9-00`–`W9-02c` (QA, Audit, Gates) | `independent-code-review`, `differential-review`, `safe-release` |

## 4. Verification & Loader Evidence (Observed 2026-12-09)
- **Structural & Security Verification:** Automated Python scan across `.agents/skills/` confirmed `25` skill directories (`60` files total), `25/25` valid unique YAML frontmatters, `0` executable scripts (`.sh`/`.py`/`.js`/`.ts`), `0` security flags, and `0` stale Expo/SQLite-authority instructions.
- **Live Antigravity Loader Check (`list_skills` / `lookup_skill`):**
  - `lookup_skill("mobile-ux")` immediately loaded the **updated WP0 Flutter-first content** directly from `.agents/skills/mobile-ux/SKILL.md`.
  - `list_skills` and `lookup_skill("rust-pg-ledger")` confirm that Antigravity discovers new skill folder names at **session initialization** (`list_skills` showed the 5 pre-existing session-start skills; newly created folders require a fresh conversation/session after branch merge/checkout to appear in the auto-discovery menu, though agents can read `.agents/skills/<name>/SKILL.md` directly by path in the interim).

## 5. Rollback / Removal Instructions
Because all installed skills are purely declarative Markdown folders inside `.agents/skills/` without hooks, global configs, or installers:
- To remove any individual skill: `rm -rf .agents/skills/<skill-name>` and update this registry.
- To roll back the entire batch: revert the PR/commit on `docs/skill-enablement` without affecting any application code or database state.
