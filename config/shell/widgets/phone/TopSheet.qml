import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../services"
import ".."

/**
 * A sheet that slides down from behind the status bar: quick settings and notifications.
 * It is as high as its content, up to the whole screen; a tap beside it or a swipe up on
 * the handle or beside it, which it follows, puts it away. The content goes below the bar
 * and above the handle.
 */
PanelWindow {
    id: root

    required property var modelData
    property string name
    // a swipe up anywhere on the sheet puts it away, not only on its handle
    property bool swipeAnywhere: false
    // ... except where it starts on something that scrolls: the swipe is that list's
    property bool onList: false
    function scrolls(item: Item, at: point): bool {
        const p = item.mapFromItem(null, at.x, at.y);
        if (!item.visible || item.clip && !item.contains(p)) return false;
        if (item.contentY !== undefined && item.contentHeight > item.height + 1 && item.contains(p)) return true;
        return item.children.some(c => root.scrolls(c, at));
    }
    property bool open: false
    // what the content wants; it gets at most `roomHeight`
    property real contentHeight: 0
    readonly property real roomHeight: height - barHeight - handle.height
    readonly property real barHeight: Appearance.sizes.statusBarHeightCurrent
    default property alias content: body.data

    signal dismissed()

    // hyprphone: the finger on the status bar pulls its half's sheet down (DrawerPull);
    // not the calendar or the wallpapers, which are sheets too
    property bool pullable: false // by either half of the status bar
    property string alias // a second name the desktop may pull it by
    signal pulledOpen(bool right)
    readonly property bool dragging: DrawerPull.kind === "top" && !open
        && (DrawerPull.target !== "" ? DrawerPull.target === name || DrawerPull.target === alias : pullable)
    // the open sheet, pulled down once more or back up, may change its content before it
    // closes: then the finger's way (px, down positive) is the content's
    property bool stretchDown: false
    property bool stretchUp: false
    property bool stretching: false
    signal stretchStarted()
    signal stretch(real dy)
    signal stretched(real dy, real speed)
    property real stretchedBy: 0
    // A pull from the status bar over the open sheet. Taken up only as the finger moves:
    // the pull that opened the sheet ends while it is still going by its name.
    property bool pulledAgain: false
    Connections {
        target: DrawerPull
        function onFingerYChanged() {
            if (DrawerPull.kind !== "top" || DrawerPull.target !== "") return;
            if (!root.pulledAgain) {
                if (!root.open || !root.stretchDown) return;
                root.pulledAgain = root.stretching = true;
                root.stretchStarted();
            }
            root.stretch((DrawerPull.fingerY - DrawerPull.startY) * PhoneConfig.screenHeight);
        }
    }
    function follow(): real {
        // from the status bar the edge is under the finger; from the desktop it goes by the travel
        const from = DrawerPull.target !== "" ? DrawerPull.startY : 0;
        const at = (DrawerPull.fingerY - from) * PhoneConfig.screenHeight - sheet.height;
        // all the way out it only gives way a little
        return at <= 0 ? Math.max(-sheet.height, at) : 24 * (1 - 1 / (1 + at / 120));
    }
    // where the sheet is, 0 down
    readonly property real offset: slide.value
    Spring { id: slide; to: -sheet.height; response: 0.42; damping: 0.85 }
    readonly property real finger: dragging ? follow() : 0
    onFingerChanged: if (dragging) slide.hold(finger)
    onDraggingChanged: if (dragging) slide.grab(follow(), false)
    onOffsetChanged: if (visible) MotionLog.note("sheet." + name, offset + sheet.height)
    function settle(): void { slide.glideTo(open ? 0 : -sheet.height); }
    Connections {
        target: DrawerPull
        function onTopReleased(y, speed) {
            if (root.pulledAgain) {
                root.pulledAgain = root.stretching = false;
                root.stretched((y - DrawerPull.startY) * PhoneConfig.screenHeight, -speed * PhoneConfig.screenHeight);
                return;
            }
            if (!root.dragging) return;
            slide.release(-speed * PhoneConfig.screenHeight);
            // the faster the swipe down, the shorter it may be: 150 px at rest, 10 from 400 px/s
            const travel = (y - (DrawerPull.target !== "" ? DrawerPull.startY : 0)) * PhoneConfig.screenHeight;
            const down = -speed * PhoneConfig.screenHeight;
            if (down > -200 && travel >= Math.max(10, 150 - 0.35 * down)) root.pulledOpen(DrawerPull.target !== "" ? DrawerPull.target === root.name : DrawerPull.side > 0.5);
            else root.settle();
        }
    }
    // the open sheet under a finger on its handle or beside it, from `pushedFrom` up
    property real pushedFrom: 0
    Speedometer { id: pushSpeed }
    function push(y: real): void {
        const dy = y - root.pushedFrom, up = Math.min(0, dy);
        if (!slide.held && !root.stretching && root.open && Math.abs(dy) > 4 * Appearance.effectiveScale
                && (dy > 0 ? root.stretchDown : root.stretchUp)) {
            root.stretching = true;
            pushSpeed.reset(dy);
            root.stretchStarted();
        }
        if (root.stretching) {
            root.stretchedBy = dy;
            pushSpeed.add(dy);
            root.stretch(dy);
            return;
        }
        if (!slide.held) {
            if (!root.open || up > -4 * Appearance.effectiveScale) return;
            slide.grab(up, false);
            pushSpeed.reset(up);
        }
        slide.hold(up);
        pushSpeed.add(up);
    }
    // whether the finger was moving it
    function endPush(): bool {
        if (root.stretching) {
            root.stretching = false;
            root.stretched(root.stretchedBy, pushSpeed.speed());
            return true;
        }
        if (!slide.held || root.dragging) return false;
        const v = pushSpeed.speed(), flick = 0.35 * root.height;
        MotionLog.note("release", -v);
        slide.release(v);
        if (root.open && v < flick && (v < -flick || slide.to < -40 * Appearance.effectiveScale)) root.dismissed();
        else root.settle();
        return true;
    }

    screen: modelData
    // on its way out it lets the next swipe through to the desktop
    mask: open ? null : noInput
    Region { id: noInput }
    visible: open || dragging || slide.running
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

    onOpenChanged: {
        settle();
        if (open) {
            GlobalFocusGrab.addDismissable(root);
        } else {
            GlobalFocusGrab.removeDismissable(root);
        }
    }
    Connections {
        target: GlobalFocusGrab
        function onDismissed() { root.dismissed(); }
    }

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colScrim
        opacity: Math.max(0, Math.min(1, 1 + root.offset / Math.max(1, sheet.height)))
        MouseArea {
            anchors.fill: parent
            // a tap or a swipe up beside the sheet puts it away
            onPressed: mouse => root.pushedFrom = mouse.y
            onPositionChanged: mouse => { if (pressed) root.push(mouse.y); }
            onReleased: mouse => {
                if (!root.endPush() && root.open && Math.abs(root.pushedFrom - mouse.y) < 10) GlobalFocusGrab.dismiss();
            }
            onCanceled: root.endPush()
        }
    }

    Rectangle {
        id: sheet
        width: parent.width
        height: root.barHeight + body.height + handle.height
        y: root.offset
        // its content grew or shrank while it was away
        onHeightChanged: if (!root.open && !root.dragging && !slide.running) slide.jump(-height)
        color: Appearance.colors.colLayer0
        bottomLeftRadius: PhoneConfig.sheetCornerRadius * Appearance.effectiveScale
        bottomRightRadius: bottomLeftRadius

        // when it swings a little past its place there is no gap above it
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.top }
            height: 40
            color: parent.color
        }

        // passive, and on top: below the content it would hear nothing of a press
        Item {
            anchors.fill: parent
            z: 1
            PointHandler {
                enabled: root.swipeAnywhere
                onActiveChanged: if (active) root.onList = root.scrolls(body, point.scenePosition)
            }
        }
        DragHandler {
            enabled: root.swipeAnywhere && root.open && !root.onList
            target: null
            xAxis.enabled: false
            onActiveChanged: {
                if (active) root.pushedFrom = centroid.scenePressPosition.y;
                else root.endPush();
            }
            onCentroidChanged: if (active) root.push(centroid.scenePosition.y)
        }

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
                property bool pushed: false
                onPressed: mouse => { root.pushedFrom = mapToItem(null, 0, mouse.y).y; pushed = false; }
                onPositionChanged: mouse => { if (pressed) root.push(mapToItem(null, 0, mouse.y).y); }
                onReleased: pushed = root.endPush()
                onCanceled: root.endPush()
                onClicked: if (!pushed) root.dismissed()
            }
        }
    }
}
