import "../../core"
import "../../services"
import "phone"
import QtQuick
import Quickshell
import Quickshell.Wayland

/**
 * Window for the quick settings: covers the screen, the panel slides in from the top.
 */
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: panelWindow
        required property var modelData
        screen: modelData

        readonly property bool isOpen: GlobalStates.quickSettingsOpen && GlobalStates.activeScreen === modelData

        visible: isOpen || closeTimer.running
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }

        // No exclusiveZone here: setting it switches Quickshell back to
        // ExclusionMode.Normal, which pushed the sheet below the status bar and
        // cut the slide animation off at the bar's edge.
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "nandoroid:quick-settings"
        // Below the status bar (which goes to Overlay meanwhile), so the sheet slides
        // behind the transparent bar instead of over it. Top layers sit under fullscreen
        // windows, so keep Overlay there.
        WlrLayershell.layer: isOpen || closeTimer.running
            ? (HyprlandData.fullscreenActive ? WlrLayer.Overlay : WlrLayer.Top)
            : WlrLayer.Background
        WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Timer { id: closeTimer; interval: 300 }

        onIsOpenChanged: {
            if (isOpen) {
                GlobalFocusGrab.addDismissable(panelWindow);
            } else {
                GlobalFocusGrab.removeDismissable(panelWindow);
                GlobalStates.quickSettingsEditMode = false;
                closeTimer.restart();
            }
        }

        function close() {
            GlobalStates.quickSettingsOpen = false;
            GlobalStates.quickSettingsEditMode = false;
        }

        Connections {
            target: GlobalFocusGrab
            function onDismissed() { panelWindow.close(); }
        }

        // dims what the sheet does not cover; a tap there closes
        Rectangle {
            anchors.fill: parent
            color: Appearance.colors.colScrim
            opacity: panelWindow.isOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 280 } }
            MouseArea {
                anchors.fill: parent
                onClicked: if (panelWindow.isOpen) GlobalFocusGrab.dismiss()
            }
        }

        PhoneQuickSettings {
            id: content
            width: parent.width
            height: implicitHeight
            screenHeight: panelWindow.height
            barHeight: Appearance.sizes.statusBarHeightCurrent
            y: panelWindow.isOpen ? 0 : -height
            onClosed: panelWindow.close()

            Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.standard } }
        }
    }
}
