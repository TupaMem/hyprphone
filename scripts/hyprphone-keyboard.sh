#!/bin/sh
# hyprphone: show or hide the on-screen keyboard.
# Usage: hyprphone-keyboard [toggle|show|hide|status]
#
# The keyboard is hyprphone-kbd (touch/), a program of its own that keeps running
# when the Quickshell shell crashes. It normally runs as the systemd user service
# hyprphone-kbd.service; if it is not running this starts it. wvkbd is the fallback
# only when hyprphone-kbd is not installed.
set -u

cmd="${1:-toggle}"
case "$cmd" in
    toggle|show|hide|status) ;;
    *) echo "usage: $0 [toggle|show|hide|status]" >&2; exit 2 ;;
esac

KBD="$(command -v hyprphone-kbd 2>/dev/null || true)"
[ -n "$KBD" ] || { [ -x "$HOME/.local/bin/hyprphone-kbd" ] && KBD="$HOME/.local/bin/hyprphone-kbd"; }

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

# ── fallback: wvkbd ──────────────────────────────────────────────────────────
is_running() {
    pgrep -x wvkbd-mobintl >/dev/null 2>&1 || pgrep -x wvkbd >/dev/null 2>&1
}
hide_kb() {
    pkill -x wvkbd-mobintl 2>/dev/null
    pkill -x wvkbd 2>/dev/null
}
show_kb() {
    if command -v wvkbd-mobintl >/dev/null 2>&1; then
        exec wvkbd-mobintl -L 200
    elif command -v wvkbd >/dev/null 2>&1; then
        exec wvkbd -L 200
    fi
    command -v notify-send >/dev/null 2>&1 \
        && notify-send "hyprphone" "no on-screen keyboard installed (hyprphone-kbd or wvkbd)"
    echo "hyprphone-keyboard: neither hyprphone-kbd nor wvkbd is installed" >&2
    exit 1
}
case "$cmd" in
    toggle) if is_running; then hide_kb; else show_kb; fi ;;
    show)   if is_running; then :; else show_kb; fi ;;
    hide)   hide_kb ;;
    status) if is_running; then echo visible; else echo hidden; fi ;;
esac
