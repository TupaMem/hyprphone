#!/bin/sh
# hyprphone: collect what the on-screen keyboard sees, to find out why it does not open.
# Usage: hyprphone-kbd-report [SECONDS]   (default 60)
# Restarts hyprphone-kbd with its debug log on (in place of Stevia or squeekboard meanwhile), waits while you tap text fields in the
# apps where it fails, then writes everything to ~/hyprphone-kbd-report.txt.
set -u
SECS="${1:-60}"
OUT="$HOME/hyprphone-kbd-report.txt"

systemctl --user set-environment HYPRPHONE_KBD_DEBUG=1
systemctl --user restart hyprphone-kbd.service
since="$(date '+%Y-%m-%d %H:%M:%S')"
echo "The keyboard logs every text field it hears about for ${SECS}s."
echo "Now tap text fields in the apps where it does not open (and one where it does)."
sleep "$SECS"
systemctl --user unset-environment HYPRPHONE_KBD_DEBUG
if [ "$("$HOME/.local/bin/hyprphone-keyboard" which 2>/dev/null)" = hyprphone-kbd ]; then
    systemctl --user restart hyprphone-kbd.service
else
    "$HOME/.local/bin/hyprphone-keyboard" start
fi

{
    echo "== hyprphone keyboard report $(date)"
    echo "== hyprphone: $(git -C "$HOME/.local/share/hyprphone/source" log -1 --oneline 2>/dev/null || cat "$HOME/.config/nandoroid/install_state.json" 2>/dev/null)"
    echo "== environment (input method variables)"
    env | grep -E '^(QT_IM_MODULE|GTK_IM_MODULE|XMODIFIERS|SDL_IM_MODULE|QT_QPA_PLATFORM|GDK_BACKEND|ELECTRON_OZONE_PLATFORM_HINT)=' || echo "(none set)"
    systemctl --user show-environment 2>/dev/null | grep -E 'IM_MODULE|XMODIFIERS' || true
    echo "== other input methods running"
    pgrep -a -f 'fcitx|ibus|wvkbd|squeekboard|maliit|hyprphone-kbd' || echo "(none)"
    echo "== keyboard service"
    systemctl --user status hyprphone-kbd.service --no-pager 2>&1 | head -20
    echo "== keyboard log since $since"
    journalctl --user -u hyprphone-kbd.service --since "$since" --no-pager 2>&1 | tail -300
    echo "== windows (class, title, xwayland, focus)"
    hyprctl -j clients 2>/dev/null | jq -r '.[] | "\(.class)\t\(.title)\txwayland=\(.xwayland)\tfocusHistoryID=\(.focusHistoryID)"' 2>/dev/null || hyprctl clients
    echo "== layers"
    hyprctl layers 2>&1 | grep -E 'namespace|Layer level' | head -40
    echo "== electron/chromium flags"
    for f in "$HOME"/.config/electron*-flags.conf "$HOME"/.config/chromium-flags.conf "$HOME"/.config/chrome-flags.conf; do
        [ -f "$f" ] && { echo "-- $f"; cat "$f"; }
    done
} > "$OUT" 2>&1
echo "Saved: $OUT"
