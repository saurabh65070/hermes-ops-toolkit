#!/usr/bin/env bash
# Hermes Ops Toolkit installer (user-level, no root required)
# Installs scripts to $HERMES_HOME/scripts and systemd user units to ~/.config/systemd/user
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HERMES_HOME="${HERMES_HOME:-$HOME/.hermes}"
SCRIPT_DIR="$HERMES_HOME/scripts"
UNIT_DIR="$HOME/.config/systemd/user"

echo "== Hermes Ops Toolkit install =="
echo "repo:    $REPO_DIR"
echo "scripts: $SCRIPT_DIR"
echo "units:   $UNIT_DIR"

mkdir -p "$SCRIPT_DIR/health" "$UNIT_DIR"
install -m 755 "$REPO_DIR"/scripts/*.sh "$SCRIPT_DIR"/
install -m 755 "$REPO_DIR"/scripts/*.py "$SCRIPT_DIR"/ 2>/dev/null || true
install -m 755 "$REPO_DIR"/health/* "$SCRIPT_DIR"/health/ 2>/dev/null || true

# Env file for the timers
if [ -f "$REPO_DIR/config.env" ]; then
    cp "$REPO_DIR/config.env" "$HERMES_HOME/ops-toolkit.env"
    chmod 600 "$HERMES_HOME/ops-toolkit.env"
    echo "env:     $HERMES_HOME/ops-toolkit.env (600)"
else
    echo "env:     none copied — create $REPO_DIR/config.env from config.example.env"
fi

for u in "$REPO_DIR"/systemd/*.service "$REPO_DIR"/systemd/*.timer; do
    [ -f "$u" ] || continue
    name="$(basename "$u")"
    if [[ "$name" == *.service ]] && [ -f "$HERMES_HOME/ops-toolkit.env" ] && ! grep -q EnvironmentFile "$u"; then
        sed "/^\[Service\]/a EnvironmentFile=-$HERMES_HOME/ops-toolkit.env" "$u" > "$UNIT_DIR/$name"
    else
        cp "$u" "$UNIT_DIR/$name"
    fi
done

systemctl --user daemon-reload
ENABLE=""
for u in "$UNIT_DIR"/*.timer; do
    [ -f "$u" ] && ENABLE="$ENABLE $(basename "$u")"
done
# shellcheck disable=SC2086
[ -n "$ENABLE" ] && systemctl --user enable $ENABLE
echo "enabled timers:$ENABLE"

echo ""
echo "Done. Verify with:"
echo "  systemctl --user list-timers"
echo "  bash $SCRIPT_DIR/health-check.sh"
