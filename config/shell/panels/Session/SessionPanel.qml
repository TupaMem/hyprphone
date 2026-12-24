import "../../core"
import QtQuick
import Quickshell
import Quickshell.Wayland

Variants {
    id: root
    model: Quickshell.screens

    delegate: Loader {
        id: panelLoader
        required property var modelData
        active: GlobalStates.sessionOpen && !GlobalStates.screenLocked && GlobalStates.activeScreen === modelData
        sourceComponent: PanelWindow {
            id: sessionWindow
            screen: modelData

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "nandoroid:session"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            color: "transparent"

            Rectangle {
                anchors.fill: parent
                color: Appearance.colors.colScrim
                NumberAnimation on opacity { from: 0; to: 1; duration: 200 }
                MouseArea {
                    anchors.fill: parent
                    onClicked: GlobalStates.sessionOpen = false
                }
            }

            SessionContent {
                id: content
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: implicitHeight
                onClosed: GlobalStates.sessionOpen = false
                transform: Translate {
                    NumberAnimation on y { from: content.implicitHeight; to: 0; duration: 260; easing.type: Easing.OutCubic }
                }
            }
        }
    }
}
