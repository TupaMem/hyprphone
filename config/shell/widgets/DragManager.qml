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

    // hyprphone: the finger's speed to the right at the lift, px per second
    property real speedX: 0
    Speedometer { id: meter }
    // whether what follows the finger should fly off: pulled far enough, or flicked
    function flung(diffX: real, threshold: real): bool {
        if (Math.abs(diffX) > threshold) return diffX * root.speedX > -300 * Math.abs(diffX);
        return Math.abs(diffX) > threshold / 4 && diffX * root.speedX > 700 * Math.abs(diffX);
    }
    // how long an OutCubic takes over `distance` so that it starts at the finger's speed
    function flightTime(distance: real): int {
        return Math.max(140, Math.min(320, 3000 * distance / Math.max(1, Math.abs(root.speedX))));
    }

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
            root.speedX = 0;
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
            root._dragDiffX = mouse.x - startX
            root._dragDiffY = mouse.y - startY
            meter.add(root._dragDiffX);
            root.dragPressed(_dragDiffX, _dragDiffY);
            root.dragging = true;
        }
    }
    onCanceled: (mouse) => {
        if (!root.interactive) {
            return;
        }
        released(mouse);
    }
}
