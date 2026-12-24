import QtQuick
import "../../../core"
import "../../../services"

/**
 * What every quick settings layout has in common with its host (PhoneQuickSettings):
 * these signals, the levels, and implicitHeight as the height it needs.
 */
Item {
    id: root
    property bool editMode: false
    // Room to draw in; a layout that fills the screen uses all of it
    property real available: 0
    readonly property real s: Appearance.effectiveScale
    readonly property QsLevels levels: QsLevels {}

    signal openPage(string page)
    signal closeThen(var action)

    function openSettings() { root.closeThen(() => GlobalStates.activateSettings()); }
    function openPowerMenu() { root.closeThen(() => { GlobalStates.sessionOpen = true; }); }
}
