# Hermes Ops Toolkit

Self-healing operations layer for [Hermes Agent](https://hermes-agent.nousresearch.com) and always-on AI agent deployments on a VPS.

Agent frameworks give you an agent. They do not give you the boring-but-critical part: keeping it alive 24/7, backing it up with rollback, detecting silent failures, and alerting you before you find out from absence of output. This toolkit is that layer — hardened from production use on a personal Hermes deployment (gateway + dashboard + workspace + cron timers) and packaged so anyone can run the same patterns.

## What it does

| Capability | Scripts | How it self-heals |
|---|---|---|
| Health checks | `health-check.sh`, `health-check-automated.sh` | 15+ probes: services, disk, RAM, auth files, timers, backups, tunnels |
| Auto-fix + learning | `health/auto-fix.sh`, `health/learner.sh` | Applies safe repairs, logs what failed, feeds a fix-history the health system learns from |
| Chain watchdog | `chain-watchdog.sh` | Probes relay → workspace → gateway; two consecutive failures triggers auto-repair + push alert |
| Cloudflare tunnel watchdog | `tunnel-watchdog.sh` | Quick tunnels get a new random hostname on every restart; this probes the live URL, restarts the service, and pushes the new working URL so bookmarks never silently die |
| Gateway restart watcher | `gateway-restart-watcher.sh` | Out-of-process restart: a session inside the gateway writes a request file; a systemd unit outside the process tree performs the restart safely |
| Backups + rollback | `backup.sh`, `auto-backup.sh`, `backup-to-dropbox.sh`, `restore.sh` | Versioned tar.gz with manifest, 7-day retention, Dropbox sync with OAuth token auto-refresh |
| Push notifications | `telegram_verify.sh` (+ shared env) | Retry + dedupe (success once/day, failures rate-limited), bot diagnostics |
| Daily lint | `daily-health-lint.sh`, `lint.sh` | shellcheck / yamllint / pylint sweep over your agent scripts |
| Maintenance | `daily-summary.sh`, `weekly-cleanup.sh`, `weekly-model-check.sh`, `memory-clean.sh` | Scheduled housekeeping via systemd timers |
| Graph rebuilds | `rebuild-on-change.sh`, `auto-rebuild.py`, `build-graph.sh` | Rebuild knowledge-graph artifacts on file change |
| Host monitors | `vps-health-monitor.sh`, `freellm-health-monitor.sh` | RAM/disk/service sweeps and free-LLM provider health polling |

Plus `systemd/`: 21 ready-to-install `.service`/`.timer` units that schedule everything above with user-level systemd — no root, no cron clutter, full journald logging.

## Why this matters

Most agent deployments die quietly: a tunnel hostname rotates, a timer silently fails, a token expires, and the agent stops producing output with no error anywhere. This toolkit turns that failure class into detected, alerted, auto-repaired events. It is the missing ops layer between "agent framework" and "agent you can trust unattended."

## Requirements

- Linux with systemd user services (Ubuntu/Debian tested)
- `bash`, `curl`, `python3`
- Optional: `shellcheck`, `yamllint`, `pylint`, `dropbox` python package

## Quick start

```bash
git clone https://github.com/saurabh65070/hermes-ops-toolkit.git
cd hermes-ops-toolkit
cp config.example.env config.env        # fill in your own creds — see below
chmod 600 config.env
./install.sh                            # copies scripts + timers, reloads systemd
systemctl --user list-timers | grep hermes   # verify the schedule
bash scripts/health-check.sh            # first health sweep
```

## Configuration

All credentials are read from the environment — nothing is hardcoded:

| Variable | Used by | Notes |
|---|---|---|
| `HERMES_HOME` | everything | defaults to `$HOME/.hermes` |
| `HERMES_BACKUP_DIR` | backup/restore | defaults to `$HOME/backup` |
| `TELEGRAM_BOT_TOKEN` | notifiers, watchdogs | optional; scripts degrade silently if unset |
| `TELEGRAM_CHAT_ID` | notifiers, watchdogs | optional |
| `WORKSPACE_IP` | chain watchdog | your VPS IP or hostname |

`install.sh` sources `config.env` into the timer environment drop-ins. Never commit `config.env` (it is in `.gitignore`).

## Layout

```
scripts/    30 production scripts (health, watchdogs, backup, notifications, maintenance)
systemd/    21 .service/.timer units for user-level scheduling
install.sh  installer for scripts + timers + env drop-in
config.example.env
```

## Security posture

- No credentials in any file in this repo (verified by secret scan before publishing).
- Backups `chmod 600` sensitive files and warn about auth.json contents.
- Watchdogs alert before damage: two-failure rule prevents restart storms.

## License

MIT
