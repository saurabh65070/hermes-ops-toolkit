#!/bin/bash
# =============================================================================
# VPS HEALTH MONITOR & AUTO-HEALER — ${WORKSPACE_IP:-your-vps-ip}
# Monitors: systemd user services, systemd system services, docker containers,
#           HTTP endpoints. Auto-restarts on failure. Alerts via Telegram.
# Runs every 3 minutes via systemd timer.
# =============================================================================

set -uo pipefail

# --- Paths ---
STATE_DIR="${HERMES_HOME:-$HOME/.hermes}/state"
LOG_DIR="${HERMES_HOME:-$HOME}/logs"
STATE_FILE="$STATE_DIR/vps-health-state.json"
LOG_FILE="$LOG_DIR/vps-health.log"
TELEGRAM_ENV="config.env" 2>/dev/null || source "${HERMES_HOME:-$HOME/.hermes}/telegram.env"
TUNNEL_STATE="${HERMES_HOME:-$HOME/.hermes}/state/tunnel_url.txt"

mkdir -p "$STATE_DIR" "$LOG_DIR"

export XDG_RUNTIME_DIR="/run/user/$(id -u)"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"

# Resource thresholds
DISK_WARN=85
DISK_CRIT=95
RAM_MIN_MB=500

# --- Load Telegram credentials ---
TELEGRAM_BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}"
TELEGRAM_CHAT_ID="${TELEGRAM_CHAT_ID:-}"
if [ -f "$TELEGRAM_ENV" ]; then
    # shellcheck disable=SC1090
    source "$TELEGRAM_ENV"
fi

# --- Logging ---
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

alert() {
    local msg="⚠️ VPS ALERT: $1"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ALERT: $1" | tee -a "$LOG_FILE"
    if [ -n "${TELEGRAM_BOT_TOKEN:-}" ] && [ -n "${TELEGRAM_CHAT_ID:-}" ]; then
        curl -s --max-time 15 -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
            -d "chat_id=${TELEGRAM_CHAT_ID}" \
            --data-urlencode "text=$msg" > /dev/null 2>&1 || true
    fi
}

recovery() {
    local msg="✅ VPS RECOVERED: $1"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] RECOVERY: $1" | tee -a "$LOG_FILE"
    if [ -n "${TELEGRAM_BOT_TOKEN:-}" ] && [ -n "${TELEGRAM_CHAT_ID:-}" ]; then
        curl -s --max-time 15 -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
            -d "chat_id=${TELEGRAM_CHAT_ID}" \
            --data-urlencode "text=$msg" > /dev/null 2>&1 || true
    fi
}

# --- State management (JSON) ---
# State file shape: {"checks": {"name": {"status": "ok|fail", "fails": 0}}}
get_state() {
    local name="$1"
    local key="$2"
    if [ -f "$STATE_FILE" ]; then
        python3 -c "
import json,sys
try:
    d=json.load(open('$STATE_FILE'))
    print(d.get('checks',{}).get('$name',{}).get('$key',''))
except Exception:
    print('')
" 2>/dev/null
    else
        echo ""
    fi
}

set_state() {
    local name="$1"; local key="$2"; local val="$3"
    python3 - "$STATE_FILE" "$name" "$key" "$val" <<'PY'
import json, sys, os
path, name, key, val = sys.argv[1:5]
d = {}
if os.path.exists(path):
    try:
        d = json.load(open(path))
    except Exception:
        d = {}
checks = d.setdefault('checks', {})
entry = checks.setdefault(name, {})
entry[key] = val
d['checks'] = checks
os.makedirs(os.path.dirname(path), exist_ok=True)
with open(path, 'w') as f:
    json.dump(d, f, indent=2)
PY
}

# Threshold: restart + alert after this many consecutive failures
FAIL_THRESHOLD=2

# --- Check runners ---

# Returns 0=healthy, 1=unhealthy
check_systemd_user() {
    local svc="$1"
    if systemctl --user is-active --quiet "$svc" 2>/dev/null; then
        return 0
    fi
    return 1
}

check_systemd_system() {
    local svc="$1"
    if systemctl is-active --quiet "$svc" 2>/dev/null; then
        return 0
    fi
    return 1
}

check_docker() {
    local container="$1"
    local status
    status=$(docker inspect --format='{{.State.Status}}' "$container" 2>/dev/null || echo "")
    if [ "$status" = "running" ]; then
        return 0
    fi
    return 1
}

check_docker_healthy() {
    local container="$1"
    local health
    health=$(docker inspect --format='{{.State.Health.Status}}' "$container" 2>/dev/null || echo "none")
    # 'healthy' or 'none' (no healthcheck) = OK ; 'unhealthy' = FAIL
    if [ "$health" = "healthy" ] || [ "$health" = "none" ]; then
        return 0
    fi
    return 1
}

check_http() {
    local url="$1"
    local code
    if [[ "$url" == https://* ]]; then
        code=$(curl -s -k -o /dev/null -w "%{http_code}" --max-time 10 "$url" 2>/dev/null || echo "000")
    else
        code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "$url" 2>/dev/null || echo "000")
    fi
    if [ "$code" = "200" ] || [ "$code" = "401" ]; then
        return 0
    fi
    return 1
}

check_traefik_80() {
    local code
    code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 -H "Host: ${WORKSPACE_IP:-your-vps-ip}" http://127.0.0.1:80/ 2>/dev/null || echo "000")
    if [ "$code" = "200" ] || [ "$code" = "401" ]; then
        return 0
    fi
    return 1
}

# Check that a TCP port is accepting connections
check_port() {
    local port="$1"
    (echo > /dev/tcp/127.0.0.1/"$port") 2>/dev/null
}

# Check disk usage on a mount point (returns 0 if below warn threshold)
check_disk() {
    local mount="$1"
    local usage
    usage=$(df "$mount" 2>/dev/null | awk 'NR==2 {print $5}' | tr -d '%')
    [ -z "$usage" ] && return 1
    if [ "$usage" -ge "$DISK_CRIT" ]; then
        return 2  # critical
    elif [ "$usage" -ge "$DISK_WARN" ]; then
        return 1  # warning
    fi
    return 0
}

# Check available RAM in MB
check_ram() {
    local available
    available=$(free -m 2>/dev/null | awk '/Mem:/ {print $7}')
    [ -z "$available" ] && return 1
    [ "$available" -gt "$RAM_MIN_MB" ] && return 0 || return 1
}

# Check TLS certificate expiry (days remaining)
check_cert_expiry() {
    local host="$1"; local port="$2"
    local enddate days remaining
    enddate=$(echo | openssl s_client -connect "${host}:${port}" -servername "$host" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
    [ -z "$enddate" ] && return 1
    remaining=$(python3 -c "
import datetime
try:
    exp = datetime.datetime.strptime('$enddate', '%b %d %H:%M:%S %Y %Z')
    print(max(0, (exp - datetime.datetime.utcnow()).days))
except Exception:
    print(-1)
" 2>/dev/null)
    [ -z "$remaining" ] && return 1
    [ "$remaining" -lt 7 ] && return 2   # critical: expires in < 7 days
    [ "$remaining" -lt 14 ] && return 1  # warning: expires in < 14 days
    return 0
}

# --- Healers ---

heal_systemd_user() {
    local svc="$1"
    log "RESTARTING user service: $svc"
    systemctl --user restart "$svc" >> "$LOG_FILE" 2>&1 || true
    sleep 5
}

heal_systemd_system() {
    local svc="$1"
    log "RESTARTING system service: $svc"
    sudo systemctl restart "$svc" >> "$LOG_FILE" 2>&1 || true
    sleep 5
}

heal_docker() {
    local container="$1"
    log "RESTARTING docker container: $container"
    docker restart "$container" >> "$LOG_FILE" 2>&1 || true
    sleep 8
}

heal_docker_compose() {
    local dir="$1"; local svc="$2"
    log "RESTARTING docker compose: $dir/$svc"
    (cd "$dir" && docker compose restart "$svc" >> "$LOG_FILE" 2>&1) || true
    sleep 8
}

heal_traefik() {
    local name="$1"
    log "RESTARTING Traefik proxy (coolify-proxy) for: $name"
    docker restart coolify-proxy >> "$LOG_FILE" 2>&1 || true
    sleep 8
}

# Resource checks cannot be auto-restarted; healer logs manual action needed
heal_disk() {
    local name="$1"
    log "MANUAL ACTION NEEDED: disk usage critical on $name - free up space or expand storage"
    alert "$name disk CRITICAL - manual cleanup required"
}

heal_ram() {
    local name="$1"
    log "MANUAL ACTION NEEDED: available RAM below ${RAM_MIN_MB}MB on $name"
    alert "$name RAM critically low - manual intervention required"
}

heal_cert() {
    local name="$1"
    log "MANUAL ACTION NEEDED: TLS certificate expiring soon for $name"
    alert "$name TLS certificate expiring - renew soon"
}

# --- Evaluate a single check ---
# name: unique check id
# check_fn: function returning 0/1/2 (2 = critical, immediate alert)
# heal_fn: function to call on failure (can be empty)
eval_check() {
    local name="$1"; local check_cmd="$2"; local heal_cmd="$3"
    local prev_status prev_fails
    prev_status=$(get_state "$name" "status")
    prev_fails=$(get_state "$name" "fails")
    [ -z "$prev_fails" ] && prev_fails=0

    local rc=0
    eval "$check_cmd" || rc=$?

    # rc=2 means critical failure (e.g., disk full, cert expiring soon) -> immediate alert
    if [ "$rc" -eq 2 ]; then
        set_state "$name" "status" "fail"
        set_state "$name" "fails" "$((prev_fails + 1))"
        log "CRITICAL: $name (rc=2)"
        alert "$name is CRITICAL (rc=2)"
        return 1
    fi

    if [ "$rc" -eq 0 ]; then
        # Healthy now
        if [ "$prev_status" = "fail" ]; then
            recovery "$name is back online"
        fi
        set_state "$name" "status" "ok"
        set_state "$name" "fails" "0"
        return 0
    else
        # Unhealthy (rc=1)
        local new_fails=$((prev_fails + 1))
        set_state "$name" "status" "fail"
        set_state "$name" "fails" "$new_fails"
        log "FAIL: $name (consecutive fails: $new_fails)"
        if [ "$new_fails" -ge "$FAIL_THRESHOLD" ]; then
            alert "$name is DOWN (fails: $new_fails)"
            if [ -n "$heal_cmd" ]; then
                eval "$heal_cmd" "$name"
            fi
        fi
        return 1
    fi
}

# =============================================================================
# CHECK DEFINITIONS
# =============================================================================

log "=== VPS Health Check Cycle Started ==="

# ---- Systemd user services ----
declare -A USER_SVCS=(
    ["cloudflared-hermes"]="cloudflared-hermes.service"
    ["cloudflared-openmausbot"]="cloudflared-openmausbot.service"
    ["hermes-gateway"]="hermes-gateway.service"
    ["hermes-workspace"]="hermes-workspace.service"
    ["hermes-workspace-relay"]="hermes-workspace-relay.service"
    ["hermes-workspace-tls"]="hermes-workspace-tls.service"
    ["hermes-dashboard"]="hermes-dashboard.service"
    ["hermes-local-stt"]="hermes-local-stt.service"
    ["gateway-restart-watcher"]="gateway-restart-watcher.service"
)
for name in "${!USER_SVCS[@]}"; do
    svc="${USER_SVCS[$name]}"
    eval_check "$name" "check_systemd_user $svc" "heal_systemd_user $svc"
done

# ---- Systemd user TIMER services (oneshot services run via timer) ----
declare -A USER_TIMERS=(
    ["router-watch"]="router-watch.timer"
)
for name in "${!USER_TIMERS[@]}"; do
    timer="${USER_TIMERS[$name]}"
    eval_check "$name" "check_systemd_user $timer" "heal_systemd_user $timer"
done

# ---- Systemd system services ----
declare -A SYS_SVCS=(
    ["freellm-health.timer"]="freellm-health.timer"
)
for name in "${!SYS_SVCS[@]}"; do
    svc="${SYS_SVCS[$name]}"
    eval_check "$name" "check_systemd_system $svc" "heal_systemd_system $svc"
done

# ---- Docker containers (status=running) ----
declare -A DOCKER_STATUS=(
    ["coolify"]="coolify"
    ["coolify-db"]="coolify-db"
    ["coolify-redis"]="coolify-redis"
    ["coolify-sentinel"]="coolify-sentinel"
    ["coolify-proxy"]="coolify-proxy"
    ["omniroute"]="omniroute"
    ["freellmapi"]="freellmapi"
    ["openmausbot_container"]="openmausbot_container"
    ["omb-relay"]="omb-relay"
    ["omb-direct-relay"]="omb-direct-relay"
    ["claude-ui"]="claude-ui"
    ["hermes-agent"]="hermes-agent"
)
for name in "${!DOCKER_STATUS[@]}"; do
    c="${DOCKER_STATUS[$name]}"
    eval_check "$name" "check_docker $c" "heal_docker $c"
done

# ---- Docker containers (health must be healthy/none) ----
declare -A DOCKER_HEALTH=(
    ["omb-api-relay"]="omb-api-relay"
)
for name in "${!DOCKER_HEALTH[@]}"; do
    c="${DOCKER_HEALTH[$name]}"
    eval_check "$name" "check_docker_healthy $c" "heal_docker $c"
done

# ---- HTTP endpoints ----
declare -A HTTP_CHECKS=(
    ["hermes-relay-3000"]="http://127.0.0.1:3000/"
    ["hermes-gateway-3002"]="http://127.0.0.1:3002/"
    ["omniroute-api"]="http://127.0.0.1:20128/v1/models"
    ["coolify-8080"]="8080"
    ["hermes-agent-8081"]="http://127.0.0.1:8081/"
    ["tls-3443"]="https://127.0.0.1:3443/"
)
for name in "${!HTTP_CHECKS[@]}"; do
    val="${HTTP_CHECKS[$name]}"
    if [[ "$val" == http* ]]; then
        eval_check "$name" "check_http $val" ""
    else
        eval_check "$name" "check_port $val" "heal_traefik $name"
    fi
done

# ---- Traefik port 80 (needs Host header + custom healer) ----
eval_check "traefik-80" "check_traefik_80" "heal_traefik traefik-80"

# ---- Public IP endpoint ----
eval_check "public-ip-3000" "check_http http://${WORKSPACE_IP:-your-vps-ip}:3000/" ""

# ---- TryCloudflare tunnel URL ----
if [ -f "$TUNNEL_STATE" ]; then
    TUNNEL_URL=$(cat "$TUNNEL_STATE" 2>/dev/null || echo "")
    if [ -n "$TUNNEL_URL" ]; then
        eval_check "tunnel-trycloudflare" "check_http $TUNNEL_URL/" ""
    fi
fi

# ---- Resource checks ----
eval_check "disk-root" "check_disk /" "heal_disk disk-root"
eval_check "disk-home" "check_disk ${HERMES_HOME:-$HOME}" "heal_disk disk-home"
eval_check "ram-available" "check_ram" "heal_ram ram-available"
eval_check "cert-tls-3443" "check_cert_expiry 127.0.0.1 3443" "heal_cert cert-tls-3443"

log "=== VPS Health Check Cycle Complete ==="
