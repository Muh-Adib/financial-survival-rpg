# Antigravity Native Persistent `/automation` Guide (:20 WIB)

- **Owner Authorization (`#7#issuecomment-7607571582` Relay, `2026-12-11`):** Approved activation in principle of **Antigravity Native Persistent Automation** every hour at **minute `:20` WIB (`Asia/Jakarta`)**, scoped strictly to `Financial Survival RPG` (no merge, no production deploy, no paid services, no VPS provisioning, no external pilot, no force push).
- **Security Gate (`ENV-SCHED-01` / Review `#7608051335`):**
  - Antigravity `sidecars.md` `access_grants` performs command-prefix matching (`command(<prefix>)`), which **cannot** enforce `--no-force`, branch-not-`main`, or disallow trailing options like `git diff --output=<file>` / `git log --output=<file>` / `git fetch --upload-pack=<cmd>` inside broad prefixes (`4884501280`).
  - Therefore, [`fsr-automation-sidecar.json`](./fsr-automation-sidecar.json) restricts `access_grants` **exclusively to 3 non-file-writing, non-exec read-only commands** (`gh issue view 7 -R Muh-Adib/financial-survival-rpg`, `gh pr list -R Muh-Adib/financial-survival-rpg`, `git status`). `git diff`, `git log`, `git fetch origin`, unpinned `gh pr view`, and all write/code/test actions remain **interactive / explicit user confirmation** (`interactive_only_excluded`) until an audited wrapper validating arguments is merged on `main`.
  - Note on enforcement boundary: on **Antigravity Remote Agents**, GitHub/git credentials are further sandboxed by the platform to `<project_resources>` (`Muh-Adib/financial-survival-rpg`) and forbid `main` policy updates unless separately allowed; on a **Local Antigravity App** host, OS permissions are user-wide, making strict exclusion of file-output-capable prefixes mandatory.
- **Verified Environment Reality (Observed Live on `2026-12-11` Remote Run):**
  1. **Antigravity Web Remote Agents** spin up a fresh **ephemeral DevBox VM** per `/automation` conversation cloned from `main`. Because `PR #15` is not merged (`merge` forbidden), `main` does not yet contain `docs/ROADMAP.md` or `fsr_automation.py`, and `~/.local/state/fsr-automation/` does **NOT** persist across separate Remote Agent conversations.
  2. Consequently, on Remote Agents, **GitHub Control Issue `#7` comments (`<!-- fsr-local-automation -->` cursor) + PR head SHAs** act as the durable cross-session state, while local `repo.lock.json` / `cursor.json` persistence and `NO_CHANGE` filesystem skipping require a **persistent always-on local host** (e.g., Antigravity App on the Owner's computer) and remain **`ENV-SCHED-01 OPEN / PARTIAL`** until proven across consecutive scheduled `:20 WIB` ticks.

---

## Owner 2-Step Activation Instructions (Read-Only Safe Baseline)

### Step 1 — Create the Automation in Antigravity Web / App
Paste this exact `/automation` prompt (matching [`fsr-automation-sidecar.json`](./fsr-automation-sidecar.json) read-only posture):

```prompt
/automation every hour at minute 20 in Asia/Jakarta (CRON_TZ=Asia/Jakarta 20 * * * *), open Financial Survival RPG (${repo_dir}), read AGENTS.md, Control Issue #7 (gh issue view 7 -R Muh-Adib/financial-survival-rpg), open PRs, and docs/ROADMAP.md (fetching PR #15 if not yet merged on main). Check GitHub state with gh (and ~/.local/state/fsr-automation/state/cursor.json + fsr_automation.py if present on a persistent host): if NO_CHANGE beyond our <!-- fsr-local-automation --> report, exit cleanly without posting on GitHub; otherwise execute one bounded eligible roadmap slice matching current gate status, verify with real commands, and post one concise <!-- fsr-local-automation --> [AGENT REPORT] on Issue #7. Strictly forbid merge, deploy, tag/release, VPS provisioning, paid services, real data, pilot, or force push.
```

### Step 2 — Verify Least-Privilege Permissions Before Enabling
1. Open the **Automations** dashboard tab (initializes **Paused**).
2. Confirm workspace scope is strictly **Financial Survival RPG** (`workspace_uris`) and **DO NOT** pre-approve broad `git push`, `gh api`, `git checkout`, or `python3` grants (`interactive_only_excluded`).
3. Keep `access_grants` limited to read-only inspection; approve any specific commit/PR update/comment interactively or only after a dedicated audited wrapper exists on `main`.
4. To complete **`ENV-SCHED-01`** closure, collect live proof of: (a) an automatic `:20 WIB` scheduled tick, (b) cross-session lock/cursor persistence across two runs on a persistent host, (c) `NO_CHANGE` silent exit, and (d) single-scheduler non-duplication.
