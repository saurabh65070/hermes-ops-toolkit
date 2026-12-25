#!/bin/bash
echo "=== Weekly Cleanup $(date) ==="
echo "--- Cleaning old logs (>7 days) ---"
find ${HERMES_HOME:-$HOME/.hermes}/logs -name "*.log" -mtime +7 -delete 2>/dev/null
echo "  Done"
echo "--- Cleaning temp files (>30 days) ---"
find /tmp -type f -mtime +30 -delete 2>/dev/null
echo "  Done"
echo "--- Removing old temp dirs (>1 day) ---"
rm -rf ${HERMES_HOME:-$HOME/.hermes}/cache/scratch/* 2>/dev/null
echo "  Done"
echo "--- Checking disk space ---"
df -h /home | tail -1
echo "============================================"
echo "Cleanup completed"
