#!/bin/bash
# ============================================================================
# HERMES RESTORE SCRIPT
# ============================================================================
# Restore Hermes from a backup.
# Usage: ./restore.sh <backup_name.tar.gz>
# ============================================================================

set -euo pipefail

BACKUP_FILE="${1}"
BACKUP_DIR="${HERMES_BACKUP_DIR:-$HOME/backup}"

if [ -z "$BACKUP_FILE" ]; then
  echo "Usage: ./restore.sh <backup_name.tar.gz>"
  echo "Available backups:"
  ls -la ${HERMES_BACKUP_DIR:-$HOME/backup}/ 2>/dev/null || echo "No backups found in ${HERMES_BACKUP_DIR:-$HOME/backup}/"
  exit 1
fi

if [ ! -f "${HERMES_BACKUP_DIR:-$HOME/backup}/$BACKUP_FILE" ]; then
  echo "❌ Backup not found: $BACKUP_FILE"
  echo "Available backups:"
  ls -la ${HERMES_BACKUP_DIR:-$HOME/backup}/ 2>/dev/null || echo "No backups found"
  exit 1
fi

echo "=========================================="
echo "HERMES RESTORE"
echo "=========================================="
echo "Restore from: $BACKUP_FILE"
echo "Date: $(date)"
echo "=========================================="
echo ""

# Create temp directory
TEMP_DIR=$(mktemp -d /tmp/hermes-restore-XXXXXX)
echo "Extraction directory: $TEMP_DIR"

# Step 1: Extract backup
echo ""
echo "[1/6] Extracting backup..."
tar -xzf "${HERMES_BACKUP_DIR:-$HOME/backup}/$BACKUP_FILE" -C "$TEMP_DIR"
echo "✅ Extracted"

# Step 2: Restore workspace dist
echo ""
echo "[2/6] Restoring workspace dist..."
if [ -f "$TEMP_DIR/workspace/dist.tar.gz" ]; then
  cd ${HERMES_HOME:-$HOME}/hermes-workspace
  tar -xzf "$TEMP_DIR/workspace/dist.tar.gz"
  echo "✅ Workspace dist restored"
fi

# Step 3: Restore hermes config
echo ""
echo "[3/6] Restoring hermes config..."
if [ -d "$TEMP_DIR/hermes" ]; then
  # Backup existing config first
  if [ -d "${HERMES_HOME:-$HOME/.hermes}" ]; then
    cp ${HERMES_HOME:-$HOME/.hermes}/config.yaml ${HERMES_HOME:-$HOME/.hermes}/config.yaml.bak.$(date +%F)
    cp ${HERMES_HOME:-$HOME/.hermes}/auth.json ${HERMES_HOME:-$HOME/.hermes}/auth.json.bak.$(date +%F)
    cp ${HERMES_HOME:-$HOME/.hermes}/workspace-login.env ${HERMES_HOME:-$HOME/.hermes}/workspace-login.env.bak.$(date +%F)
  fi

  # Restore files
  if [ -f "$TEMP_DIR/hermes/config.yaml" ]; then
    cp "$TEMP_DIR/hermes/config.yaml" ${HERMES_HOME:-$HOME/.hermes}/config.yaml
    echo "  ✅ config.yaml restored"
  fi
  if [ -f "$TEMP_DIR/hermes/auth.json" ]; then
    cp "$TEMP_DIR/hermes/auth.json" ${HERMES_HOME:-$HOME/.hermes}/auth.json
    chmod 600 ${HERMES_HOME:-$HOME/.hermes}/auth.json
    echo "  ✅ auth.json restored (secure: 600)"
  fi
  if [ -f "$TEMP_DIR/hermes/SOUL.md" ]; then
    cp "$TEMP_DIR/hermes/SOUL.md" ${HERMES_HOME:-$HOME/.hermes}/SOUL.md
    echo "  ✅ SOUL.md restored"
  fi
  if [ -f "$TEMP_DIR/hermes/workspace-login.env" ]; then
    cp "$TEMP_DIR/hermes/workspace-login.env" ${HERMES_HOME:-$HOME/.hermes}/workspace-login.env
    chmod 600 ${HERMES_HOME:-$HOME/.hermes}/workspace-login.env
    echo "  ✅ workspace-login.env restored (secure: 600)"
  fi
  echo "  ✅ Hermes config restored"
fi

# Step 4: Restore workspace UI
echo ""
echo "[4/6] Restoring workspace UI..."
if [ -d "$TEMP_DIR/workspace" ]; then
  for file in ${HERMES_HOME:-$HOME/.hermes}/workspace/src/screens/chat/components/chat-sidebar.tsx ${HERMES_HOME:-$HOME/.hermes}/workspace/src/routes/obsidian-graph.tsx; do
    if [ -f "$TEMP_DIR/workspace/$(basename $file)" ]; then
      cp "$TEMP_DIR/workspace/$(basename $file)" "$file"
      echo "  ✅ $(basename $file) restored"
    fi
  done
fi

# Step 5: Restore vault files
echo ""
echo "[5/6] Restoring vault files..."
if [ -d "$TEMP_DIR/vault-files" ]; then
  for file in "$TEMP_DIR/vault-files"/*.md "$TEMP_DIR/vault-files"/*.json; do
    if [ -f "$file" ]; then
      cp "$file" "${HERMES_HOME:-$HOME}/vault/$(basename $file)"
      echo "  ✅ $(basename $file) restored"
    fi
  done
fi

# Step 6: Restore scripts
echo ""
echo "[6/6] Restoring scripts..."
if [ -d "$TEMP_DIR/scripts" ]; then
  for script in "$TEMP_DIR/scripts"/*.sh "$TEMP_DIR/scripts"/*.py; do
    if [ -f "$script" ]; then
      cp "$script" "${HERMES_HOME:-$HOME/.hermes}/scripts/"
      chmod 755 "${HERMES_HOME:-$HOME/.hermes}/scripts/$(basename $script)"
      echo "  ✅ $(basename $script) restored"
    fi
  done
fi

# Clean up
rm -rf "$TEMP_DIR"

echo ""
echo "=========================================="
echo "RESTORE COMPLETE"
echo "=========================================="
echo ""
echo "Next steps (in order):"
echo "  1. hermes workspace restart"
echo "  2. hermes gateway restart"
echo "  3. Verify with: ./health-check.sh"
echo ""
echo "To verify restore, run:"
echo "  ./health-check.sh"
echo ""
