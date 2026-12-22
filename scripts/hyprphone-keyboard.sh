#!/bin/sh
# hyprphone: the on-screen keyboard.
# Usage: hyprphone-keyboard [toggle|show|hide|status]
#        hyprphone-keyboard use hyprphone-kbd|squeekboard   switch keyboards (kept across reboots)
#        hyprphone-keyboard which                           print the keyboard in use
#        hyprphone-keyboard start                           start the keyboard in use (Hyprland runs this)
#
# Two keyboards can sit on the seat, one at a time (Wayland allows a single input method):
# - hyprphone-kbd (touch/, ours), the default, service hyprphone-kbd.service;
# - squeekboard (Phosh's keyboard, package squeekboard), service hyprphone-squeekboard.service.
# Both run outside the Quickshell shell, so they keep working when it crashes. The choice
# is in ~/.config/hyprphone/keyboard.
set -u

CHOICE="${XDG_CONFIG_HOME:-$HOME/.config}/hyprphone/keyboard"
KBD="$(command -v hyprphone-kbd 2>/dev/null || true)"
[ -n "$KBD" ] || { [ -x "$HOME/.local/bin/hyprphone-kbd" ] && KBD="$HOME/.local/bin/hyprphone-kbd"; }
SQB="$HOME/.local/bin/hyprphone-squeekboard"

which_kbd() {
    k="$(cat "$CHOICE" 2>/dev/null | tr -d '[:space:]')"
    case "$k" in
        squeekboard) command -v squeekboard >/dev/null 2>&1 && { echo squeekboard; return; } ;;
    esac
    echo hyprphone-kbd
}

# start the chosen keyboard and stop the other one, which would hold the seat
start() {
    if [ "$(which_kbd)" = squeekboard ]; then
        on=hyprphone-squeekboard; off=hyprphone-kbd; run="$SQB"
    else
        on=hyprphone-kbd; off=hyprphone-squeekboard; run="$KBD"
    fi
    systemctl --user stop "$off.service" >/dev/null 2>&1
    if ! systemctl --user restart "$on.service" >/dev/null 2>&1; then
        # no systemd user session: a restart loop of our own
        pkill -f "hyprphone-kbd$" 2>/dev/null; pkill -x squeekboard 2>/dev/null
        [ -n "$run" ] && setsid -f sh -c "while pgrep -x Hyprland >/dev/null; do '$run'; sleep 1; done" >/dev/null 2>&1
    fi
}

osk_visible() {
    busctl --user get-property sm.puri.OSK0 /sm/puri/OSK0 sm.puri.OSK0 Visible 2>/dev/null | grep -q true
}
osk_set() {
    busctl --user call sm.puri.OSK0 /sm/puri/OSK0 sm.puri.OSK0 SetVisible b "$1" >/dev/null 2>&1
}

cmd="${1:-toggle}"
case "$cmd" in
    which) which_kbd; exit 0 ;;
    start) start; exit 0 ;;
    use)
        case "${2:-}" in
            hyprphone-kbd|squeekboard) ;;
            *) echo "usage: $0 use hyprphone-kbd|squeekboard" >&2; exit 2 ;;
        esac
        if [ "$2" = squeekboard ] && ! command -v squeekboard >/dev/null 2>&1; then
            echo "squeekboard is not installed: sudo pacman -S squeekboard" >&2; exit 1
        fi
        mkdir -p "$(dirname "$CHOICE")"
        echo "$2" > "$CHOICE"
        start
        echo "on-screen keyboard: $2"
        exit 0 ;;
    toggle|show|hide|status) ;;
    *) echo "usage: $0 [toggle|show|hide|status|which|start|use NAME]" >&2; exit 2 ;;
esac

if [ "$(which_kbd)" = squeekboard ]; then
    if ! busctl --user status sm.puri.OSK0 >/dev/null 2>&1; then
        case "$cmd" in hide) exit 0 ;; status) echo hidden; exit 0 ;; esac
        start
        i=0
        while [ $i -lt 30 ] && ! busctl --user status sm.puri.OSK0 >/dev/null 2>&1; do sleep 0.1; i=$((i + 1)); done
    fi
    case "$cmd" in
        show) osk_set true ;;
        hide) osk_set false ;;
        toggle) if osk_visible; then osk_set false; else osk_set true; fi ;;
        status) if osk_visible; then echo visible; else echo hidden; fi ;;
    esac
    exit 0
fi

if [ -n "$KBD" ]; then
    if ! "$KBD" ctl status >/dev/null 2>&1; then
        [ "$cmd" = hide ] && exit 0
        [ "$cmd" = status ] && { echo hidden; exit 0; }
        # start it: as the service when systemd runs the session, else directly
        if ! systemctl --user start hyprphone-kbd.service >/dev/null 2>&1; then
            setsid -f "$KBD" >/dev/null 2>&1
        fi
        i=0
        while [ $i -lt 20 ] && ! "$KBD" ctl status >/dev/null 2>&1; do sleep 0.1; i=$((i + 1)); done
    fi
    exec "$KBD" ctl "$cmd"
fi

command -v notify-send >/dev/null 2>&1 && notify-send "hyprphone" "no on-screen keyboard installed (hyprphone-kbd or squeekboard)"
echo "hyprphone-keyboard: neither hyprphone-kbd nor squeekboard is installed" >&2
exit 1
