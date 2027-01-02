import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../services"
import "../../widgets"

/**
 * Hyprphone: the arrow at the screen's edge during a Back swipe. It follows the finger's
 * height, stretches with the pull and fills with the accent colour once lifting goes back.
 * Its picture says where that leads: the keyboard away, back, or home.
 */
PanelWindow {
    id: root

    required property var modelData
    readonly property real unit: Appearance.effectiveScale
    // eases out against the finger, like a rubber band; let go, it springs back
    readonly property real reach: 1 - Math.exp(-BackNavigation.pulled * 9)
    readonly property bool active: BackNavigation.active
    readonly property real pull: Math.max(0, band.value)
    Spring { id: band; response: 0.28; rest: 0.004; give: 0.05 }
    Spring { id: pop; response: 0.24; damping: 0.5; rest: 0.01 }
    onActiveChanged: {
        if (active) band.grab(reach, false);
        else { band.release(0); band.glideTo(0); pop.glideTo(0); }
    }
    onReachChanged: if (active) band.hold(reach)
    readonly property bool armed: BackNavigation.armed
    onArmedChanged: if (active) pop.glideTo(armed ? 1 : 0)
    onPullChanged: MotionLog.note("arrow", pull * 58)

    screen: modelData
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "hyprphone:back-arrow"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    visible: active || band.running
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
        opacity: Math.min(1, root.pull * 6)
        scale: 1 + 0.12 * pop.value

        Behavior on color { ColorAnimation { duration: 100 } }

        MaterialSymbol {
            anchors.centerIn: parent
            text: ({ keyboard: "keyboard_hide", home: "home" })[BackNavigation.target] ?? "arrow_back"
            iconSize: 24 * root.unit
            color: BackNavigation.armed ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurface
        }
    }
}
