# `G0` / `B06` Reconciliation, Isolated Bug Reproductions & `FSR-Q01`–`FSR-Q06` Remediation Plan

- **Audit Updated:** `2026-12-11` (`Asia/Jakarta`)
- **Supervisor Review References:** [`#7#issuecomment-7592569589`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7592569589) (`FSR-Q01`–`Q06`), [`#7#issuecomment-7606942091`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7606942091) (`B06` / 5 threads), [`#7#issuecomment-7607571582`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7607571582) (Supervisor relay of Owner direction: `v0.0.1` adaptive roadmap & `:20 WIB` automation in principle), [`#7#issuecomment-7608051335`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7608051335) (exact-SHA PR #15 follow-up items 1–6), [`#7#issuecomment-7615161624`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7615161624) (Supervisor delta review `F26` prose + `F32c` aggregate `nw_incomplete`)
- **Owner General GO Permalink:** [`#7#issuecomment-7605515228`](https://github.com/Muh-Adib/financial-survival-rpg/issues/7#issuecomment-7605515228) (`"go dan jalankan"` — general execution authorization without waiving `B06`; no separate per-OD GitHub comment exists)
- **Baseline & Candidate SHAs (Preserved Untouched):** PR `#6` `db3eaf29b169fe85bf25b1827f9508c4157efdad` | PR `#10` `ee5267b751aaeeee15eb04c89d815eae933dc4bb` | Prototype Candidate PR `#13` `5b6f0c36dfc1ba4ada9ca4eb2b67dfd544292174`
- **Current Gate Determination:** **`B06` (`W0-01` Independent Exact-SHA Review) = `IN_REVIEW / WITHHOLD` for App Implementation (`v0.0.1` code / `v0.0.2+`)** — Docs/Spec/Skills/Roadmap closure submitted in consolidated PR `#15`; NO app coding starts until Supervisor clears the new exact SHA.

---

## 1. Reconciliation of `G0` / `B06` & Owner Governance

1. **Owner Mandate & Policy Defaults Reconciled:** Owner general GO (`#7#issuecomment-7605515228`) and Supervisor relay (`#7#issuecomment-7607571582`) establish immediate execution intent under adaptive incremental SemVer starting `v0.0.1`, preserve all `75` decisions (`D01`–`D60` + `15` subdecisions), authorize Antigravity Native Persistent `/automation` (`:20` WIB) in principle subject to least-privilege grants, and continue progress **after independent gates pass** without requesting redundant general GO. Option A / Recommended defaults (`OD-01`–`OD-08`) serve as the active WP0 specification baseline pending `B06` clearance.
2. **`B06` Gate Kept Strict:** Per Supervisor reviews `#7#issuecomment-7606942091`, `#7#issuecomment-7608051335`, and `#7#issuecomment-7615161624`, PR `#15` resolves all **5** PR `#10` spec threads (`4881212166`, `4881212175`, `4881212181`, `4881212193`, `4881212202`), all **6** follow-up review corrections (`F32`/`F32c`, `F16c` deterministic split, per-trigger `Recovery XP` / clawback / refinancing + `33` vectors, read-only sidecar `access_grants`, `258` split atomic capabilities in `milestone_traceability.v1.json`, governance citation alignment), PR `#15` exact-SHA review findings (`4884501237` WP0 `README` `B06` gate, `4884501260` `V-B06-04d` nonnegative liquidity, `4884501280` sidecar `--output`-capable prefix removal, `4884501290` `F16` capped reserve + `V-B06-01j..01m`), `4884487626` (`Unfunded CC` total liability parity), delta review `#7615161624` (`F26` post-state prose + `F32c` aggregate multi-holding `scope.nw_incomplete` / `V-B06-05g`), **3** PR `#12` art-spec threads, and **3** PR `#11` skill threads without modifying application code (`src/`, `backend/`, `mobile/`, `spikes/`). `PR #13` is explicitly classified as an archived prototype candidate, NOT `v0.0.1`.

---

## 2. Isolated Synthetic Reproductions Against Prototype `5b6f0c36` (Read-Only)

Executed against compiled `backend/target/debug/fsr-backend` on ephemeral `127.0.0.1:18089` (plus static inspection of `mobile/`) with **zero edits to repository files**:

### `FSR-Q01` (CRITICAL — Authentication, Token Verification & Tenant/MCP Isolation -> Targeted `v0.0.2`)
- **Code Root Cause:** `backend/src/server.rs:15-33, 61-74, 86-94` constructs hardcoded `TokenClaims { sub: "user_1", owner_scope_id: "scope_1", issuer: "https://auth.fsr.local", exp_unix: 2_000_000_000, scope: "ledger:write", step_up_verified: true }` on `/v1/*` and hardcoded `McpToken { scopes: {"draft:write"}, revoked: false }` on `/mcp/tools/draft_recovery_plan`, trusting unverified `X-Token-Audience`.
- **Observed HTTP Repro #1 (Unauthenticated Read — NO `Authorization` header):** `GET /v1/snapshot` -> **`HTTP 200`** (`"ownerScopeId":"scope_demo"`).
- **Observed HTTP Repro #2 (Unauthenticated MCP Draft Forgery):** `POST /mcp/tools/draft_recovery_plan` (`X-Token-Audience: mcp-gateway`, zero OAuth token/consent) -> **`HTTP 200`**.

### `FSR-Q02` (CRITICAL — PostgreSQL 16 Runtime Persistence & Erasure -> Targeted `v0.0.3` / `v0.0.4`)
- **Code Root Cause:** `backend/src/main.rs:11-19` boots an in-memory `ScopeLedger::new("scope_demo", ...)` and `backend/src/server.rs:15-76` has zero `/v1/commands`, `/v1/changes`, `/v1/cycles/close`, or `/v1/account/erase` routes backed by `PgLedgerStore`.
- **Observed HTTP Repro #3:** `POST /v1/commands` -> **`HTTP 404`** (`{"code":"NOT_FOUND","message":"unknown route"}`).
- **Additional Prototype PR `#13` Defects Linked (`4881229141`, `4881229147`, `4881229174`, `4881229184`):** Scope erasure FK/trigger failure on commitments/reclass/valuations/closed cycles; `assets.insert` overwriting same `asset_id`; permanent open operational depletion episode; unchecked narrow `as i64` wrapping summed card debt.

### `FSR-Q03` (CRITICAL — Flutter Real Backend Integration, SQLCipher & Native Platform Build -> Targeted `v0.0.5`–`v0.0.7`)
- **Observed Reality on `5b6f0c36`:** `mobile/pubspec.yaml:9-15` depends solely on `sdk: flutter` (no HTTP client, SQLCipher, or Keystore plugin); `mobile/android/` & `mobile/ios/` do **not** exist (`NO CLEAN APK BUILD`); `main.dart:5,104,495` & `fsr_mobile_engine.dart:196-205` instantiate in-memory `FsrAppController`, hardcode `Sync v12`, seed fake `cmd-101`, and hardcode `stepUpVerified: true`.

### `FSR-Q04` (HIGH — Visual Asset & Living World Craft -> Targeted `v0.0.8` & `v0.4.x`)
- Pixel-verified in [`VISUAL-ASSET-AUDIT.md`](./VISUAL-ASSET-AUDIT.md): 6 identical rounded-rect+circle icons, 4 border+circle state placeholders, primitive unused avatar layers (`main.dart:172` renders `CircleAvatar(Icon(Icons.person))`), `living_world_zones.blend` containing only Zone 1, `.blend1` autosaves committed, plus 3 PR `#12` art-spec geometry/checksum issues resolved in `docs/assets/`.

### `FSR-Q05` (RESOLVED / **`LIVE_VERIFIED`** — Skill Enablement & Anti-Slop, Issue `#9`)
- **Resolved without reinstalling:** Installed `6` pure-Markdown `miqdadbadjuber/anti-slop` modules (`aff9f889`) + `riomulyadi/bug-slop` (`34ddabf7`), excluded all scripts/MCPs, updated `docs/SKILL-REGISTRY.md`, deferred `spec-to-code-compliance` (`4881201046`), fixed `ledger-invariants` (`4881201032`) & `spec-gate` (`4881201036`), and verified live Antigravity loading (**`list_skills` returned all `32` project skills**; **`lookup_skills(["antislop", "antislop-human", "bug-slop"])` succeeded with `0` `not_found`**).

---

## 3. Substantive Strictly Disjoint Audit Across All `75` Unique Decisions (`FSR-Q06` Reconciled)

Full atomic mapping of every ID (including `v1` baseline ref, `R*`/`F*`/`ADR*`, `258` split `atomic_capabilities` with stack-accurate planned suites/negative cases, explicit `dependencies`, `release_gate`, separated `actual_evidence` vs `planned_evidence`, and open runtime gaps) lives in [`docs/wp0/TRACEABILITY-MATRIX.md`](../wp0/TRACEABILITY-MATRIX.md) and [`docs/roadmap/milestone_traceability.v1.json`](../roadmap/milestone_traceability.v1.json). Summary of strictly **disjoint** buckets (**`8 + 27 + 12 + 11 + 17 = 75`**, `0` overlaps, **`D32` included**):

| Strictly Disjoint Bucket | Unique Count | Exact Exclusive Decision IDs | Honest Pre-`B06` Runtime Status | Primary Target Milestones & Key Open Gaps |
|---|---|---|---|---|
| **1. Governance, Economics & Quality Gates** | **`8`** | `D11, D12, D20, D32, D57, D58, D59, D60` | **`PENDING_B06`** | `v0.0.1-dev.1`, `v0.0.1`, `v0.8.x`–`v1.0.0` (`B06` pending; `PR#13#4881229166` fake 35d soak metrics must become real multi-day soak) |
| **2. Financial Core & Accounting Invariants** | **`27`** | `D13, D14, D15, D26, D26.1, D26.2, D26.3, D26.4, D33, D34, D35, D36, D37, D38, D39, D44, D45, D46, D47, D48, D49, D50, D51, D52, D53, D54, D55` | **`DOMAIN_UNWIRED_HTTP`** | `v0.0.4`, `v0.1.x` (`FSR-Q02` `/v1/commands` 404; implement `B06` `F16b/c`, component-aware `F26/F27`, `DUE_TODAY` index, `F32`/`F32b`/`F32c` NW, plus `PR#13#4881229147`, `4881229174`, `4881229184`) |
| **3. Identity, Security, Sync & Persistence** | **`12`** | `D19, D19.1, D21, D22, D23, D24, D24.1, D24.2, D24.3, D25, D28, D56` | **`AUTH_SYNC_BROKEN_BOUNDARY`** | `v0.0.1`, `v0.0.2`, `v0.0.3`, `v0.0.7`, `v0.8.x` (`FSR-Q01` hardcoded auth, `FSR-Q02` PG unwired, `FSR-Q03` mobile sync unwired, `PR#13#4881229141` PG erasure FKs/triggers) |
| **4. Flutter UI, Capture, Prologue & Assets** | **`11`** | `D01, D02, D03, D06, D07, D07.1, D10, D10.1, D18, D30, D31` | **`UI_PROTOTYPE_PLACEHOLDER_ASSETS`** | `v0.0.5`–`v0.0.8`, `v0.2.x`, `v0.4.x`, `v0.6.x` (`FSR-Q03` missing `android/` & SQLCipher, `FSR-Q04` placeholder PNGs, `PR#13#4881229153` negative cash in `prologue_engine.mjs`) |
| **5. RPG Progression, Companion, MCP & Exports** | **`17`** | `D04, D04.1, D05, D08, D08.1, D09, D09.1, D16, D17, D27, D27.1, D27.2, D29, D40, D41, D42, D43` | **`COMPANION_RPG_DOMAIN_ONLY`** | `v0.0.8`, `v0.3.x`, `v0.5.x` (`B06#4881212193` per-trigger `Recovery XP` / clawback / refinancing churn, `FSR-Q01` forged MCP header bypass, LKP portability & real HTTP wiring) |

*(Total = `8 + 27 + 12 + 11 + 17 = 75` unique Decision IDs, `258` split atomic capabilities; **`0/75` runtime-verified** — spec self-checks only.)*

---

## 4. Remaining Human / Supervisor Blockers

| Blocker ID | Owner / Gate | Action Needed | Resume Condition |
|---|---|---|---|
| **`B06`** (`W0-01` Spec Gate) | ChatGPT Senior Supervisor | Review new exact SHA of consolidated `PR #15` (addressing `#7608051335` items 1–6, 5 `B06` threads, 3 PR `#12` threads, 3 PR `#11` threads, `Q05`, `Q06`, `v0.0.1` roadmap) | Supervisor verdict **`APPROVE SPECIFICATION`** -> unlocks `v0.0.1` clean baseline -> `v0.0.2` (`Q01`) -> `v0.0.3` (`Q02`) without redundant generic GO asks |
| **`ENV-SCHED-01`** (`Native /automation`) | Product Owner / Host | Sidecar [`fsr-automation-sidecar.json`](./scheduler-templates/fsr-automation-sidecar.json) hardened strictly to read-only grants; Remote DevBox VMs reset `~/.local/state/` across runs. Keep write grants interactive and prove scheduled `:20 WIB` tick + cross-session lock/cursor + `NO_CHANGE` + single scheduler on a persistent host (or merged GitHub-cursor workflow). | Actual multi-run `:20 WIB` scheduled + `NO_CHANGE` + lock/cursor evidence |
| **`B03b`** (`ENV-DEVICE-01`) | Owner / QA | Connect physical Android (`API 26+ >=3GB RAM`) / iPhone when reaching `v0.9.x` / `G6b` | Physical device soak evidence |
| **`B05` & `G6b/G6c`** | Product Owner | Explicit separate authorization prior to VPS/cost provisioning, `main` merge, GitHub Release tags, or closed/public pilot | Explicit Owner permission per external gate |
