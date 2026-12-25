#!/bin/bash
# Daily Health Check + Lint for The Automation Team
# Runs daily: checks system health and code quality
# (Removes Hermes Agent status to avoid unnecessary notifications)

set -uo pipefail

LOG_DIR="${HERMES_HOME:-$HOME/.hermes}/logs"
TIMESTAMP=$(date +"%Y-%m-%d %H:%M:%S")
LOG_FILE="$LOG_DIR/daily-health-lint.log"

# Notify Telegram
notify_telegram() {
    local BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}"
    local CHAT_ID="${TELEGRAM_CHAT_ID:-}"
    local message="$1"
    local response
    response=$(curl -s "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" \
        -d "chat_id=${CHAT_ID}" \
        -d "text=${message}" 2>&1)
    if echo "$response" | grep -q '"ok":true'; then
        log "   ✅ Telegram sent: ${message:0:50}..."
    else
        log "   ❌ Telegram FAILED: $response"
    fi
}

# Log function
log() {
    echo "[${TIMESTAMP}] $1" | tee -a "$LOG_FILE"
}

# Step 2: Check system resources
check_resources() {
    log "🖥️  Checking system resources..."
    
    local cpu=$(top -bn1 | grep "Cpu(s)" | sed "s/.*, *\\// /" | awk '{print $2}' | cut -d. -f1)
    local ram_total=$(free | grep Mem: | awk '{print $2}')
    local ram_used=$(free | grep Mem: | awk '{print $3}')
    local mem=$((ram_used * 100 / ram_total))
    local disk=$(df ${HERMES_HOME:-$HOME} | tail -1 | awk '{print $5}' | sed 's/%//g')
    
    log "   CPU: ${cpu}% | Memory: ${mem}% | Disk: ${disk}%"
    
    if [ "$cpu" -gt 80 ] 2>/dev/null; then
        log "⚠️  High CPU usage: ${cpu}%"
    fi
    if [ "$mem" -gt 80 ]; then
        log "⚠️  High Memory usage: ${mem}%"
    fi
    if [ "$disk" -gt 80 ]; then
        log "⚠️  High Disk usage: ${disk}%"
    fi
}

# Step 3: Run health check
run_health_check() {
    log "🏥 Running health check..."
    
    if [ -f ${HERMES_HOME:-$HOME/.hermes}/scripts/health-check-automated.sh ]; then
        bash ${HERMES_HOME:-$HOME/.hermes}/scripts/health-check-automated.sh 2>&1 | tail -5 | while read -r line; do
            log "   $line"
        done
    else
        log "⚠️  Health check script not found"
    fi
}

# Step 4: Run lint check
run_lint() {
    log "🔍 Running lint check..."
    
    if [ -f ${HERMES_HOME:-$HOME/.hermes}/scripts/lint.sh ]; then
        ${HERMES_HOME:-$HOME/.hermes}/scripts/lint.sh 2>&1 | tail -10 | while read -r line; do
            log "   $line"
        done
    else
        log "⚠️  Lint script not found"
    fi
}

# Step 5: Check Graph status
check_graph() {
    log "📊 Checking knowledge graph..."
    
    local graph_json="${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/graph.json"
    local vault_graph="${HERMES_HOME:-$HOME}/vault/.obsidian/graph.json"
    local graphify_graph="${HERMES_HOME:-$HOME}/vault/graphify-out/graph.json"
    
    if [ -f "$graph_json" ]; then
        local nodes=$(python3 -c "
import json
with open('$graph_json') as f:
    data = json.load(f)
    print(len(data.get('nodes', [])))
" 2>/dev/null || echo "0")
        log "✅ Graph: ${nodes} nodes"
    else
        log "⚠️  Graph.json not found"
    fi
}

# Step 6: Check Vault
check_vault() {
    log "📚 Checking vault..."
    
    local vault="${HERMES_HOME:-$HOME}/vault"
    if [ -d "$vault" ]; then
        local md_files=$(find "$vault" -name "*.md" -type f 2>/dev/null | wc -l)
        log "✅ Vault: ${md_files} markdown files"
    else
        log "⚠️  Vault not found"
    fi
}

# Step 7: Send completion notification
send_completion() {
    local exit_code=$?
    local status="✅ Completed"
    local color="✅"
    
    if [ $exit_code -ne 0 ]; then
        status="⚠️  Issues found"
        color="⚠️"
    fi
    
    log "$status (exit: $exit_code)"
    notify_telegram "📋 Daily Health + Lint: ${status}"
    notify_telegram "📊 Time: ${TIMESTAMP}"
    notify_telegram "🔍 Done: Health check, Lint, Graph, Vault"
}

# Main
main() {
    export TIMESTAMP
    export LOG_FILE
    log "========================================"
    log "🤖 The Automation Team - Daily Health Check"
    log "========================================"
    log "⏰ Time: ${TIMESTAMP}"
    
    # Check system resources
    check_resources
    
    # Run health check
    run_health_check
    
    # Run lint check
    run_lint
    
    # Check Graph
    check_graph
    
    # Check Vault
    check_vault
    
    # Send completion notification
    send_completion
    
    log "========================================"
    log "✅ Daily health check complete (no Hermes check)"
    log "========================================"
}

main "$@"
