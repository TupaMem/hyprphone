#!/bin/sh
# The volume keys (config/hypr/nandoroid/nandoroid.lua): volume-key.sh up|down|mute
# Works without the shell. While an alarm rings the shell names its sink in the file below
# (services/SoundLevels.qml), and the keys move the alarm.
sink="$(cat "${XDG_RUNTIME_DIR:-/tmp}/hyprphone-volume-keys" 2>/dev/null)"
case "$sink" in '' | *[!0-9]*) sink= ;; esac
[ -n "$sink" ] && wpctl get-volume "$sink" >/dev/null 2>&1 || sink=@DEFAULT_AUDIO_SINK@

case "${1:-}" in
    # half of a screenshot (power + volume down)? hyprphone-screen sees both keys; without it
    # the volume just changes
    down) case "$("$HOME/.local/bin/hyprphone-screen" volume-down 2>/dev/null)" in skip*) exit 0 ;; esac ;;
esac

case "${1:-}" in
    # louder also means "not muted"
    up) wpctl set-mute "$sink" 0; exec wpctl set-volume -l 1 "$sink" 5%+ ;;
    down) exec wpctl set-volume "$sink" 5%- ;;
    mute) exec wpctl set-mute "$sink" toggle ;;
    *) echo "usage: volume-key.sh up|down|mute" >&2; exit 2 ;;
esac
