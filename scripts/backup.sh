#!/bin/bash
# ============================================================================
# HERMES BACKUP SCRIPT
# ============================================================================
# Full backup of Hermes Agent, Workspace, Vault, and all configuration files.
# Usage: ./backup.sh [backup_name]
# ============================================================================

set -euo pipefail

# Configuration
BACKUP_DIR="${HERMES_BACKUP_DIR:-$HOME/backup}"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_NAME="${1:-backup_${TIMESTAMP}}"
BACKUP_PATH="$BACKUP_DIR/$BACKUP_NAME"
HOSTNAME=$(hostname)
USERNAME=$(whoami)

# Backup directories
BACKUPS_DIRS=(
  "${HERMES_HOME:-$HOME/.hermes}"
  "${HERMES_HOME:-$HOME}/hermes-workspace"
  "${HERMES_HOME:-$HOME}/vault"
  "${HERMES_HOME:-$HOME/.hermes}/scripts"
  "${HERMES_HOME:-$HOME/.hermes}/logs"
)

# Files to backup (big files excluded from tar)
FILES_TO_BACKUP=(
  "${HERMES_HOME:-$HOME/.hermes}/config.yaml"
  "${HERMES_HOME:-$HOME/.hermes}/auth.json"
  "${HERMES_HOME:-$HOME/.hermes}/SOUL.md"
  "${HERMES_HOME:-$HOME}/hermes-workspace/vite.config.ts"
  "${HERMES_HOME:-$HOME}/hermes-workspace/server-entry.js"
  "${HERMES_HOME:-$HOME}/hermes-workspace/src/screens/chat/components/chat-sidebar.tsx"
  "${HERMES_HOME:-$HOME}/hermes-workspace/src/routes/obsidian-graph.tsx"
  "${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/unified-graph.html"
  "${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/build_graph.py"
)

# Create backup directory
mkdir -p "$BACKUP_PATH"

echo "=========================================="
echo "HERMES BACKUP"
echo "=========================================="
echo "Date: $(date)"
echo "Host: $HOSTNAME"
echo "User: $USERNAME"
echo "Backup path: $BACKUP_PATH"
echo "=========================================="
echo ""

# Step 1: Create directory structure
echo "[1/7] Creating directory structure..."
mkdir -p "$BACKUP_PATH"
mkdir -p "$BACKUP_PATH/scripts"
mkdir -p "$BACKUP_PATH/vault"
mkdir -p "$BACKUP_PATH/hermes"
mkdir -p "$BACKUP_PATH/hermes-system"
mkdir -p "$BACKUP_PATH/workspace"
mkdir -p "$BACKUP_PATH/vault-files"
echo "✅ Directory structure created"

# Step 2: Backup scripts
echo "[2/7] Backing up scripts..."
for script in ${HERMES_HOME:-$HOME/.hermes}/scripts/*.sh ${HERMES_HOME:-$HOME/.hermes}/scripts/*.py; do
  if [ -f "$script" ]; then
    cp "$script" "$BACKUP_PATH/scripts/"
    chmod 600 "$BACKUP_PATH/scripts/$(basename $script)"
    echo "  ✅ $(basename $script)"
  fi
done

# Step 3: Backup workspace files (small config files)
echo "[3/7] Backing up workspace config files..."
for file in \
  "${HERMES_HOME:-$HOME}/hermes-workspace/vite.config.ts" \
  "${HERMES_HOME:-$HOME}/hermes-workspace/server-entry.js" \
  "${HERMES_HOME:-$HOME}/hermes-workspace/src/screens/chat/components/chat-sidebar.tsx" \
  "${HERMES_HOME:-$HOME}/hermes-workspace/src/routes/obsidian-graph.tsx"; do
  if [ -f "$file" ]; then
    cp "$file" "$BACKUP_PATH/workspace/"
    echo "  ✅ $(basename $file)"
  fi
done

# Step 4: Backup vault files
echo "[4/7] Backing up vault files..."
for file in ${HERMES_HOME:-$HOME}/vault/*.md ${HERMES_HOME:-$HOME}/vault/*.json; do
  if [ -f "$file" ]; then
    cp "$file" "$BACKUP_PATH/vault-files/"
    echo "  ✅ $(basename $file)"
  fi
done

# Step 5: Backup workspace dist (critical for graph and UI)
echo "[5/7] Backing up workspace dist (critical UI files)..."
if [ -d "${HERMES_HOME:-$HOME}/hermes-workspace/dist" ]; then
  tar -czf "$BACKUP_PATH/workspace/dist.tar.gz" -C ${HERMES_HOME:-$HOME}/hermes-workspace/dist .
  echo "  ✅ workspace/dist.tar.gz"
fi

# Step 6: Backup Hermes system config
echo "[6/7] Backing up hermes system config..."
for file in \
  "${HERMES_HOME:-$HOME/.hermes}/config.yaml" \
  "${HERMES_HOME:-$HOME/.hermes}/auth.json" \
  "${HERMES_HOME:-$HOME/.hermes}/SOUL.md" \
  "${HERMES_HOME:-$HOME/.hermes}/workspace-login.env"; do
  if [ -f "$file" ]; then
    cp "$file" "$BACKUP_PATH/hermes/"
    echo "  ✅ $(basename $file)"
  fi
done

# Step 7: Backup logs (last 100 lines of each)
echo "[7/7] Backing up logs (last 100 lines)..."
for log in ${HERMES_HOME:-$HOME/.hermes}/logs/*.log; do
  if [ -f "$log" ]; then
    local_name=$(basename "$log")
    tail -100 "$log" > "$BACKUP_PATH/hermes/$local_name"
    echo "  ✅ $(basename $log) (last 100 lines)"
  fi
done

# Step 8: Create manifest
echo "[8/8] Creating manifest..."
cat > "$BACKUP_PATH/manifest.txt" << MANIFEST_END
HERMES BACKUP MANIFEST
======================
Generated: $(date)
Host: $HOSTNAME
User: $USERNAME
Backup Path: $BACKUP_PATH

CONTENTS:
$(find "$BACKUP_PATH" -type f | sort | while read -r f; do
  echo "  - $f ($(stat -c%s "$f") bytes)"
done)

RESTORE INSTRUCTIONS:
1. Extract this backup: tar -xzf $BACKUP_NAME.tar.gz -C ${HERMES_HOME:-$HOME}/
2. Restore workspace: Extract dist.tar.gz to workspace
3. Restore hermes config: Copy files to ${HERMES_HOME:-$HOME/.hermes}/
4. Restart workspace: hermes workspace restart
5. Restart gateway: hermes gateway restart

SECURITY ALERT: This backup contains API keys and passwords.
Keep secure: chmod 600 on auth.json and workspace-login.env

MANIFEST END
echo "  ✅ manifest.txt created"

# Step 9: Create tar.gz archive
echo "[9/9] Creating tar.gz archive..."
cd "$BACKUP_DIR"
tar -czf "$BACKUP_NAME.tar.gz" "$BACKUP_NAME"
echo "  ✅ $BACKUP_DIR/$BACKUP_NAME.tar.gz"

# Step 10: Clean up uncompressed directory
rm -rf "$BACKUP_PATH"
echo "  ✅ Removed uncompressed directory"

echo ""
echo "=========================================="
echo "BACKUP COMPLETE"
echo "=========================================="
echo "Backup name: $BACKUP_NAME"
echo "Archive: $BACKUP_DIR/$BACKUP_NAME.tar.gz"
echo "Size: $(du -sh "$BACKUP_DIR/$BACKUP_NAME.tar.gz" | cut -f1)"
echo "=========================================="
echo ""
echo "To restore this backup:"
echo "  1. tar -xzf $BACKUP_NAME.tar.gz -C ${HERMES_HOME:-$HOME}/"
echo "  2. Extract workspace: tar -xzf workspace/dist.tar.gz -C ${HERMES_HOME:-$HOME}/hermes-workspace/"
echo "  3. Restart workspace: hermes workspace restart"
echo "  4. Restart gateway: hermes gateway restart"
echo ""
