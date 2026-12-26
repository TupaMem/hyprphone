#!/bin/sh
# tests/app_info.sh: scripts/app-info.sh with a stand-in for pacman.
set -u
SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/config/shell/scripts/app-info.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home/.local/share/applications" "$T/a b/applications"
touch "$T/a b/applications/kitty.desktop" "$T/home/.local/share/applications/mine.desktop"
cat > "$T/bin/pacman" <<'PACMAN'
#!/bin/sh
case "$1 $3" in
    "-Qqo "*kitty.desktop) echo kitty ;;
    "-Qi kitty") printf 'Name            : kitty\nVersion         : 0.44.0-1\nDescription     : A terminal : fast\nInstalled Size  : 62.10 MiB\n' ;;
    *) echo "error: no package owns it" >&2; exit 1 ;;
esac
PACMAN
chmod +x "$T/bin/pacman"
bad=0
is() { # expected, ID
    got="$(HOME="$T/home" XDG_DATA_HOME='' XDG_DATA_DIRS="$T/none:$T/a b" PATH="$T/bin:$PATH" sh "$SCRIPT" "$2" 2>&1)"
    [ "$got" = "$1" ] || { echo "FAIL: app-info $2"; echo "  want: $1"; echo "  got:  $got"; bad=1; }
}
is "file=$T/a b/applications/kitty.desktop
package=kitty
version=0.44.0-1
size=62.10 MiB" kitty
is "file=$T/home/.local/share/applications/mine.desktop" mine
is "" gone
[ "$bad" = 0 ] && echo "ok:   app info"
exit $bad
