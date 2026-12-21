#!/usr/bin/env bash
# Static self-check for hyprphone (no phone hardware needed).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0
check() { if "$@"; then echo "ok:   $*"; else echo "FAIL: $*"; fail=1; fi; }

bash -n "$REPO/install.sh"
sh -n "$REPO/scripts/hyprphone-keyboard.sh"
echo "ok:   shell syntax"

python3 - "$REPO/config/nandoroid/config.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["statusBar"]["leftModules"] == ["statusIconsGroup"]
assert d["statusBar"]["rightModules"] == ["battery"]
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
    config/hypr/nandoroid/nandoroid.lua \
    touch/Cargo.toml; do
    [ -f "$REPO/$f" ] || { echo "FAIL: missing $f"; fail=1; }
done
echo "ok:   required files"

grep -q 'PhoneConfig' "$REPO/config/shell/core/Appearance.qml"
grep -q 'PhoneConfig.launcherColumns' "$REPO/config/shell/panels/Launcher/LauncherContent.qml"
grep -q 'EdgeGestures' "$REPO/config/shell/shell.qml"
grep -q 'singleton PhoneConfig' "$REPO/config/shell/core/qmldir"
echo "ok:   phone patches wired"

# Phone window layouts: full-screen single-pane windows instead of desktop sidebars.
grep -q 'PhoneNavList 1.0 PhoneNavList.qml' "$REPO/config/shell/widgets/qmldir"
grep -q 'PhoneNavList {' "$REPO/config/shell/panels/Settings/Settings.qml"
grep -q 'phonePageOpen' "$REPO/config/shell/panels/Settings/Settings.qml"
grep -q 'phoneTabs' "$REPO/config/shell/panels/SystemMonitor/SystemMonitorPanel.qml"
grep -q 'phoneLayout' "$REPO/config/shell/panels/Dashboard/DashboardContent.qml"
grep -q 'phoneLayout' "$REPO/config/shell/panels/Dashboard/DashCalendar.qml"
grep -q 'phoneFit' "$REPO/config/shell/panels/Session/SessionContent.qml"
grep -q 'btnSize' "$REPO/config/shell/panels/QuickActions/QuickActionsContent.qml"
grep -q 'phoneLayout' "$REPO/config/shell/panels/WallpaperSelector/WallpaperSelectorContent.qml"
grep -q 'cameraGap' "$REPO/config/shell/panels/StatusBar/WorkspaceIndicator.qml"
grep -q 'cameraCutoutWidth' "$REPO/config/shell/core/PhoneConfig.qml"
echo "ok:   phone window layouts wired"

# Hyprland 0.55+ removed these; keep them from creeping back in.
! grep -rq 'workspace_swipe' "$REPO/config/hypr"
! grep -rq 'vfr' "$REPO/config/hypr"
grep -q 'bottom: edge !== "bottom"' "$REPO/config/shell/panels/Gestures/EdgeStrip.qml"
echo "ok:   no removed Hyprland options"

# Syntax-parse QML files whose imports are not needed (qmlformat ignores imports).
# qmllint exits 255 on unresolved Quickshell imports, so use qmlformat.
if command -v qmlformat >/dev/null 2>&1; then
    for f in panels/Gestures/EdgeStrip.qml panels/Gestures/EdgeGestures.qml \
             panels/Launcher/Launcher.qml panels/Launcher/LauncherContent.qml \
             panels/QuickSettings/QuickSettingsPanel.qml \
             panels/NotificationCenter/NotificationCenterPanel.qml shell.qml \
             widgets/PhoneNavList.qml panels/Settings/Settings.qml \
             panels/SystemMonitor/SystemMonitorPanel.qml \
             panels/SystemMonitor/pages/OverviewPage.qml panels/SystemMonitor/pages/ProcessesPage.qml \
             panels/Dashboard/DashboardContent.qml panels/Dashboard/DashCalendar.qml \
             panels/Session/SessionContent.qml panels/QuickActions/QuickActionsContent.qml \
             panels/Overview/Overview.qml panels/WallpaperSelector/WallpaperSelectorContent.qml \
             panels/WallpaperSelector/WallSelHeader.qml panels/WallpaperSelector/WallSelGridIsland.qml \
             panels/Settings/pages/Audio/AudioSettings.qml panels/Settings/pages/Audio/SysSounds.qml \
             panels/Settings/pages/System/SysDateTime.qml panels/Settings/pages/System/SysScreenshot.qml \
             panels/StatusBar/StatusBar.qml panels/StatusBar/DynamicIsland.qml panels/StatusBar/WorkspaceIndicator.qml \
             panels/Launcher/AppIcon.qml; do
        qmlformat "$REPO/config/shell/$f" >/dev/null
    done
    # qmlformat chokes on pragma Singleton/ComponentBehavior; strip pragmas to parse.
    TMPQ="$(mktemp --suffix=.qml)"
    grep -v '^pragma ' "$REPO/config/shell/core/PhoneConfig.qml" > "$TMPQ"
    qmlformat "$TMPQ" >/dev/null
    rm -f "$TMPQ"
    echo "ok:   qml parse (qmlformat)"
fi

# Dry-run must not create anything under HOME
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
HOME="$TMP" "$REPO/install.sh" --dry-run --yes --no-packages --no-autologin >/dev/null
if [ -n "$(find "$TMP" -mindepth 1 -print -quit)" ]; then
    echo "FAIL: dry-run wrote files"; fail=1
else
    echo "ok:   dry-run leaves HOME untouched"
fi

# Real (file-only) install + uninstall in a throwaway HOME
HOME="$TMP" "$REPO/install.sh" --yes --no-packages --no-autologin --scale 2.25 >/dev/null
[ -x "$TMP/.local/bin/hyprphone-keyboard" ]
[ -f "$TMP/.config/quickshell/nandoroid/core/PhoneConfig.qml" ]
grep -q 'scale = "2.25"' "$TMP/.config/hypr/nandoroid/phone.lua"
grep -q '# >>> hyprphone >>>' "$TMP/.bash_profile"
echo "ok:   fake-HOME install"
HOME="$TMP" "$REPO/install.sh" --uninstall --no-autologin >/dev/null
[ ! -e "$TMP/.config/quickshell/nandoroid" ]
[ ! -e "$TMP/.config/hypr/nandoroid" ]
! grep -q 'hyprphone' "$TMP/.bash_profile"
echo "ok:   fake-HOME uninstall"

exit "$fail"
