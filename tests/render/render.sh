#!/usr/bin/env bash
# Cloud/headless layout preview for hyprphone at the phone's resolution.
#
# Renders the shell from this checkout in a headless Wayland compositor and
# saves screenshots, so window layouts can be checked without the phone.
# Panel: 1440x3168 at scale 3 (OnePlus 13, see EidolonProject
# profiles/device/oneplus-dodge.toml) = 480x1056 logical px.
#
# Needs root on a Debian/Ubuntu host with debootstrap. Everything lives in a
# chroot (default /srv/hyprphone-render); nothing is installed on the host
# beyond debootstrap. Hyprland needs a GPU render node, so the preview runs
# under sway (wlroots headless + pixman). Hyprland IPC data (monitors,
# workspaces) is therefore missing; window rules are emulated in sway.
#
#   sudo tests/render/render.sh setup          # once: chroot, Qt 6.10, Quickshell from source, fonts
#   sudo tests/render/render.sh start          # sway + shell from this checkout
#   sudo tests/render/render.sh shot NAME SCENE...   # e.g. shot after settings3 monitor0 dashboard session
#   sudo tests/render/render.sh ipc TARGET FN  # any `quickshell ipc call`
#   sudo tests/render/render.sh texts          # texts now on the screen that are cut off or run out of the window
#   sudo tests/render/render.sh ipc hpdebug state dashboardTab '"alarm"'    # any property of GlobalStates
#   sudo tests/render/render.sh run CMD...     # e.g. run notify-send Hello, run player.py
#
# Scenes: home, settings (the list), settings-ID (a page of services/SettingsPages.qml, with
# @N scrolled down by N px: settings-display@400), monitorN, about-main / about-update / about-dependency / about-credits,
# wallpaper, and any IPC target with open/close (dashboard, session,
# launcher, quicksettings, notifications, overview).
# UI_LANG=ru_RU starts the shell in that language.
# FAKE_PHONE=1 puts tests/fake-phone (nmcli, mmcli...) in front of the real tools, so the
# quick settings show a phone with a SIM, Wi-Fi and a flashlight instead of a bare chroot.
# Shots land in $OUT (default ./render-shots).
set -euo pipefail

R="${RENDER_ROOT:-/srv/hyprphone-render}"
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${OUT:-$PWD/render-shots}"
SUITE="${SUITE:-resolute}"   # Ubuntu 26.04: Qt 6.10
MIRROR="${MIRROR:-http://archive.ubuntu.com/ubuntu}"
QS_REPO="${QS_REPO:-https://github.com/quickshell-mirror/quickshell}"
BAR=47   # status bar height in logical px (48 * effectiveScale)

FAKE_PATH=""; [ "${FAKE_PHONE:-0}" = 1 ] && FAKE_PATH=/opt/fake-phone:

in_root() { chroot "$R" runuser -u phone -- env LANG=C.UTF-8 PATH="$FAKE_PATH/usr/bin:/bin" \
    DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus FAKE=/run/user/1000/fake-phone HYPRPHONE_LEDS_DIR=/run/user/1000/fake-phone/leds XDG_RUNTIME_DIR=/run/user/1000 HOME=/home/phone \
    WAYLAND_DISPLAY=wayland-1 QT_QPA_PLATFORM=wayland LIBGL_ALWAYS_SOFTWARE=1 "$@"; }

mounts() {
    for m in proc sys dev dev/pts; do mountpoint -q "$R/$m" || mount --bind "/$m" "$R/$m"; done
    mountpoint -q "$R/dev/shm" || mount -t tmpfs tmpfs "$R/dev/shm"
    chmod 1777 "$R/dev/shm"
    cp /etc/resolv.conf "$R/etc/resolv.conf"
}

setup() {
    command -v debootstrap >/dev/null || { echo "install debootstrap first"; exit 1; }
    [ -e "/usr/share/debootstrap/scripts/$SUITE" ] || ln -s gutsy "/usr/share/debootstrap/scripts/$SUITE"
    [ -d "$R/etc" ] || debootstrap --variant=minbase --components=main,universe "$SUITE" "$R" "$MIRROR"
    mounts
    echo "deb $MIRROR $SUITE main universe" > "$R/etc/apt/sources.list"
    chroot "$R" env DEBIAN_FRONTEND=noninteractive bash -c 'apt-get update -qq && apt-get install -y -qq --no-install-recommends \
        sway grim imagemagick jq python3 curl ca-certificates git cmake ninja-build g++ pkg-config \
        fonts-noto-core fonts-noto-color-emoji fonts-jetbrains-mono libgl1-mesa-dri libegl-mesa0 libegl-dev libgl-dev \
        qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev qt6-shadertools-dev \
        qt6-wayland qt6-wayland-dev qt6-wayland-private-dev qt6-svg-plugins qt6-image-formats-plugins qt6-declarative-dev-tools \
        qml6-module-qt5compat-graphicaleffects qml6-module-qtquick-shapes qml6-module-qtquick-effects qml6-module-qtquick-layouts \
        qml6-module-qtquick-controls qml6-module-qtquick-window qml6-module-qt-labs-folderlistmodel qml6-module-qtcore \
        qml6-module-qtqml-workerscript qml6-module-qtquick-templates qml6-module-qtmultimedia \
        libwayland-dev wayland-protocols libdrm-dev libgbm-dev libcli11-dev libpipewire-0.3-dev libpam0g-dev \
        libpolkit-agent-1-dev libpolkit-gobject-1-dev libglib2.0-dev libxkbcommon-dev libvulkan-dev glslang-tools spirv-tools libunwind-dev \
        dbus python3-dbus python3-gi libnotify-bin'
    if [ ! -x "$R/usr/bin/quickshell" ]; then
        [ -d "$R/opt/quickshell" ] || git clone --depth 1 "$QS_REPO" "$R/opt/quickshell"
        chroot "$R" bash -c 'cd /opt/quickshell && cmake -GNinja -B build -DCMAKE_BUILD_TYPE=RelWithDebInfo \
            -DCRASH_HANDLER=OFF -DX11=OFF -DUSE_JEMALLOC=OFF -DI3=OFF -DCMAKE_INSTALL_PREFIX=/usr && ninja -C build && ninja -C build install'
    fi
    local F="$R/usr/share/fonts/hyprphone"; mkdir -p "$F"
    if ! ls "$F"/MaterialSymbolsRounded*.ttf >/dev/null 2>&1; then
        curl -sSL -o "$F/MaterialSymbolsRounded.ttf" \
            "https://raw.githubusercontent.com/google/material-design-icons/master/variablefont/MaterialSymbolsRounded%5BFILL,GRAD,opsz,wght%5D.ttf"
    fi
    if ! ls "$F"/GoogleSansFlex*.ttf >/dev/null 2>&1; then
        local tmp; tmp="$(mktemp -d)"
        git clone -q --depth 1 https://github.com/end-4/google-sans-flex.git "$tmp/gsf"
        find "$tmp/gsf" -iname '*.ttf' -exec cp {} "$F/" \;
        rm -rf "$tmp"
    fi
    chroot "$R" fc-cache -f >/dev/null
    chroot "$R" bash -c 'id phone >/dev/null 2>&1 || useradd -m -u 1000 -s /bin/bash phone'
    mkdir -p "$R/run/user/1000" "$R/home/phone/.config/sway" "$R/home/phone/Pictures/Wallpapers"
    cat > "$R/home/phone/.config/sway/config" <<EOF
output HEADLESS-1 mode 1440x3168 scale 3 position 0 0
default_border none
gaps inner 3
gaps outer 4
# Emulates the Hyprland rules in config/hypr/nandoroid/nandoroid.lua (float + centre below the bar)
for_window [title="^(Settings|System Monitor|Welcome to NAnDoroid)$"] floating enable, move absolute position 0 $BAR
EOF
    for i in 1 2 3 4; do cp "$REPO/config/shell/assets/wallpapers/default_wallpaper.png" "$R/home/phone/Pictures/Wallpapers/sample_$i.png"; done
    chroot "$R" chown -R phone:phone /home/phone /run/user/1000
    chmod 700 "$R/run/user/1000"
    echo "render root ready: $R"
}

deploy() {
    local cfg="$R/home/phone/.config"
    rm -rf "$cfg/quickshell/nandoroid"; mkdir -p "$cfg/quickshell" "$cfg/nandoroid"
    cp -r "$REPO/config/shell" "$cfg/quickshell/nandoroid"
    jq --arg l "${UI_LANG:-auto}" '.language.ui = $l' "$REPO/config/nandoroid/config.json" > "$cfg/nandoroid/config.json"
    # Preview-only IPC to jump straight to a Settings / System Monitor page and to look at the texts.
    python3 - "$cfg/quickshell/nandoroid" <<'PY'
import sys
def patch(name, old, new):
    p = f"{sys.argv[1]}/{name}"; s = open(p).read()
    assert old in s, name
    open(p, "w").write(s.replace(old, new, 1))
patch("core/GlobalStates.qml", "    property string dashboardTab", "    property var previewTexts: []\n    property real previewScroll: 0\n    property string previewSearch: \"\"\n    property string dashboardTab")
patch("widgets/StyledText.qml", "    id: root\n", "    id: root\n    Component.onCompleted: GlobalStates.previewTexts.push(root)\n")
patch("widgets/phone/SettingPage.qml", "    id: root\n", "    id: root\n    Connections { target: GlobalStates; enabled: root.enabled; function onPreviewScrollChanged() { root.contentY = Math.min(GlobalStates.previewScroll, Math.max(0, root.contentHeight - root.height)) } }\n")
patch("panels/Settings/Settings.qml", "                        id: search\n", "                        id: search\n                        Connections { target: GlobalStates; function onPreviewSearchChanged() { search.text = GlobalStates.previewSearch } }\n")
p = f"{sys.argv[1]}/shell.qml"; s = open(p).read()
anchor = '    IpcHandler {\n        target: "settings"'
s = s.replace(anchor, '''    IpcHandler {
        target: "hpdebug"
        function settingsPage(id: string, down: int): void { GlobalStates.previewScroll = 0; SearchRegistry.pendingJump = { pageIndex: SettingsPages.indexOf(id), query: "" }; Qt.callLater(() => GlobalStates.previewScroll = down) }
        function settingsFind(id: string, name: string): void { SearchRegistry.pendingJump = { pageIndex: SettingsPages.indexOf(id), query: name } }
        function settingsSearch(text: string): void { GlobalStates.previewSearch = text }
        function monitorPage(i: int): void { GlobalStates.systemMonitorIndex = i }
        function aboutView(v: string): void { GlobalStates.settingsAboutView = v }
        function state(name: string, value: string): void { GlobalStates[name] = JSON.parse(value) }
        function dialog(title: string, text: string): void { DialogService.requestConfirmation({ titleText: title, messageText: text }, () => {}, () => {}) }
        function search(query: string): void { LauncherSearch.query = query }
        function alarm(time: string, label: string): void { AlarmService.addAlarm({ time: time, label: label, days: [0, 1, 2, 3, 4], enabled: true }) }
        function ring(): void { AlarmService.ring(AlarmService.alarms[0]) }
        function found(query: string): string { return SearchRegistry.getResultsRanked(query).slice(0, 5).map(r => JSON.stringify(r)).join("\n") }
        // one line for each text that shows: what is wrong with it (cut, wide, out), tab, the text
        function texts(): string {
            const out = [];
            for (const t of GlobalStates.previewTexts) {
                try {
                    const w = t.visible && t.text !== "" ? t.Window.window : null;
                    if (!w || !w.visible) continue;
                    const at = t.mapToItem(null, 0, 0), wide = t.width > 0 && t.contentWidth > t.width + 1;
                    const shift = t.horizontalAlignment === Text.AlignHCenter ? (t.width - t.contentWidth) / 2 : 0;
                    out.push([t.truncated ? "cut" : "", wide ? "wide" : "", at.x + shift < -1 || at.x + shift + t.contentWidth > w.width + 1 ? "out" : ""]
                        .filter(x => x).join(",") + "\\t" + String(t.text).replace(/\\n/g, " "));
                } catch (e) {} // gone
            }
            return out.join("\\n");
        }
    }

''' + anchor, 1)
open(p, 'w').write(s)
PY
    chroot "$R" chown -R phone:phone /home/phone
    [ -n "$FAKE_PATH" ] || return 0
    local state="$R/run/user/1000/fake-phone"
    rm -rf "$R/opt/fake-phone" "$state"; cp -r "$REPO/tests/fake-phone" "$R/opt/fake-phone"
    mkdir -p "$state/leds/led:torch_0" "$R/home/phone/.local/bin"
    touch "$state"/{running,wifi,wifi-up,wwan,modem,gsm,gsm-up,ap}
    echo 0 > "$state/leds/led:torch_0/brightness"; echo 500 > "$state/leds/led:torch_0/max_brightness"
    # going dark leaves the level file, as touch/src/screen.rs does
    printf '#!/bin/sh\n[ "$1" != off ] || echo "panel 800" >"$XDG_RUNTIME_DIR/hyprphone-screen.level"\necho "on, touch free, power key ok"\n' > "$R/home/phone/.local/bin/hyprphone-screen"
    chmod +x "$R/home/phone/.local/bin/hyprphone-screen"
    chroot "$R" chown -R phone:phone /run/user/1000/fake-phone /home/phone/.local
}

start() {
    mounts
    deploy
    # a session bus, for notifications (notify-send) and players (fake-phone/player.py)
    in_root bash -c 'pgrep -x dbus-daemon >/dev/null || { rm -f /run/user/1000/bus; dbus-daemon --session --address=$DBUS_SESSION_BUS_ADDRESS --fork --nopidfile; }' || true
    in_root bash -c 'pkill -x quickshell; pkill -x sway; sleep 1; cd ~
        WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 nohup sway > /tmp/sway.log 2>&1 &
        sleep 4; nohup quickshell -c nandoroid > /tmp/qs.log 2>&1 & sleep 12' || true
    grep -E "ERROR|caused by" "$R/tmp/qs.log" | grep -v "HyprlandData\|CustomIcon\|pipewire" | head || true
}

ipc() { in_root quickshell -c nandoroid ipc call "$@" >/dev/null 2>&1 || true; }

shot() {
    local name="$1"; shift
    mkdir -p "$OUT" "$R/tmp/shots"; chmod 777 "$R/tmp/shots"
    for sc in "$@"; do
        case "$sc" in
            home) ;;
            settings) ipc settings open_direct ;;
            settings-*) ipc settings open_direct; local at="${sc#settings-}"; ipc hpdebug settingsPage "${at%@*}" "$( [ "$at" = "${at#*@}" ] && echo 0 || echo "${at#*@}")" ;;
            monitor[0-9]) ipc systemmonitor open_direct; ipc hpdebug monitorPage "${sc#monitor}" ;;
            about-*) ipc settings open_direct; ipc hpdebug settingsPage about 0; sleep 1; ipc hpdebug aboutView "${sc#about-}" ;;
            wallpaper) ipc wallpaper toggle ;;
            *) ipc "$sc" open ;;
        esac
        sleep "${WAIT:-3}"
        in_root grim -o HEADLESS-1 "/tmp/shots/${name}_$sc.png"
        cp "$R/tmp/shots/${name}_$sc.png" "$OUT/"
        case "$sc" in
            home) ;;
            settings* | page-* | about-*) ipc settings close ;;
            monitor*) ipc systemmonitor close ;;
            wallpaper) ipc wallpaper toggle ;;
            *) ipc "$sc" close ;;
        esac
        sleep 1
    done
    echo "shots in $OUT"
}

case "${1:-}" in
    setup) setup ;;
    start) start ;;
    mounts | deploy) "$1" ;; # for tests/motion
    shot) shift; shot "$@" ;;
    ipc) shift; ipc "$@" ;;
    texts) in_root quickshell -c nandoroid ipc call hpdebug texts | grep -P '^\S' ;;
    run) shift; in_root "$@" ;;
    *) sed -n '2,25p' "$0"; exit 1 ;;
esac
