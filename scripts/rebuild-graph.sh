#!/bin/bash
# Auto-rebuild obsidian graph when vault changes
# Runs every 5 minutes via cron

VAULT_DIR="${HERMES_HOME:-$HOME}/vault"
GRAPH_DIR="${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph"
BUILD_SCRIPT="$GRAPH_DIR/build_graph.py"
LOCK_FILE="/tmp/rebuild-graph.lock"

# Check if already running
if [ -f "$LOCK_FILE" ]; then
    if [ $(( $(date +%s) - $(stat -c %Y "$LOCK_FILE" 2>/dev/null || echo 0) )) -gt 600 ]; then
        rm -f "$LOCK_FILE"
    else
        exit 0
    fi
fi

touch "$LOCK_FILE"

# Run the build script
cd "$GRAPH_DIR" || exit 1
python3 "$BUILD_SCRIPT"

# Clean up lock
rm -f "$LOCK_FILE"

exit 0
