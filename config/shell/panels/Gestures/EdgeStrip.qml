import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../services"

/**
 * Invisible strip along a side edge, only while touch-shell does not hold the touchscreen.
 * Without touch-shell it does Back itself (Escape); with one that only reads along (no
 * /dev/uinput) it just keeps the swipe from the app below.
 */
PanelWindow {
    id: root

    required property var modelData
    property string edge: "left" // "left" | "right"

    readonly property real thickness: PhoneConfig.edgeWidth * Appearance.effectiveScale
    // as in touch/src/nav.rs (BACK_ARM, BACK_CONE)
    readonly property real threshold: 32 * Appearance.effectiveScale

    screen: modelData
    color: "transparent"
    exclusiveZone: 0
    exclusionMode: ExclusionMode.Ignore
    visible: !GlobalStates.screenLocked && !TouchStream.holdsTouch
    WlrLayershell.namespace: "hyprphone:gesture-" + edge
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: edge === "left"
        right: edge === "right"
    }

    implicitWidth: thickness

    mask: Region {
        item: touchArea
    }

    MouseArea {
        id: touchArea
        anchors.fill: parent
        preventStealing: true

        property real startX: 0
        property real startY: 0

        onPressed: (mouse) => {
            startX = mouse.x;
            startY = mouse.y;
        }
        onReleased: (mouse) => {
            const dx = mouse.x - startX;
            const dy = mouse.y - startY;
            const inward = root.edge === "left" ? dx : -dx;
            if (!TouchStream.doesBack && inward > root.threshold && 0.58 * Math.abs(dy) < inward)
                Quickshell.execDetached(["wtype", "-k", "Escape"]);
        }
    }
}
