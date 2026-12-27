#!/bin/sh
# hyprphone: the power menu, and the power button when hyprphone-screen is not there.
# hyprphone-screen reads the power button itself (short press: screen off/on; hold: `menu`
# below). Hyprland still runs "down" on press and "up" on release: they do nothing while
# hyprphone-screen has the button, and otherwise open the menu after a HOLD (default 2.5 s).
# "screenshot" is hyprphone-screen's too: power + volume down.
# Usage: hyprphone-power menu|screenshot|down|up
set -u
HOLD="${HYPRPHONE_POWER_HOLD:-2.5}"
PIDF="${XDG_RUNTIME_DIR:-/tmp}/hyprphone-power.pid"

cancel() {
    [ -f "$PIDF" ] || return 0
    kill "$(cat "$PIDF")" 2>/dev/null
    rm -f "$PIDF"
}

shell_runs() { pgrep -x quickshell >/dev/null 2>&1 || pgrep -f "qs -c nandoroid" >/dev/null 2>&1; }

# the shell's power menu, or the rescue picker (it has one too) when the shell is not running
menu() {
    if shell_runs; then
        quickshell -c nandoroid ipc call session toggle
    else
        exec "$HOME/.local/bin/hyprphone-rescue"
    fi
}

# the shell knows the folder and shows the picture; without it the picture is only saved
screenshot() {
    shell_runs && quickshell -c nandoroid ipc call screenshots take && return
    dir="$HOME/Pictures/Screenshots"
    mkdir -p "$dir" && grim "$dir/Screenshot_$(date +%Y-%m-%d-%H-%M-%S).png"
}

case "${1:-}" in
    screenshot) screenshot ;;
    menu) menu ;;
    down)
        cancel
        case "$("$HOME/.local/bin/hyprphone-screen" status 2>/dev/null)" in *"power key ok"*) exit 0 ;; esac
        (
            sleep "$HOLD" || exit 0
            rm -f "$PIDF"
            menu
        ) &
        echo $! >"$PIDF"
        ;;
    up) cancel ;;
    *) echo "usage: $0 menu|screenshot|down|up" >&2; exit 2 ;;
esac
