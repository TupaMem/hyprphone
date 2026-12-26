import "../../core"
import "../../widgets"
import "../../widgets/phone"
import QtQuick

/** One level (brightness, microphone, player) as a slider that can be dragged. */
Item {
    id: root

    property real value: 0
    property string icon: ""
    property string name: ""
    property real least: 0
    signal moved(real value)

    readonly property real s: Appearance.effectiveScale
    implicitHeight: 72 * s

    StyledRectangularShadow { target: card; z: -1 }
    Rectangle {
        id: card
        anchors.fill: parent
        radius: height / 2
        color: Appearance.m3colors.m3surfaceContainer
        LevelSlider {
            anchors { fill: parent; margins: 8 * root.s }
            value: root.value
            icon: root.icon
            name: root.name
            least: root.least
            onMoved: value => root.moved(value)
        }
    }
}
