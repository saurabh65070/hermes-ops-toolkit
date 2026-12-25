#!/bin/bash
# gateway-restart-watcher — lives OUTSIDE the gateway process tree.
# Touch ${HERMES_HOME:-$HOME/.hermes}/gateway-restart.request from inside the gateway;
# this watcher (own systemd unit) performs the restart safely and logs it.
REQ=${HERMES_HOME:-$HOME/.hermes}/gateway-restart.request
LOG=${HERMES_HOME:-$HOME/.hermes}/logs/gateway-restart-watcher.log
echo "[$(date '+%F %T')] watcher started" >> "$LOG"
while true; do
    if [ -f "$REQ" ]; then
        echo "[$(date '+%F %T')] restart requested -> restarting hermes-gateway" >> "$LOG"
        rm -f "$REQ"
        systemctl --user restart hermes-gateway.service
        echo "[$(date '+%F %T')] restart done (exit=$?)" >> "$LOG"
    fi
    sleep 3
done
