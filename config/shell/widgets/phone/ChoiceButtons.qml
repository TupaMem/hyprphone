pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/**
 * A few values as equal buttons, in one row, or in two when the words need it.
 * choices: [{ value, text }] or, for a sign in place of the word, [{ value, symbol }]
 */
GridLayout {
    id: root

    property var choices: []
    property var value
    signal chosen(var value)
    property color colPlain: Appearance.m3colors.m3surfaceContainerLow // of the ones not chosen

    readonly property real s: Appearance.effectiveScale
    // the widest word, and how many of that width fit beside each other
    // (not from this layout's own implicitWidth: that follows from `columns`)
    readonly property var widths: Array.from(children, c => c.implicitWidth ?? 0)
    readonly property real widest: Math.max(0, ...widths)
    readonly property int fit: Math.max(1, Math.floor((width + columnSpacing) / (widest + columnSpacing)))
    readonly property int count: choices.length
    // words of very different length: all in one row, each as wide as it needs
    readonly property bool uneven: fit < count && widths.reduce((sum, w) => sum + w, 0) + columnSpacing * (count - 1) <= width
    columns: fit >= count || uneven || width <= 0 ? Math.max(1, count) : Math.max(1, Math.min(fit, Math.ceil(count / 2)))
    uniformCellWidths: !uneven
    columnSpacing: 4 * s
    rowSpacing: 4 * s

    Repeater {
        model: root.choices
        RippleButton {
            id: choice
            required property var modelData
            readonly property bool current: modelData.value === root.value
            Layout.fillWidth: true
            implicitHeight: 48 * root.s
            buttonRadius: current ? height / 2 : Appearance.rounding.small
            focusPolicy: Qt.NoFocus
            colBackground: current ? Appearance.colors.colPrimary : root.colPlain
            onClicked: root.chosen(modelData.value)
            leftPadding: 8 * root.s
            rightPadding: 8 * root.s
            contentItem: Item {
                implicitWidth: choice.modelData.symbol ? sign.implicitWidth : label.implicitWidth
                MaterialSymbol {
                    id: sign
                    anchors.centerIn: parent
                    visible: !!choice.modelData.symbol
                    text: choice.modelData.symbol ?? ""
                    iconSize: 24 * root.s
                    color: choice.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                }
                StyledText {
                    id: label
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width)
                    elide: Text.ElideRight
                    text: choice.modelData.text ?? ""
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: choice.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                }
            }
        }
    }
}
