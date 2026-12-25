#!/bin/bash
echo "=== Resource Check $(date) ==="
echo "--- RAM ---"
free -h | awk 'NR==2 {print "Total:" $2 " Used:" $3 " (" $3/$2*100 "%.1f")" }'
echo "--- Disk ---"
df -h /home | tail -1 | awk '{print "Root disk:", $5, "($6)"}'
df -h ${HERMES_BACKUP_DIR:-$HOME/backup} 2>/dev/null | tail -1 | awk '{print "Backup disk:", $5, "($6)"}'
echo "--- Top 3 Memory Processes ---"
ps aux --sort=-%mem | head -3 | awk '{printf "  %-15s %6.2f%% %6.2f%% %s\n", $11, $3, $4, $12}'
