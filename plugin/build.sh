#!/bin/sh
# Build for the installed Hyprland (again after every Hyprland update), then
# `hyprctl plugin load /path/to/hpnav.so`. An installed phone uses scripts/hyprphone-plugin.sh. Without it the shell moves pictures instead.
cd "$(dirname "$0")" && exec g++ -std=c++2b -shared -fPIC -O2 --no-gnu-unique $(pkg-config --cflags hyprland) hpnav.cpp -o hpnav.so
