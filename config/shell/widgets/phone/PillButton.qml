import QtQuick
import "../../core"
import ".."

/** A button with a word on it, as wide as the word. */
RippleButton {
    id: root
    property bool primary: false
    readonly property real s: Appearance.effectiveScale
    implicitHeight: 44 * s
    leftPadding: 20 * s
    rightPadding: 20 * s
    buttonRadius: height / 2
    focusPolicy: Qt.NoFocus
    colBackground: primary ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
    contentItem: Item {
        implicitWidth: label.implicitWidth
        StyledText {
            id: label
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width)
            elide: Text.ElideRight
            text: root.buttonText
            font.weight: Font.Medium
            color: root.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
        }
    }
}
