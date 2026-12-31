pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import "../../widgets"
import "../../widgets/visualizer"
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * The home screen under the windows: the widgets (services/HomeWidgets.qml lists them, one
 * HomeWidget.qml each), the swipes up and down on it and its menu. A long press on a widget
 * takes it in the hand and opens WidgetEditor.qml; elsewhere it opens the menu.
 */
Variants {
    id: root
    model: Quickshell.screens

    PanelWindow {
        id: widgetRoot
        required property var modelData
        screen: modelData
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:desktop-widgets"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        color: "transparent"
        visible: !GlobalStates.screenLocked && !forceHideTimer.running

        // Mouse region masking: Capture input based on interaction setting
        mask: Region {
            item: widgetRoot.shouldInteract ? gestureArea : null
        }

        Timer {
            id: forceHideTimer
            interval: 100
            repeat: false
        }

        property bool isWorkspaceChanging: false
        Timer {
            id: wsChangeBlockTimer
            interval: 250
            onTriggered: widgetRoot.isWorkspaceChanging = false
        }

        function forceTop() {
            forceHideTimer.restart();
        }

        Timer {
            id: delayedRefreshTimer
            interval: 2500 // 2.5 seconds - enough for wallpaper engine to init
            repeat: false
            onTriggered: widgetRoot.forceTop()
        }

        Connections {
            target: WallpaperEngineService
            function onIsRunningChanged() { 
                if (WallpaperEngineService.isRunning) {
                    delayedRefreshTimer.restart();
                }
            }
            
            // Also refresh when Matugen finishes (screenshot version increases)
            function onScreenshotVersionChanged() {
                widgetRoot.forceTop();
            }
        }

        // Centralized desktop state tracking
        readonly property bool isDesktopEmpty: {
            if (!Config.ready || GlobalStates.screenLocked) return false;
            
            let currentWsId = HyprlandData.activeWorkspace ? HyprlandData.activeWorkspace.id : -1;
            let windowsOnWs = HyprlandData.hyprlandClientsForWorkspace(currentWsId);
            
            // Ignore wallpaper engine and other shell-related windows
            const ignoreClasses = ["linux-wallpaperengine", "Quickshell", "waybar", "ags", "fuzzel", "com.github.casainho.linux-wallpaperengine"];
            const ignoreTitles = ["linux-wallpaperengine", "Wallpaper Engine"];
            
            let realWindows = windowsOnWs.filter(win => {
                if (!win.mapped || win.class === "") return false;
                if (ignoreClasses.includes(win.class)) return false;
                if (ignoreTitles.some(t => win.title.includes(t))) return false;
                return true;
            });
            
            return realWindows.length === 0;
        }

        readonly property bool shouldInteract: {
            if (!Config.ready || GlobalStates.screenLocked) return false;
            let blockWhenWindows = true;
            if (Config.options.interactions && Config.options.interactions.desktop) {
                blockWhenWindows = Config.options.interactions.desktop.blockWhenWindowsOpen;
            }
            return !blockWhenWindows || isDesktopEmpty;
        }

        // ── Desktop Visualizer State ──
        readonly property bool _showVisualizer: {
            if (!Config.ready || !Config.options.appearance.background.showCava) return false;
            if (GameMode.active || !ScreenPower.inUse) return false;
            return MprisController.isPlaying;
        }
        property bool _cavaActive: false
        on_ShowVisualizerChanged: {
            if (_showVisualizer && !_cavaActive) {
                CavaService.refCount++;
                _cavaActive = true;
            } else if (!_showVisualizer && _cavaActive) {
                CavaService.refCount--;
                _cavaActive = false;
            }
        }
        Component.onDestruction: {
            if (_cavaActive) CavaService.refCount--;
        }

        // Mouse interaction for the desktop
        MouseArea {
            id: gestureArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property int startX: 0
            property int startY: 0
            property bool isDragging: false
            Speedometer { id: downSpeed }
            property bool pulling: false
            property bool rising: false
            function letGo(): void {
                isDragging = false;
                widgetEditor.letGo();
                if (!pulling && !rising) return;
                pulling = false;
                rising = false;
                DrawerPull.deskRelease(-downSpeed.speed() / PhoneConfig.screenHeight);
            }
            
            onPressed: (mouse) => {
                if (mouse.button === Qt.RightButton && widgetRoot.shouldInteract && !widgetRoot.isWorkspaceChanging) {
                    desktopContextMenu.openAt(mouse.x, mouse.y);
                    mouse.accepted = true;
                    return;
                }
                if (mouse.button === Qt.LeftButton) desktopContextMenu.close();
                startX = mouse.x;
                startY = mouse.y;
                downSpeed.reset(mouse.y);
                isDragging = true;
            }
            
            onPositionChanged: (mouse) => {
                widgetEditor.carry(mouse.x, mouse.y); // a long press took a widget
                if (isDragging) {
                    let deltaY = startY - mouse.y;
                    downSpeed.add(mouse.y);
                    // Swipe Up -> App Launcher, on a phone with the finger
                    if (PhoneConfig.enabled && !pulling && (rising || deltaY > 10 && deltaY > Math.abs(mouse.x - startX))) {
                        rising = true;
                        DrawerPull.deskUp(startY / PhoneConfig.screenHeight, mouse.y / PhoneConfig.screenHeight);
                    }
                    else if (!PhoneConfig.enabled && deltaY > 100) {
                        isDragging = false;
                        GlobalStates.launcherOpen = true;
                    }
                    // Swipe Down -> Regional Panels
                    // Swipe Down on a phone: the sheet comes with the finger (TopSheet decides)
                    else if (PhoneConfig.enabled) {
                        if (deltaY < -10 && -deltaY > Math.abs(mouse.x - startX)) pulling = true;
                        if (!pulling) return;
                        const third = startX / parent.width;
                        DrawerPull.deskPull(third < 0.33 ? "notification-center" : third <= 0.66 ? "dashboard" : "quick-settings",
                            startY / PhoneConfig.screenHeight, mouse.y / PhoneConfig.screenHeight);
                    }
                    // Swipe Down -> Regional Panels
                    else if (deltaY < -100) {
                        isDragging = false;
                        let relativeX = startX / parent.width;
                        if (relativeX < 0.33) {
                            GlobalStates.notificationCenterOpen = !GlobalStates.notificationCenterOpen;
                        } else if (relativeX <= 0.66) {
                            GlobalStates.dashboardOpen = !GlobalStates.dashboardOpen;
                        } else {
                            GlobalStates.quickSettingsOpen = !GlobalStates.quickSettingsOpen;
                        }
                    }
                }
            }
            // hyprphone: a long press takes a widget in the hand; on the empty desktop it
            // opens the menu, as a right click
            pressAndHoldInterval: 450
            onPressAndHold: (mouse) => {
                if (!PhoneConfig.enabled || mouse.button !== Qt.LeftButton || pulling || rising) return;
                if (!widgetRoot.shouldInteract || widgetRoot.isWorkspaceChanging) return;
                isDragging = false;
                const widget = widgetEditor.at(mouse.x, mouse.y);
                if (widget) {
                    GlobalStates.widgetsEditing = true;
                    widgetEditor.take(widget, mouse.x, mouse.y);
                } else desktopContextMenu.openAt(mouse.x, mouse.y);
            }
            onReleased: letGo()
            onCanceled: letGo()
        }

        DesktopVisualizer {
            id: desktopWave
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: {
                if (!Config.ready) return parent.height * 0.4;
                const s = Config.options.appearance.background.cavaStyle ?? "wave";
                if (["mirror", "aurora", "dots"].includes(s)) return Config.options.appearance.background.cavaHeight ?? 260;
                if (s === "bars") return 240;
                return parent.height * 0.4;
            }
            z: 5
            style: Config.ready ? (Config.options.appearance.background.cavaStyle ?? "wave") : "wave"
            sensitivity: Config.ready ? (Config.options.appearance.background.cavaSensitivity ?? 1) : 1
            bandHeight: Config.ready ? (Config.options.appearance.background.cavaHeight ?? 260) : 260
            colorSource: Config.ready ? (Config.options.appearance.background.cavaColorSource ?? "theme") : "theme"
            baseColor: Appearance.m3colors.m3primary
            opacityMultiplier: Config.options.appearance.background.cavaOpacity
            opacity: widgetRoot._showVisualizer ? 1.0 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 800; easing.type: Easing.InOutQuad } }
        }

        // the wallpaper steps back while the widgets are changed
        Rectangle {
            anchors.fill: parent
            z: 6
            color: Appearance.colors.colScrim
            opacity: GlobalStates.widgetsEditing ? 0.6 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        }
        Item {
            anchors.fill: parent
            z: 9
            Repeater {
                id: homeWidgets
                model: HomeWidgets.all
                HomeWidget {
                    required property var modelData
                    info: modelData
                    editor: widgetEditor
                }
            }
        }
        WidgetEditor {
            id: widgetEditor
            anchors.fill: parent
            z: 10
            widgets: homeWidgets
        }

        DesktopContextMenu {
            id: desktopContextMenu
            screen: widgetRoot.modelData
            visible: false
        }

        // whatever opens or comes to the front ends the changing of widgets
        onShouldInteractChanged: if (!shouldInteract) GlobalStates.widgetsEditing = false
        Connections {
            target: GlobalStates
            function onAnyPanelOpenChanged() { if (GlobalStates.anyPanelOpen) GlobalStates.widgetsEditing = false; }
        }
        Connections {
            target: HyprlandData
            function onActiveWorkspaceChanged() {
                widgetRoot.isWorkspaceChanging = true;
                wsChangeBlockTimer.restart();
                desktopContextMenu.close();
                GlobalStates.widgetsEditing = false;
            }
        }
    }
}
