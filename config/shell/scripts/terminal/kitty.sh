#!/bin/sh
# hyprphone: lets the shell's terminal menu talk to kitty (hyprphone.conf, next to this file).
# Usage: kitty.sh on|off|status|first
#   on      an include at the top of kitty.conf; nothing else in that file is touched
#   off     takes it out again
#   first   `on`, once ever: the shell runs this when it starts, and if you take the include
#           out it stays out
set -u
CONF="${KITTY_CONFIG_DIRECTORY:-$HOME/.config/kitty}/kitty.conf"
DONE="$HOME/.local/state/hyprphone/kitty-menu"
BEGIN='# >>> hyprphone >>>'
END='# <<< hyprphone <<<'

is_on() { grep -qxF "$BEGIN" "$CONF" 2>/dev/null; }
# through the file, not over it: it may be a link into someone's dotfiles
rewrite() { new="$(cat; echo .)" && printf '%s' "${new%.}" > "$CONF"; }

on() {
    is_on && return 0
    mkdir -p "$(dirname "$CONF")" || return 1
    [ -e "$CONF" ] || : > "$CONF" || return 1
    { printf '%s\n' "$BEGIN" 'include ~/.config/quickshell/nandoroid/scripts/terminal/hyprphone.conf' "$END"; cat "$CONF"; } | rewrite
}

case "${1:-}" in
    on) on ;;
    off)
        is_on || exit 0
        sed "/^$BEGIN\$/,/^$END\$/d" "$CONF" | rewrite ;;
    status) if is_on; then echo on; else echo off; fi ;;
    first)
        [ ! -e "$DONE" ] && command -v kitty >/dev/null 2>&1 || exit 0
        on && mkdir -p "$(dirname "$DONE")" && : > "$DONE" ;;
    *) sed -n '2,8p' "$0" >&2; exit 2 ;;
esac
