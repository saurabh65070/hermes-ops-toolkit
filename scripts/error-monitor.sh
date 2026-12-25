#!/bin/bash
echo "=== Error/Alert Monitor $(date) ==="
echo "--- Health ---"
if [ -f ${HERMES_HOME:-$HOME/.hermes}/scripts/health-check.sh ]; then
    HEALTH=$(bash ${HERMES_HOME:-$HOME/.hermes}/scripts/health-check.sh 2>&1 | grep "Passed:" | awk '{print $2}')
    echo "  Health: $HEALTH/15 passing"
else
    echo "  Health: ❌ Script missing"
fi

echo "--- Backups ---"
LOCAL=$(ls ${HERMES_BACKUP_DIR:-$HOME/backup}/*.tar.gz 2>/dev/null | wc -l)
echo "  Local backups: $LOCAL"

echo "--- Dropbox Token ---"
if [ -f ${HERMES_HOME:-$HOME/.hermes}/secrets/dropbox.json ]; then
    if python3 -c "
import json
d = json.load(open('${HERMES_HOME:-$HOME/.hermes}/secrets/dropbox.json'))
print('  Dropbox: ✅ Token configured')
" 2>/dev/null; then
        echo "  Dropbox: ✅ Config OK"
    else
        echo "  Dropbox: ❌ Config Invalid"
    fi
else
    echo "  Dropbox: ❌ Missing config"
fi

echo "--- Workspace ---"
if curl -s http://127.0.0.1:3002/ 2>/dev/null | head -1 | grep -q "200"; then
    echo "  Workspace: ✅ OK"
else
    echo "  Workspace: ⚠️ Check"
fi

echo "============================================"
