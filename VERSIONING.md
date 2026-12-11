# Versioning Policy — Financial Survival RPG

- **Standard:** Semantic Versioning **SemVer 2.0.0** (`MAJOR.MINOR.PATCH[-prerelease]`).
- **Scope Anchor:** Pre-1.0 versions build toward **`1.0.0`** covering **all `75` distinct agreed decisions (`D01`–`D60` + `15` subdecisions)** across `R01`–`R18` without feature drops (`D57 B` + `D58 C`).

---

## 1. Version Stages & Increment Rules

| Range | Purpose | Entry / Promotion Rules |
|---|---|---|
| **`0.0.1-dev.1`** | Current specification closure, adaptive roadmap, unique 75-ID ledger, audited inert skills (`FSR-Q05 VERIFIED`), & native `/automation` package | Docs-only branch (`B06` review candidate; zero app code) |
| **`0.0.1`** | Clean reviewed baseline milestone | Promoted ONLY after `B06` independent exact-SHA review passes AND clean baseline verification corpus/build contract is locked |
| **`0.0.2` – `0.0.9`** | Core engineering foundations & verified vertical slice (`Auth` -> `Real PG16` -> `Invariants` -> `Flutter` -> `Slice` -> `Offline Sync` -> `RPG/Art` -> `Integration`) | Each `PATCH` (`0.0.X`) promotes ONLY after failing-first tests + negative scenarios + real runtime integration + independent exact-SHA review pass |
| **`0.1.x` – `0.8.x`** | Incremental P0/P1/P2 product feature waves (`0.1` Financial Core, `0.2` Connected Mobile & Capture, `0.3` RPG Progression, `0.4` 2.5D Living World/Art, `0.5` Companion/LKP/MCP, `0.6–0.8` Prologue/P2/Soak/Hardening) | `MINOR` increments per completed capability wave verified on real PostgreSQL 16 + Flutter runtime; `-dev.N` marks in-progress branches |
| **`0.9.x-rc.N`** | Release Candidates & physical hardware/pilot readiness | Physical Android device soak (`ENV-DEVICE-01` / `B03b`), independent security/UX audit, `G6a`/`G6b` gates |
| **`1.0.0`** | Complete Verified Product | All `75/75` unique decisions verified end-to-end, `0` critical/high open financial/security defects, `B05`/`G6c` Owner signoff |

---

## 2. Strict Anti-Noise & Governance Rules

1. **No bump per run:** Routine automation runs, cursor updates, doc typos, or blocked checks do NOT increment version numbers.
2. **Pre-release suffixes:**
   - **`-dev.N`**: active pre-gate branch/milestone work not yet cleared by independent review.
   - **`-rc.N`**: feature-complete release candidate undergoing soak/device/pilot verification.
3. **Human-Gated Actions (Never Automated):**
   - **Zero** `git tag`, GitHub Release publication, `main` merge, deploy, VPS provisioning, paid services, or pilot rollout without explicit Owner authorization.
4. **Archived Prototype Disposition (`PR #13`):**
   - Draft PR `#13` (`5b6f0c36dfc1ba4ada9ca4eb2b67dfd544292174`) is explicitly classified as an **unversioned, unmerged prototype reference** (`unreleased`, carrying open `FSR-Q01..Q04` and Codex `P1/P2` findings). It is NOT `v0.0.1` and is NOT merged as production baseline.
