#!/usr/bin/env bash
# The sound levels (config/pipewire/) on a real PipeWire and WirePlumber of their own, with
# the phone's sink as Eidolon makes it: a pipe, read here to measure what reaches the
# speaker. Needs pipewire, wireplumber (0.5), pipewire-pulse, paplay, jq and python3, and
# touches nothing of the session it runs in. In the cloud: copy the checkout into the render
# root (tests/render/render.sh) and run it there.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for c in pipewire wireplumber pipewire-pulse pw-play paplay wpctl pw-dump pw-metadata jq python3; do
    command -v "$c" >/dev/null || { echo "skip: tests/levels.sh needs $c"; exit 0; }
done
T="$(mktemp -d)"
exec 2> >(grep -v 'mod\.rt' >&2) # no realtime scheduling in a container
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$T"' EXIT
export XDG_RUNTIME_DIR="$T/run" XDG_STATE_HOME="$T/state" XDG_CONFIG_HOME="$T/config" PULSE_SERVER="unix:$T/run/pulse/native"
mkdir -m700 "$T/run" "$T/state" "$T/config"; mkfifo "$T/out"
for d in pipewire-pulse.conf.d client.conf.d; do install -D "$REPO/config/pipewire/hyprphone-roles.conf" "$T/config/pipewire/$d/60-roles.conf"; done
mkdir -p "$T/config/pipewire/pipewire.conf.d"
cat > "$T/config/pipewire/pipewire.conf.d/50-phone.conf" <<CONF
context.modules = [ { name = libpipewire-module-pipe-tunnel args = {
    tunnel.mode = sink pipe.filename = "$T/out" audio.format = S16LE audio.rate = 48000 audio.channels = 2 audio.position = [ FL FR ]
    node.name = "test-phone" node.description = "Phone" stream.props = { priority.session = 1001 priority.driver = 1001 } } } ]
CONF
python3 - "$T" <<'PY' &
import math, os, struct, sys, time, wave
t = sys.argv[1]
w = wave.open(t + "/tone.wav", "wb"); w.setparams((2, 2, 48000, 0, "NONE", ""))
w.writeframes(b"".join(struct.pack("<hh", v, v) for v in (int(16384 * math.sin(i * 0.0576)) for i in range(96000)))); w.close()
pipe = os.open(t + "/out", os.O_RDWR)
with open(t + "/peaks", "a", buffering=1) as f:
    while True:
        b = os.read(pipe, 65536)
        f.write("%.3f %.4f\n" % (time.time(), max(map(abs, struct.unpack("<%dh" % (len(b) // 2), b[:len(b) // 2 * 2]))) / 16384))
PY
sleep 0.5
for p in pipewire wireplumber pipewire-pulse; do "$p" >"$T/$p.log" 2>&1 & sleep 0.7; done
# a name of its own: on the phone the system's configuration makes the real one here too
sed 's/"eidolon-phone"/"test-phone"/' "$REPO/config/pipewire/hyprphone-levels.conf" > "$T/levels.conf"
levels() { pipewire -c "$T/levels.conf" >"$T/levels.log" 2>&1 & LEVELS=$!; sleep 1.5; }
levels

bad=0
id() { pw-dump 2>/dev/null | jq -r --arg n "$1" '.[] | select(.info.props["node.name"] == $n) | .id'; }
default() { wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | sed -n 's/.*node.name = "\(.*\)"/\1/p'; }
is() { if [ "$2" = "$3" ]; then echo "ok:   $1"; else echo "FAIL: $1: $3, not $2"; bad=1; fi; }
# what reaches the speaker while a command plays, 1 = as loud as the file
hear() { # name, expected, command...
    local name="$1" want="$2" t0; shift 2
    t0="$(date +%s.%N)"; timeout 0.9 "$@" >/dev/null 2>&1; sleep 0.3
    if awk -v t="$t0" -v w="$want" '$1 > t + 0.35 && $2 > m { m = $2 } END { exit !(m > w - 0.02 && m < w + 0.02) }' "$T/peaks"
    then echo "ok:   $name"; else echo "FAIL: $name: $(tail -n1 "$T/peaks"), not $want"; bad=1; fi
}
tone="$T/tone.wav"
notification="pw-play --media-role Notification"

is "media is the default sink" hyprphone.media "$(default)"
wpctl set-volume "$(id hyprphone.media)" 0.5; wpctl set-volume "$(id hyprphone.notification)" 0.8; wpctl set-volume "$(id hyprphone.alarm)" 0.9
hear "media at 50 %" 0.125 pw-play "$tone"
hear "a notification at 80 %" 0.512 $notification "$tone"
hear "a PulseAudio event at 80 %" 0.512 env PULSE_PROP=media.role=event paplay "$tone"
wpctl set-mute "$(id hyprphone.media)" 1
hear "media muted" 0 pw-play "$tone"
hear "the alarm at 90 % with media muted" 0.729 pw-play --target hyprphone.alarm "$tone"
wpctl set-mute "$(id hyprphone.media)" 0

pw-cli create-node adapter '{ factory.name=support.null-audio-sink node.name=bt media.class=Audio/Sink priority.session=1010 object.linger=true audio.position=[FL FR] }' >/dev/null; sleep 0.7
is "headphones become the default sink" bt "$(default)"
hear "the alarm stays on the speaker" 0.729 pw-play --target hyprphone.alarm "$tone"
out="$(id hyprphone.notification.out)"
pw-metadata "$out" target.object bt >/dev/null; sleep 0.3
hear "notifications go along to the headphones" 0 $notification "$tone"
pw-cli destroy "$(id bt)"; pw-metadata -d "$out" target.object >/dev/null; sleep 0.7
is "and media comes back" hyprphone.media "$(default)"
hear "and so do notifications" 0.512 $notification "$tone"

sleep 5.5
is "the speaker rests after the last sound" suspended "$(pw-dump | jq -r '.[] | select(.info.props["node.name"] == "test-phone") | .info.state')"
kill "$LEVELS"; sleep 0.7
is "without the levels the speaker is the default" test-phone "$(default)"
hear "and notifications still sound" 1 $notification "$tone"
levels
is "the levels are remembered" "Volume: 0.90" "$(wpctl get-volume "$(id hyprphone.alarm)")"
exit "$bad"
