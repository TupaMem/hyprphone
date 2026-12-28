import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"
import "../../widgets"
import "../Dock"

PanelWindow {
    id: root
    
    visible: GlobalStates.launcherOpen || root.dragging || rise.running

    // hyprphone: a finger pulls the closed drawer up, from the bottom edge or anywhere on
    // an empty desktop (touch-shell streams it, see services/DrawerPull.qml). As in
    // Android's launchers the drawer moves by how far the finger has travelled, from the
    // first pixel, follows it back down, and fades in with how far it is out.
    readonly property bool dragging: PhoneConfig.enabled && DrawerPull.active && !GlobalStates.launcherOpen
    readonly property real openY: screen.height - content.height - root.keyboardInset + 2 * Appearance.effectiveScale
    readonly property real travel: Math.max(0, (DrawerPull.startY - DrawerPull.fingerY) * screen.height)
    // past its place it only gives way a little
    readonly property real dragY: screen.height - travel > openY ? screen.height - travel : openY - 16 * (1 - 1 / (1 + (openY - screen.height + travel) / 120))
    // 0 closed .. 1 open, from where the drawer actually is, so the shade behind it and the
    // drawer's own fade follow the finger, the settle after release and the swipe down
    readonly property real progress: Math.max(0, Math.min(1, (screen.height - content.y) / Math.max(1, screen.height - openY)))

    // Where the drawer is. It goes on at the finger's speed when let go, and a finger may
    // catch it on its way.
    Spring {
        id: rise
        to: root.screen.height
        response: 0.48
        damping: 0.88
    }
    function settle(): void {
        if (!GlobalStates.launcherOpen && AppLaunch.covering) rise.jump(root.screen.height);
        else rise.glideTo(GlobalStates.launcherOpen ? root.openY : root.screen.height);
    }
    Connections {
        target: GlobalStates
        function onLauncherOpenChanged() { root.settle(); }
    }
    // the on-screen keyboard came or went, the content grew: the drawer's place is another
    onOpenYChanged: if (GlobalStates.launcherOpen && !rise.held) rise.shift(openY)
    onDraggingChanged: if (dragging) rise.grab(dragY, false)
    onDragYChanged: if (dragging) rise.hold(dragY)

    Connections {
        target: DrawerPull
        enabled: PhoneConfig.enabled
        // open on a flick up, close on a flick down; otherwise by how far it came up
        function onReleased(y, speed) {
            if (GlobalStates.launcherOpen || !rise.held) return;
            const open = speed > 0.35 || (speed > -0.35 && root.progress >= 0.25);
            rise.release(-speed * root.screen.height);
            if (open) GlobalStates.launcherOpen = true;
            else root.settle();
        }
    }

    // hyprphone: the swipe down on the open drawer, with the same rules
    Connections {
        target: content
        enabled: PhoneConfig.enabled
        function onPulled(amount) {
            if (!GlobalStates.launcherOpen) return;
            if (!rise.held) rise.grab(root.openY + amount, false);
            rise.hold(root.openY + amount);
        }
        function onPullReleased(amount, speed) {
            if (!rise.held || root.dragging) return;
            MotionLog.note("release", -speed);
            // speed: screens per second downwards
            rise.release(speed * root.screen.height);
            if (speed > 0.35 || (speed > -0.35 && amount > content.closeThreshold)) GlobalStates.launcherOpen = false;
            else root.settle();
        }
    }

    // Fill the screen with a transparent window to handle clicks outside
    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    WlrLayershell.namespace: "quickshell:launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: GlobalStates.launcherOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    HyprlandFocusGrab {
        id: grab
        windows: [root]
        active: GlobalStates.launcherOpen
        // hyprphone: a tap on the on-screen keyboard (another program) ends the grab; take it back
        onCleared: {
            if (PhoneConfig.enabled && GlobalStates.launcherOpen && OnScreenKeyboard.touchedRecently())
                Qt.callLater(() => { grab.active = Qt.binding(() => GlobalStates.launcherOpen); });
        }
    }

    // hyprphone: keep the drawer above the on-screen keyboard
    readonly property real keyboardInset: PhoneConfig.enabled && OnScreenKeyboard.visible ? OnScreenKeyboard.height : 0

    color: "transparent"
    
    onVisibleChanged: {
        if (visible) {
            LauncherSearch.query = "";
        }
    }
    
    // hyprphone: the window leaves the on-screen keyboard's strip out of its input region,
    // so key taps reach a keyboard drawn below this layer (squeekboard, Stevia) instead of
    // the tap-outside handler, which would close the drawer
    mask: Region { item: inputArea }
    Item {
        id: inputArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height - root.keyboardInset
    }

    // hyprphone: the desktop dims as the drawer comes up; not over the keyboard's strip,
    // where a keyboard below this layer shows through
    Rectangle {
        visible: PhoneConfig.enabled
        anchors.fill: inputArea
        color: "black"
        opacity: 0.35 * root.progress
    }

    // Close on click outside (on the window background)
    MouseArea {
        anchors.fill: parent
        // a swipe up that lands while the drawer is still going down must not count as a tap
        // outside it: its lift would close what it has just opened
        property bool wasOpen: false
        onPressed: wasOpen = GlobalStates.launcherOpen
        onClicked: if (wasOpen) GlobalStates.launcherOpen = false
    }
    
    readonly property var screen: Quickshell.screens[0]

    DockContextMenu { id: appMenu; screen: root.screen }

    LauncherContent {
        id: content
        onMenuRequested: (app, icon) => {
            if (AppLaunch.picker) return;
            const p = icon.mapToItem(null, 0, 0);
            appMenu.openFor(Qt.rect(p.x, p.y, icon.width, icon.height), TaskbarApps.appFor(app.id));
        }
        
        // Ensure width is correctly scaled and doesn't exceed screen width
        // hyprphone: edge-to-edge bottom sheet sized for 4-column phone grid
        width: PhoneConfig.enabled
            ? screen.width
            : Math.min(screen.width * 0.9, (9 * 100 + 48) * Appearance.effectiveScale)
        // Added 1px to hide the bottom border off-screen
        // hyprphone: full-height app drawer below the status bar
        height: PhoneConfig.enabled
            ? screen.height - Appearance.sizes.statusBarHeightCurrent - root.keyboardInset
            : (screen.height * 0.7 + 1) * Appearance.effectiveScale
        anchors.horizontalCenter: parent.horizontalCenter
        
        y: rise.value
        // fades in over the first third of the way, like Android's drawer, and out over the last
        opacity: Math.min(1, 3 * root.progress)
        focus: true
        onYChanged: if (root.visible) MotionLog.note("drawer", y)

        // when it swings a little past its place there is no gap below it
        Rectangle {
            visible: PhoneConfig.enabled && content.y < root.openY
            anchors { left: parent.left; right: parent.right; top: parent.bottom; topMargin: -parent.radius }
            height: parent.radius + 40
            z: -2
            color: parent.color
        }

        // Capture Escape key to close
        Keys.onEscapePressed: GlobalStates.launcherOpen = false
    }
}
