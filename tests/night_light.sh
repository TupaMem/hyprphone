#!/bin/sh
# tests/night_light.sh: scripts/night-light.sh against stand-ins for hyprsunset and hyprctl.
set -u
SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/config/shell/scripts/night-light.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
printf '#!/bin/sh\necho "start $*" >> "$T/log"; touch "$T/up"\n' > "$T/bin/hyprsunset"
printf '#!/bin/sh\n[ -e "$T/up" ] || exit 3\n[ $# -gt 2 ] || [ "$2" = identity ] && echo "$2 ${3:-}" >> "$T/log"\nexit 0\n' > "$T/bin/hyprctl"
printf '#!/bin/sh\necho stop >> "$T/log"; rm -f "$T/up"\n' > "$T/bin/pkill"
chmod +x "$T/bin/"*; export T
fail=0
check() { # name, what it has to print, what it has to have done, arguments
    name=$1 out=$2 did=$3; shift 3; : > "$T/log"
    got=$(PATH="$T/bin:/usr/bin:/bin" sh "$SCRIPT" "$@" | tr '\n' ' ') log=$(tr '\n' ',' < "$T/log")
    [ "$got" = "$out" ] && [ "$log" = "$did" ] || { echo "FAIL: night light, $name: '$got' '$log'"; fail=1; }
}
check "off already" "6500 " "" 6500 6500 1
check "on" "5250 4000 " "stop,start --temperature 6500 --gamma 100,temperature 5250,temperature 4000," 6500 4000 2
check "warmer" "3000 " "temperature 3000," 4000 3000 1
check "off, but dimmed" "4750 6500 " "temperature 4750,identity ," 3000 6500 2 60
check "off" "6500 " "identity ,stop," 6500 6500 1
[ "$fail" = 0 ] && echo "ok:   night light"
exit "$fail"
