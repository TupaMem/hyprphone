import QtQuick

/**
 * A convenience MouseArea for handling drag events.
 * 100% Adapted from the 'ii' source port for robust interaction.
 */
MouseArea {
    id: root
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton

    property bool interactive: true
    property bool automaticallyReset: true
    readonly property real dragDiffX: _dragDiffX
    readonly property real dragDiffY: _dragDiffY
    property real startX: 0
    property real startY: 0
    property real regionTopLeftX: Math.min(startX, startX + _dragDiffX)
    property real regionTopLeftY: Math.min(startY, startY + _dragDiffY)
    property real regionWidth: Math.abs(_dragDiffX)
    property real regionHeight: Math.abs(_dragDiffY)

    signal dragPressed(diffX: real, diffY: real)
    signal dragReleased(diffX: real, diffY: real)
    
    property bool dragging: false
    property real _dragDiffX: 0
    property real _dragDiffY: 0

    // hyprphone: where the finger is on the screen. This area is often part of what it drags;
    // measured in its own coordinates the drag got half the way and shook on every step.
    property point grip
    function drawn(mouse): point {
        const at = root.mapToItem(null, mouse.x, mouse.y);
        return Qt.point(at.x - root.grip.x, at.y - root.grip.y);
    }

    // hyprphone: the finger's speed to the right at the lift, px per second
    property real speedX: 0
    Speedometer { id: meter }
    // whether what follows the finger should fly off: pulled far enough, or flicked
    function flung(diffX: real, threshold: real): bool {
        if (Math.abs(diffX) > threshold) return diffX * root.speedX > -300 * Math.abs(diffX);
        return Math.abs(diffX) > threshold / 4 && diffX * root.speedX > 700 * Math.abs(diffX);
    }
    // How what was let go flies `distance` further: a time, and a curve that begins at the
    // finger's speed (Easing.BezierSpline).
    function flightTime(distance: real): int {
        return Math.max(160, Math.min(340, 1500 * distance / Math.max(1, Math.abs(root.speedX))));
    }
    function flightCurve(distance: real): list<real> {
        const slope = Math.abs(root.speedX) * root.flightTime(distance) / 1000 / Math.max(1, distance);
        return [0.35, 0.35 * Math.min(2.8, slope), 0.65, 1, 1, 1];
    }

    // hyprphone: a tap; a finger never rests to the pixel, so a little way is still one
    signal tapped(at: point)
    property real slop: 10
    property bool moved: false

    function resetDrag() {
        _dragDiffX = 0
        _dragDiffY = 0
    }

    onPressed: (mouse) => {
        if (!root.interactive) {
            if (mouse.button === Qt.LeftButton) {
                mouse.accepted = false;
            }
            return;
        }
        if (mouse.button === Qt.LeftButton) {
            startX = mouse.x
            startY = mouse.y
            root.grip = root.mapToItem(null, mouse.x, mouse.y);
            root.speedX = 0;
            root.moved = false;
            meter.reset(0);
        }
    }
    onReleased: (mouse) => {
        if (!root.interactive) {
            return;
        }
        dragging = false
        root.speedX = meter.speed();
        root.dragReleased(_dragDiffX, _dragDiffY);
        if (root.automaticallyReset) {
            root.resetDrag();
        }
    }
    onPositionChanged: (mouse) => {
        if (!root.interactive) {
            return;
        }
        if (mouse.buttons & Qt.LeftButton) {
            const moved = root.drawn(mouse);
            root._dragDiffX = moved.x
            root._dragDiffY = moved.y
            if (Math.abs(moved.x) > root.slop || Math.abs(moved.y) > root.slop) root.moved = true;
            meter.add(root._dragDiffX);
            root.dragPressed(_dragDiffX, _dragDiffY);
            root.dragging = true;
        }
    }
    onClicked: (mouse) => {
        if (root.interactive && mouse.button === Qt.LeftButton && !root.moved) root.tapped(Qt.point(mouse.x, mouse.y));
    }
    onCanceled: (mouse) => {
        if (!root.interactive) {
            return;
        }
        released(mouse);
    }
}
