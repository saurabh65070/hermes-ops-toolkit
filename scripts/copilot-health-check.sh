#!/bin/bash
# Copilot-Aware Health Check - One Notification Only
# Sends one notification per day when completed

set -uo pipefail

LOG_DIR="${HERMES_HOME:-$HOME/.hermes}/logs"
TIMESTAMP=$(date +"%Y-%m-%d %H:%M:%S")
LOG_FILE="$LOG_DIR/copilot-health-check.log"
DAY_FLAG="${HERMES_HOME:-$HOME/.hermes}/logs/last-run-date.txt"
TEAM_MEMBERS="Hermes (Telegram), Copilot (VS Code)"

# Notify Telegram (only one final notification)
notify_telegram() {
    local BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}"
    local CHAT_ID="${TELEGRAM_CHAT_ID:-}"
    local message="$1"
    curl -s "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" \
        -d "chat_id=${CHAT_ID}" \
        -d "text=${message}" 2>/dev/null > /dev/null
}

# Log function
log() {
    echo "[${TIMESTAMP}] $1" | tee -a "$LOG_FILE"
}

# Step 1: Check if Copilot is online
check_copilot() {
    log "🤖 Checking if Copilot is online..."
    
    if pgrep -f "code --rpc" > /dev/null 2>&1; then
        log "✅ Copilot detected (VS Code RPC)"
        COPILOT_ONLINE=true
    elif pgrep -f "github-copilot" > /dev/null 2>&1; then
        log "✅ Copilot detected (GitHub process)"
        COPILOT_ONLINE=true
    elif pgrep -f "Code.exe" > /dev/null 2>&1; then
        log "✅ Copilot detected (VS Code process)"
        COPILOT_ONLINE=true
    else
        log "⚠️  Copilot not detected - skipping"
        COPILOT_ONLINE=false
    fi
}

# Step 2: Check if already ran today
check_ran_today() {
    log "📅 Checking if already ran today..."
    
    if [ -f "$DAY_FLAG" ]; then
        local last_run=$(cat "$DAY_FLAG" 2>/dev/null)
        local today=$(date +%Y-%m-%d)
        
        if [ "$last_run" = "$today" ]; then
            log "✅ Already ran today: $last_run"
            echo "ALREADY_RAN"
            return 0
        else
            log "🔄 Different day - ready to run"
            echo "READY"
        fi
    else
        log "🆕 No run today - ready to run"
        echo "READY"
    fi
}

# Step 3: Mark as run
mark_ran_day() {
    local date=$(date +%Y-%m-%d)
    log "🏷️  Marking run for $date"
    echo "$date" > "$DAY_FLAG"
}

# Step 4: Run health check
run_health_check() {
    log "🏥 Running health check..."
    
    if [ -f ${HERMES_HOME:-$HOME/.hermes}/scripts/health-check-automated.sh ]; then
        bash ${HERMES_HOME:-$HOME/.hermes}/scripts/health-check-automated.sh 2>&1 | tail -5 | while read -r line; do
            log "   ✅ $line"
        done
    else
        log "⚠️  Health check script not found"
    fi
}

# Step 5: Run lint check
run_lint() {
    log "🔍 Running lint check..."
    
    if [ -f ${HERMES_HOME:-$HOME/.hermes}/scripts/lint.sh ]; then
        ${HERMES_HOME:-$HOME/.hermes}/scripts/lint.sh 2>&1 | tail -5 | while read -r line; do
            log "   🔍 $line"
        done
    else
        log "⚠️  Lint script not found"
    fi
}

# Main
main() {
    log "========================================"
    log "🤖 The Automation Team - Health Check with Copilot"
    log "========================================"
    
    check_copilot
    
    if [ "$COPILOT_ONLINE" = true ]; then
        log "🚀 Copilot is online - proceeding with check..."
        
        local status=$(check_ran_today)
        
        if [ "$status" = "READY" ]; then
            run_health_check
            run_lint
            mark_ran_day
            # SINGLE NOTIFICATION at the end
            notify_telegram "📋 *The Automation Team - Health Check Complete*"
            notify_telegram "👥 Members: Hermes (Telegram), Copilot (VS Code)"
            notify_telegram "✅ Health check and lint: Done"
            notify_telegram "📊 Time: ${TIMESTAMP}"
            log "✅ Health check completed for today"
        else
            log "⏭️  Skipped - already ran today"
        fi
    else
        log "⚡ Copilot not online - skipping"
    fi
    
    log "========================================"
}

main "$@"
