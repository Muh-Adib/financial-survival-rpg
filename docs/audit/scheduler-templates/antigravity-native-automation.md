# Native Antigravity `/automation` Configuration (DO NOT ACTIVATE BEFORE OWNER APPROVAL)

Per official documentation (`https://antigravity.google/docs/commands/automation.md`):
- `/automation` runs on **Antigravity App** and **Antigravity Web ([Remote Agents](https://antigravity.google/docs/remote-agents#automations-and-swarm))**.
- Uses 5-field cron pinned with `CRON_TZ=<IANA zone>`, persists across sessions/restarts, starts in **Paused** state until the user reviews `agent_permissions` and turns it **On**, and starts a fresh agent conversation on each run.
- Unattended runs automatically deny unapproved actions unless scoped grants (e.g., `command(gh issue view)`, `command(python3 /path/to/fsr_automation.py ...)`) were recorded during the initial test run or reviewed in `sidecar.json` / Automations tab.

## Proposed Setup Prompt (Paste into Antigravity App or Remote Agents ONLY AFTER Owner Approval)

```prompt
/automation every hour at minute 20 Asia/Jakarta time (CRON_TZ=Asia/Jakarta 20 * * * *), run python3 /ABS/PATH/fsr_automation.py run-once --mode REVIEW_ONLY against /ABS/PATH/financial-survival-rpg. If status is NO_CHANGE exit cleanly with zero GitHub posts. Only if actionable changes occurred on Muh-Adib/financial-survival-rpg (#7/#8/#9/open PRs), execute one bounded authorized slice matching gate_status and post one consolidated [AGENT REPORT] with <!-- fsr-local-automation --> to Issue #7.
```

## Activation & Safety Rules
1. Staggered at **`:20` WIB (`Asia/Jakarta`)**, +10 minutes after ChatGPT Senior Supervisor (`:10` WIB).
2. Keep `sidecar.json` `agent_permissions` strictly scoped (no wildcard shell, no auto-merge, no deploy/provisioning).
3. Review permissions in the **Automations** dashboard tab before switching from **Paused** to **On**.
4. Switch **Off** and archive once all agreed scope is verified and Owner grants final sign-off.
