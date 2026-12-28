import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import "../../core"
import "../../services"
import "../../widgets"

/**
 * hyprphone: opening an app, as Android does it. A card with the app's icon grows from the
 * tapped icon to the window's place at once, waits there for the app's window and dissolves
 * into it. The idea and the springs' feel follow AOSP Launcher3's app launch.
 */
PanelWindow {
    id: root

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    visible: root.busy
    WlrLayershell.namespace: "hyprphone:launch"
    WlrLayershell.layer: WlrLayer.Overlay

    property bool busy: false
    property rect from: Qt.rect(0, 0, 1, 1)
    property string icon: ""
    readonly property real top: Appearance.sizes.statusBarHeightCurrent
    // 0 at the icon, 1 where the window will be
    readonly property real grown: Math.max(0, Math.min(1, (wide.value - from.width) / Math.max(1, into.width - from.width)))
    // where the window will be
    property rect into: Qt.rect(0, 0, 1, 1)
    onGrownChanged: {
        if (!busy) return;
        if (grown > 0.9) root.launchNow();
        if (grown > 0.97) root.closeDrawer();
    }
    // Hyprland stands still for 40-60 ms when a window appears: the app is started once the
    // card has all but grown, so that this falls on a still picture.
    property var launch: null
    function launchNow(): void {
        const run = root.launch;
        root.launch = null;
        if (run) run();
    }
    // whatever the card does, the app starts
    Timer { id: latest; interval: 400; onTriggered: root.launchNow() }
    function closeDrawer(): void {
        AppLaunch.covering = true;
        GlobalStates.launcherOpen = false;
        AppLaunch.covering = false;
    }

    Spring { id: midX; rest: 0.5; response: 0.34; damping: 0.95 }
    Spring { id: midY; rest: 0.5; response: 0.36; damping: 0.92 }
    Spring { id: wide; rest: 0.5; response: 0.34; damping: 0.95 }
    Spring { id: high; rest: 0.5; response: 0.38; damping: 0.92 }

    function start(from: rect, icon: string, launch: var): void {
        root.launchNow(); // one tapped a moment ago
        root.launch = launch;
        latest.restart();
        fade.stop();
        card.opacity = 1;
        root.from = from;
        root.into = AppLaunch.into.width > 0 ? AppLaunch.into
            : Qt.rect(0, root.top, root.screen.width, root.screen.height - root.top);
        root.icon = icon;
        midX.jump(from.x + from.width / 2);
        midY.jump(from.y + from.height / 2);
        wide.jump(from.width);
        high.jump(from.height);
        root.busy = true;
        midX.glideTo(root.into.x + root.into.width / 2);
        midY.glideTo(root.into.y + root.into.height / 2);
        wide.glideTo(root.into.width);
        high.glideTo(root.into.height);
        settle.stop();
        patience.restart();
    }
    function end(): void {
        root.launchNow();
        fade.stop();
        settle.stop();
        patience.stop();
        root.busy = false;
    }
    function dissolve(): void {
        patience.stop();
        root.closeDrawer();
        fade.restart();
    }

    // the window is there: go at once, a moment for its first frame. Hyprland's own opening
    // animation ends under the dissolving card.
    Timer { id: settle; interval: 80; onTriggered: root.dissolve() }
    // an app that opens no new window, or a very slow one
    Timer { id: patience; interval: 3000; onTriggered: root.dissolve() }
    NumberAnimation { id: fade; target: card; property: "opacity"; to: 0; duration: 150; onFinished: root.end() }

    Connections {
        target: AppLaunch
        function onStarted(from, icon, launch) { root.start(from, icon, launch); }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (root.busy && event.name === "openwindow") settle.restart();
        }
    }
    // a swipe from the edge means something else is wanted now
    Connections {
        target: NavGesture
        function onStarted() { root.end(); }
    }

    Rectangle {
        id: card
        x: midX.value - width / 2
        y: midY.value - height / 2
        width: wide.value
        height: high.value
        radius: root.from.width * 0.3 * (1 - root.grown) + 22 * root.grown
        color: Appearance.m3colors.m3surface

        IconImage {
            anchors.centerIn: parent
            width: root.from.width * (0.67 + 0.93 * root.grown)
            height: width
            source: root.icon
        }
    }
}
