#!/bin/bash
# Hermes Workspace tunnel watchdog
# - verifies the live trycloudflare URL serves the app
# - auto-restarts the tunnel when it's down
# - pushes the current working URL to Telegram whenever it changes
# (quick tunnels get a NEW random hostname on every restart; old bookmarks die)

set -u
SERVICE="cloudflared-hermes.service"
# systemctl --user needs XDG_RUNTIME_DIR under cron
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
STATE="${HERMES_HOME:-$HOME/.hermes}/state/tunnel_url.txt"
LOG="${HERMES_HOME:-$HOME/.hermes}/logs/tunnel-watchdog.log"
IP_URL="http://${WORKSPACE_IP:-your-vps-ip}:3000"

source config.env" 2>/dev/null || source "${HERMES_HOME:-$HOME/.hermes}/telegram.env 2>/dev/null

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG"; }

send_notification() {
    [ -z "${TELEGRAM_BOT_TOKEN:-}" ] && { log "no telegram token"; return 1; }
    curl -s --max-time 15 -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
        -d "chat_id=${TELEGRAM_CHAT_ID}" \
        --data-urlencode "text=$1" \
        -d "disable_notification=false" > /dev/null
}

current_url() {
    sudo journalctl -u "$SERVICE" --no-pager 2>/dev/null \
        | grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' | tail -1
}

probe() { curl -s -m 20 -o /dev/null -w "%{http_code}" "$1/" 2>/dev/null; }

seed_and_notify() {
    local url="$1" reason="$2"
    mkdir -p "$(dirname "$STATE")"
    echo "$url" > "$STATE"
    send_notification "Workspace link ($reason):\n\n$url\n\nOld links no longer work — open this one and re-create your bookmark / home-screen shortcut.\nIP backup (never changes): $IP_URL" "🌐 Hermes Workspace URL"
}

URL=$(current_url)
SAVED=$(cat "$STATE" 2>/dev/null)

# Healthy?
if [ -n "$URL" ] && [ "$(probe "$URL")" = "200" ]; then
    if [ "$URL" != "$SAVED" ]; then
        log "URL changed: $SAVED -> $URL"
        seed_and_notify "$URL" "updated"
    else
        log "OK $URL"
    fi
    exit 0
fi

# Down: restart the tunnel service and re-check
log "probe failed (url=$URL), restarting $SERVICE"
sudo systemctl restart "$SERVICE"
sleep 25
URL=$(current_url)
CODE=$(probe "$URL")
if [ -n "$URL" ] && [ "$CODE" = "200" ]; then
    log "repaired: $URL"
    seed_and_notify "$URL" "auto-repaired"
else
    log "STILL DOWN after restart (code=$CODE url=$URL)"
    send_notification "Workspace tunnel down (code=${CODE:-none}). Check: systemctl status $SERVICE\nIP backup: $IP_URL" "⚠️ Workspace ALERT"
fi
