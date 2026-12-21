#!/bin/sh
# hyprphone: power button. The power menu opens only after the button has
# been held for HOLD seconds (default 2.5), like on Android; a short press
# does nothing. Hyprland runs "down" on press and "up" on release.
# Usage: hyprphone-power down|up
set -u
HOLD="${HYPRPHONE_POWER_HOLD:-2.5}"
PIDF="${XDG_RUNTIME_DIR:-/tmp}/hyprphone-power.pid"

cancel() {
    [ -f "$PIDF" ] || return 0
    kill "$(cat "$PIDF")" 2>/dev/null
    rm -f "$PIDF"
}

case "${1:-}" in
    down)
        cancel
        (
            sleep "$HOLD" || exit 0
            rm -f "$PIDF"
            # the shell's power menu, or the rescue picker (it has one too)
            # when the shell is not running
            if pgrep -x quickshell >/dev/null 2>&1 || pgrep -f "qs -c nandoroid" >/dev/null 2>&1; then
                quickshell -c nandoroid ipc call session toggle
            else
                exec "$HOME/.local/bin/hyprphone-rescue"
            fi
        ) &
        echo $! >"$PIDF"
        ;;
    up) cancel ;;
    *) echo "usage: $0 down|up" >&2; exit 2 ;;
esac
