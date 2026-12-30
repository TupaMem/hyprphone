//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

import "core"
import "services"
import "widgets"
import "panels/StatusBar"
import "panels/Dashboard"
import "panels/NotificationCenter"
import "panels/QuickSettings"
import "panels/WallpaperSelector"
import "panels/Background"
import "panels/NotificationPopup"
import "panels/OSD"
import "panels/Alarm"
import "panels/Snackbar"
import "panels/Lock"
import "panels/Session"
import "panels/Launcher"
import "panels/SystemMonitor"
import "panels/Polkit"
import "panels/Dialog"
import "panels/RegionSelector"
import "panels/Screenshots"
import "panels/Share"
import "panels/ScreenCorners"
import "panels/Overview"
import "panels/Recents"
import "panels/Dock"
import "panels/Gestures"
import "panels/Onboarding"
import "panels/FloatingLyrics"
import "panels/DatePicker"
import "panels/TimePicker"
import "panels/Settings"
import "panels/NetworkDialog"

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

ShellRoot {
    id: root

    // Reference singletons to ensure they are instantiated at startup
    readonly property var _caffeine: Caffeine
    readonly property var _versionService: VersionService
    readonly property var _backNavigation: BackNavigation
    readonly property var _wakeups: Wakeups
    readonly property var _autoBrightness: AutoBrightness
    readonly property var _autoRotate: AutoRotate
    readonly property var _earSensor: EarSensor
    readonly property var _nightTime: NightTime

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Wallpapers.syncSettings() // Ensure Wallpapers service is active and synced
        SmartAutomation.runAutomationCycle() // Kickstart smart automation
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready && !Config.options.system.onboardingCompleted) {
                GlobalStates.onboardingOpen = true;
            }
        }
    }

    // ── Phase 0: Lock Screen ──
    Lock {}

    // ── Phase 1: Background ──
    Background {}
    DesktopWidgets {}
    FloatingLyrics {}

    // ── Phase 2: Status Bar ──
    StatusBar {}
    StatusBarTrayOverflow { id: trayOverflow }
    MediaNotchPopup {}

    // ── Phase 3: Popups ──
    NotificationPopup {}

    // ── Phase 4: Floating Panels (Dashboard, NotificationCenter, QuickSettings) ──
    QuickSettingsPanel {}
    DashboardPanel {}

    // ── Phase 5: Popup closer (bridges closePopups signal to panel states) ──
    Connections {
        target: GlobalStates
        function onClosePopups() {
            GlobalStates.notificationCenterOpen = false;
            GlobalStates.quickSettingsOpen = false;
            GlobalStates.quickSettingsEditMode = false;
            GlobalStates.dashboardOpen = false;
            GlobalStates.wallpaperSelectorOpen = false;
        }
    }

    // ── Phase 6: Wallpaper Selector & Screen Decor ──
    WallpaperSelector {}
    ScreenCorners {}

    // tests/motion/motion.sh
    IpcHandler {
        target: "motion"
        function start(): void { MotionLog.start() }
        function stop(): string { return MotionLog.stop() }
    }

    IpcHandler {
        target: "wallpaper"
        function openDesktop() {

            GlobalStates.wallpaperSelectorTarget = "desktop";
            GlobalStates.wallpaperSelectorOpen = true;
        }

        function openLock() {

            GlobalStates.wallpaperSelectorTarget = "lock";
            GlobalStates.wallpaperSelectorOpen = true;
        }

        function toggle() {
            GlobalStates.wallpaperSelectorOpen = !GlobalStates.wallpaperSelectorOpen;
        }
    }

    // ── Phase 7: OSD ──
    OSD {}

    // ── Phase 7.5: Alarm & Snackbar ──
    AlarmPanel {}
    SnackbarPanel {}

    // ── Phase 8: Session Menu ──
    Loader { active: Config.ready && Config.options.system ? (Config.options.system.unloadInactivePanels ? GlobalStates.sessionOpen : true) : true; asynchronous: false; sourceComponent: SessionPanel {} }

    // ── Phase 8.5: Dock ──
    Dock {}

    // ── Phase 8.6: Hyprphone touch edge gestures ──
    EdgeGestures {}

    // The end of the screen-off animation: even the lowest backlight is far from off
    // on the OLED panel, so black fades in over everything while the backlight goes
    // down (hyprphone-screen calls this). Takes no input.
    PanelWindow {
        id: veil
        property bool covered: false
        property real level: covered ? 1 : 0
        Behavior on level { NumberAnimation { duration: veil.covered ? 250 : 150 } }
        visible: level > 0
        color: Qt.rgba(0, 0, 0, level)
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:veil"
    }
    IpcHandler {
        target: "veil"
        function cover(): void { veil.covered = true; ScreenPower.lit = false; }
        function uncover(): void { veil.covered = false; ScreenPower.lit = true; }
    }

    // ── Phase 9: Launcher & Overview ──
    Launcher {}
    Loader { active: Config.ready && Config.options.system ? (Config.options.system.unloadInactivePanels ? GlobalStates.overviewOpen : true) : true; asynchronous: false; sourceComponent: OverviewPopup {} }

    // hyprphone: an app grows out of its icon
    Loader { active: PhoneConfig.enabled; sourceComponent: LaunchSplash {} }

    // hyprphone: the swipe from the bottom edge and the recent apps
    Recents {}

    // ── Phase 10: Settings ──
    Loader {
        active: Config.ready && Config.options.system
            ? (Config.options.system.unloadInactivePanels ? GlobalStates.settingsOpen : true)
            : true
        asynchronous: false
        sourceComponent: Settings {}
    }


    // ── Phase 12: System Monitor & Onboarding ──
    Loader {
        active: GlobalStates.systemMonitorOpen
        sourceComponent: SystemMonitorPanel {}
    }
    Loader {
        active: GlobalStates.onboardingOpen
        sourceComponent: OnboardingPanel {}
    }

    // ── Phase 13: Polkit Agent & Date / Time Pickers ──
    PolkitPanel {}
    DialogPanel {}
    DatePickerPanel {}
    TimePickerPanel {}
    AddNetworkPanel {}
    NetworkPasswordPanel {}

    IpcHandler {
        target: "recents"
        function open() { NavGesture.recentsOpen = true }
        function close() { NavGesture.recentsOpen = false }
        function toggle() { NavGesture.toggleRecents() }
    }

    IpcHandler {
        target: "launcher"
        function open() { GlobalStates.launcherOpen = true }
        function close() { GlobalStates.launcherOpen = false }
        function toggle() { GlobalStates.launcherOpen = !GlobalStates.launcherOpen }
    }

    Process {
        id: avatarPickerProc
        command: ["zenity", "--file-selection", "--title=" + I18nService.tr("Select Avatar"), "--file-filter=" + I18nService.tr("Images") + " | *.png *.jpg *.jpeg *.webp *.svg", "--modal"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = this.text.trim();
                if (path !== "") {
                    Config.options.bar.avatar_path = path;
                    Config.options.profile.avatarPicture = path;
                }
            }
        }
    }

    Connections {
        target: Wallpapers
        function onPickerFinished() {
            GlobalStates.wallpaperSelectorOpen = true;
        }
    }

    IpcHandler {
        target: "settings"
        function open() { GlobalStates.activateSettings() }
        function open_direct() { GlobalStates.settingsOpen = true }
        function close() { GlobalStates.settingsOpen = false }
        function toggle() { GlobalStates.activateSettings() }
        function browse_avatar() { avatarPickerProc.running = true }
    }

    IpcHandler {
        target: "notifications"
        function open() { GlobalStates.notificationCenterOpen = true }
        function close() { GlobalStates.notificationCenterOpen = false }
        function toggle() { GlobalStates.notificationCenterOpen = !GlobalStates.notificationCenterOpen }
    }

    // for touch-shell: a pull from the top edge, x from 0 (left) to 1 (right)
    IpcHandler {
        target: "shade"
        function pull(x: real): void { GlobalStates.pullShade(x) }
    }

    IpcHandler {
        target: "quicksettings"
        function open() { GlobalStates.quickSettingsOpen = true }
        function close() { GlobalStates.quickSettingsOpen = false }
        function toggle() { GlobalStates.quickSettingsOpen = !GlobalStates.quickSettingsOpen }
    }

    IpcHandler {
        target: "screenshots"
        function open() { GlobalStates.screenshotGalleryOpen = true }
        function close() { GlobalStates.screenshotGalleryOpen = false }
        function toggle() { GlobalStates.screenshotGalleryOpen = !GlobalStates.screenshotGalleryOpen }
        // power + volume down (scripts/hyprphone-power.sh)
        function take(): void { Screenshot.take() }
    }

    IpcHandler {
        target: "overview"
        function open() { GlobalStates.overviewOpen = true }
        function close() { GlobalStates.overviewOpen = false }
        function toggle() { GlobalStates.overviewOpen = !GlobalStates.overviewOpen }
    }

    IpcHandler {
        target: "dashboard"
        function open() { GlobalStates.dashboardOpen = true }
        function close() { GlobalStates.dashboardOpen = false }
        function toggle() { GlobalStates.dashboardOpen = !GlobalStates.dashboardOpen }
    }

    IpcHandler {
        target: "session"
        function open() { GlobalStates.sessionOpen = true }
        function close() { GlobalStates.sessionOpen = false }
        function toggle() { GlobalStates.sessionOpen = !GlobalStates.sessionOpen }
    }

    IpcHandler {
        target: "systemmonitor"
        function open() { GlobalStates.activateSystemMonitor() }
        function open_direct() { GlobalStates.systemMonitorOpen = true }
        function close() { GlobalStates.systemMonitorOpen = false }
        function toggle() { GlobalStates.activateSystemMonitor() }
    }

    // ── Phase 14: Region Selector ──
    RegionSelector { id: regionSelector }
    RecordingMarker {}
    ScreenshotGallery {}
    ShareSheet {}

    GlobalShortcut {
        name: "regionScreenshot"
        description: "Takes a screenshot of the selected region"
        onPressed: regionSelector.screenshot()
    }
    GlobalShortcut {
        name: "regionSearch"
        description: "Searches the selected region"
        onPressed: regionSelector.search()
    }
    GlobalShortcut {
        name: "regionOcr"
        description: "Recognizes text in the selected region"
        onPressed: regionSelector.ocr()
    }
    GlobalShortcut {
        name: "regionRecord"
        description: "Records the selected region"
        onPressed: regionSelector.record()
    }
    GlobalShortcut {
        name: "regionRecordWithSound"
        description: "Records the selected region with sound"
        onPressed: regionSelector.recordWithSound()
    }
    GlobalShortcut {
        name: "regionQRCode"
        description: "Scans a QR code in the selected region"
        onPressed: regionSelector.qrcode()
    }

    // ── Phase 15: Screenshot Overlay ──
    AccentPicker {}

    Variants {
        model: Quickshell.screens
        
        Loader {
            id: screenshotOverlayLoader
            required property var modelData
            active: true
            sourceComponent: ScreenshotOverlay {
                targetScreen: screenshotOverlayLoader.modelData
            }

            Connections {
                target: GlobalStates
                function onScreenshotTaken(path) {
                    if (Config.options.screenshot.showPreview) {
                        screenshotOverlayLoader.item.imagePath = path;
                    }
                }
            }
        }
    }
}
