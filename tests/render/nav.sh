#!/usr/bin/env bash
# The swipe from the bottom edge in the cloud render: recorded touches go through the real
# touch-shell (--replay) to the real shell, and the screen is filmed.
#
#   sudo tests/render/render.sh setup              # once, see there
#   sudo tests/render/nav.sh setup                 # once: apps to show, the recorder
#   sudo SCALE=1 tests/render/nav.sh start         # sway + apps on three desktops + shell
#   sudo tests/render/nav.sh shell                # only the shell again, after a change
#   sudo tests/render/nav.sh play NAME             # tests/render/touches/NAME.txt -> $OUT/NAME.mp4
#   sudo tests/render/nav.sh play cards pointer    # the same as a mouse: the shell's own part
#   sudo tests/render/nav.sh reset [DESKTOP]       # close Recents, show that desktop
#   sudo tests/render/nav.sh shot NAME             # a still
#   python3 tests/render/doubled.py $OUT/slow_start.mp4   # is the app seen twice? (reset 1 before play)
#
# Not shown here, because sway stands in for Hyprland (fake_hypr.py answers its IPC): live
# window pictures (each window is a PNG taken at the start), touches reaching apps (no
# /dev/uinput in the cloud), Hyprland's own animations, its Lua config, the phone's speed.
# SCALE 3 is the phone's resolution. Software rendering draws some 20 frames a second, so
# SLOW=N films everything N times slower (touches, springs and animations alike) and speeds
# the film up again: 60 honest frames a second. Give it to `start`/`shell` and `play` alike.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
R="${RENDER_ROOT:-/srv/hyprphone-render}"
OUT="${OUT:-$PWD/render-shots}"
SCALE="${SCALE:-1}"
SLOW="${SLOW:-1}"

in_root() { chroot "$R" runuser -u phone -- env LANG=C.UTF-8 XDG_RUNTIME_DIR=/run/user/1000 HOME=/home/phone \
    WAYLAND_DISPLAY=wayland-1 SWAYSOCK=/run/user/1000/sway.sock HYPRLAND_INSTANCE_SIGNATURE=render \
    QT_QPA_PLATFORM=wayland LIBGL_ALWAYS_SOFTWARE=1 PATH=/usr/local/bin:/usr/bin:/bin "$@"; }

setup() {
    chroot "$R" env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
        foot wf-recorder gnome-calculator gnome-text-editor adwaita-icon-theme wtype >/dev/null
}

deploy() {
    "$HERE/render.sh" mounts
    "$HERE/render.sh" deploy
    install -m755 "$HERE/fake_hypr.py" "$R/usr/local/bin/fake_hypr"
    ln -sf fake_hypr "$R/usr/local/bin/hyprctl"
    cargo build -q --release --bin touch-shell --example pointer --manifest-path "$REPO/touch/Cargo.toml"
    install -m755 "$REPO/touch/target/release/examples/pointer" "$R/usr/local/bin/pointer"
    install -m755 "$REPO/touch/target/release/touch-shell" "$R/usr/local/bin/touch-shell"
    # sway cannot capture single windows: WindowPicture shows the files `pictures` made
    cp "$HERE/WindowPicture.stand-in.qml" "$R/home/phone/.config/quickshell/nandoroid/panels/Recents/WindowPicture.qml"
    if [ "$SLOW" != 1 ]; then
        (cd "$R/home/phone/.config/quickshell/nandoroid/panels" && sed -i -E \
            -e "s/\b(duration|interval): ([^;}]+)/\1: $SLOW * (\2)/" -e "s/step\(frameTime\)/step(frameTime \/ $SLOW)/" \
            -e "s/(switchTime): ([0-9]+)/\1: $SLOW * \2/" Recents/*.qml Gestures/BackArrow.qml Launcher/Launcher.qml ../widgets/phone/TopSheet.qml)
    fi
    sed -i "s/^output HEADLESS-1 mode .*/output HEADLESS-1 mode $((480 * SCALE))x$((1056 * SCALE)) scale $SCALE position 0 0/" "$R/home/phone/.config/sway/config"
    chroot "$R" chown -R phone:phone /home/phone
}

shell() {
    deploy
    in_root bash -c 'pkill -u phone -x quickshell; sleep 0.3; cd ~; QS_ICON_THEME=Adwaita nohup quickshell -c nandoroid > /tmp/qs.log 2>&1 & sleep "${WAIT:-6}"'
    grep -E "ERROR|WARN.*(Recents|panels/Gestures|NavGesture|TouchStream|BackNav|DrawerPull)|caused by" "$R/tmp/qs.log" | grep -v pipewire | head -20 || true
}

start() {
    deploy
    in_root bash -c 'for p in quickshell sway fake_hypr; do pkill -u phone -x $p; done; sleep 0.5; rm -rf /tmp/pictures "$XDG_RUNTIME_DIR"/wayland-* "$XDG_RUNTIME_DIR"/hyprphone-touch.sock; cd ~
        WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 nohup sway > /tmp/sway.log 2>&1 &
        sleep 2; nohup fake_hypr serve > /tmp/fake_hypr.log 2>&1 &
        sleep 0.5
        swaymsg -q "workspace number 1; exec gnome-calculator"; sleep 2.5
        swaymsg -q "workspace number 2; exec foot -f monospace:size=9 sh -c \"ls --color -la /usr/share | head -60; exec sleep 9999\""; sleep 1.5
        swaymsg -q "workspace number 3; exec gnome-text-editor --standalone /opt/quickshell/README.md"; sleep 2.5
        swaymsg -q "splitv; exec foot -f monospace:size=9 sh -c \"head -40 /etc/services; exec sleep 9999\""; sleep 1.5
        true' || true
    shell
    in_root fake_hypr pictures # with the status bar there, so the windows have their size
}

# Desktop 3 in front, nothing of the shell open
reset() {
    in_root bash -c 'quickshell -c nandoroid ipc call recents close; quickshell -c nandoroid ipc call launcher close; swaymsg -q "workspace number ${1:-3}"; sleep 0.8' reset "$@" >/dev/null 2>&1 || true
}

# play NAME [PROGRAM]: touch-shell --replay, or `pointer` for what the shell does by itself
play() {
    local name="$1" with="${2:-touch-shell --replay}"
    mkdir -p "$OUT"
    install -m644 "$HERE/touches/$name.txt" "$R/tmp/touches.txt"
    in_root rm -f /tmp/nav.mp4
    in_root env TS_REPLAY_SLOW="$SLOW" bash -c 'wf-recorder -r 60 -f /tmp/nav.mp4 -c libx264 -p crf=16 -p preset=ultrafast -x yuv420p > /tmp/rec.log 2>&1 & rec=$!
        sleep 0.7; '"$with"' /tmp/touches.txt; sleep 0.6; kill -INT $rec; wait $rec' || true
    # without the still start, at the right speed
    ffmpeg -nostdin -v error -y -ss 1.5 -i "$R/tmp/nav.mp4" -vf "setpts=PTS/$SLOW,fps=60" -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart "$OUT/$name.mp4"
}

shot() {
    mkdir -p "$OUT"
    in_root grim -o HEADLESS-1 /tmp/nav.png
    cp "$R/tmp/nav.png" "$OUT/$1.png"
}

case "${1:-}" in
    setup | start | shell) "$1" ;;
    play | shot) "$@" ;;
    reset) shift; reset "$@" ;;
    run) shift; in_root "$@" ;;
    *) sed -n '2,23p' "$0"; exit 1 ;;
esac
