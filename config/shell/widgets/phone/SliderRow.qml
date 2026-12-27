import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/** A setting moved along a line, 0 .. 1. */
SegmentedWrapper {
    id: root
    property string symbol
    property string title
    property string picture: "" // an app's icon in place of the symbol
    property var also: []
    property real value: 0
    property string valueText: `${Math.round(value * 100)}%`
    signal moved(real value)

    readonly property real s: Appearance.effectiveScale
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 24 * s
    orientation: Qt.Vertical
    color: Appearance.m3colors.m3surfaceContainerHigh
    opacity: enabled ? 1 : 0.5

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16 * root.s; rightMargin: 16 * root.s }
        spacing: 8 * root.s
        RowLayout {
            spacing: 16 * root.s
            Image {
                id: picture
                visible: status === Image.Ready
                Layout.preferredWidth: 24 * root.s
                Layout.preferredHeight: 24 * root.s
                source: root.picture
                sourceSize: Qt.size(48 * root.s, 48 * root.s)
            }
            MaterialSymbol { visible: root.symbol !== "" && !picture.visible; text: root.symbol; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
            StyledText { Layout.fillWidth: true; text: root.title; elide: Text.ElideRight; color: Appearance.colors.colOnLayer1 }
            StyledText { text: root.valueText; color: Appearance.colors.colSubtext }
        }
        LevelSlider {
            Layout.fillWidth: true
            implicitHeight: 40 * root.s
            scrolls: true
            track: Appearance.m3colors.m3secondaryContainer
            value: root.value
            onMoved: value => root.moved(value)
        }
    }
}
