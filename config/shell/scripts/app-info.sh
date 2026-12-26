#!/bin/sh
# app-info.sh ID: the package behind an app of the drawer, by its .desktop file.
# One NAME=VALUE a line: file, package, version, size. No package lines when the file
# belongs to none (put there by hand, an Android app) or there is no pacman.
set -u
export LC_ALL=C
[ -n "${1:-}" ] || exit 1

file=""
IFS=:
for dir in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
    [ -f "$dir/applications/$1.desktop" ] && { file="$dir/applications/$1.desktop"; break; }
done
unset IFS
[ -n "$file" ] || exit 0
echo "file=$file"

package="$(pacman -Qqo -- "$file" 2>/dev/null | head -n 1)"
[ -n "$package" ] || exit 0
pacman -Qi -- "$package" 2>/dev/null | sed -n \
    -e 's/^Name *: /package=/p' \
    -e 's/^Version *: /version=/p' \
    -e 's/^Installed Size *: /size=/p'
