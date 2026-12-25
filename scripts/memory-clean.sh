#!/bin/bash
echo "=== Memory Clean $(date) ==="
echo "--- Cleaning Hermes cache ---"
rm -rf ${HERMES_HOME:-$HOME/.hermes}/cache/pruned/* 2>/dev/null
echo "  Done"
echo "--- Cleaning build cache ---"
rm -rf ${HERMES_HOME:-$HOME}/hermes-workspace/node_modules/.cache 2>/dev/null
echo "  Done"
echo "--- Checking disk usage ---"
echo "=== Memory Clean Complete ==="
