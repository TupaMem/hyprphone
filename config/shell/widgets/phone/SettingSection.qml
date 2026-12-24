import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/** A heading and the lines under it. */
ColumnLayout {
    id: root
    property string symbol
    property string title
    default property alias lines: body.data

    Layout.fillWidth: true
    Layout.bottomMargin: 16 * Appearance.effectiveScale
    spacing: 12 * Appearance.effectiveScale

    RowLayout {
        spacing: 12 * Appearance.effectiveScale
        MaterialSymbol { text: root.symbol; iconSize: 24 * Appearance.effectiveScale; color: Appearance.colors.colPrimary }
        StyledText {
            Layout.fillWidth: true
            text: root.title
            font.pixelSize: Appearance.font.pixelSize.large
            font.family: Appearance.font.family.title
            font.weight: Font.Medium
            color: Appearance.colors.colOnLayer1
        }
    }
    ColumnLayout {
        id: body
        Layout.fillWidth: true
        spacing: 2 * Appearance.effectiveScale
    }
}
