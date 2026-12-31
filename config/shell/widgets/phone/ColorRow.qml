pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/** One of the theme's colours. */
SegmentedWrapper {
    id: root
    property string symbol: "palette"
    property string title
    property var also: []
    property var colors: ["primary", "secondary", "tertiary", "error", "surface", "onSurface", "onLayer1"]
    property var paint: null // name => color, where a name does not mean the theme's own
    property string value
    signal chosen(string value)

    readonly property real s: Appearance.effectiveScale
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 24 * s
    orientation: Qt.Vertical
    maxRadius: groupRadius
    color: Appearance.m3colors.m3surfaceContainerHigh

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 * root.s }
        spacing: 6 * root.s
        RowLayout {
            spacing: 16 * root.s
            MaterialSymbol { text: root.symbol; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
            StyledText { Layout.fillWidth: true; text: root.title; color: Appearance.colors.colOnLayer1 }
        }
        RowLayout {
            spacing: 0
            Repeater {
                model: root.colors
                Item {
                    id: place
                    required property string modelData
                    Layout.fillWidth: true
                    implicitHeight: dot.implicitHeight
                    ColorPickerButton {
                        id: dot
                        anchors.centerIn: parent
                        colorString: place.modelData
                        Binding on buttonColor { when: root.paint !== null; value: root.paint?.(place.modelData) ?? "white" }
                        isHighlighted: root.value === place.modelData
                        onClicked: root.chosen(place.modelData)
                    }
                }
            }
        }
    }
}
