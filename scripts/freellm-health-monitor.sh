#!/bin/bash
# =============================================================================
# FreeLLMAPI + OmniRoute Robust Health Monitor & Auto-Healing System
# Backbone durability script — runs every 2 minutes via cron
# =============================================================================

set -euo pipefail

VPS="ubuntu@${WORKSPACE_IP:-your-vps-ip}"
SSH_KEY="${HERMES_SSH_KEY:-$HOME/.ssh/id_ed25519}"
FREELLM_KEY="${FREELLM_KEY:-}"
OMNIROUTE_KEY="${OMNIROUTE_KEY:-}"
LOG_FILE="$HOME/logs/freellm-health-monitor.log"
ALERT_LOG="$HOME/logs/freellm-alerts.log"

mkdir -p "$HOME/logs"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

alert() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ALERT: $1" | tee -a "$ALERT_LOG" "$LOG_FILE"
}

# Check FreeLLMAPI via public port 80 (primary check)
check_freellm_public() {
    local code
    code=$(curl -s -o /dev/null -w "%{http_code}" -m 10 -H "Authorization: Bearer $FREELLM_KEY" http://${WORKSPACE_IP:-your-vps-ip}/v1/models 2>/dev/null || echo "000")
    if [ "$code" = "200" ] || [ "$code" = "401" ]; then
        log "OK: FreeLLMAPI public (port 80) healthy (HTTP $code — service responded, auth required)"
        return 0
    else
        alert "FAIL: FreeLLMAPI public (port 80) returned HTTP $code"
        return 1
    fi
}

# Check OmniRoute public access (primary check)
check_omniroute_public() {
    local code
    code=$(curl -s -o /dev/null -w "%{http_code}" -m 10 -H "Authorization: Bearer $OMNIROUTE_KEY" http://${WORKSPACE_IP:-your-vps-ip}:20128/v1/models 2>/dev/null || echo "000")
    if [ "$code" = "200" ] || [ "$code" = "401" ]; then
        log "OK: OmniRoute public (port 20128) healthy (HTTP $code — service responded, auth required)"
        return 0
    else
        alert "FAIL: OmniRoute public (port 20128) returned HTTP $code"
        return 1
    fi
}

# Restart FreeLLMAPI container (local — script runs on the VPS)
restart_freellm() {
    alert "RESTARTING: FreeLLMAPI container"
    cd /opt/freellmapi && docker compose restart freellmapi >> "$LOG_FILE" 2>&1
    sleep 10
    if check_freellm_public; then
        log "RECOVERED: FreeLLMAPI router"
    else
        alert "CRITICAL: FreeLLMAPI router still down after restart"
    fi
}

# Restart OmniRoute container (local — script runs on the VPS)
restart_omniroute() {
    alert "RESTARTING: OmniRoute container"
    cd /opt/omniroute && docker compose restart omniroute >> "$LOG_FILE" 2>&1
    sleep 10
    if check_omniroute_public; then
        log "RECOVERED: OmniRoute"
    else
        alert "CRITICAL: OmniRoute still down after restart"
    fi
}

# Restart Traefik proxy (if public access broken)
restart_traefik() {
    alert "RESTARTING: Traefik proxy (coolify-proxy)"
    docker restart coolify-proxy >> "$LOG_FILE" 2>&1
    sleep 5
    if check_freellm_public && check_omniroute_public; then
        log "RECOVERED: Traefik proxy"
    else
        alert "CRITICAL: Traefik proxy still failing after restart"
    fi
}

# Main health check loop
main() {
    log "=== Health Check Cycle Started ==="

    local freellm_ok=0
    local omniroute_ok=0

    check_freellm_public || freellm_ok=1
    check_omniroute_public || omniroute_ok=1

    # Auto-healing
    if [ $freellm_ok -ne 0 ]; then
        restart_freellm
    fi

    if [ $omniroute_ok -ne 0 ]; then
        restart_omniroute
    fi

    # If internal OK but public broken, restart Traefik
    if curl -s -o /dev/null -w '%{http_code}' -m 5 http://127.0.0.1:3001/v1/models -H "Authorization: Bearer $FREELLM_KEY" 2>/dev/null | grep -q "200"; then
        if ! check_freellm_public; then
            restart_traefik
        fi
    fi

    if curl -s -o /dev/null -w '%{http_code}' -m 5 http://127.0.0.1:20128/v1/models -H "Authorization: Bearer $OMNIROUTE_KEY" 2>/dev/null | grep -q "200"; then
        if ! check_omniroute_public; then
            restart_traefik
        fi
    fi

    log "=== Health Check Cycle Complete ==="
}

main "$@"
