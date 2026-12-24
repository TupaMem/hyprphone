import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/** A setting moved along a line, 0 .. 1. */
SegmentedWrapper {
    id: root
    property string symbol
    property string title
    property real value: 0
    property string valueText: `${Math.round(value * 100)}%`
    signal moved(real value)

    readonly property real s: Appearance.effectiveScale
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 24 * s
    orientation: Qt.Vertical
    color: Appearance.m3colors.m3surfaceContainerHigh

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16 * root.s; rightMargin: 16 * root.s }
        spacing: 8 * root.s
        RowLayout {
            spacing: 16 * root.s
            MaterialSymbol { visible: root.symbol !== ""; text: root.symbol; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
            StyledText { Layout.fillWidth: true; text: root.title; color: Appearance.colors.colOnLayer1 }
            StyledText { text: root.valueText; color: Appearance.colors.colSubtext }
        }
        StyledSlider {
            Layout.fillWidth: true
            stopIndicatorValues: []
            value: root.value
            onMoved: root.moved(value)
        }
    }
}
