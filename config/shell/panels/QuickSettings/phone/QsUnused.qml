import QtQuick
import "../../../core"
import "../../../services"
import "../../../widgets"

/** Edit mode: the tiles that are not in the list, one tap to add. */
Column {
    id: root
    property var hiddenTypes: []
    readonly property var types: QuickToggles.unused.filter(t => !hiddenTypes.includes(t))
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
        list: root.types.map(type => ({ type: type, size: 1 }))
    }
}
