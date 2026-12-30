#!/bin/sh
# hyprphone-ctl: everything the quick settings need from the device, in one place.
# The shell (services/PhoneControls.qml) only runs this script and shows what it says,
# so a wrong guess about the phone is corrected here and nowhere else.
#
#   hyprphone-ctl.sh status [NAME...]   one line per control: NAME=STATE|DETAIL
#   hyprphone-ctl.sh NAME on|off        switch it; on failure the reason is on stderr
#   hyprphone-ctl.sh hotspot info       network name and password, one per line
#   hyprphone-ctl.sh data apn [NAME]    the access point name, or set it ("auto": the operator's)
#
# STATE   on, off or unavailable
# DETAIL  on/off: text to show (network name) or nothing
#         unavailable: a reason code; PhoneControls.qml has the words for each
#
# To replace one control on one phone, without touching this file, put an executable
# at ~/.config/hyprphone/controls/NAME. It gets "status", "on" or "off" and answers
# "status" with STATE|DETAIL.
#
# Tested only against fake tools (tests/ctl.sh), never on the phone.
set -u
export LC_ALL=C

CONTROLS="data airplane hotspot rotate light flashlight saver sleep"
HOOKS="${XDG_CONFIG_HOME:-$HOME/.config}/hyprphone/controls"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/hyprphone"
AIRPLANE="$STATE_DIR/airplane"
LEDS="${HYPRPHONE_LEDS_DIR:-/sys/class/leds}"
HOTSPOT=hyprphone-hotspot

have() { command -v "$1" >/dev/null 2>&1; }
fail() { echo "$*" >&2; exit 1; }
off_because() { echo "unavailable|$1"; }

# ── NetworkManager ──────────────────────────────────────────────────────────
nm_ready() { have nmcli && [ "$(nmcli -g RUNNING general 2>/dev/null)" = running ]; }
# first device of a type, as DEVICE:STATE
nm_device() { nmcli -t -f DEVICE,TYPE,STATE device 2>/dev/null | awk -F: -v t="$1" '$2 == t { print $1 ":" $3; exit }'; }
# first saved connection of a type, as UUID
nm_connection() { nmcli -t -f UUID,TYPE connection show 2>/dev/null | awk -F: -v t="$1" '$2 == t { print $1; exit }'; }

# ── Mobile data: ModemManager's modem through NetworkManager ─────────────────
# Off takes the data connection down and leaves the modem registered, so calls and
# SMS keep working; only airplane mode turns the radio off.
data_status() {
    nm_ready || { off_because no-networkmanager; return; }
    [ -e "$AIRPLANE" ] && { off_because airplane; return; }
    dev="$(nm_device gsm)"
    [ -n "$dev" ] || { off_because no-modem; return; }
    if have mmcli; then
        modem="$(mmcli -L 2>/dev/null | sed -n 's|.*/Modem/\([0-9]*\).*|\1|p' | head -n1)"
        if [ -n "$modem" ]; then
            case "$(mmcli -m "$modem" -K 2>/dev/null | sed -n 's/^modem\.generic\.state-failed-reason *: *//p')" in
                sim-missing) off_because no-sim; return ;;
            esac
        fi
    fi
    case "${dev#*:}" in
        connected*) echo "on|$(nmcli -g GENERAL.CONNECTION device show "${dev%%:*}" 2>/dev/null)" ;;
        *) echo "off|" ;;
    esac
}
# the UUID of the data connection, made when there is none; its access point (APN) comes
# from NetworkManager's provider list (mobile-broadband-provider-info) until one is set
data_connection() {
    [ -n "$(nm_connection gsm)" ] ||
        nmcli connection add type gsm ifname '*' con-name 'Mobile data' gsm.auto-config yes >/dev/null || return 1
    nm_connection gsm
}
data_apn() { # [NAME|auto]
    case "${1-}" in
        '') uuid="$(nm_connection gsm)"
            [ -z "$uuid" ] || nmcli -g gsm.apn connection show uuid "$uuid" 2>/dev/null
            return 0 ;;
        *[!A-Za-z0-9._-]*) fail "an access point name has letters, digits, dots and dashes" ;;
    esac
    uuid="$(data_connection)" || exit 1
    if [ "$1" = auto ]; then
        nmcli connection modify uuid "$uuid" gsm.apn "" gsm.auto-config yes || exit 1
    else
        nmcli connection modify uuid "$uuid" gsm.auto-config no gsm.apn "$1" || exit 1
    fi
    # a running connection takes it over only when it is started again
    [ "$(data_status | cut -d'|' -f1)" != on ] || nmcli -w 30 connection up uuid "$uuid" >/dev/null
}
data_on() {
    nmcli radio wwan on || exit 1
    uuid="$(data_connection)" || exit 1
    nmcli connection modify uuid "$uuid" connection.autoconnect yes || exit 1
    nmcli -w 30 connection up uuid "$uuid" >/dev/null
}
data_off() {
    uuid="$(nm_connection gsm)"
    [ -n "$uuid" ] || return 0
    # first autoconnect, or NetworkManager brings it straight back
    nmcli connection modify uuid "$uuid" connection.autoconnect no || exit 1
    [ "$(data_status | cut -d'|' -f1)" = on ] || return 0
    nmcli connection down uuid "$uuid" >/dev/null
}

# ── Airplane mode: both radios off, and back to what they were ───────────────
# Bluetooth belongs to the shell's BluetoothStatus service, which does the same.
airplane_status() {
    nm_ready || { off_because no-networkmanager; return; }
    if [ -e "$AIRPLANE" ]; then echo "on|"; else echo "off|"; fi
}
airplane_on() {
    [ -e "$AIRPLANE" ] && return 0
    was="wifi=$(nmcli -g WIFI radio)
wwan=$(nmcli -g WWAN radio)"
    { mkdir -p "$STATE_DIR" && printf '%s\n' "$was" > "$AIRPLANE"; } || exit 1
    nmcli radio all off || { rm -f "$AIRPLANE"; exit 1; }
}
airplane_off() {
    [ -e "$AIRPLANE" ] || return 0
    for radio in wifi wwan; do
        if grep -qx "$radio=enabled" "$AIRPLANE"; then nmcli radio "$radio" on || exit 1; fi
    done
    rm -f "$AIRPLANE"
}

# ── Hotspot ─────────────────────────────────────────────────────────────────
hotspot_status() {
    nm_ready || { off_because no-networkmanager; return; }
    [ -e "$AIRPLANE" ] && { off_because airplane; return; }
    dev="$(nm_device wifi)"; dev="${dev%%:*}"
    [ -n "$dev" ] || { off_because no-wifi; return; }
    [ "$(nmcli -g WIFI-PROPERTIES.AP device show "$dev" 2>/dev/null)" = yes ] || { off_because no-ap; return; }
    if nmcli -t -f NAME connection show --active 2>/dev/null | grep -qx "$HOTSPOT"; then
        echo "on|$(nmcli -g 802-11-wireless.ssid connection show "$HOTSPOT" 2>/dev/null)"
    else
        echo "off|"
    fi
}
hotspot_on() {
    nmcli radio wifi on || exit 1
    if nmcli -t -f NAME connection show 2>/dev/null | grep -qx "$HOTSPOT"; then
        nmcli -w 30 connection up "$HOTSPOT" >/dev/null
    else
        dev="$(nm_device wifi)"
        # without a password argument NetworkManager makes a random one
        nmcli device wifi hotspot ifname "${dev%%:*}" con-name "$HOTSPOT" \
            ssid "${HYPRPHONE_HOTSPOT_SSID:-$(uname -n)}" >/dev/null
    fi
}
hotspot_off() { nmcli connection down "$HOTSPOT" >/dev/null; }
hotspot_info() {
    nmcli -g 802-11-wireless.ssid connection show "$HOTSPOT" 2>/dev/null || exit 1
    nmcli -s -g 802-11-wireless-security.psk connection show "$HOTSPOT" 2>/dev/null
}

# ── Auto-rotate ─────────────────────────────────────────────────────────────
# Only says whether there is an accelerometer (iio-sensor-proxy); whether rotation is on
# is the shell's setting, and services/AutoRotate.qml turns the screen.
has_sensor() {
    have busctl && have monitor-sensor && [ "$(timeout 2 busctl --system get-property net.hadess.SensorProxy \
        /net/hadess/SensorProxy net.hadess.SensorProxy "$1" 2>/dev/null)" = "b true" ]
}
rotate_status() { if has_sensor HasAccelerometer; then echo "off|"; else off_because no-accelerometer; fi; }
rotate_on() { :; }
rotate_off() { :; }

# ── Automatic brightness: the same for the light sensor, services/AutoBrightness.qml ──
light_status() { if has_sensor HasAmbientLight; then echo "off|"; else off_because no-light-sensor; fi; }
light_on() { :; }
light_off() { :; }

# ── Flashlight: the kernel's LED class ──────────────────────────────────────
# Qualcomm's flash driver has torch LEDs that set the current and a switch LED that
# applies it (led:torch_0, led:switch_0). On the OnePlus 13 switch_0 lights LEDs 0 and 3
# (of one colour), switch_1 the other two.
torches() { for led in "$LEDS"/*torch*; do [ -f "$led/brightness" ] && echo "$led"; done; }
flashlight_status() {
    set -- $(torches)
    [ $# -gt 0 ] || { off_because no-flashlight; return; }
    [ -w "$1/brightness" ] || { off_because no-permission; return; }
    if [ "$(cat "$1/brightness" 2>/dev/null || echo 0)" -gt 0 ]; then echo "on|"; else echo "off|"; fi
}
flashlight_set() { # on|off
    for led in $(torches); do
        level=0
        if [ "$1" = on ]; then
            # a third of the maximum: the LED heats up at full current
            max="$(cat "$led/max_brightness" 2>/dev/null || echo 1)"
            level="${HYPRPHONE_TORCH_LEVEL:-$((max / 3))}"
            [ "$level" -gt 0 ] || level=1
        fi
        echo "$level" > "$led/brightness" || exit 1
    done
    for led in "$LEDS"/*switch_0*; do
        [ -f "$led/brightness" ] || continue
        if [ "$1" = on ]; then echo 1; else echo 0; fi > "$led/brightness" || exit 1
    done
}
flashlight_on() { flashlight_set on; }
flashlight_off() { flashlight_set off; }

# ── Battery saver ───────────────────────────────────────────────────────────
# power-profiles-daemon, when a real driver is behind its power-saver profile (with
# only "placeholder" drivers it switches nothing). eidolon-power has no such command
# yet; when it gets one, this is the place.
saver_status() {
    if have powerprofilesctl && powerprofilesctl list 2>/dev/null | awk '
        /^[* ] *[a-z-]+:$/ { inside = /power-saver:/ }
        inside && /Driver:/ && !/placeholder/ { found = 1 }
        END { exit !found }'; then
        if [ "$(powerprofilesctl get 2>/dev/null)" = power-saver ]; then echo "on|"; else echo "off|"; fi
    else
        off_because no-saver
    fi
}
saver_on() { powerprofilesctl set power-saver; }
saver_off() { powerprofilesctl set balanced; }

# ── Sleep ───────────────────────────────────────────────────────────────────
# Turns the screen off through hyprphone-screen. eidolon-power's daemon suspends the
# phone by itself a while after that. Never `systemctl suspend` (logind makes
# NetworkManager drop Wi-Fi first) and never DPMS (it hung the panel).
SCREEN="$HOME/.local/bin/hyprphone-screen"
sleep_status() {
    # without a power key it can read, nothing would light the screen again
    case "$("$SCREEN" status 2>/dev/null)" in
        *"power key ok"*) echo "off|" ;;
        *) off_because no-screen-service ;;
    esac
}
sleep_on() {
    case "$(sleep_status)" in unavailable*) fail "the screen could not be turned on again" ;; esac
    "$SCREEN" off
}
sleep_off() { "$SCREEN" on; }

# ────────────────────────────────────────────────────────────────────────────
status_of() {
    if [ -x "$HOOKS/$1" ]; then
        answer="$("$HOOKS/$1" status 2>/dev/null | head -n1)"
    else
        answer="$("$1_status")"
    fi
    case "$answer" in
        on\|*|off\|*|unavailable\|*) echo "$1=$answer" ;;
        *) echo "$1=unavailable|error" ;;
    esac
}
known() { case " $CONTROLS " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

usage() { sed -n '6,9s/^# *//p' "$0" >&2; exit 2; }

case "${1:-}" in
    status)
        shift
        # shellcheck disable=SC2086 # a list of names
        [ $# -gt 0 ] || set -- $CONTROLS
        for name in "$@"; do known "$name" || fail "no control $name"; done
        for name in "$@"; do status_of "$name"; done
        exit 0 ;;
esac
if [ "${1:-} ${2:-}" = "data apn" ] && [ $# -le 3 ]; then data_apn "${3-}"; exit; fi
[ $# -eq 2 ] && known "$1" || usage
case "$2" in
    on|off) if [ -x "$HOOKS/$1" ]; then exec "$HOOKS/$1" "$2"; else "$1_$2"; fi ;;
    info) [ "$1" = hotspot ] || usage; hotspot_info ;;
    *) usage ;;
esac
