#!/bin/bash
# Telegram Bot Verification and Diagnosis Script

BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}"
CHAT_ID="${TELEGRAM_CHAT_ID:-}"
API_BASE="https://api.telegram.org/bot${BOT_TOKEN}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

echo "=== Telegram Bot Verification ==="
log "Checking bot: $BOT_TOKEN"
log "Checking chat: $CHAT_ID"
echo ""

# 1. Check bot info
log "1. Checking bot info..."
BOT_INFO=$(curl -s "${API_BASE}/getMe" 2>&1)
BOT_OK=$(echo "$BOT_INFO" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('ok', False))" 2>/dev/null)
BOT_NAME=$(echo "$BOT_INFO" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('result', {}).get('first_name', 'N/A'))" 2>/dev/null)

if [ "$BOT_OK" = "True" ]; then
    log "✅ Bot is active"
    log "   Name: $BOT_NAME"
else
    log "❌ Bot is not accessible"
    log "   Error: $(echo "$BOT_INFO" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('description', 'Unknown'))" 2>/dev/null)"
    log "   This means the bot token is incorrect or the bot is not activated"
fi

echo ""

# 2. Test sendMessage
log "2. Testing sendMessage..."
TEST_MSG="Test message from Hermes"
send_result=$(curl -s -X POST "${API_BASE}/sendMessage" \
    -d "chat_id=${CHAT_ID}" \
    -d "text=${TEST_MSG}" \
    -d "parse_mode=Markdown" 2>&1)

send_ok=$(echo "$send_result" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('ok', False))" 2>/dev/null)
send_id=$(echo "$send_result" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('result', {}).get('message_id', 'N/A'))" 2>/dev/null)

if [ "$send_ok" = "True" ]; then
    log "✅ Message sent successfully (message_id: $send_id)"
else
    echo "❌ Message failed to send"
    echo "   Error: $(echo "$send_result" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('description', 'Unknown'))" 2>/dev/null)"
fi

echo ""

# 3. Check chat
log "3. Checking chat..."
CHAT_INFO=$(curl -s "https://api.telegram.org/bot${BOT_TOKEN}/getChat" \
    -d "chat_id=${CHAT_ID}" 2>&1)

CHAT_OK=$(echo "$CHAT_INFO" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('ok', False))" 2>/dev/null)

if [ "$CHAT_OK" = "True" ]; then
    log "✅ Chat is accessible"
else
    log "❌ Chat is not accessible"
    log "   Error: $(echo "$CHAT_INFO" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('description', 'Unknown'))" 2>/dev/null)"
fi

echo ""
log "=== Verification Complete ==="
