import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"

PanelWindow {
    id: root
    
    visible: GlobalStates.launcherOpen || root.dragging || (content && content.opacity > 0)

    // hyprphone: a finger pulls the closed drawer up from the bottom edge (touch-shell
    // streams it, see services/DrawerPull.qml); the drawer's top follows the finger
    readonly property bool dragging: PhoneConfig.enabled && DrawerPull.active && !GlobalStates.launcherOpen
    readonly property real openY: screen.height - content.height - root.keyboardInset + 2 * Appearance.effectiveScale
    readonly property real dragY: Math.max(openY, Math.min(screen.height, DrawerPull.fingerY * screen.height))

    Connections {
        target: DrawerPull
        enabled: PhoneConfig.enabled
        // open on a flick up, close on a flick down; otherwise by how far it came up
        function onReleased(y, speed) {
            if (GlobalStates.launcherOpen) return;
            const shown = screen.height - Math.max(root.openY, Math.min(screen.height, y * screen.height));
            if (speed > 0.35 || (speed > -0.35 && shown >= content.height * 0.25))
                GlobalStates.launcherOpen = true;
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
    // so key taps reach a keyboard drawn below this layer (squeekboard) instead of the
    // tap-outside handler, which would close the drawer
    mask: Region { item: inputArea }
    Item {
        id: inputArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height - root.keyboardInset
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
                    opacity: 1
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
                        duration: 250
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
                    }
                    NumberAnimation {
                        target: content
                        property: "opacity"
                        duration: 200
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
                        duration: 300
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.emphasized
                    }
                    NumberAnimation {
                        target: content
                        property: "opacity"
                        to: 0
                        duration: 200
                    }
                }
            }
        ]
        
        // Capture Escape key to close
        Keys.onEscapePressed: GlobalStates.launcherOpen = false
    }
}
