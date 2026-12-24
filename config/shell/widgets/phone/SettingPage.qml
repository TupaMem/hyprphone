import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../core"
import ".."

/** A page of Settings: a title, a line about it, and its sections below each other. */
Flickable {
    id: root
    property string title
    property string note: ""
    default property alias sections: column.data

    contentHeight: column.implicitHeight + 48 * Appearance.effectiveScale
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: StyledScrollBar {}

    ColumnLayout {
        id: column
        width: root.width - 12 * Appearance.effectiveScale
        spacing: 12 * Appearance.effectiveScale
        ColumnLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 12 * Appearance.effectiveScale
            spacing: 4 * Appearance.effectiveScale
            StyledText {
                text: root.title
                font.pixelSize: Appearance.font.pixelSize.huge
                font.family: Appearance.font.family.title
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.fillWidth: true
                visible: root.note !== ""
                text: root.note
                wrapMode: Text.WordWrap
                color: Appearance.colors.colSubtext
            }
        }
    }
}
