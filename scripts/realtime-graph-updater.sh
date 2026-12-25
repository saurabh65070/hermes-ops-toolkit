#!/bin/bash
# Real-time graph updater - watches vault and updates graph.json on changes

VAULT_DIR="${HERMES_HOME:-$HOME}/vault"
GRAPH_DIR="${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph"
GRAPH_JSON="$GRAPH_DIR/graph.json"
GRAPH_SCRIPT="$GRAPH_DIR/build_graph.py"

echo "=== Real-time Graph Updater started ==="
echo "Watching: $VAULT_DIR"
echo "Target: $GRAPH_JSON"
echo "Press Ctrl+C to stop"

# Ensure graph directory exists
mkdir -p "$GRAPH_DIR"

# Initial graph generation
echo "Initial graph generation..."
python3 "$GRAPH_SCRIPT" 2>&1

# Watch for changes in the vault
echo "Watching for vault changes... (Ctrl+C to stop)"

# Use inotifywait to monitor for file changes
inotifywait -m -r -e modify -e create -e delete -e move \
    --format '%w%f %e %T' \
    "$VAULT_DIR" | while read -r file event time; do
    echo "[$(date)] File change: $file ($event)"
    echo "  Updating graph..."
    python3 ${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/build_graph.py 2>&1 | tail -3
    echo "  Graph updated at $(date)"
done
