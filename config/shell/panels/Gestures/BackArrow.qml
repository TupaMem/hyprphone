import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../services"
import "../../widgets"

/**
 * Hyprphone: the arrow at the screen's edge during a Back swipe. It follows the finger's
 * height, stretches with the pull and fills with the accent colour once lifting goes back.
 */
PanelWindow {
    id: root

    required property var modelData
    readonly property real unit: Appearance.effectiveScale
    // eases out against the finger, like a rubber band
    readonly property real pull: 1 - Math.exp(-BackNavigation.pulled * 9)

    screen: modelData
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "hyprphone:back-arrow"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    visible: BackNavigation.active || bubble.opacity > 0
    // both sides stay on the edge the last swipe came from while the arrow fades
    anchors {
        top: true
        bottom: true
        left: BackNavigation.fromLeft
        right: !BackNavigation.fromLeft
    }
    implicitWidth: 96 * unit

    Rectangle {
        id: bubble
        readonly property real size: 44 * root.unit
        readonly property real inset: (size + 14 * root.unit) * root.pull - size

        height: size
        width: size + 20 * root.unit * root.pull
        radius: height / 2
        x: BackNavigation.fromLeft ? inset : root.width - width - inset
        y: Math.max(Appearance.sizes.statusBarHeightCurrent, Math.min(root.height - height, BackNavigation.fingerY * root.height - height / 2 - 60 * root.unit))
        color: BackNavigation.armed ? Appearance.colors.colPrimary : Appearance.m3colors.m3surfaceContainerHigh
        opacity: BackNavigation.active ? 1 : 0

        Behavior on color { ColorAnimation { duration: 100 } }
        Behavior on opacity { NumberAnimation { duration: 120 } }

        MaterialSymbol {
            anchors.centerIn: parent
            text: "arrow_back"
            iconSize: 24 * root.unit
            color: BackNavigation.armed ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurface
            scale: BackNavigation.armed ? 1.1 : 0.9
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }
        }
    }
}
