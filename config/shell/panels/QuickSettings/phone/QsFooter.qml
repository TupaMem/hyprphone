import QtQuick
import QtQuick.Layouts
import "../../../core"
import "../../../services"
import "../../../widgets"
import "../../../widgets/phone"

/** Edit, notifications, settings and power, at the bottom of the panel where the thumb is. */
RowLayout {
    id: root
    property bool editMode: false
    signal settings()
    signal power()
    signal notifications()

    spacing: 8 * Appearance.effectiveScale

    PhoneRoundButton {
        symbol: root.editMode ? "check" : "edit"
        toggled: root.editMode
        onClicked: GlobalStates.quickSettingsEditMode = !GlobalStates.quickSettingsEditMode
    }
    StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: 4 * Appearance.effectiveScale
        text: root.editMode ? I18nService.tr("Drag a tile to move it") : ""
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
        wrapMode: Text.Wrap
    }
    PhoneRoundButton {
        visible: root.editMode
        symbol: "restart_alt"
        onClicked: {
            const before = Config.options.quickSettings.toggles;
            QuickToggles.reset();
            SnackbarService.show(I18nService.tr("Tiles are back to the default"), I18nService.tr("Undo"),
                () => QuickToggles.save(before), SnackbarService.undoDuration);
        }
    }
    PhoneRoundButton { visible: !root.editMode; symbol: "notifications"; onClicked: root.notifications() }
    PhoneRoundButton { visible: !root.editMode; symbol: "settings"; onClicked: root.settings() }
    PhoneRoundButton { visible: !root.editMode; symbol: "power_settings_new"; onClicked: root.power() }
}
