#!/bin/bash
# ============================================================================
# HERMES DROPBOX BACKUP (AUTO-REFRESH)
# ============================================================================
set -euo pipefail

export HOME="${HERMES_HOME:-$HOME}"
BACKUP_DIR="${HERMES_BACKUP_DIR:-$HOME/backup}"
DROPBOX_DIR="/Backups/HermesOps-Backup"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="backup_${TIMESTAMP}.tar.gz"
DROPBOX_PATH="${DROPBOX_DIR}/${BACKUP_FILE}"

# Notification state for zero-spam dedup
NOTIFY_STATE="${HERMES_HOME:-$HOME/.hermes}/state/backup-notify-state.json"
TODAY=$(date +%Y-%m-%d)
mkdir -p ${HERMES_HOME:-$HOME/.hermes}/state

# Telegram Notification (deduped: success once per day, failures rate-limited)
TELEGRAM_BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}"
CHAT_ID="${TELEGRAM_CHAT_ID:-}"

notify_telegram() {
    local message="$1"
    local response
    response=$(curl -s "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
        -d "chat_id=${CHAT_ID}" \
        -d "text=${message}" 2>&1)
    if echo "$response" | grep -q '"ok":true'; then
        echo "   ✅ Telegram sent"
    else
        echo "   ❌ Telegram FAILED: $response"
    fi
}

# Should we send a success notification? Only once per UTC day.
should_notify_success() {
    [ ! -f "$NOTIFY_STATE" ] && return 0
    local last
    last=$(python3 -c "import json; f='$NOTIFY_STATE'; print(json.load(open(f)).get('last_success',''))" 2>/dev/null || echo "")
    [ "$last" != "$TODAY" ]
}

# Record a success notification
record_success_notify() {
    python3 -c "
import json, os
f='$NOTIFY_STATE'
d=json.load(open(f)) if os.path.exists(f) else {}
d['last_success']='$TODAY'
json.dump(d, open(f,'w'))
" 2>/dev/null || true
}

# Should we send a failure notification? Rate-limited: once per hour per failure key.
should_notify_failure() {
    local key="$1"
    [ ! -f "$NOTIFY_STATE" ] && return 0
    local last now
    now=$(date +%s)
    last=$(python3 -c "import json; f='$NOTIFY_STATE'; print(json.load(open(f)).get('fail_${key}',0))" 2>/dev/null || echo "0")
    [ $((now - last)) -gt 3600 ] && return 0
    return 1
}

# Record a failure notification
record_failure_notify() {
    local key="$1"
    python3 -c "
import json, os, time
f='$NOTIFY_STATE'
d=json.load(open(f)) if os.path.exists(f) else {}
d['fail_${key}']=int(time.time())
json.dump(d, open(f,'w'))
" 2>/dev/null || true
}

# Failure handler: rate-limited Telegram on error (deduped per hour per failure key)
on_failure() {
    local key="$1"
    if should_notify_failure "$key"; then
        record_failure_notify "$key"
        notify_telegram "🚨 Backup FAILED: ${key} at $(date '+%H:%M UTC') — check logs"
    fi
}

trap 'on_failure "step-$LINENO"' ERR

echo "=========================================="
echo "DROPBOX BACKUP (AUTO-REFRESH)"
echo "=========================================="
echo "Date: $(date)"
echo "=========================================="
echo ""

# Step 1: Create small backup
echo "[1/4] Creating small backup..."
mkdir -p "$BACKUP_DIR"

tar --exclude='hermes-workspace/dist/server/assets/*.js' \
    --exclude='hermes-workspace/dist/server/assets/*.css' \
    --exclude='hermes-workspace/dist/server/*.js' \
    --exclude='hermes-workspace/dist/server/*.css' \
    --exclude='hermes-workspace/node_modules' \
    --exclude='hermes-workspace/dist/server/assets' \
    --exclude='sk_v21_hermes/.env' \
    -czf "$BACKUP_DIR/$BACKUP_FILE" \
    ${HERMES_HOME:-$HOME/.hermes}/config.yaml \
    ${HERMES_HOME:-$HOME/.hermes}/auth.json \
    ${HERMES_HOME:-$HOME/.hermes}/SOUL.md \
    ${HERMES_HOME:-$HOME/.hermes}/workspace-login.env \
    ${HERMES_HOME:-$HOME/.hermes}/scripts/ \
    ${HERMES_HOME:-$HOME}/sk_v21_hermes/ \
    ${HERMES_HOME:-$HOME}/hermes-workspace/vite.config.ts \
    ${HERMES_HOME:-$HOME}/hermes-workspace/server-entry.js \
    ${HERMES_HOME:-$HOME}/hermes-workspace/src/screens/chat/components/chat-sidebar.tsx \
    ${HERMES_HOME:-$HOME}/hermes-workspace/src/routes/obsidian-graph.tsx \
    ${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/unified-graph.html \
    ${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/graph.json \
    ${HERMES_HOME:-$HOME}/vault/ \
    2>&1 | tail -3

LATEST_BACKUP=$(ls -1t "$BACKUP_DIR"/*.tar.gz 2>/dev/null | head -1)
echo "  ✅ Backup created: $(basename "$LATEST_BACKUP")"
BKPSIZE=$(du -sh "$LATEST_BACKUP" 2>/dev/null | cut -f1)
echo "  📦 Backup size: $BKPSIZE"

# Step 2: Upload to Dropbox (with auto refresh)
echo "[2/4] Uploading to Dropbox..."
${HERMES_HOME:-$HOME/.hermes}/tools/python-3.14.9+20261021-linux-arm64/bin/python3.14 -c "
import os, dropbox, json, urllib.request, urllib.parse

# Load token
with open('${HERMES_HOME:-$HOME/.hermes}/secrets/dropbox.json') as f:
    data = json.load(f)

token = ''

# Always refresh access token (they expire every ~4 hours)
if True:
    print('  🔄 Getting fresh access token...')
    params = urllib.parse.urlencode({
        'grant_type': 'refresh_token',
        'refresh_token': data['refresh_token'],
        'client_id': data['app_key'],
        'client_secret': data['app_secret']
    })
    req = urllib.request.Request('https://api.dropboxapi.com/oauth2/token', params.encode(), method='POST')
    res = urllib.request.urlopen(req)
    tokens = json.loads(res.read())
    token = tokens['access_token']
    data['access_token'] = token
    with open('${HERMES_HOME:-$HOME/.hermes}/secrets/dropbox.json', 'w') as f:
        json.dump(data, f)
    print('  ✅ Token refreshed')

# Upload
dbx = dropbox.Dropbox(token)
with open('$LATEST_BACKUP', 'rb') as f:
    dbx.files_upload(f.read(), '$DROPBOX_PATH', mode=dropbox.files.WriteMode.overwrite, mute=True)
print('  ✅ Uploaded to Dropbox')
" 2>&1 | tail -3

# Step 3: Local cleanup
echo "[3/4] Managing local backups..."
ls -1t "$BACKUP_DIR"/*.tar.gz 2>/dev/null | tail -n +11 | xargs -r rm -f
echo "  ✅ Local backup count: $(ls -1 "$BACKUP_DIR"/*.tar.gz 2>/dev/null | wc -l)"

# Step 4: Dropbox cleanup
echo "[4/4] Managing Dropbox backups..."
${HERMES_HOME:-$HOME/.hermes}/tools/python-3.14.9+20261021-linux-arm64/bin/python3.14 -c "
import os, json, urllib.request, urllib.parse, dropbox
with open('${HERMES_HOME:-$HOME/.hermes}/secrets/dropbox.json') as f:
    data = json.load(f)
token = data.get('access_token', '')
if not token:
    print('⚠️  No token - skipping cleanup')
    exit(0)
dbx = dropbox.Dropbox(token)
response = dbx.files_list_folder(path='/Backups/HermesOps-Backup', limit=20)
entries = response.entries
if len(entries) > 10:
    entries.sort(key=lambda x: x.path_lower)
    for file in entries[:len(entries) - 10]:
        dbx.files_delete_v2(path=file.path_lower)
    print(f'  ✅ Deleted {len(entries) - 10} old backups')
else:
    print(f'  ✅ Dropbox count OK: {len(entries)}')
" 2>&1 | tail -3

# Send Telegram notification — success only once per UTC day (zero-spam)
BKPSIZE=$(du -sh "$LATEST_BACKUP" 2>/dev/null | cut -f1)
LOCAL_COUNT=$(ls -1 "$BACKUP_DIR"/*.tar.gz 2>/dev/null | wc -l)
if should_notify_success; then
    notify_telegram "✅ Backup OK: ${BACKUP_FILE} (${BKPSIZE}), Local: ${LOCAL_COUNT}, Dropbox synced"
    record_success_notify
fi

echo "=========================================="
echo "BACKUP COMPLETE"
echo "=========================================="
echo "Local: $(ls -1 "$BACKUP_DIR"/*.tar.gz 2>/dev/null | wc -l) backups"
echo "=========================================="
