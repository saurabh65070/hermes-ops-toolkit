#!/bin/bash
# ============================================================================
# HERMES HEALTH CHECK SCRIPT
# ============================================================================
# Check the health of Hermes Agent, Workspace, Graph, and all services.
# Usage: ./health-check.sh
# ============================================================================

set -euo pipefail

echo "=========================================="
echo "HERMES HEALTH CHECK"
echo "=========================================="
echo "Date: $(date)"
echo "Host: $(hostname)"
echo ""

# Array to store results
PASS=0
FAIL=0
WARNING=0

check_result() {
  local desc="$1"
  local status="$2"
  if [ "$status" -eq 0 ]; then
    echo "  ✅ $desc"
    PASS=$((PASS + 1))
  else
    echo "  ❌ $desc"
    FAIL=$((FAIL + 1))
  fi
}

echo "--- Services ---"
echo "1. Workspace server on port 3002..."
if curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:3002/ 2>/dev/null | grep -q "200"; then
  check_result "Workspace HTTP 200" 0
else
  check_result "Workspace HTTP 200" 1
fi

echo "2. Gateway active..."
if systemctl --user is-active hermes-gateway.service 2>/dev/null | grep -q "active"; then
  check_result "Gateway service active" 0
else
  check_result "Gateway service active" 1
fi

echo "3. Gateway listening on port 3000..."
if curl -s -o /dev/null -w "%{http_code}" http://${WORKSPACE_IP:-your-vps-ip}:3000/ 2>/dev/null | grep -q "200"; then
  check_result "Gateway HTTP 200" 0
else
  check_result "Gateway HTTP 200" 1
fi

echo "4. Graph page accessible..."
if curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:3002/obsidian-graph/graph.json 2>/dev/null | grep -q "200"; then
  check_result "Graph JSON accessible" 0
else
  check_result "Graph JSON accessible" 1
fi

echo ""
echo "--- Model & AI ---"
echo "5. Model & AI providers..."
echo "   Checking model providers in config..."
if grep -q "fallback_providers" ${HERMES_HOME:-$HOME/.hermes}/config.yaml 2>/dev/null; then
  echo "  ✅ Model config present"
  PASS=$((PASS + 1))
else
  echo "  ❌ Model config missing"
  FAIL=$((FAIL + 1))
fi

echo "   Checking AI service connectivity..."
if curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:3002/ 2>/dev/null | grep -q "200"; then
  echo "  ✅ Workspace API responding"
  PASS=$((PASS + 1))
else
  echo "  ❌ Workspace API not responding"
  FAIL=$((FAIL + 1))
fi

echo ""
echo "--- Graph & Workspace UI ---"
echo "7. Graph data (graph.json)..."
NODE_COUNT=$(curl -s http://127.0.0.1:3002/obsidian-graph/graph.json 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); print(len(d.get('nodes',[])))" 2>/dev/null)
if [ -n "$NODE_COUNT" ]; then
  echo "  ✅ Graph nodes: $NODE_COUNT"
  PASS=$((PASS + 1))
else
  echo "  ❌ Graph nodes: failed to load"
  FAIL=$((FAIL + 1))
fi

echo "8. Graph viewer accessible..."
if curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:3002/obsidian-graph/unified-graph.html 2>/dev/null | grep -q "200"; then
  check_result "Unified graph HTML accessible" 0
else
  check_result "Unified graph HTML accessible" 1
fi

echo "9. Graph page accessible..."
if curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:3002/obsidian-graph/unified-graph.html 2>/dev/null | grep -q "200"; then
  check_result "Unified graph HTML accessible" 0
else
  check_result "Unified graph HTML accessible" 1
fi

echo "10. Graph button in sidebar..."
if grep -q "obsidian-graph/unified-graph" ${HERMES_HOME:-$HOME}/hermes-workspace/src/screens/chat/components/chat-sidebar.tsx 2>/dev/null; then
  echo "  ✅ Graph button configured in sidebar"
  PASS=$((PASS + 1))
else
  echo "  ❌ Graph button not configured"
  FAIL=$((FAIL + 1))
fi

echo ""
echo "--- File integrity ---"
echo "10. Hermes config.yaml..."
if [ -f "${HERMES_HOME:-$HOME/.hermes}/config.yaml" ]; then
  echo "  ✅ Config file present"
  PASS=$((PASS + 1))
else
  echo "  ❌ Config file missing"
  FAIL=$((FAIL + 1))
fi

echo "11. Auth file with credentials..."
if [ -f "${HERMES_HOME:-$HOME/.hermes}/auth.json" ]; then
  if grep -q "access_token" "${HERMES_HOME:-$HOME/.hermes}/auth.json" 2>/dev/null; then
    echo "  ✅ Auth file with tokens present"
    PASS=$((PASS + 1))
  else
    echo "  ⚠️  Auth file exists but no tokens"
    WARNING=$((WARNING + 1))
  fi
else
  echo "  ❌ Auth file missing"
  FAIL=$((FAIL + 1))
fi

echo "12. Workspace password configured..."
if [ -f "${HERMES_HOME:-$HOME/.hermes}/workspace-login.env" ]; then
  if grep -q "HERMES_PASSWORD" "${HERMES_HOME:-$HOME/.hermes}/workspace-login.env" 2>/dev/null; then
    echo "  ✅ Workspace password configured"
    PASS=$((PASS + 1))
  else
    echo "  ❌ No HERMES_PASSWORD"
    FAIL=$((FAIL + 1))
  fi
else
  echo "  ❌ workspace-login.env missing"
  FAIL=$((FAIL + 1))
fi

echo ""
echo "--- Build & Deployment ---"
echo "13. Workspace build artifacts..."
if ls ${HERMES_HOME:-$HOME}/hermes-workspace/dist/server/assets/chat-screen-*.js 2>/dev/null | grep -q .; then
  echo "  ✅ Build artifacts present ($(ls ${HERMES_HOME:-$HOME}/hermes-workspace/dist/server/assets/chat-screen-*.js | wc -l) files)"
  PASS=$((PASS + 1))
else
  echo "  ❌ No build artifacts"
  FAIL=$((FAIL + 1))
fi

echo "14. Graph assets..."
if [ -f "${HERMES_HOME:-$HOME}/hermes-workspace/public/obsidian-graph/graph.json" ]; then
  echo "  ✅ Graph data present"
  PASS=$((PASS + 1))
else
  echo "  ❌ Graph data missing"
  FAIL=$((FAIL + 1))
fi

echo ""
echo "=========================================="
echo "HEALTH CHECK SUMMARY"
echo "=========================================="
echo "  ✅ Passed: $PASS"
echo "  ⚠️  Warnings: $WARNING"
echo "  ❌ Failed: $FAIL"
echo "=========================================="

if [ $FAIL -eq 0 ] && [ $WARNING -eq 0 ]; then
  echo "Status: HEALTHY - All systems operational"
  exit 0
elif [ $FAIL -eq 0 ]; then
  echo "Status: DEGRADED - Some warnings, but functional"
  exit 0
else
  echo "Status: UNHEALTHY - $FAIL issues found, needs attention"
  exit 1
fi
