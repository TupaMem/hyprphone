import QtQuick
import "../core"
import "../services"

// hyprphone: where a top sheet (notifications, quick settings) is. It comes down with the
// finger, its lower edge under it, goes back up with a swipe below it, and settles from
// wherever the finger let go. Also takes the touches below the sheet.
MouseArea {
    id: root

    required property Item sheet
    required property bool isOpen
    required property bool rightHalf  // the half of the status bar it is pulled from
    signal opened()
    signal dismissed()

    readonly property real closedY: -sheet.height - sheet.y - 40 * Appearance.effectiveScale
    readonly property bool dragging: PhoneConfig.enabled && DrawerPull.kind === "top" && !isOpen && (DrawerPull.side > 0.5) === rightHalf
    readonly property bool moving: dragging || slide.running
    property real shift: closedY
    readonly property real offset: dragging ? follow() : shift

    function follow(): real {
        return Math.max(closedY, Math.min(0, DrawerPull.fingerY * PhoneConfig.screenHeight - sheet.height - sheet.y));
    }
    function settle(): void {
        slide.to = isOpen ? 0 : closedY;
        slide.restart();
    }
    onIsOpenChanged: settle()
    // its content grew or shrank while it was away
    onClosedYChanged: if (!isOpen && !moving) shift = closedY

    NumberAnimation {
        id: slide
        target: root; property: "shift"; duration: 280
        easing.type: Easing.OutCubic
    }

    Connections {
        target: DrawerPull
        function onTopReleased(y, speed) {
            if (!root.dragging) return;
            root.shift = root.follow();
            // down is negative
            if (speed < -0.35 || (speed < 0.35 && y > 0.25)) root.opened();
            else root.settle();
        }
    }

    property real pressY: 0
    onPressed: mouse => pressY = mouse.y
    onPositionChanged: mouse => { if (isOpen) shift = Math.min(0, mouse.y - pressY) }
    onCanceled: settle()
    onReleased: mouse => {
        if (!isOpen) return;
        const up = pressY - mouse.y;
        if (Math.abs(up) < 10 || up > 60 * Appearance.effectiveScale) root.dismissed();
        else settle();
    }
}
