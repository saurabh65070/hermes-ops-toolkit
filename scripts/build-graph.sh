#!/bin/bash
echo "=== Graph Rebuild $(date) ==="

echo "=== Step 1: Building Workspace ==="
cd ${HERMES_HOME:-$HOME}/hermes-workspace 2>/dev/null || cd ${HERMES_HOME:-$HOME}/hermes-workspace
pnpm run build 2>&1 | tail -5

echo "=== Step 2: Generating Graph Data ==="
python3 ${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/build_graph.py 2>&1 | tail -10

echo "=== Step 3: Moving Graph Data to Public Folder ==="
cp ${HERMES_HOME:-$HOME}/vault/obsidian-graph/graph.json ${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/graph.json 2>/dev/null || \
python3 ${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/build_graph.py

echo "=== Graph Rebuild Complete ==="
