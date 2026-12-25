#!/usr/bin/env bash
# Full-chain watchdog for Hermes at ${WORKSPACE_IP:-your-vps-ip}:3000
# Probes relay -> workspace -> gateway. Two consecutive failures => auto-repair + Telegram alert.
set -u
STATE=${HERMES_HOME:-$HOME/.hermes}/state/chain_fail_count
LOG=${HERMES_HOME:-$HOME/.hermes}/logs/chain-watchdog.log
mkdir -p ${HERMES_HOME:-$HOME/.hermes}/state
source config.env" 2>/dev/null || source "${HERMES_HOME:-$HOME/.hermes}/telegram.env 2>/dev/null

tg_notify() {
    [ -z "${TELEGRAM_BOT_TOKEN:-}" ] && return 0
    curl -s --max-time 15 -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
        -d "chat_id=${TELEGRAM_CHAT_ID}" \
        --data-urlencode "text=$1" > /dev/null
}

fail=0
# 1. relay+workspace: page
curl -s -m 15 -o /dev/null -w "%{http_code}" http://127.0.0.1:3000/ | grep -q 200 || fail=1
# 2. workspace API alive (auth endpoint responds, 401 with dummy is fine)
code=$(curl -s -m 15 -o /dev/null -w "%{http_code}" -X POST http://127.0.0.1:3000/api/auth -H 'Content-Type: application/json' -d '{"password":"__probe__"}')
[ "$code" = "401" ] || fail=1
# 3. gateway chat pipeline
curl -s -m 15 -o /dev/null http://127.0.0.1:8642/healthz || \
curl -s -m 15 -o /dev/null "http://127.0.0.1:9119/api/status" || fail=1

count=$(cat "$STATE" 2>/dev/null || echo 0)
if [ "$fail" = "0" ]; then
  echo 0 > "$STATE"
  echo "[$(date '+%F %T')] OK" >> "$LOG"
  exit 0
fi
count=$((count+1))
echo $count > "$STATE"
echo "[$(date '+%F %T')] FAIL #$count (auth_code=$code)" >> "$LOG"

if [ "$count" -ge 2 ]; then
  echo "[$(date '+%F %T')] repairing..." >> "$LOG"
  systemctl --user restart hermes-workspace-relay.service hermes-workspace.service
  sleep 8
  if curl -s -m 20 -o /dev/null -w "%{http_code}" http://127.0.0.1:3000/ | grep -q 200; then
    echo 0 > "$STATE"
    echo "[$(date '+%F %T')] REPAIRED" >> "$LOG"
    tg_notify "⚠️ Hermes :3000 self-repaired (workspace/relay restarted automatically)"
  else
    echo "[$(date '+%F %T')] still down after repair" >> "$LOG"
    ~/.hermes/scripts/tg-notify.sh "🔴 Hermes :3000 failed and auto-repair did not restore it — agent needs attention" || true
  fi
fi
