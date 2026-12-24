import QtQuick
import "../../../core"
import "../../../widgets"

RippleButton {
    id: root
    property string symbol
    property bool filled: true

    implicitWidth: 48 * Appearance.effectiveScale
    implicitHeight: implicitWidth
    buttonRadius: height / 2
    focusPolicy: Qt.NoFocus
    colBackground: filled ? Appearance.colors.colLayer3 : "transparent"
    colBackgroundToggled: Appearance.colors.colPrimary

    contentItem: Item {
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.symbol
            iconSize: 24 * Appearance.effectiveScale
            fill: root.toggled ? 1 : 0
            color: root.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
        }
    }
}
