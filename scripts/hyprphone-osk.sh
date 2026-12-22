#!/bin/sh
# hyprphone: run one of Phosh's on-screen keyboards as hyprphone's keyboard.
# Usage: hyprphone-osk squeekboard|stevia
# Started by hyprphone-osk@NAME.service when `hyprphone-keyboard use NAME` chose it. Both
# take the D-Bus name sm.puri.OSK0 and draw a layer surface named "osk". Besides the
# keyboard it keeps $XDG_RUNTIME_DIR/hyprphone-kbd.visible up to date ("1", height in
# logical px, top edge as a fraction of the screen; or "0"), which the shell watches to
# keep the app drawer above the keyboard, as with hyprphone-kbd.
set -u
case "${1:-squeekboard}" in
    squeekboard) PROG=squeekboard ;;
    stevia) PROG="$(command -v phosh-osk-stevia || echo /usr/libexec/phosh-osk-stevia)" ;;
    *) echo "usage: $0 squeekboard|stevia" >&2; exit 2 ;;
esac
RT="${XDG_RUNTIME_DIR:-/tmp}"
VIS="$RT/hyprphone-kbd.visible"

# both open only when this is on; layouts come from the GNOME input sources
gsettings set org.gnome.desktop.a11y.applications screen-keyboard-enabled true 2>/dev/null
# Stevia folds itself only with GTK's own input method off (it talks text-input-v3 then)
gsettings set org.gnome.desktop.interface gtk-im-module '' 2>/dev/null
case "$(gsettings get org.gnome.desktop.input-sources sources 2>/dev/null)" in
    ""|"@a(ss) []"|"[]") gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'us'), ('xkb', 'ru')]" 2>/dev/null ;;
esac

"$PROG" &
SQ=$!
trap 'kill $SQ 2>/dev/null; echo 0 > "$VIS"; exit 0' TERM INT

refresh() {
    if busctl --user get-property sm.puri.OSK0 /sm/puri/OSK0 sm.puri.OSK0 Visible 2>/dev/null | grep -q true; then
        sleep 0.15 # the layer surface maps a moment after the property changes
        geo="$(hyprctl -j layers 2>/dev/null | jq -r '[.. | objects | select(.namespace? == "osk")][0] | "\(.h) \(.y)"' 2>/dev/null)"
        mon="$(hyprctl -j monitors 2>/dev/null | jq -r '.[0] | "\(.height) \(.scale)"' 2>/dev/null)"
        h="${geo%% *}"; y="${geo##* }"
        case "$h" in ""|null) h=280; y="" ;; esac
        frac=""
        if [ -n "$y" ] && [ -n "$mon" ]; then
            frac="$(echo "$y ${mon% *} ${mon#* }" | awk '{ if ($2 > 0) printf "%.4f", $1 / ($2 / $3) }')"
        fi
        printf '1\n%s\n%s\n' "$h" "$frac" > "$VIS"
    else
        echo 0 > "$VIS"
    fi
}

echo 0 > "$VIS"
# wait for the keyboard's D-Bus name, then follow its Visible property
i=0
while [ $i -lt 50 ] && ! busctl --user status sm.puri.OSK0 >/dev/null 2>&1; do sleep 0.1; i=$((i + 1)); done
stdbuf -oL gdbus monitor --session --dest sm.puri.OSK0 --object-path /sm/puri/OSK0 2>/dev/null | while read -r _; do refresh; done &
MON=$!
wait $SQ
st=$?
kill $MON 2>/dev/null
echo 0 > "$VIS"
exit $st
