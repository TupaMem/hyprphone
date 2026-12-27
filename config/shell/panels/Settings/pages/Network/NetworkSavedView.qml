import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** The networks the phone knows. A tap opens the details: password, forget. */
ColumnLayout {
    Layout.fillWidth: true
    spacing: 2 * Appearance.effectiveScale

    Repeater {
        model: Network.savedConnections
        SettingRow {
            required property string modelData
            symbol: "wifi"
            title: modelData
            note: Network.activeNetwork?.ssid === modelData ? I18nService.tr("Connected") : ""
            leads: true
            onTapped: root.openSavedDetails(modelData)
        }
    }
    StyledText {
        visible: Network.savedConnections.length === 0
        Layout.fillWidth: true
        Layout.topMargin: 48 * Appearance.effectiveScale
        horizontalAlignment: Text.AlignHCenter
        text: I18nService.tr("No saved networks")
        color: Appearance.colors.colSubtext
    }
}
