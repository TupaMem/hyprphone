import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"

/**
 * Invisible edge strip that turns touchscreen swipes into phone actions.
 * left/right: swipe inward = Back (Escape)
 * bottom: swipe up = toggle on-screen keyboard
 * Declared in hyprphone; no-op on desktop.
 */
PanelWindow {
    id: root

    required property var modelData
    property string edge: "left" // "left" | "right" | "bottom"

    readonly property real thickness: PhoneConfig.edgeWidth * Appearance.effectiveScale
    readonly property real threshold: 56 * Appearance.effectiveScale

    screen: modelData
    color: "transparent"
    exclusiveZone: 0
    exclusionMode: ExclusionMode.Ignore
    visible: !GlobalStates.screenLocked
    WlrLayershell.namespace: "hyprphone:gesture-" + edge
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: edge !== "bottom"
        bottom: edge !== "bottom"
        left: edge !== "right"
        right: edge !== "left"
    }

    implicitHeight: edge === "bottom" ? thickness : modelData.height
    implicitWidth: edge === "bottom" ? modelData.width : thickness

    mask: Region {
        item: touchArea
    }

    function fire(action) {
        if (action === "back") {
            Quickshell.execDetached(["wtype", "-k", "Escape"]);
        } else if (action === "keyboard") {
            Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/hyprphone-keyboard", "toggle"]);
        }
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
            if (root.edge === "left" && dx > root.threshold && Math.abs(dy) < Math.abs(dx)) {
                root.fire("back");
            } else if (root.edge === "right" && -dx > root.threshold && Math.abs(dy) < Math.abs(dx)) {
                root.fire("back");
            } else if (root.edge === "bottom" && -dy > root.threshold && Math.abs(dx) < Math.abs(dy)) {
                root.fire("keyboard");
            }
        }
    }
}
