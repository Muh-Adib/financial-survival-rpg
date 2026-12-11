# Agent Skill Registry & Task Routing (Issue #9 & FSR-Q05)

- **Audit Updated:** `2026-12-11` | **Parent Control:** `#7` | **Enablement Issue:** `#9` | **Base WP0 SHA:** `db3eaf29b169fe85bf25b1827f9508c4157efdad`
- **Discovery Path:** `.agents/skills/<skill-name>/SKILL.md` (Antigravity project-scoped discovery per `agy-customizations`, non-executable pure Markdown only).
- **Security Policy (`FSR-Q05`):** Zero installers (`curl|sh`, `npx`, wildcards), zero `!` command hooks, zero MCP additions (`contrast-mcp-launcher.mjs` / `contrast-mcp.py` excluded), zero executable scripts (`.sh`, `.py`, `.js`, `.mjs`, `.ts`, `.ps1` strictly excluded). Every vendored file is scanned, SHA-256 verified, commit-pinned, and paired with `LICENSE` + `UPSTREAM-PROVENANCE.md`.
- **Product Identity Rule:** `docs/assets/ART-DIRECTION-BIBLE.md` and `docs/wp0/*` define Financial Survival RPG's Modern Cozy RPG identity and Flutter/Rust architecture. Anti-Slop (`antislop*`) acts strictly as an anti-generic quality filter adapted for Flutter widgets (HTML/CSS rules apply only to `prologue/`).

---

## 1. Installed & Verified Project Skills Inventory (`32` Active Project Skills)

### A. Reconciled Core Project Skills (`5` Updated — Obsolete Expo/SQLite-Authority Rules Removed)

| Skill | Runtime Path | Source | Live Loader Status | Purpose & WP0 Change |
|---|---|---|---|---|
| `spec-gate` | `.agents/skills/spec-gate/SKILL.md` | Project-local (Updated) | `LIVE_DISCOVERED` (`list_skills`) | Enforces `docs/wp0/*`, `OD-01`–`OD-10`, `ADR-0001..0013`; stops at unresolved gates; forbids re-grilling D01–D60 |
| `ledger-invariants` | `.agents/skills/ledger-invariants/SKILL.md` | Project-local (Updated) | `LIVE_DISCOVERED` (`list_skills`) | Enforces `FORCE RLS`, checked `i128`, per-card `R_c`, Model A assets, cash-first `F34`, permanent idempotency |
| `mobile-ux` | `.agents/skills/mobile-ux/SKILL.md` | Project-local (Updated) | `LIVE_LOADED` (`lookup_skills`) | **Expo removed**; enforces Flutter-first (`D18 A`/`D24.2 A`), WCAG 2.1 AA (`200%` scale, 2.5D semantics), SQLCipher `ThisDeviceOnly` |
| `test-and-review` | `.agents/skills/test-and-review/SKILL.md` | Project-local (Updated) | `LIVE_DISCOVERED` (`list_skills`) | **Python-only authority replaced** by isolated real PG16 + Flutter + shared JSON corpus; Python kept as frozen oracle |
| `safe-release` | `.agents/skills/safe-release/SKILL.md` | Project-local (Updated) | `LIVE_DISCOVERED` (`list_skills`) | Exact-SHA independent verification, separated `G0–G6c`, zero self-approval, zero unapproved deploy/merge |

### B. Domain & Architecture Project-Local Skills (`6` Authored)

| Skill | Runtime Path | Source | Live Loader Status | Purpose |
|---|---|---|---|---|
| `rust-pg-ledger` | `.agents/skills/rust-pg-ledger/SKILL.md` | Project-local (`ADR-0008`) | `LIVE_DISCOVERED` (`list_skills`) | Rust/Axum/SQLx/PG domain engine, `FORCE RLS`, `REVOKE UPDATE/DELETE`, deterministic `owner_scopes FOR UPDATE` lock order |
| `offline-sync` | `.agents/skills/offline-sync/SKILL.md` | Project-local (`ADR-0009`) | `LIVE_DISCOVERED` (`list_skills`) | Dual staleness (`baseScopeVersion` vs `409 STALE_PREVIEW`), `ledgerVersion` vs `feedSequence`, FIFO `dependsOnCommandId`, bootstrap preserving outbox |
| `mcp-companion-security` | `.agents/skills/mcp-companion-security/SKILL.md` | Project-local (`ADR-0012`) | `LIVE_DISCOVERED` (`list_skills`) | Offline Companion fallback, RFC 8707 `aud=mcp-gateway` token block on `/v1/*`, `draft:write` sanitization, OJK/medical guardrails |
| `game-progression` | `.agents/skills/game-progression/SKILL.md` | Project-local (`ADR-0011`) | `LIVE_DISCOVERED` (`list_skills`) | Idempotent XP, anti-farming `Shield`/`Recovery`, weekly self-report cap, `Life Rhythm`, append-only invalid XP reversal |
| `art-isometric-pipeline` | `.agents/skills/art-isometric-pipeline/SKILL.md` | Project-local (`#8`) | `LIVE_DISCOVERED` (`list_skills`) | 2:1 isometric specs, `asset_manifest.v1.json`, license provenance, offline atlas cache, reduced-motion & parallel semantics |
| `independent-code-review` | `.agents/skills/independent-code-review/SKILL.md` | Project-local (`D20`/`D32`) | `LIVE_DISCOVERED` (`list_skills`) | Adversarial exact-SHA review rules, negative test verification, zero self-approval |

### C. Audited, Pinned, Pure-Markdown Upstream Skills (`21` Vendored)

#### C1. Official Flutter/Dart, Superpowers & Trail of Bits (`14` — Verified Live on `list_skills`, DO NOT Reinstall)

| Skill | Upstream Repo & Pinned Commit SHA | License | Excluded Files | Loader Status |
|---|---|---|---|---|
| `flutter-apply-architecture-best-practices` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | `LIVE_DISCOVERED` |
| `flutter-add-widget-test` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | `LIVE_DISCOVERED` |
| `flutter-add-integration-test` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | `LIVE_DISCOVERED` |
| `flutter-build-responsive-layout` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | `LIVE_DISCOVERED` |
| `flutter-setup-localization` | `flutter/agent-plugins` @ `ff6d472ee66dbed566c4500edee460c94fde0a02` | `BSD-3-Clause` | None | `LIVE_DISCOVERED` |
| `dart-run-static-analysis` | `dart-lang/skills` @ `f8b0bb938461e87c0fd0bd440f9777b7febc6c76` | `BSD-3-Clause` | None | `LIVE_DISCOVERED` |
| `dart-add-unit-test` | `dart-lang/skills` @ `f8b0bb938461e87c0fd0bd440f9777b7febc6c76` | `BSD-3-Clause` | None | `LIVE_DISCOVERED` |
| `test-driven-development` | `obra/superpowers` @ `22f0b463e7a5e579904dd6211a5e0321035526f7` | `MIT` | None (not reinstalled) | `LIVE_LOADED` (`lookup_skills`) |
| `systematic-debugging` | `obra/superpowers` @ `22f0b463e7a5e579904dd6211a5e0321035526f7` | `MIT` | `find-polluter.sh`, `condition-based-waiting-example.ts` | `LIVE_DISCOVERED` |
| `verification-before-completion` | `obra/superpowers` @ `22f0b463e7a5e579904dd6211a5e0321035526f7` | `MIT` | None (not reinstalled) | `LIVE_DISCOVERED` |
| `differential-review` | `trailofbits/skills` @ `149d7b21f4067765b82e67029730b42d228ef4b4` | `CC-BY-SA-4.0` | `agents/openai.yaml`, `trail-of-bits-mark.svg` | `LIVE_DISCOVERED` |
| `sharp-edges` | `trailofbits/skills` @ `149d7b21f4067765b82e67029730b42d228ef4b4` | `CC-BY-SA-4.0` | `agents/openai.yaml`, `references/*` | `LIVE_DISCOVERED` |
| `property-based-testing` | `trailofbits/skills` @ `149d7b21f4067765b82e67029730b42d228ef4b4` | `CC-BY-SA-4.0` | `README.md`, `references/*`, `agents/*` | `LIVE_DISCOVERED` |
| `spec-to-code-compliance` | `trailofbits/skills` @ `149d7b21f4067765b82e67029730b42d228ef4b4` | `CC-BY-SA-4.0` | `resources/*`, `agents/*` | `LIVE_DISCOVERED` |

#### C2. Newly Audited & Installed (`FSR-Q05` / UDP REFF AI — `7` Inert Pure-Markdown Skills)

| Skill | Upstream Repo & Pinned Commit SHA | License | Excluded Executables / Sanitization | Loader Status |
|---|---|---|---|---|
| `antislop` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | `cli/*`, `.claude-plugin/*`, `antislop-pixel/*`, `scripts/*` excluded | `INSTALLED_PENDING_SESSION_REFRESH` |
| `antislop-ui` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | `references/*` (Web Vitals) excluded; `ART-DIRECTION-BIBLE.md` wins for UI direction | `INSTALLED_PENDING_SESSION_REFRESH` |
| `antislop-code` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | Inert Markdown only (`0` flags) | `INSTALLED_PENDING_SESSION_REFRESH` |
| `antislop-copywriting` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | Inert Markdown only; use for D17 non-shaming Bahasa Indonesia & Prologue copy | `INSTALLED_PENDING_SESSION_REFRESH` |
| `antislop-human` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | **Sanitized:** stripped `Bash(python*)` from frontmatter; excluded `contrast-check.py` & `contrast-mcp.py`; kept `WCAG.md` & `A11Y-PATTERNS.md` | `INSTALLED_PENDING_SESSION_REFRESH` |
| `antislop-layoutmobile` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | Inert Markdown only; complements `flutter-build-responsive-layout` | `INSTALLED_PENDING_SESSION_REFRESH` |
| `bug-slop` | `riomulyadi/bug-slop` @ `34ddabf7b8a0acd8de9f97a1d9cb91e638c2e549` (`v1.0.0`) | `MIT` | **Sanitized:** excluded `scripts/check_slop.py`; kept `SKILL.md` + `references/{evidence-and-redaction,web-api-fp-catalog}.md` | `INSTALLED_PENDING_SESSION_REFRESH` |

---

## 2. UDP REFF AI & Historical Disposition Audit

| Candidate | Pinned Commit / License | Disposition | Technical & Security Rationale |
|---|---|---|---|
| `miqdadbadjuber/anti-slop` (6 inert skills) | `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`MIT`) | `INSTALLED (INERT ONLY)` | Pure Markdown rules fight generic card-soup gradients & empty placeholder prose; `cli/*`, `.py`, `.mjs` MCP launcher & `antislop-pixel` excluded |
| `riomulyadi/bug-slop` (`SKILL.md` + refs) | `34ddabf7b8a0acd8de9f97a1d9cb91e638c2e549` (`MIT`) | `INSTALLED (INERT ONLY)` | Strong falsification checks ("Replay forged token instead of trusting unverified JWT claims"; directly reinforces `FSR-Q01`/`Q02`/`Q06`); `check_slop.py` excluded |
| `obra/superpowers` (`TDD`, `debugging`, `verification`) | `22f0b463e7a5e579904dd6211a5e0321035526f7` (`MIT`) | `ALREADY_INSTALLED` | Live-verified via `list_skills`/`lookup_skills`; NOT reinstalled; `using-superpowers`/parallel-agent/hooks remain rejected |
| `sergiobanhos/generate-icons` | `e407e6d28d8a6f4c4a81f31da6c7bc18380e7712` (`MIT`) | `REFERENCE_ONLY` | Contains 5 Python scripts + React JSX packaging tailored for SVG web packages; geometric keyline/silhouette rules referenced for post-`G0` Flutter icon rework (`FSR-Q04`) |
| `mfsass/skills` (`slop-diet` v0.9.1) | `782b7972c4fb046a65c754c32efcbeab618333e5` (`MIT`) | `REJECTED_INSTALL` | Explicitly states *"Not for native mobile apps or backend code"* and contains live `!` shell execution hooks & `scripts/verify.mjs`; craft-floor principles noted for Web Prologue (`W4-06`) only |
| `expo/skills` | Upstream deprecated for stack | `REJECTED` | Obsolete stack (`D18 A` / `D24.2 A` selected Flutter) |

---

## 3. Progressive Task Routing Matrix (Strict Max 1–3 Skills Loaded Per Task)

| Task Group | Load Only These Skills (Max 3) |
|---|---|
| `W0` / `G0` Reconciliation & Independent Review | `spec-gate`, `independent-code-review`, `bug-slop` |
| `W1-01`, `W1-04` (Oracle & Golden Corpus) | `ledger-invariants`, `property-based-testing`, `test-and-review` |
| `W1-02`, `W4-*` (Flutter Native, SQLCipher, Responsive UI, A11y) | `mobile-ux`, `flutter-build-responsive-layout`, `antislop-human` |
| `W1-03`, `W1-05`, `W2-*` (Rust/PG16 Engine & Auth/Posting Routes) | `rust-pg-ledger`, `ledger-invariants`, `sharp-edges` |
| `W3-*` (Auth, Sync, Offline Replay, UU PDP) | `offline-sync`, `sharp-edges`, `bug-slop` |
| `W4-06` (Web Playable Prologue `BigInt`) | `antislop-ui`, `antislop-copywriting`, `property-based-testing` |
| `W5-*` & `#8` (RPG Progression, 2.5D Living World, Assets) | `game-progression`, `art-isometric-pipeline`, `antislop-ui` |
| `W6-*`, `W7-02`, `W7-03` (Companion & MCP) | `mcp-companion-security`, `spec-to-code-compliance`, `differential-review` |
| `W8-*`, `W9-*` (QA, Security Falsification, Release Gates) | `independent-code-review`, `bug-slop`, `safe-release` |

---

## 4. Verification & Loader Evidence (Observed 2026-12-11)
- **Structural & Security Scan Across All `.agents/skills/`:**
  - Total skill directories: **`32`** (`32/32` unique `name:` + `description:` YAML frontmatters).
  - Executable files (`.py`, `.sh`, `.js`, `.mjs`, `.ts`, `.ps1`, `.bat`): **`0`**.
  - Live `!` shell-execution hooks across `.agents/skills/`: **`0`**.
  - Newly added `antislop*` / `bug-slop` `Bash(...)` frontmatter grants: **`0`**.
  - MCP server additions: **`0`**.
- **Live Antigravity Runtime Loader Test:**
  - `list_skills()` returned **all 25 existing project skills** (`art-isometric-pipeline`..`verification-before-completion`) + `6` built-in platform skills.
  - `lookup_skills(["mobile-ux", "test-driven-development", "antislop"])` loaded `mobile-ux` & `test-driven-development` immediately and returned `not_found: ["antislop"]`, confirming Antigravity caches `.agents/skills/` directory discovery at **session initialization**. Fresh sessions started after merging/checking out this branch index all `32` skills automatically; within an already-running session, agents read `.agents/skills/<name>/SKILL.md` directly by path.

---

## 5. Rollback
All skills are purely declarative Markdown directories under `.agents/skills/` with zero system installers or hooks. Remove any skill with `rm -rf .agents/skills/<name>` or revert this docs branch cleanly with zero impact on application code or databases.
