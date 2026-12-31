#!/bin/sh
# tests/volume_key.sh: scripts/volume-key.sh leaves the volume alone when hyprphone-screen says
# that the press took a screenshot, and works without it. In a call it moves the call.
set -u
SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/config/shell/scripts/volume-key.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/.local/bin"
printf '#!/bin/sh\necho "$*" >> "%s/log"\n' "$T" > "$T/bin/wpctl"; chmod +x "$T/bin/wpctl"
printf '#!/bin/sh\n[ "$1" = volume-down ] && cat "%s/answer"\n' "$T" > "$T/screen"; chmod +x "$T/screen"
printf '#!/bin/sh\necho "$*" >> "%s/log"\n[ ! -e "%s/broken" ]\n' "$T" "$T" > "$T/bin/busctl"; chmod +x "$T/bin/busctl"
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
echo go > "$T/answer"; echo '{"route": "earpiece"}' > "$T/eidolon-call.json"
call="--user --quiet call org.mobian_project.CallAudio /org/mobian_project/CallAudio org.eidolon.CallAudio1 SetVolume s"
is "$call down" down; is "$call up" up; is "set-mute @DEFAULT_AUDIO_SINK@ toggle" mute
echo 57 > "$T/hyprphone-volume-keys"; is "set-volume 57 5%-" down    # an alarm rings in the call
rm "$T/hyprphone-volume-keys"; touch "$T/broken"; is "$down" down
[ "$bad" = 0 ] && echo "ok:   volume key"
exit $bad
