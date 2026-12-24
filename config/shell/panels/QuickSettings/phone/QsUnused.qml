import QtQuick
import "../../../core"
import "../../../services"
import "../../../widgets"
import "../../../widgets/phone"
import "../../../core/functions/quickToggles.js" as Tiles

/** Edit mode: the tiles that are not in the list, one tap to add. */
Column {
    id: root
    readonly property var types: QuickToggles.unused
    visible: types.length > 0
    spacing: 14 * Appearance.effectiveScale

    StyledText {
        text: I18nService.tr("Available")
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: Font.DemiBold
        color: Appearance.colors.colSubtext
    }
    QsTileGrid {
        width: parent.width
        editMode: true
        listed: false
        cells: Tiles.packSmall(root.types, columns)
    }
}
