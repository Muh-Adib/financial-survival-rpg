# Local Automation Environment Audit, Design & Operations Runbook

- **Audit Date:** `2026-12-11` (`Asia/Jakarta`)
- **Control Issue:** `https://github.com/Muh-Adib/financial-survival-rpg/issues/7`
- **Gate Status:** **`REVIEW_ONLY / WITHHOLD`** (Scheduler **NOT** activated; prepared for Owner review/activation only)
- **Out-of-Tree Harness Location:** `/home/antigravity/.local/state/fsr-automation/`
- **Unactivated Scheduler Templates (Repo Mirror):** `docs/audit/scheduler-templates/`

---

## 1. Automation Environment Audit (Deliverable #1)

| Component | Verified Observed State |
|---|---|
| **OS & Kernel** | `Ubuntu 24.04.5 LTS` (`Linux devbox 6.18.65 x86_64`) |
| **Host Type & Persistence** | Remote Antigravity DevBox VM — pauses/sleeps between conversation turns (`session-scoped`), NOT an always-on daemon server |
| **Compute & Disk** | `2` vCPU, `7.8 GiB` RAM (`7.1 GiB` available), `8.0 GiB` swap, `98 GiB` overlay (`84 GiB` free) |
| **Git & GitHub Auth** | `git 2.56.1`, `gh 2.103.3` authenticated as `Muh-Adib` with read/write repo access |
| **Repo Working Tree** | `/home/antigravity/Muh-Adib/financial-survival-rpg` |
| **Agent CLIs** | `agy`: `NOT_FOUND`, `claude`: `NOT_FOUND`, `codex`: `NOT_FOUND` (`/opt/antigravity/bin` contains plugin OAuth helpers only) |
| **OS Schedulers** | `crontab`/`cron`: `NOT_FOUND`, `at`: `NOT_FOUND`, `launchctl`: `NOT_FOUND`, `systemctl --user list-timers`: fails (`Failed to connect to bus: No medium found`) |
| **Toolchains** | `rustc 1.100.0`, `cargo 1.100.0`, `Flutter 3.50.0`, `Dart 3.14.0`, `PostgreSQL 16.16`, `SQLCipher 4.5.6`, `Blender 4.0.2`, `Node v22.23.5`, `Python 3.12.16` |
| **Skills Runtime** | `32` project skills under `.agents/skills/` (`25` session-indexed + `7` `antislop*`/`bug-slop` active next session / readable by path now) |

---

## 2. Root Cause Why Previous Local Automation Did Not Run (Deliverable #2)

A two-layer structural gap prevented unattended execution on the previous cycle:

1. **Pausable VM & Missing Scheduler Daemon (`ENV-SCHED-01`):** This workspace runs inside a managed remote DevBox VM that pauses between turns and has neither `cron`/`launchd`/`at` nor an active user D-Bus session for `systemd --user` timers.
2. **Missing Engineering-Agent Invoker Binary:** Even if an OS timer fired here, `agy` headless CLI is not installed in the DevBox (`command -v agy` exits non-zero). The previous `fsr_automation.py` only polled `gh` and wrote `cursor.json`; `fsr_automation.py start` honestly exited `2` (`BLOCKED_NO_HOST_SCHEDULER`) rather than pretending a polling loop invokes an engineering agent.

---

## 3. Verified Antigravity Unattended Invocation Methods (Deliverable #3)

Verified directly against official documentation (`https://antigravity.google/docs/commands/automation.md`, `schedule.md`, `cli/headless.md`, `cli/reference.md`):

| Official Mechanism | Verified Capability & Syntax | Recommended Use |
|---|---|---|
| **Antigravity Native `/automation`** | Runs on **Antigravity App** & **Antigravity Web (Remote Agents)**; survives restarts; cron pinned with `CRON_TZ=Asia/Jakarta`; starts fresh chat per run; starts **Paused** until user approves scoped `agent_permissions` | **Primary Option** if Owner enables via Antigravity App / Remote Agents Automations tab |
| **Antigravity Headless CLI `agy -p`** | `agy -p "<prompt>" --output-format json --print-timeout 15m --model <pinned-slug> --mode default --sandbox`; non-interactive; exits non-zero on error/unknown model (no silent fallback); uses cached auth | **Primary Option** on an always-on workstation (macOS `launchd`, Linux `systemd --user` with linger, Windows Task Scheduler) |
| **Antigravity `/schedule`** | Conversation-scoped timer/cron (`MaxIterations`, `IsDaemon`) | Session check-ins only (dies if session closes) |

Zero unverified or fabricated flags are used. `fsr_automation.py` refuses `--invoke-agent` (`BLOCKED_NO_AGENT_CLI`) unless verified `agy` is actually on `PATH`.

---

## 4. Owner-Authorized Native Automation Package (`2026-12-11` — `:20 WIB`)

- **Owner Authorization Relay (`#7#issuecomment-7607571582`):** Relays Owner approval in principle for **Antigravity Native Persistent Automation** every hour at **minute `:20` Asia/Jakarta** (`CRON_TZ=Asia/Jakarta 20 * * * *`), staggered **+10 minutes** after ChatGPT Senior Supervisor (`:10` WIB), subject to scoped permissions and no new paid service/provisioning.
- **Actual Permission Enforcement & Hardening (`ENV-SCHED-01` / `#7608051335`):**
  - Antigravity `sidecars.md` `access_grants` performs command-prefix matching (`command(<prefix>)`), which **cannot** enforce negative argument guards (e.g., forbidding `--force` or `main` inside `git push`, forbidding `PUT .../merge` inside `gh api`, forbidding `--output=<file>` inside `git diff`/`git log`, forbidding `--upload-pack` inside `git fetch`, or restricting arbitrary `python3` code; `4884501280`).
  - Accordingly, [`fsr-automation-sidecar.json`](./scheduler-templates/fsr-automation-sidecar.json) restricts automatic `access_grants` **strictly to 3 non-file-writing, non-exec read-only commands** (`command(gh issue view 7 -R Muh-Adib/financial-survival-rpg)`, `command(gh pr list -R Muh-Adib/financial-survival-rpg)`, `command(git status)`). All mutating/execution commands plus file-output-capable/unpinned prefixes (`gh api`, `gh issue comment`, `gh pr create`, `gh pr view`, `git checkout`, `git add`, `git commit`, `git push`, `git diff`, `git log`, `git fetch origin`, `python3`, `cargo test`, `flutter test`, `flutter analyze`) are listed under `interactive_only_excluded` and stay interactive / human-approved until an audited argument-validating wrapper is merged on `main`.
  - On **Remote Agents**, GitHub/git credentials are further bounded by platform project attachment (`<project_resources>` = `Muh-Adib/financial-survival-rpg`) and policy restrictions on `main`; on a **Local App** workstation, OS permissions are user-wide, making strict exclusion of `--output`-capable prefixes essential.
- **Live Remote DevBox Observation (`2026-12-11T06:47Z` / `13:47 WIB`):**
  - A live `/automation` invocation in Remote Agents booted a **fresh ephemeral DevBox VM** cloned from `main` (`3e624ac`). Neither unmerged `docs/ROADMAP.md` nor out-of-tree `~/.local/state/fsr-automation/` persisted from the earlier DevBox conversation (`ls ~/.local/state/` showed only `gh/`).
  - **Consequence:** On Remote Agents, durable cross-session cursor state MUST be derived from **GitHub Control Issue `#7` + open PR head SHAs** (never assuming `~/.local/state/` survives across ephemeral VMs), while cross-session filesystem `repo.lock.json` / `cursor.json` persistence, automatic `:20 WIB` scheduled tick proof, `NO_CHANGE` skip proof, and single-scheduler verification remain **`ENV-SCHED-01 OPEN / PARTIAL`** until proven across consecutive scheduled runs on a persistent host (or merged GitHub-cursor harness).
- **Verified Official Package (`docs/audit/scheduler-templates/`):**
  - [`fsr-automation-sidecar.json`](./scheduler-templates/fsr-automation-sidecar.json) — `sidecars.md` `builtin: "schedule"` + `agentapi new-conversation` schema with project-scoped `workspace_uris` (`${repo_dir}`) and read-only `access_grants`.
  - [`antigravity-native-automation.md`](./scheduler-templates/antigravity-native-automation.md) — **Exact 2-step Owner UI activation flow** for Antigravity Web (**Remote Agents -> Automations**) or Antigravity App **`/automation`**.
  - Fallback workstation templates (for local always-on hosts with `agy -p`): `com.muhadib.fsr.local-agent.plist` (macOS), `fsr-local-agent.{service,timer}` (Linux), `fsr-local-agent-windows-task.ps1`, and `crontab.example`.

---

## 5. Lock, Durable Cursor, Backoff & Anti-Loop Design (Persistent Workstation Harness — Out-of-Tree Reference)

*(Note: `~/.local/state/fsr-automation/fsr_automation.py` is an out-of-tree local workstation script created in the earlier conversation VM; it is NOT stored in this ephemeral DevBox VM across sessions and is NOT present in `main`.)*

1. **Atomic Single-Instance Lock (`state/repo.lock.json` via `O_CREAT | O_EXCL`):**
   - Stores `pid`, `hostname`, `execution_id`, `repo_path`, `mode`, `acquired_at`, `heartbeat_at`, `lease_expires_at`.
   - Active live lock causes immediate `LOCK_ACTIVE_SKIP` exit without disturbing the active worker.
   - Stale lock recovery runs ONLY when `(same_host and not pid_alive)` OR `(different_host and lease_expired)`.
2. **11-Field Atomic Durable Cursor (`state/cursor.json`, `0600`, `fsync` + `os.replace`, zero credentials):**
   - `last_processed_comment_id`, `last_reviewed_head_sha`, `current_task_id`, `claimed_branch`, `claimed_owner`, `gate_status`, `task_phase` (`READY | CLAIMED | IN_PROGRESS | VERIFYING | IN_REVIEW | BLOCKED | VERIFIED | CLOSED`), `completed_verification_evidence`, `retry_count`, `blocker_fingerprint`, `last_actionable_report_id`, `resume_condition`.
3. **Resilience & Anti-Loop:**
   - Bounded retry (`--max-retries 3`) with exponential backoff (`2s, 4s, 8s`) on `gh` calls and `SIGTERM`/`SIGINT` graceful checkpoint save + lock cleanup.
   - Ignores self comments (`<!-- fsr-local-automation -->` and `self_comment_ids`).
   - Exits cleanly with `NO_CHANGE` (zero GitHub posts, zero `agy` token spend) when digest is unchanged.
   - Deduplicates identical failure/blocker fingerprints in cursor rather than posting repetitive comments.
   - Rotating logs (`1 MiB` x `5` backups) in `~/.local/state/fsr-automation/logs/runner.log`.

---

## 6. Operations Runbook (Deliverable #6)

```bash
RUNNER="$HOME/.local/state/fsr-automation/fsr_automation.py"

# Check live status, lock, cursor, and next :20 WIB slot
python3 "$RUNNER" status

# Safe read-only poll + cursor sync (zero GitHub comments or code edits)
python3 "$RUNNER" run-once --mode REVIEW_ONLY --dry-run

# Pause / Resume / Controlled Stop (wait for any live lock; stop sets STOPPED flag)
python3 "$RUNNER" pause
python3 "$RUNNER" resume
python3 "$RUNNER" stop

# Controlled post-approval start gate (exits 2 unless Owner approved AND host has scheduler + agy)
python3 "$RUNNER" start
python3 "$RUNNER" start --confirm-owner-approval
```

**Shutdown After Final Signoff:** Run `python3 "$RUNNER" stop`, disable/unload OS scheduler (`launchctl bootout` / `systemctl --user disable --now fsr-local-agent.timer` / toggle Off in Antigravity Automations tab), and verify `status` shows `"stopped": true, "lock_active": false`.

---

## 7. Verified Test Evidence (Deliverables #8, #9, #10)

Executed on `devbox` (`2026-12-11T00:16Z`):

| Test | Command Summary | Observed Result |
|---|---|---|
| **#8A Dry-Run Observation** | `fsr_automation.py run-once --mode REVIEW_ONLY --dry-run` | `status: "STATE_CHANGED_OBSERVED"`, detected `#7#issuecomment-7592569589` (`IC_kwDOWCrUB88AAAABxI1q9Q`), `gate_status: "REVIEW_ONLY_WITHHOLD"`, `0` GitHub writes |
| **#8B No-Op Anti-Loop** | Second immediate `run-once --mode REVIEW_ONLY --dry-run` | `status: "NO_CHANGE"`, `agent_invocation.status: "SKIPPED_NO_CHANGE"`, `0` GitHub writes |
| **#8C Honest No-Fake-Agent** | `run-once --invoke-agent --force-agent-check` | `status: "BLOCKED_NO_AGENT_CLI"` (`blocker_id: "ENV-SCHED-01"`, refused fake execution) |
| **#8D/E Start Safety** | `start` & `start --confirm-owner-approval` | Exit `2` (`HOLD_AWAITING_OWNER_ACTIVATION`, then `BLOCKED_ENV_SCHED_01`) |
| **#9 Duplicate Prevention** | Live background PID `41834` holding `repo.lock.json` + concurrent `run-once` | Concurrent run returned `LOCK_ACTIVE_SKIP`, logged `holder_pid=41834`, `LIVE_HOLDER_STILL_ALIVE=true` |
| **#10 Restart Recovery** | Dead PID `999999` + expired lease + `cursor.json` (`task_phase: "IN_PROGRESS"`, `W0-RECONCILE-CHECKPOINT`) | Logged `STALE_LOCK_RECOVERED`, `CHECKPOINT_RESUMED`, completed run cleanly, `lock_exists_after_run=false` |
