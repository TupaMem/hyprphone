import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/**
 * The words of a settings line: its name and, below, what it does. In a RowLayout it takes
 * the room that the control leaves and wraps, so a long name never runs under the control.
 */
ColumnLayout {
    id: root
    property string title
    property string note: ""

    Layout.fillWidth: true
    Layout.topMargin: 10 * Appearance.effectiveScale
    Layout.bottomMargin: 10 * Appearance.effectiveScale
    spacing: 1 * Appearance.effectiveScale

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
