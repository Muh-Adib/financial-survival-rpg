# Antigravity Native Persistent `/automation` Guide (:20 WIB)

- **Owner Authorization (`2026-12-11`):** Approved activation of **Antigravity Native Persistent Automation** every hour at **minute `:20` WIB (`Asia/Jakarta`)**, scoped strictly to `Financial Survival RPG` (no merge, no production deploy, no paid services, no VPS provisioning, no external pilot, no force push).
- **Verified Official Surfaces (`antigravity.google/docs/commands/automation.md` & `docs/sidecars.md`):**
  1. **Antigravity App** (local always-on computer -> `~/.gemini/config/sidecars/<id>/sidecar.json`) OR **Antigravity Web** (**Remote Agents -> Automations tab**, cloud-scheduled even when laptop sleeps).
  2. **Important Honest Environment Fact:** This remote DevBox container (`devbox`) has no `~/.gemini/config/sidecars/` daemon or `agy` CLI (`command -v agy` = `NOT_FOUND`). Attempting to write a fake sidecar file inside `/home/antigravity/.gemini/` on this ephemeral DevBox will NOT schedule cloud runs — Antigravity's Automations scheduler registers new automations via the **Antigravity Web Automations UI** or **Antigravity App `/automation` command** as an Owner UI step!

---

## Owner 2-Step Activation Instructions (Prove Live Scheduled Run)

### Step 1 — Create the Automation in Antigravity Web / App
Paste this exact `/automation` command in your Antigravity App or Remote Agents chat (referencing [`fsr-automation-sidecar.json`](./fsr-automation-sidecar.json)):

```prompt
/automation every hour at minute 20 in Asia/Jakarta (CRON_TZ=Asia/Jakarta 20 * * * *), open Financial Survival RPG (${repo_dir}), read AGENTS.md, Control Issue #7, docs/ROADMAP.md, and ~/.local/state/fsr-automation/state/cursor.json. Check GitHub state with gh and fsr_automation.py: if NO_CHANGE, exit cleanly without posting on GitHub; otherwise execute one bounded eligible roadmap slice matching current gate status, verify with real tests, and post one concise <!-- fsr-local-automation --> [AGENT REPORT] on Issue #7. Strictly forbid merge, deploy, tag/release, VPS provisioning, paid services, real data, pilot, or force push.
```

### Step 2 — Review Scoped Grants & Run First Verification Execution
1. Open the **Automations** dashboard tab (automation initializes in **Paused** state per official docs).
2. Confirm workspace access is limited strictly to **Financial Survival RPG** (`workspace_uris`) and permissions match the least-privilege list in [`fsr-automation-sidecar.json`](./fsr-automation-sidecar.json) (no destructive OS/deploy grants, no fallback model).
3. Switch the automation **ON** and click **Run Now** once (or wait for the next `:20 WIB` tick).
4. **Proof Collected Automatically Once Fired:** The scheduled conversation will execute `run-once`, verify single-instance lock + `cursor.json` persistence, test `NO_CHANGE` anti-loop, and log the live scheduled run ID + timestamp back to Issue `#7` if any actionable delta exists (or cleanly in `runner.log` if `NO_CHANGE`).
