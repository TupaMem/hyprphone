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
    property var choices: []
    property var value
    signal chosen(var value)

    readonly property real s: Appearance.effectiveScale
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 28 * s
    orientation: Qt.Vertical
    color: Appearance.m3colors.m3surfaceContainerHigh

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
        RowLayout {
            Layout.fillWidth: true
            spacing: 4 * root.s
            uniformCellSizes: true
            Repeater {
                model: root.choices
                RippleButton {
                    id: choice
                    required property var modelData
                    readonly property bool current: modelData.value === root.value
                    Layout.fillWidth: true
                    implicitHeight: 44 * root.s
                    buttonRadius: current ? height / 2 : 12 * root.s
                    focusPolicy: Qt.NoFocus
                    colBackground: current ? Appearance.colors.colPrimary : Appearance.m3colors.m3surfaceContainerLow
                    onClicked: root.chosen(modelData.value)
                    contentItem: Item {
                        StyledText {
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width)
                            elide: Text.ElideRight
                            text: choice.modelData.text
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: choice.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }
    }
}
