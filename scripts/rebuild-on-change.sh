#!/bin/bash
# Real-time graph rebuild: watches vault for changes and rebuilds immediately
# Uses inotify (Linux native file watcher) for near-instant updates

VAULT_DIR="${HERMES_HOME:-$HOME}/vault"
GRAPH_DIR="${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph"
BUILD_SCRIPT="$GRAPH_DIR/build_graph.py"
LOG_FILE="${HERMES_HOME:-$HOME/.hermes}/scripts/rebuild-now.log"

# Check if inotifywait is available
if ! command -v inotifywait &> /dev/null; then
    echo "inotifywait not available" >> "$LOG_FILE"
    exit 1
fi

# Create lock file to prevent concurrent rebuilds
LOCK_FILE="/tmp/rebuild-on-change.lock"

echo "Watching vault for changes: $VAULT_DIR" >> "$LOG_FILE"
echo "Press Ctrl+C to stop" >> "$LOG_FILE"

# Watch for file system events:
# - create: new files (skills, notes, work)
# - modify: editing existing files
# - delete: removing files
# - move: renaming/moving files
inotifywait -m -r -e modify -e close_write -e create -e delete -e move --format '%w%f %e' "$VAULT_DIR" | while read -r file events; do
    # Skip events from inside vault (like .git, .obsidian)
    case "$file" in
        *".git"*) continue ;;
        *".obsidian"*) continue ;;
    esac
    
    # Ignore temp files and editor swap files
    case "$file" in
        *.swp|*.swo|*.tmp|*.bak) continue ;;
    esac
    
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Change detected: $file ($events)" >> "$LOG_FILE"
    
    # Run rebuild
    cd "$GRAPH_DIR" || exit 1
    
    # Check if build script exists
    if [ -f "$BUILD_SCRIPT" ]; then
        python3 "$BUILD_SCRIPT" >> "$LOG_FILE" 2>&1
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Rebuild triggered: $file" >> "$LOG_FILE"
    else
        echo "Build script not found: $BUILD_SCRIPT" >> "$LOG_FILE"
    fi
done
