#!/usr/bin/env python3
"""
Auto-rebuild obsidian graph - runs every 5 minutes
Uses a background process since cron may not be available
"""
import time
import subprocess
import os
import sys

SCRIPT_PATH = "${HERMES_HOME:-$HOME/.hermes}/scripts/rebuild-graph.sh"
INTERVAL = 300  # 5 minutes
LOG_FILE = "${HERMES_HOME:-$HOME/.hermes}/scripts/auto-rebuild.log"

def main():
    print(f"Auto-rebuild starting (interval: {INTERVAL}s)", flush=True)
    while True:
        try:
            result = subprocess.run(
                [SCRIPT_PATH],
                capture_output=True,
                text=True
            )
            status = "OK" if result.returncode == 0 else f"ERROR ({result.returncode})"
            print(f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] Rebuild: {status}", flush=True)
            if result.stdout:
                print(result.stdout.strip(), flush=True)
            if result.stderr:
                print(f"STDERR: {result.stderr.strip()}", flush=True)
        except Exception as e:
            print(f"Error: {e}", flush=True)
        
        time.sleep(INTERVAL)

if __name__ == "__main__":
    main()
