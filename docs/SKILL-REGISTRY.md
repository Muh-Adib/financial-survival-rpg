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
| `spec-to-code-compliance` | `trailofbits/skills` @ `149d7b21f4067765b82e67029730b42d228ef4b4` | `CC-BY-SA-4.0` | `resources/*`, `agents/*` | `DEFERRED_REQUIRES_UPSTREAM_PLUGIN` (`#11#4881201046`: prescribes omitted slash-command/subagent workflow; replaced in routing by `independent-code-review`, `mcp-companion-security`, `bug-slop`) |

#### C2. Newly Audited & Installed (`FSR-Q05 = VERIFIED` / UDP REFF AI — `7` Inert Pure-Markdown Skills)

| Skill | Upstream Repo & Pinned Commit SHA | License | Excluded Executables / Sanitization | Loader Status |
|---|---|---|---|---|
| `antislop` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | `cli/*`, `.claude-plugin/*`, `antislop-pixel/*`, `scripts/*` excluded | `LIVE_LOADED` (`list_skills` + `lookup_skills`) |
| `antislop-ui` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | `references/*` (Web Vitals) excluded; `ART-DIRECTION-BIBLE.md` wins for UI direction | `LIVE_DISCOVERED` (`list_skills`) |
| `antislop-code` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | Inert Markdown only (`0` flags) | `LIVE_DISCOVERED` (`list_skills`) |
| `antislop-copywriting` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | Inert Markdown only; use for D17 non-shaming Bahasa Indonesia & Prologue copy | `LIVE_DISCOVERED` (`list_skills`) |
| `antislop-human` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | **Sanitized:** stripped `Bash(python*)` from frontmatter; excluded `contrast-check.py` & `contrast-mcp.py`; kept `WCAG.md` & `A11Y-PATTERNS.md` | `LIVE_LOADED` (`list_skills` + `lookup_skills`) |
| `antislop-layoutmobile` | `miqdadbadjuber/anti-slop` @ `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`v4.1.0`) | `MIT` | Inert Markdown only; complements `flutter-build-responsive-layout` | `LIVE_DISCOVERED` (`list_skills`) |
| `bug-slop` | `riomulyadi/bug-slop` @ `34ddabf7b8a0acd8de9f97a1d9cb91e638c2e549` (`v1.0.0`) | `MIT` | **Sanitized:** excluded `scripts/check_slop.py`, `vrp-boundaries.md`, `assets/*`; kept `SKILL.md` + `references/{evidence-and-redaction,web-api-fp-catalog}.md` | `LIVE_LOADED` (`list_skills` + `lookup_skills`) |

---

## 2. UDP REFF AI & Historical Disposition Audit

| Candidate | Pinned Commit / License | Disposition | Technical & Security Rationale |
|---|---|---|---|
| `miqdadbadjuber/anti-slop` (6 inert skills) | `aff9f88931fd0b168d4d350e6a94c17cd9682c7e` (`MIT`) | `INSTALLED & LIVE_VERIFIED` | Pure Markdown rules fight generic card-soup gradients & empty placeholder prose; `cli/*`, `.py`, `.mjs` MCP launcher & `antislop-pixel` excluded |
| `riomulyadi/bug-slop` (`SKILL.md` + refs) | `34ddabf7b8a0acd8de9f97a1d9cb91e638c2e549` (`MIT`) | `INSTALLED & LIVE_VERIFIED` | Strong falsification checks ("Replay forged token instead of trusting unverified JWT claims"; directly reinforces `FSR-Q01`/`Q02`/`Q06`); `check_slop.py` excluded |
| `obra/superpowers` (`TDD`, `debugging`, `verification`) | `22f0b463e7a5e579904dd6211a5e0321035526f7` (`MIT`) | `ALREADY_INSTALLED` | Live-verified via `list_skills`/`lookup_skills`; NOT reinstalled; `using-superpowers`/parallel-agent/hooks remain rejected |
| `trailofbits/skills` (`spec-to-code-compliance`) | `149d7b21f4067765b82e67029730b42d228ef4b4` (`CC-BY-SA-4.0`) | `DEFERRED` (`#11#4881201046`) | Kept on disk unmodified with license, routed OUT of task matrix until compatible checker workflow exists; use `independent-code-review` + `mcp-companion-security` + `bug-slop` instead |
| `sergiobanhos/generate-icons` | `e407e6d28d8a6f4c4a81f31da6c7bc18380e7712` (`MIT`) | `REFERENCE_ONLY` | Contains 5 Python scripts + React JSX packaging tailored for SVG web packages; geometric keyline/silhouette rules referenced for post-`B06` Flutter icon rework (`FSR-Q04`) |
| `mfsass/skills` (`slop-diet` v0.9.1) | `782b7972c4fb046a65c754c32efcbeab618333e5` (`MIT`) | `REJECTED_INSTALL` | Explicitly states *"Not for native mobile apps or backend code"* and contains live `!` shell execution hooks & `scripts/verify.mjs`; craft-floor principles noted for Web Prologue (`W4-06`) only |
| `expo/skills` | Upstream deprecated for stack | `REJECTED` | Obsolete stack (`D18 A` / `D24.2 A` selected Flutter) |

---

## 3. Progressive Task Routing Matrix (Strict Max 1–3 Skills Loaded Per Task)

| Task Group / Version | Load Only These Skills (Max 3) |
|---|---|
| `v0.0.1` (`W0-01` / `B06` Spec Closure & Roadmap) | `spec-gate`, `independent-code-review`, `bug-slop` |
| `v0.0.1` / `W1-01`, `W1-04` (Oracle & Golden Corpus) | `ledger-invariants`, `property-based-testing`, `test-and-review` |
| `v0.0.2`, `v0.0.3`, `v0.0.4` (`Q01`/`Q02` Auth & PG Ledger) | `rust-pg-ledger`, `ledger-invariants`, `sharp-edges` |
| `v0.0.5`, `v0.0.6`, `v0.0.7` (`Q03` Flutter, SQLCipher, Sync) | `mobile-ux`, `offline-sync`, `antislop-human` |
| `v0.0.8`, `v0.3.x`, `v0.4.x` (`Q04` RPG, 2.5D Living World, Assets) | `game-progression`, `art-isometric-pipeline`, `antislop-ui` |
| `v0.5.x` (`W6-*`, `W7-02`, `W7-03` Companion & MCP) | `mcp-companion-security`, `differential-review`, `bug-slop` |
| `v0.6.x`–`v0.9.x` (`W4-06`, QA, Adversarial Review, Gates) | `independent-code-review`, `bug-slop`, `safe-release` |

---

## 4. Verification & Loader Evidence (`FSR-Q05 = VERIFIED`, 2026-12-11)
- **Structural & Security Scan Across All `.agents/skills/`:**
  - Total skill directories: **`32`** (`32/32` unique `name:` + `description:` YAML frontmatters; zero reinstalls).
  - Executable files (`.py`, `.sh`, `.js`, `.mjs`, `.ts`, `.ps1`, `.bat`): **`0`**.
  - Live `!` shell-execution hooks across `.agents/skills/`: **`0`**.
  - Newly added `antislop*` / `bug-slop` `Bash(...)` frontmatter grants: **`0`**.
  - MCP server additions: **`0`**.
- **Live Antigravity Runtime Loader Proof (Observed Post-Session Refresh `2026-12-11`):**
  - `list_skills()` returned **all `32` project skills** (`antislop`, `antislop-code`, `antislop-copywriting`, `antislop-human`, `antislop-layoutmobile`, `antislop-ui`, `art-isometric-pipeline`, `bug-slop`, plus all `24` remaining project skills and `6` built-in platform skills = `38` total entries).
  - `lookup_skills(["antislop", "antislop-human", "bug-slop"])` succeeded cleanly with **`0` `not_found`** entries and returned exact sanitized Markdown + provenance (`file_names: LICENSE, UPSTREAM-PROVENANCE.md, ...`).

---

## 5. Rollback
All skills are purely declarative Markdown directories under `.agents/skills/` with zero system installers or hooks. Remove any skill with `rm -rf .agents/skills/<name>` or revert this docs branch cleanly with zero impact on application code or databases.
