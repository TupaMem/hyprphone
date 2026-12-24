import QtQuick
import "../../../core"
import "../../../widgets"

/**
 * A slider as thick as a finger, lying or standing. The whole bar is the handle: the
 * value goes to where it is touched and follows from there.
 */
Rectangle {
    id: root

    property bool vertical: false
    property real value: 0
    property string icon
    signal moved(real value)

    readonly property real s: Appearance.effectiveScale
    // while a finger is on it the bar follows the finger, not the device's answer
    property real shown: area.pressed ? area.touched : Math.max(0, Math.min(1, value))

    implicitWidth: 56 * s
    implicitHeight: 56 * s
    radius: Math.min(width, height) * (vertical ? 0.36 : 0.5)
    color: Appearance.colors.colLayer3
    clip: false

    Behavior on shown { enabled: !area.pressed; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    // The filled part is a window onto a bar with the track's own corners, so that its
    // edge is straight and never sticks out of the corners at low values.
    Item {
        clip: true
        x: 0
        y: root.vertical ? root.height - height : 0
        width: root.vertical ? root.width : root.width * root.shown
        height: root.vertical ? root.height * root.shown : root.height
        Rectangle {
            y: -parent.y
            width: root.width
            height: root.height
            radius: root.radius
            color: Appearance.colors.colPrimary
        }
    }

    MaterialSymbol {
        readonly property bool covered: root.shown > (root.vertical ? 0.16 : 0.1)
        x: root.vertical ? (root.width - width) / 2 : 18 * root.s
        y: root.vertical ? root.height - height - 16 * root.s : (root.height - height) / 2
        text: root.icon
        iconSize: 24 * root.s
        fill: 1
        color: covered ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
    }

    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        property real touched: 0
        function follow(mouse) {
            const v = root.vertical ? 1 - mouse.y / height : mouse.x / width;
            touched = Math.max(0, Math.min(1, v));
            root.moved(touched);
        }
        onPressed: mouse => follow(mouse)
        onPositionChanged: mouse => { if (pressed) follow(mouse); }
    }
}
