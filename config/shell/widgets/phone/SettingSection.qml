import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import ".."

/**
 * A heading and the lines under it. `folds` is for what is seldom needed: the lines show
 * after a tap on the heading.
 */
ColumnLayout {
    id: root
    property string symbol
    property string title
    // other words the search finds it by, in English
    property var also: []
    property bool folds: false
    property bool folded: folds
    default property alias lines: body.data

    Layout.fillWidth: true
    Layout.bottomMargin: 16 * Appearance.effectiveScale
    spacing: 8 * Appearance.effectiveScale

    RippleButton {
        Layout.fillWidth: true
        implicitHeight: (root.folds ? 48 : 36) * Appearance.effectiveScale
        buttonRadius: height / 2
        enabled: root.folds
        opacity: 1
        focusPolicy: Qt.NoFocus
        colBackground: "transparent"
        onClicked: root.folded = !root.folded

        RowLayout {
            anchors { fill: parent; leftMargin: 4 * Appearance.effectiveScale; rightMargin: 12 * Appearance.effectiveScale }
            spacing: 12 * Appearance.effectiveScale
            MaterialSymbol { text: root.symbol; iconSize: 24 * Appearance.effectiveScale; color: Appearance.colors.colPrimary }
            StyledText {
                Layout.fillWidth: true
                text: root.title
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.large
                font.family: Appearance.font.family.title
                font.weight: Font.Medium
                color: Appearance.colors.colOnLayer1
            }
            MaterialSymbol {
                visible: root.folds
                text: "expand_more"
                rotation: root.folded ? 0 : 180
                iconSize: 24 * Appearance.effectiveScale
                color: Appearance.colors.colSubtext
                Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }
        }
    }
    ColumnLayout {
        id: body
        visible: !root.folded
        Layout.fillWidth: true
        spacing: 2 * Appearance.effectiveScale
    }
}
