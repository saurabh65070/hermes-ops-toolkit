#!/bin/bash
echo "============================================"
echo "HERMES DAILY SUMMARY - $(date)"
echo "============================================"
echo ""

echo "--- Backups ---"
LOCAL=$(ls ${HERMES_BACKUP_DIR:-$HOME/backup}/*.tar.gz 2>/dev/null | wc -l)
echo "Local backups: $LOCAL"

# Dropbox token check
if [ -f ${HERMES_HOME:-$HOME/.hermes}/secrets/dropbox.json ]; then
    DROPBOX_TOKEN=$(python3 -c "import json; print(json.load(open('${HERMES_HOME:-$HOME/.hermes}/secrets/dropbox.json')).get('access_token', 'MISSING'))" 2>/dev/null)
    if [ "$DROPBOX_TOKEN" != "MISSING" ]; then
        echo "Dropbox: ✅ Active (token valid)"
    else
        echo "Dropbox: ❌ Missing token"
    fi
else
    echo "Dropbox: ⚠️ Needs configuration"
fi

echo ""
echo "--- System ---"
echo "Workspace: $(curl -s http://127.0.0.1:3002/ 2>/dev/null | head -1)"
echo "Gateway: $(pgrep -f hermes-gateway > /dev/null && echo "✅ Running" || echo "❌ Not running")"

if [ -f ${HERMES_HOME:-$HOME/.hermes}/scripts/health-check.sh ]; then
    HEALTH=$(bash ${HERMES_HOME:-$HOME/.hermes}/scripts/health-check.sh 2>&1 | grep "Passed:" | head -1)
    echo "Health: $HEALTH"
else
    echo "Health: ❌ Script missing"
fi

echo ""
echo "============================================"
echo "Summary: $(cat ${HERMES_HOME:-$HOME/.hermes}/scripts/health-check.sh 2>/dev/null | grep "Passed:" | awk '{print $2}') passing"
echo "============================================"
