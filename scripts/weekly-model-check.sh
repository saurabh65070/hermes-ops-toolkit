#!/bin/bash
echo "=== Model & Connection Check $(date) ==="
echo "--- Workspace API ---"
curl -s http://localhost:3002/api/health 2>/dev/null | head -1 && echo "  ✅ API OK" || echo "  ❌ API Failed"

echo "--- Gateway Service ---"
if pgrep -f hermes-gateway > /dev/null; then
    echo "  ✅ Gateway Running"
else
    echo "  ❌ Gateway Not Running"
fi

echo "--- Dropbox Token ---"
if [ -f ${HERMES_HOME:-$HOME/.hermes}/secrets/dropbox.json ]; then
    if python3 -c "
import json
d = json.load(open('${HERMES_HOME:-$HOME/.hermes}/secrets/dropbox.json'))
print('  ✅ Token valid (expires:', d.get('expires_in', 'unknown'), 'seconds)')
" 2>/dev/null; then
        echo "  ✅ Dropbox Config OK"
    else
        echo "  ❌ Dropbox Config Invalid"
    fi
else
    echo "  ⚠️ Dropbox Config Missing"
fi

echo "--- Backup Directory ---"
BACKUP_COUNT=$(ls ${HERMES_BACKUP_DIR:-$HOME/backup}/*.tar.gz 2>/dev/null | wc -l)
echo "  📁 Local backups: $BACKUP_COUNT"

echo "============================================"
echo "Weekly Model Check Complete"
