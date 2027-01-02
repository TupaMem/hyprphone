#!/bin/sh
# hyprphone: the on-screen keyboard.
# Usage: hyprphone-keyboard [toggle|show|hide|status]
#        hyprphone-keyboard use hyprphone-kbd|squeekboard|stevia   switch keyboards (kept across reboots)
#        hyprphone-keyboard swap                            hyprphone-kbd or back to the other one (the app
#                                                           "Switch keyboard", also in the rescue picker)
#        hyprphone-keyboard which                           print the keyboard in use
#        hyprphone-keyboard start                           start the chosen keyboard (Hyprland runs this)
#        hyprphone-keyboard default                         print the keyboard for a new install
#        hyprphone-keyboard give-up NAME                    NAME does not run: hyprphone-kbd takes over
#                                                           until the next start of Hyprland (hyprphone-osk)
#
# Three keyboards can sit on the seat, one at a time (Wayland allows a single input method):
# - Stevia (Phosh's newer keyboard, Eidolon's package eidolon-stevia), what install.sh chooses
#   for a new install where it is there; service hyprphone-osk@stevia;
# - squeekboard (Phosh's keyboard, package squeekboard), service hyprphone-osk@squeekboard;
# - hyprphone-kbd (touch/, ours), without a choice and when the chosen one is missing or does
#   not run; service hyprphone-kbd.service.
# All run outside the Quickshell shell, so they keep working when it crashes. The choice
# is in ~/.config/hyprphone/keyboard.
set -u

CHOICE="${XDG_CONFIG_HOME:-$HOME/.config}/hyprphone/keyboard"
KBD="$(command -v hyprphone-kbd 2>/dev/null || true)"
[ -n "$KBD" ] || { [ -x "$HOME/.local/bin/hyprphone-kbd" ] && KBD="$HOME/.local/bin/hyprphone-kbd"; }
OSK="$HOME/.local/bin/hyprphone-osk"
RT="${XDG_RUNTIME_DIR:-/tmp}"
GAVE_UP="$RT/hyprphone-keyboard.gave-up"   # the keyboard that did not run in this session

installed() {
    case "$1" in
        squeekboard) command -v squeekboard >/dev/null 2>&1 ;;
        stevia) command -v phosh-osk-stevia >/dev/null 2>&1 || [ -x /usr/libexec/phosh-osk-stevia ] ;;
        *) [ -n "$KBD" ] ;;
    esac
}

# Stevia 0.59.0 and older need phoc's zphoc_device_state_v1 and quit on Hyprland;
# eidolon-stevia is newer, also where its version says 0.59.0
fits() {
    [ "$1" = stevia ] || return 0
    case "$(pacman -Q stevia 2>/dev/null)" in
        "stevia "*) [ "$(vercmp "$(pacman -Q stevia | cut -d' ' -f2)" 0.60)" -ge 0 ] ;;
    esac
}

chosen() {
    k="$(cat "$CHOICE" 2>/dev/null | tr -d '[:space:]')"
    case "$k" in
        squeekboard|stevia) installed "$k" && { echo "$k"; return; } ;;
    esac
    echo hyprphone-kbd
}

which_kbd() {
    k="$(chosen)"
    if [ "$(cat "$GAVE_UP" 2>/dev/null)" = "$k" ]; then echo hyprphone-kbd; else echo "$k"; fi
}

unit() {
    case "$1" in hyprphone-kbd) echo hyprphone-kbd.service ;; *) echo "hyprphone-osk@$1.service" ;; esac
}

# start the keyboard in use and stop the others, which would hold the seat.
# "restart" (the default) also where it runs already, "start" leaves it alone then
start() {
    k="$(which_kbd)"
    for o in hyprphone-kbd squeekboard stevia; do
        [ "$o" = "$k" ] || systemctl --user stop "$(unit "$o")" >/dev/null 2>&1
    done
    if ! systemctl --user "${1:-restart}" "$(unit "$k")" >/dev/null 2>&1; then
        # no systemd user session: one restart loop of our own, which asks each time what to run
        pkill -f "hyprphone-kbd$" 2>/dev/null; pkill -x squeekboard 2>/dev/null; pkill -f phosh-osk-stevia 2>/dev/null
        setsid -f flock -n -o "$RT/hyprphone-keyboard.loop" \
            sh -c "while pgrep -x Hyprland >/dev/null; do '$0' run; sleep 1; done" >/dev/null 2>&1
    fi
}

use() {
    mkdir -p "$(dirname "$CHOICE")"
    echo "$1" > "$CHOICE"
    forget
    start
    echo "on-screen keyboard: $1"
}

# a new session, or a new choice: every keyboard gets another try
forget() { rm -f "$GAVE_UP" "$RT"/hyprphone-osk.*.ends; }

tell() { command -v notify-send >/dev/null 2>&1 && timeout 2 notify-send "hyprphone" "$1" 2>/dev/null; echo "hyprphone-keyboard: $1" >&2; }

osk_there() { busctl --user status sm.puri.OSK0 >/dev/null 2>&1; }

osk_visible() {
    busctl --user get-property sm.puri.OSK0 /sm/puri/OSK0 sm.puri.OSK0 Visible 2>/dev/null | grep -q true
}
osk_set() {
    busctl --user call sm.puri.OSK0 /sm/puri/OSK0 sm.puri.OSK0 SetVisible b "$1" >/dev/null 2>&1
}

cmd="${1:-toggle}"
case "$cmd" in
    which)
        which_kbd
        [ "$(which_kbd)" = "$(chosen)" ] || echo "($(chosen) did not run: journalctl --user -u $(unit "$(chosen)"))" >&2
        exit 0 ;;
    default)
        if installed stevia && fits stevia; then echo stevia; else echo hyprphone-kbd; fi
        exit 0 ;;
    start) forget; start; exit 0 ;;
    run) # in the foreground, for the restart loop
        k="$(which_kbd)"
        if [ "$k" = hyprphone-kbd ]; then exec "$KBD"; else exec "$OSK" "$k"; fi ;;
    give-up)
        [ -n "$KBD" ] && [ "$(chosen)" = "${2:-}" ] || exit 1
        echo "$2" > "$GAVE_UP"
        tell "$2 does not run, hyprphone-kbd is on instead"
        # its unit conflicts with the other one's, so this also stops that; not waited for, and
        # last, since the caller is in there
        systemctl --user start --no-block hyprphone-kbd.service >/dev/null 2>&1
        exit 0 ;;
    swap)
        if [ "$(which_kbd)" != hyprphone-kbd ]; then use hyprphone-kbd
        elif installed stevia && fits stevia; then use stevia
        elif installed squeekboard; then use squeekboard
        else tell "no other keyboard is installed"; exit 1
        fi
        exit 0 ;;
    use)
        case "${2:-}" in
            hyprphone-kbd|squeekboard|stevia) ;;
            *) echo "usage: $0 use hyprphone-kbd|squeekboard|stevia" >&2; exit 2 ;;
        esac
        if ! installed "$2" || ! fits "$2"; then
            if [ "$2" != stevia ]; then how="sudo pacman -S $2"
            elif command -v eidolon-build >/dev/null 2>&1; then
                how="sudo eidolon-build --install eidolon-stevia && sudo pacman -S hunspell-en_us hunspell-ru"
            else how="it takes a build after 0.59.0, such as Eidolon's packages/eidolon-stevia"
            fi
            echo "no $2 that runs here: $how" >&2; exit 1
        fi
        use "$2"
        exit 0 ;;
    toggle|show|hide|status) ;;
    *) echo "usage: $0 [toggle|show|hide|status|which|start|swap|use NAME]" >&2; exit 2 ;;
esac

if [ "$(which_kbd)" != hyprphone-kbd ] && ! osk_there; then
    case "$cmd" in hide) exit 0 ;; status) echo hidden; exit 0 ;; esac
    start start
    i=0
    while [ $i -lt 30 ] && ! osk_there && [ "$(which_kbd)" != hyprphone-kbd ]; do sleep 0.1; i=$((i + 1)); done
fi
# asked again: it may have given up just now
if [ "$(which_kbd)" != hyprphone-kbd ]; then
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

command -v notify-send >/dev/null 2>&1 && notify-send "hyprphone" "no on-screen keyboard installed (hyprphone-kbd, squeekboard or stevia)"
echo "hyprphone-keyboard: no on-screen keyboard is installed" >&2
exit 1
