#!/usr/bin/env bash
# Static self-check for hyprphone (no phone hardware needed).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0
# FORCE=--force-arch runs the install steps on a non-Arch machine (CI, the render chroot)
FORCE="${FORCE:-}"
check() { if "$@"; then echo "ok:   $*"; else echo "FAIL: $*"; fail=1; fi; }

bash -n "$REPO/install.sh"
sh -n "$REPO/scripts/hyprphone-keyboard.sh"
sh -n "$REPO/scripts/hyprphone-plugin.sh"
bash -n "$REPO/scripts/hyprphone-tools.sh"
bash -n "$REPO/update.sh"
echo "ok:   shell syntax"

python3 - "$REPO/config/nandoroid/config.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["statusBar"]["leftModules"] == ["clock"]
assert d["statusBar"]["rightModules"] == ["statusIconsGroup", "battery"]
assert d["statusBar"]["height"] == 48
assert d["dock"]["enable"] is True and d["dock"]["showOnlyInDesktop"] is True
assert d["system"]["onboardingCompleted"] is True
PY
echo "ok:   phone preset JSON"

for f in \
    config/shell/core/PhoneConfig.qml \
    config/shell/panels/Gestures/EdgeStrip.qml \
    config/shell/panels/Gestures/EdgeGestures.qml \
    config/hypr/hyprland.lua \
    config/hypr/nandoroid/phone.lua \
    config/hypr/nandoroid/gestures.lua \
    config/hypr/nandoroid/desktops.lua \
    config/shell/services/TouchStream.qml \
    config/shell/services/NavGesture.qml \
    config/shell/services/BackNavigation.qml \
    config/shell/panels/Recents/Recents.qml \
    config/shell/panels/Gestures/BackArrow.qml \
    touch/data/back.json \
    config/hypr/nandoroid/nandoroid.lua \
    touch/Cargo.toml \
    touch/src/bin/hyprphone_kbd.rs \
    touch/src/bin/hyprphone_rescue.rs \
    touch/src/bin/hyprphone_screen.rs \
    config/systemd/hyprphone-screen.service \
    config/systemd/hyprphone-kbd.service \
    config/pipewire/hyprphone-levels.conf \
    config/pipewire/hyprphone-roles.conf \
    config/systemd/hyprphone-levels.service \
    config/shell/services/OnScreenKeyboard.qml; do
    [ -f "$REPO/$f" ] || { echo "FAIL: missing $f"; fail=1; }
done
echo "ok:   required files"

grep -q 'PhoneConfig' "$REPO/config/shell/core/Appearance.qml"
grep -q 'PhoneConfig.launcherColumns' "$REPO/config/shell/panels/Launcher/LauncherContent.qml"
grep -q 'EdgeGestures' "$REPO/config/shell/shell.qml"
grep -q 'singleton PhoneConfig' "$REPO/config/shell/core/qmldir"
echo "ok:   phone patches wired"

# Quick settings: the device script against stand-ins, and the tile list rules
sh "$REPO/tests/ctl.sh" || fail=1
sh "$REPO/tests/settings_pages.sh" || fail=1
sh "$REPO/tests/shell_version.sh" || fail=1
sh "$REPO/tests/app_info.sh" || fail=1
sh "$REPO/tests/share.sh" || fail=1
sh "$REPO/tests/night_light.sh" || fail=1
sh "$REPO/tests/volume_key.sh" || fail=1
if command -v node >/dev/null 2>&1; then node "$REPO/tests/quick_toggles.js" && node "$REPO/tests/launcher_search.js" && node "$REPO/tests/settings_index.js" && node "$REPO/tests/night.js" && node "$REPO/tests/auto_brightness.js" && node "$REPO/tests/widget_grid.js" && node "$REPO/tests/tasks.js" && node "$REPO/tests/time_words.js" && node "$REPO/tests/mobile_network.js" && node "$REPO/tests/call_sound.js" && node "$REPO/tests/i18n.js" || fail=1; fi
python3 "$REPO/tests/i18n.py" || fail=1
python3 "$REPO/tests/animations.py" || fail=1
# systemctl suspend makes NetworkManager drop Wi-Fi, DPMS hung this panel
! grep -vE '^ *#' "$REPO/config/shell/scripts/hyprphone-ctl.sh" | grep -qiE 'systemctl|dpms'

# Phone window layouts: full-screen single-pane windows instead of desktop sidebars.
grep -q 'Keys.onEscapePressed: root.back()' "$REPO/config/shell/panels/Settings/Settings.qml"
grep -q 'phoneTabs' "$REPO/config/shell/panels/SystemMonitor/SystemMonitorPanel.qml"
grep -q 'TopSheet {' "$REPO/config/shell/panels/Dashboard/DashboardPanel.qml"
grep -q 'TopSheet {' "$REPO/config/shell/panels/WallpaperSelector/WallpaperSelector.qml"
grep -q 'PhoneControls.reason' "$REPO/config/shell/panels/Session/SessionContent.qml"
# desktop panels that are gone: a leftover use would only show as an error when it is reached
! grep -rqE 'PomodoroService|TranslationService|quickActionsOpen|spotlightOpen|isSpotlight|WallSelSidebar' \
    "$REPO/config/shell" --include=*.qml --include=qmldir
grep -q 'cameraGap' "$REPO/config/shell/panels/StatusBar/WorkspaceIndicator.qml"
grep -q 'cameraCutoutWidth' "$REPO/config/shell/core/PhoneConfig.qml"
grep -q 'workspaceDotSize' "$REPO/config/shell/core/PhoneConfig.qml"
grep -q 'singleton MobileNetwork' "$REPO/config/shell/services/qmldir"
grep -q 'MobileNetwork.materialSymbol' "$REPO/config/shell/panels/StatusBar/StatusBarContent.qml"
echo "ok:   phone window layouts wired"

# Keyboard and rescue picker run outside Quickshell (touch/), started by Hyprland.
grep -q 'hyprphone-kbd.service' "$REPO/scripts/hyprphone-keyboard.sh"
grep -q 'SUPER + Escape' "$REPO/config/hypr/nandoroid/nandoroid.lua"
grep -q 'TS_RESCUE' "$REPO/config/hypr/nandoroid/nandoroid.lua"
grep -q 'hyprphone-touch.service' "$REPO/config/hypr/nandoroid/nandoroid.lua"
grep -q 'TS_RESCUE=' "$REPO/config/systemd/hyprphone-touch.service"
grep -q 'usermod -aG input' "$REPO/install.sh"
# --no-packages (how Eidolon runs it) must still build the keyboard and gestures
! sed -n '/^# 5b/,/^# 6\./p' "$REPO/install.sh" | grep -q 'NO_PACKAGES'
grep -q 'install -Dm755 "$REPO_DIR/touch/target/release/hyprphone-kbd"' "$REPO/install.sh"
grep -q 'boundsBehavior: PhoneConfig.enabled' "$REPO/config/shell/panels/Launcher/LauncherContent.qml"
! grep -q 'hyprphone-ime' "$REPO/config/hypr/nandoroid/nandoroid.lua"
grep -q 'hyprphone-kbd' "$REPO/scripts/hyprphone-keyboard.sh"
grep -q 'singleton OnScreenKeyboard' "$REPO/config/shell/services/qmldir"
grep -q 'OnScreenKeyboard.show()' "$REPO/config/shell/panels/Launcher/LauncherSearchField.qml"
grep -q 'OnScreenKeyboard.touchedRecently' "$REPO/config/shell/services/GlobalFocusGrab.qml"
grep -q 'hyprphone-rescue' "$REPO/install.sh"
grep -q 'release = true' "$REPO/config/hypr/nandoroid/nandoroid.lua"
grep -q 'hyprphone-touch.sock' "$REPO/touch/src/stream.rs"
grep -q 'hyprphone-touch.sock' "$REPO/config/shell/services/TouchStream.qml"
sh -n "$REPO/scripts/hyprphone-kbd-report.sh"
sh -n "$REPO/scripts/hyprphone-osk.sh"
grep -q 'Conflicts=hyprphone-kbd.service' "$REPO/config/systemd/hyprphone-osk@.service"
grep -q 'Conflicts=hyprphone-osk@squeekboard.service hyprphone-osk@stevia.service' "$REPO/config/systemd/hyprphone-kbd.service"
grep -q '"й ц у к е н г ш щ з х"' "$REPO/config/squeekboard/keyboards/terminal/ru.yaml"
grep -q 'keyboard .. " start"' "$REPO/config/hypr/nandoroid/nandoroid.lua"
grep -q 'enable-wayland-ime' "$REPO/install.sh"
grep -q 'IME_RETRY' "$REPO/touch/src/bin/hyprphone_kbd.rs"
# nothing else would load it, and alarms would not wake the phone
grep -q 'singleton Wakeups' "$REPO/config/shell/services/qmldir"
grep -q '_wakeups: Wakeups' "$REPO/config/shell/shell.qml"
grep -q 'singleton DrawerPull' "$REPO/config/shell/services/qmldir"
grep -q 'DrawerPull.active' "$REPO/config/shell/panels/Launcher/Launcher.qml"
# the shell retries while touch-shell is not there yet (it starts after the shell at login)
grep -q 'running: !sock.connected' "$REPO/config/shell/services/TouchStream.qml"
grep -q 'DrawerPull.startY' "$REPO/config/shell/panels/Launcher/Launcher.qml"
grep -q -- '--replay' "$REPO/touch/src/main.rs"
grep -q 'hyprphone-power' "$REPO/install.sh"
grep -q 'hyprphone-screen.service' "$REPO/config/hypr/nandoroid/nandoroid.lua"
grep -q 'install -Dm755 "$REPO_DIR/touch/target/release/hyprphone-screen"' "$REPO/install.sh"
# the panel does not come back from DPMS off (see hyprphone_screen.rs): nothing here may use it
! grep -rqE 'dpms|dsp\.dpms' "$REPO/config/hypr" "$REPO/scripts"
echo "ok:   keyboard, rescue picker and power-button hold wired"

# Gestures have one owner: every word touch-shell says is heard by the shell, and nothing
# else in the Hyprland config answers a touch.
for s in TouchStream NavGesture BackNavigation; do grep -q "singleton $s " "$REPO/config/shell/services/qmldir"; done
for w in nav recents panels back pull release cancel hello; do
    grep -q "\"$w\|($w\|\"$w " "$REPO/touch/src/engine.rs" "$REPO/touch/src/stream.rs" || { echo "FAIL: touch-shell never says $w"; fail=1; }
    grep -qE "\"$w\"" "$REPO"/config/shell/services/{TouchStream,NavGesture,BackNavigation,DrawerPull}.qml || { echo "FAIL: the shell does not hear $w"; fail=1; }
done
! grep -rqE 'hyprgrass\.(bind|gesture)\(' "$REPO/config/hypr"
grep -q 'require("nandoroid/desktops")' "$REPO/config/hypr/nandoroid/gestures.lua"
# an app picked in Recents: the shell's word to Hyprland is one that desktops.lua knows
grep -q 'package.loaded\["nandoroid/desktops"\]' "$REPO/config/shell/services/Tasks.qml"
grep -q 'function M.expect(names, beside)' "$REPO/config/hypr/nandoroid/desktops.lua"
grep -q 'ipc call recents toggle' "$REPO/config/systemd/hyprphone-touch.service"
grep -q 'target: "recents"' "$REPO/config/shell/shell.qml"
grep -q 'property string newApps: "desktop"' "$REPO/config/shell/core/Config.qml"
grep -q '60-hyprphone-uinput.rules' "$REPO/install.sh"
jq -e '.apps | length > 0' "$REPO/touch/data/back.json" >/dev/null
echo "ok:   navigation wired"

# Where new windows go
for lua in lua5.4 lua luajit; do
    command -v "$lua" >/dev/null 2>&1 || continue
    check "$lua" "$REPO/tests/lua/desktops_test.lua" && break
done

# Updater and dependency check
[ -x "$REPO/update.sh" ] && bash -n "$REPO/update.sh"
grep -q 'TupaMem/hyprphone' "$REPO/update.sh"
grep -q 'install_state.json' "$REPO/install.sh"
sh -n "$REPO/scripts/hyprphone-power.sh"
bash -n "$REPO/config/shell/scripts/install_deps.sh"
jq -e '.phone | length > 0' "$REPO/config/shell/data/dependencies.json" >/dev/null
grep -q '"phone"' "$REPO/config/shell/services/SysCheckService.qml"
echo "ok:   updater, dependency check"

# Separate sound levels: the names that the three sides have to agree on
sh -n "$REPO/config/shell/scripts/volume-key.sh"
for n in media notification alarm; do
    grep -q "node.name = \"hyprphone.$n\"" "$REPO/config/pipewire/hyprphone-levels.conf"
    grep -q "node(\"hyprphone.$n\")" "$REPO/config/shell/services/SoundLevels.qml"
done
[ "$(grep -c 'target.object = "eidolon-phone"' "$REPO/config/pipewire/hyprphone-levels.conf")" = 3 ]
grep -q 'hyprphone-volume-keys' "$REPO/config/shell/scripts/volume-key.sh"
grep -q 'hyprphone-volume-keys' "$REPO/config/shell/services/SoundLevels.qml"
grep -q 'volume-key.sh' "$REPO/config/hypr/nandoroid/nandoroid.lua"
# the alarm must not share the media's level
grep -q 'SoundLevels.routed("alarm"' "$REPO/config/shell/services/AlarmService.qml"
grep -q 'SoundLevels.routed("alarm"' "$REPO/config/shell/services/TimerService.qml"
echo "ok:   sound levels wired"

# Screenshots: power + volume down goes hyprphone-screen -> hyprphone-power -> the shell,
# and the volume key asks before it does anything
grep -q 'power_script("screenshot")' "$REPO/touch/src/bin/hyprphone_screen.rs"
grep -q 'ipc call screenshots take' "$REPO/scripts/hyprphone-power.sh"
grep -q 'function take()' "$REPO/config/shell/shell.qml"
grep -q 'hyprphone-screen" volume-down' "$REPO/config/shell/scripts/volume-key.sh"
grep -q '"volume-down"' "$REPO/touch/src/bin/hyprphone_screen.rs"
grep -q 'singleton Share' "$REPO/config/shell/services/qmldir"
echo "ok:   screenshots wired"

# Widgets: every one that services/HomeWidgets.qml names has its look and its settings, and a
# widget in the hand does not pull the drawer
sed -n 's/.*key: "\([^"]*\)".*source: "\([^"]*\)".*/\1 \2/p' "$REPO/config/shell/services/HomeWidgets.qml" | while read -r key source; do
    [ -f "$REPO/config/shell/widgets/$source" ] || { echo "FAIL: no $source"; exit 1; }
    grep -q "property JsonObject $key:" "$REPO/config/shell/core/Config.qml" || { echo "FAIL: no settings for $key"; exit 1; }
done || fail=1
grep -q 'GlobalStates.widgetsEditing' "$REPO/config/shell/services/DrawerPull.qml"
grep -q 'name: "widgets", open: GlobalStates.widgetsEditing' "$REPO/config/shell/services/BackNavigation.qml"
echo "ok:   widgets wired"

# Hyprland 0.55+ removed these; keep them from creeping back in.
! grep -rq 'workspace_swipe' "$REPO/config/hypr"
! grep -rq 'vfr' "$REPO/config/hypr"
echo "ok:   no removed Hyprland options"

find "$REPO/config/shell" -name '*.qml' -print0 | xargs -0 python3 "$REPO/tests/braces.py"
echo "ok:   qml brackets"

# Syntax-parse QML files whose imports are not needed (qmlformat ignores imports).
# qmllint exits 255 on unresolved Quickshell imports, so use qmlformat.
if command -v qmlformat >/dev/null 2>&1; then
    for f in panels/Gestures/EdgeStrip.qml panels/Gestures/EdgeGestures.qml panels/Gestures/BackArrow.qml \
             panels/Recents/Recents.qml panels/Recents/RecentsCard.qml panels/Recents/WindowPicture.qml panels/Recents/Throw.qml \
             panels/Launcher/Launcher.qml panels/Launcher/LauncherContent.qml \
             panels/QuickSettings/QuickSettingsPanel.qml \
             shell.qml \
             panels/Settings/Settings.qml \
             panels/SystemMonitor/SystemMonitorPanel.qml \
             panels/SystemMonitor/pages/OverviewPage.qml panels/SystemMonitor/pages/ProcessesPage.qml \
             panels/Dashboard/DashboardContent.qml panels/Dashboard/DashDayList.qml panels/Dashboard/DashScheduleTimeline.qml panels/Dashboard/DashScheduleEventEditor.qml panels/Dashboard/AlarmView.qml panels/Dashboard/TimerView.qml widgets/DialogCard.qml panels/Dialog/DialogPanel.qml \
             panels/Session/SessionContent.qml panels/QuickActions/QuickActionsContent.qml \
             panels/Overview/Overview.qml panels/WallpaperSelector/WallpaperSelectorContent.qml \
             panels/WallpaperSelector/WallSelHeader.qml panels/WallpaperSelector/WallSelGridIsland.qml \
             panels/Settings/pages/Audio/AudioSettings.qml panels/Settings/pages/Audio/SysSounds.qml \
             panels/Settings/pages/System/SysDateTime.qml panels/Settings/pages/System/SysScreenshot.qml \
             panels/StatusBar/StatusBar.qml panels/StatusBar/StatusBarContent.qml panels/StatusBar/DynamicIsland.qml panels/StatusBar/WorkspaceIndicator.qml \
             panels/Launcher/AppIcon.qml panels/Launcher/LauncherSearchField.qml \
             widgets/RippleButton.qml panels/Session/SessionPanel.qml \
             panels/Settings/pages/About/AboutMainView.qml panels/Settings/pages/About/AboutDependency.qml \
             panels/Settings/pages/About/AboutUpdate.qml panels/Settings/pages/About/AboutCredits.qml \
             panels/Settings/pages/About/AboutSettings.qml panels/Settings/pages/Android/AndroidSettings.qml \
             widgets/phone/FoldRow.qml widgets/phone/LinesCard.qml widgets/phone/PillButton.qml $(cd "$REPO/config/shell" && ls panels/QuickSettings/phone/*.qml) \
             panels/Screenshots/ScreenshotGallery.qml panels/Screenshots/ScreenshotViewer.qml panels/Share/ShareSheet.qml widgets/ScreenshotOverlay.qml \
             panels/Background/DesktopWidgets.qml panels/Background/HomeWidget.qml panels/Background/WidgetEditor.qml panels/Background/WidgetGallery.qml widgets/DesktopContextMenu.qml \
             panels/OSD/OSD.qml panels/OSD/OsdCard.qml panels/OSD/OsdValueIndicator.qml widgets/phone/LevelSlider.qml panels/Lock/LockSurface.qml \
             $(cd "$REPO/config/shell" && ls panels/OSD/indicators/*.qml); do
        qmlformat "$REPO/config/shell/$f" >/dev/null
    done
    # qmlformat chokes on pragma Singleton/ComponentBehavior; strip pragmas to parse.
    TMPQ="$(mktemp --suffix=.qml)"
    for f in core/PhoneConfig.qml services/OnScreenKeyboard.qml services/GlobalFocusGrab.qml services/MobileNetwork.qml services/SystemData.qml services/LauncherSearch.qml services/SysCheckService.qml services/Brightness.qml services/DrawerPull.qml services/Wakeups.qml services/SoundLevels.qml services/Osd.qml services/Audio.qml services/AlarmService.qml services/TimerService.qml services/ReminderService.qml services/PhoneControls.qml services/QuickToggles.qml services/AutoRotate.qml services/Screenshot.qml services/Share.qml core/Appearance.qml services/TouchStream.qml services/NavGesture.qml services/BackNavigation.qml services/VersionService.qml services/EidolonAndroid.qml services/HomeWidgets.qml; do
        grep -v '^pragma ' "$REPO/config/shell/$f" > "$TMPQ"
        qmlformat "$TMPQ" >/dev/null
    done
    rm -f "$TMPQ"
    echo "ok:   qml parse (qmlformat)"
fi

# Rust unit tests: gestures (rescue hold included), key layouts, .desktop parsing
if command -v cargo >/dev/null 2>&1; then
    cargo test --quiet --manifest-path "$REPO/touch/Cargo.toml" >/dev/null 2>&1 || { echo "FAIL: cargo test"; fail=1; }
    echo "ok:   cargo test (touch/)"
fi

# Dry-run must not create anything under HOME
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
HOME="$TMP" "$REPO/install.sh" --dry-run --yes --no-packages --no-build --no-autologin $FORCE >/dev/null
if [ -n "$(find "$TMP" -mindepth 1 -print -quit)" ]; then
    echo "FAIL: dry-run wrote files"; fail=1
else
    echo "ok:   dry-run leaves HOME untouched"
fi

# Real (file-only) install + uninstall in a throwaway HOME
HOME="$TMP" "$REPO/install.sh" --yes --no-packages --no-build --no-autologin --scale 2.25 $FORCE >/dev/null
[ -x "$TMP/.local/bin/hyprphone-keyboard" ]
[ -x "$TMP/.local/bin/hyprphone-power" ]
[ -x "$TMP/.local/bin/hyprphone-kbd-report" ]
[ -x "$TMP/.local/bin/hyprphone-osk" ]
[ -f "$TMP/.local/share/squeekboard/keyboards/terminal/ru.yaml" ]
[ "$(HOME="$TMP" "$TMP/.local/bin/hyprphone-keyboard" which)" = hyprphone-kbd ]
[ "$(cat "$TMP/.config/hyprphone/keyboard")" = hyprphone-kbd ]   # no Stevia here
grep -qxF "Exec=$TMP/.local/bin/hyprphone-keyboard swap" "$TMP/.local/share/applications/hyprphone-keyboard.desktop"
grep -qxF -- --enable-wayland-ime "$TMP/.config/electron-flags.conf"
[ -x "$TMP/.local/bin/hyprphone-update" ]
jq -e '.install_dir != "" and .channel == "canary"' "$TMP/.config/nandoroid/install_state.json" >/dev/null
[ -f "$TMP/.config/quickshell/nandoroid/core/PhoneConfig.qml" ]
grep -q 'scale = "2.25"' "$TMP/.config/hypr/nandoroid/phone.lua"
grep -q '# >>> hyprphone >>>' "$TMP/.bash_profile"
[ -f "$TMP/.config/hyprphone/levels.conf" ]
[ -f "$TMP/.config/systemd/user/pipewire.service.wants/hyprphone-levels.service" ]
echo "ok:   fake-HOME install"
HOME="$TMP" "$REPO/install.sh" --uninstall --no-autologin >/dev/null
[ ! -e "$TMP/.config/quickshell/nandoroid" ]
[ ! -e "$TMP/.config/hypr/nandoroid" ]
! grep -q 'hyprphone' "$TMP/.bash_profile"
[ -z "$(find "$TMP/.config/systemd" "$TMP/.config/pipewire" -name '*hyprphone*' 2>/dev/null)" ]
[ ! -e "$TMP/.local/share/applications/hyprphone-keyboard.desktop" ]
echo "ok:   fake-HOME uninstall"

# Which keyboard an install takes, and what happens when Stevia does not run. Stand-ins for
# systemd, D-Bus, pacman and Stevia itself: HYPRLAND is there while its file is, and Stevia
# ends at once while $K/broken is there.
K="$TMP/kbd"; KH="$TMP/kbdhome"; KR="$K/run"; mkdir -p "$K/bin" "$KH" "$KR"
kfake() { cat > "$K/bin/$1"; chmod 755 "$K/bin/$1"; }
kfake systemctl <<'SH'
#!/bin/sh
echo "$*" >> "$K/systemctl"
SH
kfake pgrep <<'SH'
#!/bin/sh
[ "$2" = Hyprland ] && [ -e "$K/hyprland" ]
SH
kfake busctl <<'SH'
#!/bin/sh
case "$*" in *status*) [ -e "$K/up" ] ;; *get-property*) echo "b false" ;; esac
SH
kfake pacman <<'SH'
#!/bin/sh
cat "$K/stevia-version" 2>/dev/null
SH
kfake vercmp <<'SH'
#!/bin/sh
[ "$1" = "$2" ] && echo 0 && exit
[ "$(printf '%s\n' "$1" "$2" | sort -V | head -n 1)" = "$1" ] && echo -1 || echo 1
SH
kfake phosh-osk-stevia <<'SH'
#!/bin/sh
echo "$POS_DEBUG" > "$K/pos-debug"
[ ! -e "$K/broken" ] || exit 1
touch "$K/up"; trap 'rm -f "$K/up"; exit 0' TERM
while :; do sleep 0.1; done
SH
kfake gsettings <<'SH'
#!/bin/sh
case "$1 $3" in "get completion-mode") cat "$K/mode" 2>/dev/null || echo "['hint']" ;; "set completion-mode") echo "$4" > "$K/mode" ;; esac
SH
kfake dconf <<'SH'
#!/bin/sh
cat "$K/mode" 2>/dev/null
SH
for p in gdbus hyprctl notify-send pkill setsid; do printf '#!/bin/sh\nexit 0\n' | kfake $p; done
KENV=(env HOME="$KH" XDG_CONFIG_HOME="$KH/.config" XDG_RUNTIME_DIR="$KR" K="$K" PATH="$K/bin:$PATH")
krun() { "${KENV[@]}" "$@"; }
kbd() { krun "$KH/.local/bin/hyprphone-keyboard" "$@"; }
kinstall() { krun "$REPO/install.sh" --yes --no-packages --no-build --no-autologin --scale 3 $FORCE >/dev/null 2>&1; }
choice="$KH/.config/hyprphone/keyboard"; state="$KH/.local/state/hyprphone/install-state"
# a new install takes Stevia, not one that needs phoc
echo "stevia 0.59.0-1" > "$K/stevia-version"; kinstall; [ "$(cat "$choice")" = hyprphone-kbd ]
if kbd use stevia 2>/dev/null; then echo "FAIL: a Stevia that needs phoc was taken"; fail=1; fi
rm -f "$choice" "$state"; echo "stevia 0.60.0-1" > "$K/stevia-version"; kinstall; [ "$(cat "$choice")" = stevia ]
rm -f "$choice" "$state"; echo "eidolon-stevia 0.59.0.r35.g2160702-1" > "$K/stevia-version"; kinstall; [ "$(cat "$choice")" = stevia ]
# one from before keeps what it has: a choice, and also none
echo squeekboard > "$choice"; kinstall; [ "$(cat "$choice")" = squeekboard ]
rm -f "$choice"; kinstall; [ ! -e "$choice" ]; [ "$(kbd which)" = hyprphone-kbd ]
printf '#!/bin/sh\nexit 0\n' > "$KH/.local/bin/hyprphone-kbd"; chmod 755 "$KH/.local/bin/hyprphone-kbd"
kbd use stevia >/dev/null; [ "$(kbd which)" = stevia ]
# three ends in a row: hyprphone-kbd until Hyprland starts again or someone chooses anew
touch "$K/broken" "$K/hyprland"; : > "$K/systemctl"
for _ in 1 2; do krun "$KH/.local/bin/hyprphone-osk" stevia 2>/dev/null || true; done
[ "$(kbd which)" = stevia ]
krun "$KH/.local/bin/hyprphone-osk" stevia 2>/dev/null || true
[ "$(kbd which 2>/dev/null)" = hyprphone-kbd ]; [ "$(cat "$choice")" = stevia ]
grep -q -- '--user start --no-block hyprphone-kbd.service' "$K/systemctl"
kbd start; [ "$(kbd which)" = stevia ]
# ends with Hyprland gone do not count
rm -f "$K/hyprland"
for _ in 1 2 3; do krun "$KH/.local/bin/hyprphone-osk" stevia 2>/dev/null || true; done
[ "$(kbd which)" = stevia ]
# it runs: words in every text field unless the user set it otherwise; a stop is no failure
rm -f "$K/broken"; touch "$K/hyprland"
osk_stop() { "${KENV[@]}" "$KH/.local/bin/hyprphone-osk" stevia & p=$!; i=0; while [ $i -lt 50 ] && [ ! -e "$K/up" ]; do sleep 0.1; i=$((i + 1)); done; sleep 0.5; kill $p; wait $p; }
osk_stop; [ "$(cat "$K/pos-debug")" = force-completion ]; [ "$(cat "$K/mode")" = "['manual']" ]
[ ! -e "$KR/hyprphone-osk.stevia.ends" ]
echo "@as []" > "$K/mode"; osk_stop; [ -z "$(cat "$K/pos-debug")" ]; [ "$(cat "$K/mode")" = "@as []" ]
# a start that hangs, without its D-Bus name, is a failure too
cp "$K/bin/phosh-osk-stevia" "$K/stevia.good"
printf '#!/bin/sh\nexec sleep 30\n' | kfake phosh-osk-stevia
HYPRPHONE_OSK_WAIT=3 krun "$KH/.local/bin/hyprphone-osk" stevia 2>/dev/null || true
[ "$(wc -l < "$KR/hyprphone-osk.stevia.ends")" = 1 ]
# the app "Switch keyboard": there and back
kbd swap 2>/dev/null >&2; [ "$(cat "$choice")" = hyprphone-kbd ]
kbd swap 2>/dev/null >&2; [ "$(cat "$choice")" = stevia ]
rm -f "$K/bin/phosh-osk-stevia"; [ "$(kbd which)" = hyprphone-kbd ]
echo "ok:   Stevia in new installs, hyprphone-kbd where it does not run"

# Eidolon's way: an unpacked archive, and here also a repository that cannot be reached.
# hyprphone-update has to be there all the same and fetch the checkout when run later.
ARC="$TMP/archive"; H2="$TMP/home2"; BARE="$TMP/TupaMem/hyprphone"
mkdir -p "$ARC" "$H2" "$TMP/TupaMem"
tar -C "$REPO" --exclude=./.git --exclude=./touch/target -cf - . | tar -C "$ARC" -xf -
HOME="$H2" GIT_CEILING_DIRECTORIES="$TMP" HYPRPHONE_REPO="$TMP/nowhere" "$ARC/install.sh" --yes --no-packages --no-build --no-autologin --scale 3 $FORCE >/dev/null 2>&1
[ -x "$H2/.local/bin/hyprphone-update" ]
[ ! -e "$H2/.config/nandoroid/install_state.json" ]
[ ! -e "$H2/.local/share/hyprphone/source" ]
cp -a "$ARC" "$BARE"
git -C "$BARE" init -q -b main
git -C "$BARE" add -A
git -C "$BARE" -c user.name=t -c user.email=t@localhost -c commit.gpgsign=false commit -q -m test
# stand-ins: nothing is built, and no service or shell of this machine is touched
mkdir -p "$TMP/fake"
printf '#!/bin/sh\ncase "$1" in -Dm755) [ -e "$2" ] || exit 0 ;; esac\nexec /usr/bin/install "$@"\n' > "$TMP/fake/install"
printf '#!/bin/sh\nexit 0\n' > "$TMP/fake/cargo"; printf '#!/bin/sh\nexit 1\n' > "$TMP/fake/pgrep"
printf '#!/bin/sh\nexit 0\n' > "$TMP/fake/systemctl"; chmod 755 "$TMP"/fake/*
HOME="$H2" HYPRPHONE_REPO="$BARE" PATH="$TMP/fake:$PATH" "$H2/.local/bin/hyprphone-update" shell > "$TMP/update.log" 2>&1 || { tail -n 20 "$TMP/update.log"; false; }
[ -d "$H2/.local/share/hyprphone/source/.git" ]
jq -e --arg d "$H2/.local/share/hyprphone/source" '.install_dir == $d' "$H2/.config/nandoroid/install_state.json" >/dev/null
echo "ok:   hyprphone-update fetches a missing checkout"

# Without compilers an update borrows them from eidolon-update, only when the Rust parts
# changed, and gives them back. A PATH of links leaves this machine's own compilers out.
B="$TMP/borrow"; mkdir -p "$B"
for d in /usr/bin /bin; do for f in "$d"/*; do case "${f##*/}" in cargo|rustc|g++|eidolon-update|systemctl|pgrep|install) ;; *) ln -sf "$f" "$B/" ;; esac; done; done
cp "$TMP"/fake/{install,systemctl,pgrep} "$B/"
cat > "$B/eidolon-update" <<'SH'
#!/bin/sh
echo "$1" >> "$LOG"
case "$1" in
    tools) [ ! -e "$LOG.fail" ] || exit 1; for c in cargo g++; do printf '#!/bin/sh\necho "%s $CARGO_HOME" >> "$LOG"\n' $c > "$B/$c"; chmod 755 "$B/$c"; done ;;
    tools-off) rm -f "$B/cargo" "$B/g++" ;;
esac
SH
chmod 755 "$B/eidolon-update"
borrow() { : > "$TMP/borrow.log"; HOME="$H2" B="$B" LOG="$TMP/borrow.log" XDG_RUNTIME_DIR="$TMP" WAYLAND_DISPLAY="" HYPRPHONE_REPO="$BARE" PATH="$B" "$H2/.local/bin/hyprphone-update" all > "$TMP/update.log" 2>&1 || { tail -n 20 "$TMP/update.log"; false; }; }
for b in touch-shell hyprphone-kbd hyprphone-rescue hyprphone-screen; do printf '#!/bin/sh\n' > "$H2/.local/bin/$b"; chmod 755 "$H2/.local/bin/$b"; done
rm -f "$H2/.local/state/hyprphone/touch-built"
borrow
[ "$(grep -v -e '^g++' "$TMP/borrow.log" | cut -d' ' -f1 | uniq | head -n 3 | paste -sd,)" = tools,cargo,tools-off ]
home="$(sed -n 's/^cargo //p' "$TMP/borrow.log")"; [ -n "$home" ] && [ ! -e "$home" ]
[ ! -e "$B/cargo" ]
borrow
if grep -q cargo "$TMP/borrow.log"; then echo "FAIL: unchanged Rust parts were built again"; fail=1; fi
echo "// changed" >> "$BARE/touch/src/main.rs"
git -C "$BARE" -c user.name=t -c user.email=t@localhost -c commit.gpgsign=false commit -qam change
borrow
grep -q cargo "$TMP/borrow.log"
echo "ok:   an update borrows the compilers when it needs them"

exit "$fail"
