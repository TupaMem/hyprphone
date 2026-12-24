import QtQuick
import "../../../core"
import "../../../widgets"
import "../../../widgets/phone"

/**
 * A slider as thick as a finger. The whole bar is the handle: the value goes to where it
 * is touched and follows from there.
 */
Rectangle {
    id: root

    property real value: 0
    property string icon
    signal moved(real value)

    readonly property real s: Appearance.effectiveScale
    // while a finger is on it the bar follows the finger, not the device's answer
    property real shown: area.pressed ? area.touched : Math.max(0, Math.min(1, value))

    implicitWidth: 56 * s
    implicitHeight: 56 * s
    radius: height / 2
    color: Appearance.colors.colLayer3

    Behavior on shown { enabled: !area.pressed; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    // The filled part is a window onto a bar with the track's own corners, so that its
    // edge is straight and never sticks out of the corners at low values.
    Item {
        clip: true
        width: root.width * root.shown
        height: root.height
        Rectangle {
            width: root.width
            height: root.height
            radius: root.radius
            color: Appearance.colors.colPrimary
        }
    }

    MaterialSymbol {
        x: 18 * root.s
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        iconSize: 24 * root.s
        fill: 1
        color: root.shown > 0.1 ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
    }

    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        property real touched: 0
        function follow(mouse) {
            touched = Math.max(0, Math.min(1, mouse.x / width));
            root.moved(touched);
        }
        onPressed: mouse => follow(mouse)
        onPositionChanged: mouse => { if (pressed) follow(mouse); }
    }
}
