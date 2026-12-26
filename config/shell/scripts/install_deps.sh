#!/usr/bin/env bash
# Install missing dependencies from Settings > About > Dependency Check.
# Usage: install_deps.sh pkg... ; the pseudo-package @hyprphone rebuilds
# the parts built from this repo (keyboard, gestures, rescue picker).
# Opens itself in a terminal when not started from one.
if [ -z "$HYPRPHONE_DEPS_TERM" ] && [ ! -t 1 ]; then
    export HYPRPHONE_DEPS_TERM=1
    for t in kitty foot alacritty; do
        command -v "$t" >/dev/null 2>&1 || continue
        case "$t" in
            foot) exec foot bash "$0" "$@" ;;
            *) exec "$t" -e bash "$0" "$@" ;;
        esac
    done
    . "$(dirname "$0")/i18n.sh"
    notify-send "$(t "Dependency Check")" "$(t "No terminal found (kitty, foot or alacritty)")" 2>/dev/null
    exit 1
fi

pkgs=() rebuild=0
for p in "$@"; do
    if [ "$p" = "@hyprphone" ]; then rebuild=1; else pkgs+=("$p"); fi
done

status=0
if [ "${#pkgs[@]}" -gt 0 ]; then
    echo ":: Installing: ${pkgs[*]}"
    if command -v paru >/dev/null 2>&1; then paru -S --needed "${pkgs[@]}" || status=1
    elif command -v yay >/dev/null 2>&1; then yay -S --needed "${pkgs[@]}" || status=1
    else sudo pacman -S --needed "${pkgs[@]}" || status=1
    fi
fi
if [ "$rebuild" = 1 ]; then
    if [ -x "$HOME/.local/bin/hyprphone-update" ]; then
        echo ":: Rebuilding hyprphone keyboard, gestures and rescue picker"
        "$HOME/.local/bin/hyprphone-update" all || status=1
    else
        echo "!! hyprphone-update not found: run ./install.sh from the hyprphone repo"
        status=1
    fi
fi
echo
[ "$status" = 0 ] && echo ":: Done. Press Scan now to refresh." || echo "!! Something failed, see above."
read -r -p "Press Enter to close" _
exit "$status"
