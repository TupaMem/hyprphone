import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"

/**
 * Hyprphone: the live picture of one window, wherever its desktop is; the app's icon until
 * the first frame is there. The one place that knows how a picture is taken (Hyprland's
 * toplevel export through ScreencopyView, buffers stay on the GPU).
 */
Item {
    id: root

    required property var windowData
    property real cornerRadius: 0
    // take pictures at all, and keep taking them
    property bool wanted: true
    property bool live: true
    readonly property bool hasContent: view.hasContent

    readonly property var toplevel: {
        const address = (root.windowData?.address ?? "").toLowerCase();
        return ToplevelManager.toplevels.values.find(t => `0x${t.HyprlandToplevel?.address ?? ""}`.toLowerCase() === address) ?? null;
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: root.hasContent ? "transparent" : Appearance.colors.colLayer1

        ScreencopyView {
            id: view
            anchors.fill: parent
            property bool again: false
            captureSource: root.wanted && !again && !Tasks.closing.includes(root.windowData?.address) ? root.toplevel : null
            live: root.live
        }

        // a still window that was being resized gave no frame: ask again
        Timer {
            interval: 700
            repeat: true
            running: root.visible && root.wanted && !!root.toplevel && !view.hasContent
            onTriggered: { view.again = true; view.again = false; }
        }

        Image {
            anchors.centerIn: parent
            visible: !root.hasContent
            width: Math.min(parent.width, parent.height) * 0.25
            height: width
            sourceSize: Qt.size(128, 128)
            asynchronous: true
            source: Quickshell.iconPath(AppSearch.guessIcon(root.windowData?.class ?? ""), "application-x-executable")
        }
    }
}
