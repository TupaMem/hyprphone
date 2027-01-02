#!/usr/bin/env bash
# Films a gesture and measures how it moves: stutter, lag behind the finger, a change of
# speed at the lift. The same report from the cloud render and from the phone.
#
# On the phone, in a terminal of the session (touch the screen as usual meanwhile):
#   tests/motion/motion.sh phone [SECONDS]      # film + report of what you do in 10 seconds
#   FILM=0 tests/motion/motion.sh phone         # no film: recording slows the phone a little
#
# In the cloud, where recorded touches (touches/*.txt) go through the real touch-shell and
# shell (sudo; tests/render/render.sh setup once before):
#   tests/motion/motion.sh setup                # once: apps to show, the recorder, faketime
#   tests/motion/motion.sh start                # sway, apps on three desktops, the shell
#   tests/motion/motion.sh shell                # only the shell again, after a change
#   tests/motion/motion.sh film NAME...         # touches/NAME.txt -> $OUT/NAME.mp4, .log, .txt
#   tests/motion/motion.sh report NAME...       # the report again from the .log
#   FROM=DIR ... shell                          # another checkout's shell, to compare with
#   python3 tests/motion/doubled.py $OUT/slow_start.mp4   # is the app seen twice?
#
# Software rendering draws some 20 frames a second, so in the cloud the shell and the touches
# live in slow motion (SLOW times, libfaketime: no change to the code) and the film is sped
# up again. Not shown there, because sway stands in for Hyprland (fake_hypr.py): Hyprland's
# own animations and window capture (cards are PNGs), the phone's touchscreen and speed.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
FROM="${FROM:-$REPO}"
R="${RENDER_ROOT:-/srv/hyprphone-render}"
OUT="${OUT:-$PWD/motion}"
SCALE="${SCALE:-2}"
SLOW="${SLOW:-5}"

ipc() { quickshell -c nandoroid ipc call motion "$@"; }

phone() {
    local s="${1:-10}" name="phone-$(date +%H%M%S)" rec=""
    mkdir -p "$OUT"
    ipc start
    if [ "${FILM:-1}" = 1 ] && command -v wf-recorder >/dev/null; then
        wf-recorder -D -f "$OUT/$name.mp4" >/dev/null 2>&1 & rec=$!
    fi
    echo "recording for $s seconds"
    sleep "$s"
    ipc stop > "$OUT/$name.log"
    [ -z "$rec" ] || { kill -INT "$rec"; wait "$rec" || true; }
    python3 "$HERE/analyse.py" "$OUT/$name"
}

in_root() { chroot "$R" runuser -u phone -- env LANG=C.UTF-8 XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus HOME=/home/phone \
    WAYLAND_DISPLAY=wayland-1 SWAYSOCK=/run/user/1000/sway.sock HYPRLAND_INSTANCE_SIGNATURE=render \
    QT_QPA_PLATFORM=wayland LIBGL_ALWAYS_SOFTWARE=1 QS_ICON_THEME=Adwaita PATH=/usr/local/bin:/usr/bin:/bin "$@"; }
# slowed: a program whose clock runs SLOW times slower
slowly="$(awk -v s="$SLOW" 'BEGIN { printf "env LD_PRELOAD=/usr/lib/x86_64-linux-gnu/faketime/libfaketimeMT.so.1 FAKETIME=+0x%.4f", 1 / s }')"
# at the speed of life (SLOW=1) without it: under it touch-shell never takes its second look
# after Back (touch/src/echo.rs)
[ "$SLOW" != 1 ] || slowly="env"

setup() {
    chroot "$R" env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
        foot kitty wl-clipboard wf-recorder gnome-calculator gnome-text-editor adwaita-icon-theme wtype faketime >/dev/null
}

deploy() {
    "$REPO/tests/render/render.sh" deploy
    local shell="$R/home/phone/.config/quickshell/nandoroid"
    [ "$FROM" = "$REPO" ] || { rm -rf "$shell"; cp -r "$FROM/config/shell" "$shell"; }
    install -m755 "$HERE/fake_hypr.py" "$R/usr/local/bin/fake_hypr"
    ln -sf fake_hypr "$R/usr/local/bin/hyprctl"
    cargo build -q --release --bin touch-shell --example pointer --manifest-path "$FROM/touch/Cargo.toml"
    install -m755 "$FROM/touch/target/release/examples/pointer" "$FROM/touch/target/release/touch-shell" "$R/usr/local/bin/"
    # sway cannot capture single windows
    cp "$HERE/WindowPicture.stand-in.qml" "$shell/panels/Recents/WindowPicture.qml"
    sed -i "s/^output HEADLESS-1 mode .*/output HEADLESS-1 mode $((480 * SCALE))x$((1056 * SCALE)) scale $SCALE position 0 0/" "$R/home/phone/.config/sway/config"
    # a second window goes below the first, as with dwindle on the phone
    grep -q default_orientation "$R/home/phone/.config/sway/config" || echo "default_orientation vertical" >> "$R/home/phone/.config/sway/config"
    chroot "$R" chown -R phone:phone /home/phone
}

shell() {
    deploy
    in_root bash -c 'pkill -u phone -x quickshell; sleep 0.3; cd ~; nohup '"$slowly"' quickshell -c nandoroid > /tmp/qs.log 2>&1 &
        for i in $(seq 60); do sleep 0.5; quickshell -c nandoroid ipc call motion stop >/dev/null 2>&1 && break; done; sleep "${WAIT:-6}"'
    grep -E "ERROR|caused by|WARN.*(Recents|Gestures|Launcher|TopSheet|DrawerPull|Spring|MotionLog|Dock)" "$R/tmp/qs.log" | grep -v pipewire | sort | uniq -c | head -20 || true
}

start() {
    "$REPO/tests/render/render.sh" mounts
    deploy
    in_root bash -c 'for p in quickshell sway; do pkill -u phone -x $p; done; [ ! -f /tmp/fake_hypr.pid ] || kill "$(cat /tmp/fake_hypr.pid)"; sleep 0.5; rm -rf /tmp/pictures "$XDG_RUNTIME_DIR"/wayland-* "$XDG_RUNTIME_DIR"/{hyprphone-touch,sway}.sock; cd ~
        pgrep -u phone -x dbus-daemon >/dev/null || dbus-daemon --session --address=unix:path=$XDG_RUNTIME_DIR/bus --fork --nopidfile
        WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 nohup sway > /tmp/sway.log 2>&1 &
        sleep 2; nohup fake_hypr serve > /tmp/fake_hypr.log 2>&1 & echo $! > /tmp/fake_hypr.pid
        sleep 0.5
        swaymsg -q "workspace number 1; exec gnome-calculator"; sleep 2.5
        swaymsg -q "workspace number 2; exec foot -f monospace:size=9 sh -c \"ls --color -la /usr/share | head -60; exec sleep 9999\""; sleep 1.5
        swaymsg -q "workspace number 3; exec gnome-text-editor --standalone /opt/quickshell/README.md"; sleep 2.5
        # a shell to touch: for the ring of the terminal (touches/ring_*.txt)
        sh ~/.config/quickshell/nandoroid/scripts/terminal/kitty.sh on
        printf "%s\n" "PS1=\"\\[\\e[32m\\]phone\\[\\e[0m\\] \\w \\$ \"" > ~/.bashrc
        swaymsg -q "workspace number 4; exec env LIBGL_ALWAYS_SOFTWARE=1 kitty -o font_size=9 -o shell=/bin/bash"; sleep 3
        true' || true
    shell
    in_root fake_hypr pictures # with the status bar there, so the windows have their size
}

# Lines in a touches file that say how it begins: `#: desktop N`, `#: ipc TARGET FUNCTION`,
# `#: run COMMAND`, `#: mouse` (for what the shell does with a finger itself, not touch-shell).
film() {
    local file="$HERE/touches/$1.txt" with="touch-shell --replay" desktop calls
    mkdir -p "$OUT"
    grep -q '^#: mouse' "$file" && with=pointer
    desktop="$(sed -n 's/^#: desktop //p' "$file")"
    calls="$(sed -n -e 's/^#: ipc /quickshell -c nandoroid ipc call /p' -e 's/^#: run //p' "$file")"
    install -m644 "$file" "$R/tmp/touches.txt"
    in_root rm -f /tmp/film.mp4
    in_root bash -c 'q="quickshell -c nandoroid ipc call"
        for t in recents launcher notifications quicksettings; do $q $t close; done >/dev/null 2>&1
        fake_hypr home; swaymsg -q "workspace number $1"; sleep 4
        [ -z "$2" ] || { eval "$2"; sleep 5; } >/dev/null 2>&1
        $q motion start
        wf-recorder -f /tmp/film.mp4 -c libx264 -p crf=16 -p preset=ultrafast -x yuv420p > /tmp/rec.log 2>&1 & rec=$!
        sleep 0.7; '"$slowly $with"' /tmp/touches.txt >/tmp/replay.log 2>&1; sleep 0.5
        kill -INT $rec
        # it has been seen to write the film and then hang on a still screen
        for i in $(seq 30); do kill -0 $rec 2>/dev/null || break; sleep 0.1; done; kill -KILL $rec 2>/dev/null; wait $rec; $q motion stop > /tmp/film.log' film "${desktop:-3}" "$calls" || true
    cp "$R/tmp/film.log" "$OUT/$1.log"
    # from just before the first movement, at the speed of life
    ffmpeg -nostdin -v error -y -ss "$(python3 "$HERE/analyse.py" --begins "$R/tmp/film.mp4")" -i "$R/tmp/film.mp4" -vf "settb=1/90000,setpts=(PTS-STARTPTS)/$SLOW" -fps_mode passthrough -enc_time_base 1:90000 -video_track_timescale 90000 -c:v libx264 -crf 18 -pix_fmt yuv420p -movflags +faststart "$OUT/$1.mp4"
    python3 "$HERE/analyse.py" "$OUT/$1"
}

case "${1:-}" in
    phone) shift; phone "$@" ;;
    setup | start | shell) "$1" ;;
    film) shift; for n in "$@"; do film "$n"; done ;;
    report) shift; for n in "$@"; do python3 "$HERE/analyse.py" "$OUT/$n"; done ;;
    run) shift; in_root "$@" ;;
    *) sed -n '2,24p' "$0"; exit 1 ;;
esac
