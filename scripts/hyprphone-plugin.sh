#!/bin/sh
# hyprphone: build plugin/hpnav for the installed Hyprland and load it, so that in a swipe the
# app window itself moves. `build` only builds. Without the plugin the shell moves pictures.
set -e
src="$HOME/.local/share/hyprphone/plugin/hpnav.cpp"
header=/usr/include/hyprland/src/version.h
[ -f "$src" ] && [ -f "$header" ] || { echo "hyprphone-plugin: no source or Hyprland headers" >&2; exit 1; }
# one build per Hyprland and plugin version: an update of either builds anew
dir="$HOME/.cache/hyprphone"
so="$dir/hpnav-$(cat "$src" "$header" | sha256sum | cut -c1-12).so"
if [ ! -f "$so" ]; then
    mkdir -p "$dir"
    rm -f "$dir"/hpnav-*.so
    # shellcheck disable=SC2046
    g++ -std=c++2b -shared -fPIC -O2 --no-gnu-unique $(pkg-config --cflags hyprland) "$src" -o "$so.part"
    mv "$so.part" "$so"
fi
[ "$1" = build ] && exit 0
hyprctl plugin list | grep -q "Plugin hpnav " || hyprctl plugin load "$so"
