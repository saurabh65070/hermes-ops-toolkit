#!/bin/bash
# Auto-detect Copilot and run health check

# Check for VS Code / GitHub Copilot processes
if pgrep -f "code --rpc" > /dev/null 2>&1; then
    # VS Code with RPC connection (Copilot enabled)
    echo "✅ Copilot detected (VS Code RPC)"
    
    # Run the health check
    ${HERMES_HOME:-$HOME/.hermes}/scripts/copilot-health-check.sh
    
elif pgrep -f "github-copilot" > /dev/null 2>&1; then
    # GitHub Copilot standalone
    echo "✅ Copilot detected (GitHub process)"
    
    # Run the health check
    ${HERMES_HOME:-$HOME/.hermes}/scripts/copilot-health-check.sh
    
elif pgrep -f "Code.exe" > /dev/null 2>&1; then
    # Windows: VS Code process
    echo "✅ Copilot detected (VS Code process)"
    
    # Run the health check
    ${HERMES_HOME:-$HOME/.hermes}/scripts/copilot-health-check.sh
else
    echo "⚠️  Copilot not detected - skipping"
fi
