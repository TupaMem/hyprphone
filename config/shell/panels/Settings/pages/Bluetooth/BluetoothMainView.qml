import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

import Quickshell.Bluetooth

ColumnLayout {
    id: main
    Layout.fillWidth: true
    spacing: 12 * Appearance.effectiveScale

    SettingSection {
        symbol: "bluetooth"
        title: I18nService.tr("Bluetooth")

        SwitchRow {
            symbol: BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
            title: I18nService.tr("Enable Bluetooth")
            on: BluetoothStatus.enabled
            onFlip: BluetoothStatus.toggle()
        }
        SettingRow {
            symbol: "add"
            title: I18nService.tr("Pair new device")
            visible: BluetoothStatus.enabled
            leads: true
            onTapped: root.openPairView()
        }
    }
    SettingSection {
        symbol: "devices"
        title: I18nService.tr("Saved devices")
        visible: BluetoothStatus.enabled && known.count > 0

        Repeater {
            id: known
            model: [...BluetoothStatus.connectedDevices, ...BluetoothStatus.pairedButNotConnectedDevices]
            SettingRow {
                required property var modelData
                symbol: BluetoothStatus.deviceTypeIcon(modelData)
                title: modelData.name || modelData.address
                note: modelData.connected ? I18nService.tr("Connected") + (modelData.batteryAvailable ? ` · ${Math.round(modelData.battery * 100)}%` : "")
                    : modelData.state === BluetoothDeviceState.Connecting ? I18nService.tr("Connecting...")
                    : modelData.pairing ? I18nService.tr("Pairing...")
                    : modelData.paired || modelData.trusted ? I18nService.tr("Paired") : I18nService.tr("Available")
                leads: true
                onTapped: root.openDetails(modelData)
            }
        }
    }
}
