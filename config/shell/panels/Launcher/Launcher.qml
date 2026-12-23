import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"

PanelWindow {
    id: root
    
    visible: GlobalStates.launcherOpen || root.dragging || (content && content.opacity > 0)

    // hyprphone: a finger pulls the closed drawer up, from the bottom edge or anywhere on
    // an empty desktop (touch-shell streams it, see services/DrawerPull.qml). As in
    // Android's launchers the drawer moves by how far the finger has travelled, from the
    // first pixel, follows it back down, and fades in with how far it is out.
    readonly property bool dragging: PhoneConfig.enabled && DrawerPull.active && !GlobalStates.launcherOpen
    readonly property real openY: screen.height - content.height - root.keyboardInset + 2 * Appearance.effectiveScale
    readonly property real travel: Math.max(0, (DrawerPull.startY - DrawerPull.fingerY) * screen.height)
    readonly property real dragY: Math.max(openY, screen.height - travel)
    // 0 closed .. 1 open, from where the drawer actually is, so the shade behind it and the
    // drawer's own fade follow the finger, the settle after release and the swipe down
    readonly property real progress: Math.max(0, Math.min(1, (screen.height - content.y) / Math.max(1, screen.height - openY)))

    // How the drawer settles after a finger lets go: an ease-out whose first frames
    // move at the finger's speed, so the motion carries on instead of restarting.
    property bool fromFinger: false
    property int settleMs: 250
    function settle(remaining: real, speed: real): void {
        // speed: screens per second towards where the drawer is going
        const pxPerMs = speed * screen.height / 1000;
        // OutCubic starts at 3x its average speed
        root.settleMs = pxPerMs > 0.05 ? Math.max(120, Math.min(400, 3 * remaining / pxPerMs)) : 250;
        root.fromFinger = true;
        fingerDone.restart();
    }
    Timer { id: fingerDone; interval: 450; onTriggered: root.fromFinger = false }

    Connections {
        target: DrawerPull
        enabled: PhoneConfig.enabled
        // open on a flick up, close on a flick down; otherwise by how far it came up
        function onReleased(y, speed) {
            if (GlobalStates.launcherOpen) return;
            const open = speed > 0.35 || (speed > -0.35 && root.progress >= 0.25);
            root.settle(open ? content.y - root.openY : screen.height - content.y, open ? speed : -speed);
            if (open) GlobalStates.launcherOpen = true;
        }
    }

    // hyprphone: the swipe down on the open drawer, with the same rules
    Connections {
        target: content
        enabled: PhoneConfig.enabled
        function onPullReleased(amount, speed) {
            // speed: screens per second downwards
            if (speed > 0.35 || (speed > -0.35 && amount > content.closeThreshold)) {
                root.settle(screen.height - content.y, speed);
                GlobalStates.launcherOpen = false;
            }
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
        onClicked: GlobalStates.launcherOpen = false
    }
    
    readonly property var screen: Quickshell.screens[0]

    LauncherContent {
        id: content
        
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
        
        // Default state: below screen
        y: screen.height
        opacity: 0
        focus: true

        states: [
            State {
                name: "dragging"
                when: root.dragging
                PropertyChanges {
                    target: content
                    y: root.dragY
                    // fades in over the first third of the way, like Android's drawer
                    opacity: Math.min(1, 0.2 + 2.4 * root.progress)
                }
            },
            State {
                name: "active"
                when: GlobalStates.launcherOpen
                PropertyChanges {
                    target: content
                    // Pushed 2px below screen to hide the border and avoid gaps
                    y: screen.height - height - root.keyboardInset + content.pullOffset + 2 * Appearance.effectiveScale
                    opacity: 1
                }
            }
        ]

        transitions: [
            // from closed, or from where the finger left it
            Transition {
                from: "*"
                to: "active"
                ParallelAnimation {
                    NumberAnimation {
                        target: content
                        property: "y"
                        duration: root.fromFinger ? root.settleMs : 250
                        easing.type: root.fromFinger ? Easing.OutCubic : Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
                    }
                    NumberAnimation {
                        target: content
                        property: "opacity"
                        duration: root.fromFinger ? Math.min(200, root.settleMs) : 200
                    }
                }
            },
            Transition {
                from: "*"
                to: ""
                ParallelAnimation {
                    NumberAnimation {
                        target: content
                        property: "y"
                        to: screen.height
                        duration: root.fromFinger ? root.settleMs : 300
                        easing.type: root.fromFinger ? Easing.OutCubic : Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.emphasized
                    }
                    NumberAnimation {
                        target: content
                        property: "opacity"
                        to: 0
                        // stays solid until the last part of the way down
                        duration: root.fromFinger ? root.settleMs : 200
                        easing.type: root.fromFinger ? Easing.InQuad : Easing.Linear
                    }
                }
            }
        ]
        
        // Capture Escape key to close
        Keys.onEscapePressed: GlobalStates.launcherOpen = false
    }
}
