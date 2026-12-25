#!/bin/bash
# Lint Script - Code Quality Checker for Hermes Agent
# Run this script to check all scripts, configs, and files for issues

set -euo pipefail

LOG_DIR="${HERMES_HOME:-$HOME/.hermes}/logs"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
LOG_FILE="$LOG_DIR/lint.log"
RESULT_FILE="$LOG_DIR/lint-results-$TIMESTAMP.txt"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

main() {
    mkdir -p "$LOG_DIR"
    touch "$LOG_FILE"
    echo "=== Lint Check Started: $(date) ===" > "$RESULT_FILE"
    
    log "Running lint checks..."
    echo ""
    echo "📊 Lint Check Results:"
    
    local errors=0
    
    # 1. ShellCheck
    echo "=== 1. ShellCheck (shell scripts) ==="
    shellcheck_files=$(find ${HERMES_HOME:-$HOME/.hermes}/scripts -name "*.sh" -type f 2>/dev/null)
    for file in $shellcheck_files; do
        if [ -f "$file" ]; then
            log "Checking: $file"
            output=$(shellcheck -x "$file" 2>&1) || true
            if [ -n "$output" ]; then
                echo "$output" | while read -r line; do
                    echo "  $line"
                    echo "  $line" >> "$LOG_FILE"
                    echo "  $line" | grep -qi "error" && ((errors++))
                    echo "  $line" | grep -qi "error" && echo "  ❌ $line" | tee -a "$RESULT_FILE"
                done
            else
                echo "  ✅ $file - clean"
            fi
        fi
    done
    
    # 2. YAML Check
    echo "=== 2. YAML Lint (config files) ==="
    if [ -f ${HERMES_HOME:-$HOME/.hermes}/config.yaml ]; then
        output=$(yamllint ${HERMES_HOME:-$HOME/.hermes}/config.yaml 2>&1) || true
        echo "$output" | head -5
        log "YAML check: $output"
    fi
    
    # 3. JSON Check
    echo "=== 3. JSON Check ==="
    if [ -f ${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/graph.json ]; then
        if jq . ${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/graph.json > /dev/null 2>&1; then
            echo "  ✅ Graph JSON is valid"
            log "Graph JSON: valid"
        else
            echo "  ❌ Graph JSON is invalid"
            log "Graph JSON: INVALID"
            ((errors++))
        fi
    fi
    
    # 4. Python Check
    echo "=== 4. Python Check ==="
    if command -v pylint &> /dev/null; then
        log "pylint found"
        # pylint is available
    else
        echo "  ⚠️  pylint not installed"
        log "pylint: not installed"
    fi
    
    # Summary
    echo ""
    echo "📊 Summary: $errors error(s) found"
    echo "📝 Full results saved to: $RESULT_FILE"
    echo "📝 Full log saved to: $LOG_FILE"
    
    if [ $errors -gt 0 ]; then
        echo ""
        echo "🚨 Issues found - review and fix"
        exit 1
    else
        echo ""
        echo "✅ All lint checks passed!"
        exit 0
    fi
}

main "$@"
