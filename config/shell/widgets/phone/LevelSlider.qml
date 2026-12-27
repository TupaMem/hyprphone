import QtQuick
import "../../core"
import "../../services"
import ".."

/**
 * A slider as thick as a finger. The whole bar is the handle: the value goes to where it
 * is touched and follows from there. With a name it is written on the bar, the number too.
 */
Rectangle {
    id: root

    property real value: 0
    property string icon
    property string name: ""
    // it goes no lower than this
    property real least: 0
    // on a page that scrolls: a finger that goes up or down scrolls and moves nothing here
    property bool scrolls: false
    property color track: Appearance.colors.colLayer3
    signal moved(real value)
    signal released()

    readonly property bool pressed: area.pressed
    readonly property real s: Appearance.effectiveScale
    // while a finger is on it the bar follows the finger, not the device's answer
    property real shown: area.follows ? area.touched : Math.max(0, Math.min(1, value))

    implicitWidth: 56 * s
    implicitHeight: 56 * s
    radius: height / 2
    color: track
    opacity: enabled ? 1 : 0.45

    Behavior on shown { enabled: !area.follows; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    Labels { color: Appearance.colors.colOnLayer3 }
    // The filled part is a window onto a bar with the track's own corners, so that its
    // edge is straight and never sticks out of the corners at low values. What is written
    // on the bar changes its colour with that edge.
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
        Labels { color: Appearance.colors.colOnPrimary }
    }

    component Labels: Item {
        id: labels
        property color color
        width: root.width
        height: root.height
        MaterialSymbol {
            id: symbol
            x: 18 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            iconSize: 24 * root.s
            fill: 1
            color: labels.color
        }
        StyledText {
            visible: root.name !== ""
            anchors { left: symbol.right; leftMargin: 12 * root.s; right: number.left; rightMargin: 8 * root.s; verticalCenter: parent.verticalCenter }
            text: root.name
            elide: Text.ElideRight
            font.weight: Font.Medium
            color: labels.color
        }
        StyledText {
            id: number
            visible: root.name !== ""
            anchors { right: parent.right; rightMargin: 20 * root.s; verticalCenter: parent.verticalCenter }
            text: Math.round(root.shown * 100)
            font.family: Appearance.font.family.numbers
            font.features: { "tnum": 1 }
            color: labels.color
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: !root.scrolls || follows
        property real touched: 0
        property real pressedAt: 0
        property real pressedAtY: 0
        property bool follows: false
        property bool strayed: false // up or down: not a tap
        function follow(mouse) {
            if (root.scrolls) Osd.quiet(); // the level is seen right here
            touched = Math.max(root.least, Math.min(1, mouse.x / width));
            root.moved(touched);
        }
        onPressed: mouse => {
            pressedAt = mouse.x;
            pressedAtY = mouse.y;
            strayed = false;
            follows = !root.scrolls;
            if (follows) follow(mouse);
        }
        onPositionChanged: mouse => {
            if (!follows && Math.abs(mouse.y - pressedAtY) > 8 * root.s) strayed = true;
            else if (!strayed && Math.abs(mouse.x - pressedAt) > 8 * root.s) follows = true;
            if (follows) follow(mouse);
        }
        onReleased: mouse => {
            if (!strayed) follow(mouse); // a tap too
            follows = false;
            root.released();
        }
        onCanceled: follows = false
    }
}
