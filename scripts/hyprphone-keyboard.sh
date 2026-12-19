#!/bin/sh
# hyprphone: toggle the wvkbd on-screen keyboard.
# Usage: hyprphone-keyboard [toggle|show|hide|status]
set -u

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
        && notify-send "hyprphone" "wvkbd is not installed"
    echo "hyprphone-keyboard: wvkbd is not installed" >&2
    exit 1
}

case "${1:-toggle}" in
    toggle) if is_running; then hide_kb; else show_kb; fi ;;
    show)   if is_running; then :; else show_kb; fi ;;
    hide)   hide_kb ;;
    status) if is_running; then echo visible; else echo hidden; fi ;;
    *) echo "usage: $0 [toggle|show|hide|status]" >&2; exit 2 ;;
esac
