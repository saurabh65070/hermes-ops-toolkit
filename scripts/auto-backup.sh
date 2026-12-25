#!/bin/bash
# ============================================================================
# HERMES AUTO-BACKUP + GRAPH REBUILD (DUAL ACTION)
# ============================================================================
# This script:
# 1. Rebuilds the graph (real-time)
# 2. Creates a new backup automatically
# 3. Keeps old backups (keeps last 7 days)
#
# Usage: ./auto-backup.sh (run via cron or manually)
# ============================================================================

set -euo pipefail

BACKUP_DIR="${HERMES_BACKUP_DIR:-$HOME/backup}"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_NAME="auto_backup_${TIMESTAMP}"
BACKUP_PATH="$BACKUP_DIR/$BACKUP_NAME"

echo "=========================================="
echo "AUTO-BACKUP + GRAPH REBUILD"
echo "=========================================="
echo "Date: $(date)"
echo "Host: $(hostname)"
echo "=========================================="
echo ""

# Step 1: Rebuild graph (real-time)
echo "[1/3] Rebuilding graph from vault..."
cd ${HERMES_HOME:-$HOME/.hermes}/scripts
./rebuild-graph.sh > /tmp/graph-rebuild-$(date +%s).log 2>&1
echo "  ✅ Graph rebuilt"

# Step 2: Create backup
echo "[2/3] Creating backup..."
mkdir -p "$BACKUP_DIR"
cd ${HERMES_HOME:-$HOME}

# Create backup with excluded files
tar --exclude='.git' \
    -czf "$BACKUP_PATH.tar.gz" \
    .hermes/config.yaml \
    .hermes/auth.json \
    .hermes/SOUL.md \
    .hermes/workspace-login.env \
    .hermes/scripts/ \
    hermes-workspace/vite.config.ts \
    hermes-workspace/server-entry.js \
    hermes-workspace/src/screens/chat/components/chat-sidebar.tsx \
    hermes-workspace/src/routes/obsidian-graph.tsx \
    hermes-workspace/public/obsidian-graph/unified-graph.html \
    hermes-workspace/public/obsidian-graph/graph.json \
    hermes-workspace/public/obsidian-graph/d3.v7.min.js \
    vault/ \
    2>&1 | tail -3

BKP_SIZE=$(du -sh "$BACKUP_PATH.tar.gz" | cut -f1)
echo "  ✅ Backup created: $BKP_SIZE"

# Step 3: Keep only last 7 backups
echo "[3/3] Managing backup retention (keeping last 7)..."
ls -1t ${HERMES_BACKUP_DIR:-$HOME/backup}/*.tar.gz 2>/dev/null | tail -n +8 | xargs -r rm -f 2>/dev/null
echo "  ✅ Cleaned old backups"

echo ""
echo "=========================================="
echo "AUTO-BACKUP COMPLETE"
echo "=========================================="
echo "Backup: $BACKUP_NAME"
echo "Archive: $BACKUP_PATH.tar.gz"
echo "Size: $BKP_SIZE"
echo "=========================================="
echo ""
echo "To create a new backup now: ./backup.sh"
echo "To restore:   ./restore.sh backup_NAME.tar.gz"
echo ""
