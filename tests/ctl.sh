#!/bin/sh
# tests/ctl.sh: scripts/hyprphone-ctl.sh against the stand-ins in tests/fake-phone.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
CTL="$DIR/../config/shell/scripts/hyprphone-ctl.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export FAKE="$T/fake" HOME="$T/home" HYPRPHONE_LEDS_DIR="$T/leds" PATH="$DIR/fake-phone:$PATH"
unset XDG_CONFIG_HOME XDG_STATE_HOME HYPRPHONE_TORCH_LEVEL
mkdir -p "$FAKE" "$HOME/.local/bin" "$T/leds"
bad=0
is() { # expected, command...
    want="$1"; shift
    got="$("$@" 2>&1)"
    [ "$got" = "$want" ] || { echo "FAIL: $*"; echo "  want: $want"; echo "  got:  $got"; bad=1; }
}
status() { sh "$CTL" status "$1"; }
ctl() { sh "$CTL" "$@"; }
yes() { for f in "$@"; do touch "$FAKE/$f"; done; }
no() { for f in "$@"; do rm -f "$FAKE/$f"; done; }

# nothing there yet
is "data=unavailable|no-networkmanager" status data
is "airplane=unavailable|no-networkmanager" status airplane
is "flashlight=unavailable|no-flashlight" status flashlight
is "sleep=unavailable|no-screen-service" status sleep
is "saver=unavailable|no-saver" status saver

# sensors
is "rotate=unavailable|no-accelerometer" status rotate
is "light=unavailable|no-light-sensor" status light
yes sensors
is "rotate=off|" status rotate
is "light=off|" status light
no sensors

# mobile data
yes running wifi wwan wifi-up
is "data=unavailable|no-modem" status data
yes modem no-sim
is "data=unavailable|no-sim" status data
no no-sim
is "data=off|" status data
ctl data on || bad=1
is "data=on|Mobile data" status data
ctl data off || bad=1
is "data=off|" status data
[ -e "$FAKE/wwan" ] || { echo "FAIL: data off turned the radio off"; bad=1; }
grep -q "autoconnect no" "$FAKE/log" || { echo "FAIL: data off leaves autoconnect"; bad=1; }
ctl data on
is "" ctl data apn
ctl data apn internet.example || bad=1
is "internet.example" ctl data apn
ctl data apn 'x; reboot' 2>/dev/null && { echo "FAIL: took a bad access point name"; bad=1; }
ctl data apn auto || bad=1
is "" ctl data apn

# airplane mode puts back what was on, and only that
ctl airplane on || bad=1
is "airplane=on|" status airplane
is "data=unavailable|airplane" status data
is "disabled" nmcli radio wifi
ctl airplane on; ctl airplane off || bad=1
is "enabled" nmcli radio wifi
is "enabled" nmcli -g WWAN radio
no wifi wifi-up; ctl airplane on; ctl airplane off
is "disabled" nmcli radio wifi
is "airplane=off|" status airplane
yes wifi wifi-up
# a refusal is reported and leaves no half-set state
yes refuse
is "Error: Not authorized to control networking." ctl airplane on
no refuse
is "airplane=off|" status airplane

# hotspot
is "hotspot=unavailable|no-ap" status hotspot
yes ap
is "hotspot=off|" status hotspot
ctl hotspot on || bad=1
is "hotspot=on|OnePlus13" status hotspot
is "OnePlus13
example-pass" ctl hotspot info
ctl hotspot off || bad=1
is "hotspot=off|" status hotspot

# flashlight: a third of the maximum, switch node included
for led in "torch_0 500" "torch_1 500" "switch_0 1"; do
    d="$T/leds/led:${led% *}"; mkdir -p "$d"; echo 0 > "$d/brightness"; echo "${led#* }" > "$d/max_brightness"
done
is "flashlight=off|" status flashlight
ctl flashlight on || bad=1
is "flashlight=on|" status flashlight
is "166" cat "$T/leds/led:torch_1/brightness"
is "1" cat "$T/leds/led:switch_0/brightness"
ctl flashlight off || bad=1
is "flashlight=off|" status flashlight

# battery saver: a placeholder driver switches nothing, so it does not count
yes profile-driver
is "saver=off|" status saver
ctl saver on
is "saver=on|" status saver
ctl saver off
no profile-driver
is "saver=unavailable|no-saver" status saver

# sleep needs a power key to wake the screen again
fake_screen() { printf '#!/bin/sh\necho "$1" >> "%s/screen"\necho "on, touch free, %s"\n' "$T" "$1" > "$HOME/.local/bin/hyprphone-screen"; chmod +x "$HOME/.local/bin/hyprphone-screen"; }
fake_screen "no power key"
is "sleep=unavailable|no-screen-service" status sleep
fake_screen "power key ok"
is "sleep=off|" status sleep
ctl sleep on >/dev/null
is "off" tail -n1 "$T/screen"

# a hook replaces one control; nonsense from it is an error, not a state
mkdir -p "$HOME/.config/hyprphone/controls"
hook="$HOME/.config/hyprphone/controls/flashlight"
printf '#!/bin/sh\n[ "$1" = status ] && echo "on|hook" || echo "hook $1"\n' > "$hook"; chmod +x "$hook"
is "flashlight=on|hook" status flashlight
is "hook off" ctl flashlight off
printf '#!/bin/sh\necho what\n' > "$hook"
is "flashlight=unavailable|error" status flashlight

# usage errors
ctl nothing on 2>/dev/null && { echo "FAIL: unknown control accepted"; bad=1; }
ctl data info 2>/dev/null && { echo "FAIL: data info accepted"; bad=1; }
[ "$(ctl status | wc -l)" = 8 ] || { echo "FAIL: status does not list every control"; bad=1; }
[ -e "$FAKE/unknown" ] && { echo "FAIL: questions the stand-in does not know:"; cat "$FAKE/unknown"; bad=1; }
[ "$bad" = 0 ] && echo "ok:   hyprphone-ctl.sh against the fake phone"
exit "$bad"
