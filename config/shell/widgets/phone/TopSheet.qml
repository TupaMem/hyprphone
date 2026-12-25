import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../services"

/**
 * A sheet that slides down from behind the status bar: quick settings and notifications.
 * It is as high as its content, up to the whole screen; a tap beside it or a swipe up on
 * the handle puts it away. The content goes below the bar and above the handle.
 */
PanelWindow {
    id: root

    required property var modelData
    property string name
    property bool open: false
    // what the content wants; it gets at most `roomHeight`
    property real contentHeight: 0
    readonly property real roomHeight: height - barHeight - handle.height
    readonly property real barHeight: Appearance.sizes.statusBarHeightCurrent
    default property alias content: body.data

    signal dismissed()

    // hyprphone: the finger on the status bar pulls its half's sheet down (DrawerPull);
    // not the calendar or the wallpapers, which are sheets too
    property bool pullable: false
    property bool rightHalf: false
    signal pulledOpen()
    readonly property bool dragging: pullable && DrawerPull.kind === "top" && !open && (DrawerPull.side > 0.5) === rightHalf
    function follow(): real {
        return Math.max(-sheet.height, Math.min(0, DrawerPull.fingerY * PhoneConfig.screenHeight - sheet.height));
    }
    // where the sheet is, 0 down: settles from wherever the finger let go
    property real shift: -sheet.height
    readonly property real offset: dragging ? follow() : shift
    function settle(): void {
        slide.to = open ? 0 : -sheet.height;
        slide.restart();
    }
    NumberAnimation { id: slide; target: root; property: "shift"; duration: 280; easing.type: Easing.OutCubic }
    Connections {
        target: DrawerPull
        function onTopReleased(y, speed) {
            if (!root.dragging) return;
            root.shift = root.follow();
            // down is negative
            if (speed < -0.35 || (speed < 0.35 && y > 0.25)) root.pulledOpen();
            else root.settle();
        }
    }

    screen: modelData
    visible: open || closeTimer.running || dragging || slide.running
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }

    // No exclusiveZone here: setting it switches Quickshell back to ExclusionMode.Normal,
    // which pushed the sheet below the status bar and cut the slide animation off there.
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "nandoroid:" + name
    // Below the status bar (which goes to Overlay meanwhile), so the sheet slides behind
    // the transparent bar. Top layers sit under fullscreen windows, so keep Overlay there.
    WlrLayershell.layer: HyprlandData.fullscreenActive ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Timer { id: closeTimer; interval: 300 }
    onOpenChanged: {
        settle();
        if (open) {
            GlobalFocusGrab.addDismissable(root);
        } else {
            GlobalFocusGrab.removeDismissable(root);
            closeTimer.restart();
        }
    }
    Connections {
        target: GlobalFocusGrab
        function onDismissed() { root.dismissed(); }
    }

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colScrim
        opacity: Math.max(0, 1 + root.offset / Math.max(1, sheet.height))
        MouseArea {
            anchors.fill: parent
            // a tap or a swipe up beside the sheet puts it away
            property real fromY: 0
            onPressed: mouse => fromY = mouse.y
            onReleased: mouse => {
                const up = fromY - mouse.y;
                if (root.open && (Math.abs(up) < 10 || up > 60 * Appearance.effectiveScale)) GlobalFocusGrab.dismiss();
            }
        }
    }

    Rectangle {
        id: sheet
        width: parent.width
        height: root.barHeight + body.height + handle.height
        y: root.offset
        // its content grew or shrank while it was away
        onHeightChanged: if (!root.open && !root.dragging && !slide.running) root.shift = -height
        color: Appearance.colors.colLayer0
        bottomLeftRadius: PhoneConfig.sheetCornerRadius * Appearance.effectiveScale
        bottomRightRadius: bottomLeftRadius

        // a tap between the controls does nothing, rather than reach the scrim and close
        MouseArea { anchors.fill: parent }

        Item {
            id: body
            y: root.barHeight
            width: parent.width
            height: Math.min(root.contentHeight, root.roomHeight)
        }

        Item {
            id: handle
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 22 * Appearance.effectiveScale
            Rectangle {
                anchors.centerIn: parent
                width: 40 * Appearance.effectiveScale
                height: 4 * Appearance.effectiveScale
                radius: height / 2
                color: Appearance.colors.colOutlineVariant
            }
            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -8 * Appearance.effectiveScale
                preventStealing: true
                property real fromY: 0
                onPressed: mouse => fromY = mapToItem(null, 0, mouse.y).y
                onPositionChanged: mouse => { if (pressed && fromY - mapToItem(null, 0, mouse.y).y > 40 * Appearance.effectiveScale) root.dismissed(); }
                onClicked: root.dismissed()
            }
        }
    }
}
