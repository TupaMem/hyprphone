pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import ".."

/** Small lines in a card of the settings: a text and something short at the end of each. */
SegmentedWrapper {
    id: root
    property var lines: [] // [{ text, end }]
    property int most: 30  // the rest is only counted

    readonly property real s: Appearance.effectiveScale
    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + 24 * s
    minHeight: 0
    maxRadius: groupRadius
    orientation: Qt.Vertical
    color: Appearance.m3colors.m3surfaceContainerHigh

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 20 * root.s; rightMargin: 20 * root.s }
        spacing: 8 * root.s
        Repeater {
            model: root.lines.slice(0, root.most)
            RowLayout {
                id: line
                required property var modelData
                spacing: 12 * root.s
                StyledText { Layout.fillWidth: true; text: line.modelData.text; wrapMode: Text.Wrap; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1 }
                StyledText { Layout.alignment: Qt.AlignTop; text: line.modelData.end ?? ""; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
            }
        }
        StyledText {
            visible: root.lines.length > root.most
            text: I18nService.tr("and %1 more").arg(root.lines.length - root.most)
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }
}
