pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/** A few values as one row of equal buttons. choices: [{ value, text }] */
RowLayout {
    id: root

    property var choices: []
    property var value
    signal chosen(var value)

    readonly property real s: Appearance.effectiveScale
    spacing: 4 * s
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
