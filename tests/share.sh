#!/bin/sh
# tests/share.sh: scripts/share.sh with made-up apps and a stand-in for KDE Connect.
set -u
SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/config/shell/scripts/share.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home/.local/share/applications" "$T/a b/applications/kde"
app() { printf '[Desktop Entry]\nName=x\n%b\n' "$2" > "$1.desktop"; }
A="$T/a b/applications"
app "$A/viewer" 'Exec=viewer %U\nMimeType=image/jpeg;image/png;'
app "$A/kde/paint" 'MimeType=image/*\nExec=paint %f'
app "$A/pager" 'Exec=pager %f\nMimeType=text/plain;image/pngx;'
app "$A/nofile" 'Exec=nofile\nMimeType=image/png;'
app "$A/inside" 'Exec=inside %f\nMimeType=image/png;\nNoDisplay=true'
app "$A/action" 'Exec=action %f\n[Desktop Action a]\nMimeType=image/png;'
app "$A/mine" 'Exec=mine %f\nMimeType=image/png;'
app "$T/home/.local/share/applications/mine" 'Exec=mine %f\nMimeType=text/plain;'
printf '#!/bin/sh\n[ "$1" = --list-available ] && { echo "ab12_c My other phone"; exit 0; }\n[ "$*" = "--device ab12_c --share /tmp/a b.png" ]\n' > "$T/bin/kdeconnect-cli"
printf '#!/bin/sh\n' > "$T/bin/swappy"
chmod +x "$T/bin/"*
run() { HOME="$T/home" XDG_DATA_HOME='' XDG_DATA_DIRS="$T/none:$T/a b" PATH="$T/bin:/usr/bin:/bin" sh "$SCRIPT" "$@"; }
want="$(printf 'app\tkde-paint\napp\tviewer\ndevice\tab12_c\tMy other phone\nedit\tswappy')"
got="$(run targets 2>&1 | sort)"
bad=0
[ "$got" = "$want" ] || { echo "FAIL: share.sh targets"; echo "$got"; bad=1; }
run device ab12_c "/tmp/a b.png" || { echo "FAIL: share.sh device"; bad=1; }
[ "$bad" = 0 ] && echo "ok:   share targets"
exit $bad
