import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: main
    Layout.fillWidth: true
    spacing: 12 * Appearance.effectiveScale

    readonly property var others: Network.friendlyWifiNetworks.filter(n => !n.active)
    function bars(strength) { return strength >= 60 ? "wifi" : strength >= 30 ? "wifi_2_bar" : "wifi_1_bar"; }

    SettingSection {
        id: wifi
        symbol: "wifi"
        title: I18nService.tr("Wi-Fi")

        SwitchRow {
            symbol: Network.wifiEnabled ? "wifi" : "wifi_off"
            title: I18nService.tr("Enable WiFi")
            on: Network.wifiEnabled
            onFlip: Network.toggleWifi()
        }
        SettingRow {
            readonly property var network: Network.activeNetwork
            visible: Network.wifiEnabled && network !== null
            symbol: main.bars(network?.strength ?? 0)
            title: network?.ssid ?? ""
            note: I18nService.tr("Connected")
            leads: true
            onTapped: root.openDetails(network)
            MaterialSymbol { visible: (Network.activeNetwork?.priority ?? 0) > 0; text: "push_pin"; fill: 1; iconSize: 20 * Appearance.effectiveScale; color: Appearance.colors.colSubtext }
        }
    }

    SettingSection {
        symbol: "wifi_find"
        title: I18nService.tr("Available Networks")
        visible: Network.wifiEnabled

        SettingRow {
            symbol: Network.wifiScanning ? "close" : "refresh"
            title: Network.wifiScanning ? I18nService.tr("Looking for networks…") : I18nService.tr("Look again")
            onTapped: Network.wifiScanning ? Network.cancelRescanWifi() : Network.rescanWifi()
            MaterialLoadingIndicator { visible: Network.wifiScanning; loading: visible; implicitSize: 36 * Appearance.effectiveScale }
        }
        Repeater {
            model: main.others
            SettingRow {
                required property var modelData
                symbol: main.bars(modelData.strength)
                title: modelData.ssid
                note: modelData.isSaved ? I18nService.tr("Saved") : modelData.isSecure ? I18nService.tr("Secured") : I18nService.tr("Open")
                onTapped: {
                    if (modelData.isSaved || !modelData.isSecure) Network.connectToWifiNetwork(modelData);
                    else root.openPassword(modelData);
                }
                MaterialSymbol { visible: modelData.isSecure; text: "lock"; iconSize: 20 * Appearance.effectiveScale; color: Appearance.colors.colSubtext }
            }
        }
        SettingRow {
            symbol: "add"
            title: I18nService.tr("Add network")
            onTapped: GlobalStates.addNetworkDialogOpen = true
        }
        SettingRow {
            symbol: "history"
            title: I18nService.tr("Saved Networks")
            leads: true
            onTapped: root.currentView = "saved"
        }
    }

    NetworkMobile {}
}
