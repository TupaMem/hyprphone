import QtQuick
import "../../widgets"
import "../../core"
import "../../services"

/**
 * hyprphone: what is searched, as a row of chips under the field. None chosen: apps,
 * settings and actions together. See `modes` in services/LauncherSearch.qml.
 */
ListView {
    id: root
    orientation: ListView.Horizontal
    spacing: 8 * Appearance.effectiveScale
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    model: LauncherSearch.modes
    // the chosen one is seen, also when its sign was typed
    readonly property int chosen: LauncherSearch.modes.indexOf(LauncherSearch.mode)
    onChosenChanged: if (chosen >= 0) positionViewAtIndex(chosen, ListView.Contain)
    onVisibleChanged: if (visible) positionViewAtBeginning()

    delegate: RippleButton {
        id: chip
        required property var modelData
        readonly property bool chosen: LauncherSearch.mode?.id === modelData.id
        height: root.height
        implicitWidth: row.implicitWidth + 28 * Appearance.effectiveScale
        buttonRadius: height / 2
        focusPolicy: Qt.NoFocus // the field keeps the keyboard
        colBackground: chosen ? Appearance.m3colors.m3secondaryContainer : Appearance.m3colors.m3surfaceContainerHigh
        onClicked: LauncherSearch.chooseMode(modelData.id)

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8 * Appearance.effectiveScale
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.chosen ? "close" : chip.modelData.icon
                iconSize: 18 * Appearance.effectiveScale
                color: label.color
            }
            StyledText {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: chip.modelData.name
                font.pixelSize: Appearance.font.pixelSize.small
                color: chip.chosen ? Appearance.m3colors.m3onSecondaryContainer : Appearance.m3colors.m3onSurface
            }
        }
    }
}
