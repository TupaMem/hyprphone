#!/bin/sh
# tests/volume_key.sh: scripts/volume-key.sh leaves the volume alone when hyprphone-screen says
# that the press took a screenshot, and works without it.
set -u
SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/config/shell/scripts/volume-key.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/.local/bin"
printf '#!/bin/sh\necho "$*" >> "%s/log"\n' "$T" > "$T/bin/wpctl"; chmod +x "$T/bin/wpctl"
printf '#!/bin/sh\n[ "$1" = volume-down ] && cat "%s/answer"\n' "$T" > "$T/screen"; chmod +x "$T/screen"
bad=0
is() { # expected, KEY
    : > "$T/log"
    HOME="$T" XDG_RUNTIME_DIR="$T" PATH="$T/bin:$PATH" sh "$SCRIPT" "$2"
    [ "$(tail -n 1 "$T/log")" = "$1" ] || { echo "FAIL: volume-key $2: $(cat "$T/log")"; bad=1; }
}
down="set-volume @DEFAULT_AUDIO_SINK@ 5%-" up="set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"
is "$down" down
mv "$T/screen" "$T/.local/bin/hyprphone-screen"
echo go > "$T/answer"; is "$down" down
echo skip > "$T/answer"; is "" down; is "$up" up
[ "$bad" = 0 ] && echo "ok:   volume key"
exit $bad
