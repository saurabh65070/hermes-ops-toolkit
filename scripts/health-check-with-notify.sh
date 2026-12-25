#!/bin/bash
# Run health check and send Telegram notification
${HERMES_HOME:-$HOME/.hermes}/scripts/health-check.sh

# Get health check result
RESULT=$(${HERMES_HOME:-$HOME/.hermes}/scripts/health-check.sh 2>&1)
PASSED=$(echo "$RESULT" | grep "Passed:" | awk '{print $2}')
TOTAL=$(echo "$RESULT" | grep "Passed:" | awk '{print $4}')

# Send Telegram notification
if command -v curl &> /dev/null && [ -n "$HERMES_TELEGRAM_BOT_TOKEN" ]; then
    ${HERMES_HOME:-$HOME/.hermes}/scripts/telegram_notify.sh "🩺 **Health Check: $PASSED/15 PASSING**" "System Status"
fi
