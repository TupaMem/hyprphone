pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/**
 * A setting with a few values: title above, the values as one row of buttons below.
 * choices: [{ value, text }]
 */
SegmentedWrapper {
    id: root

    property string symbol
    property string title
    property string note: ""
    // other words the search finds it by, in English
    property var also: []
    property var choices: []
    property var value
    signal chosen(var value)

    readonly property real s: Appearance.effectiveScale
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 28 * s
    orientation: Qt.Vertical
    maxRadius: groupRadius // alone it is no pill: that would cut into the buttons
    color: Appearance.m3colors.m3surfaceContainerHigh
    opacity: enabled ? 1 : 0.5

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 * root.s }
        spacing: 12 * root.s
        RowLayout {
            spacing: 16 * root.s
            MaterialSymbol { visible: root.symbol !== ""; text: root.symbol; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1 * root.s
                StyledText { Layout.fillWidth: true; text: root.title; wrapMode: Text.WordWrap; color: Appearance.colors.colOnLayer1 }
                StyledText {
                    Layout.fillWidth: true
                    visible: root.note !== ""
                    text: root.note
                    wrapMode: Text.WordWrap
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }
        }
        ChoiceButtons {
            Layout.fillWidth: true
            choices: root.choices
            value: root.value
            onChosen: value => root.chosen(value)
        }
    }
}
