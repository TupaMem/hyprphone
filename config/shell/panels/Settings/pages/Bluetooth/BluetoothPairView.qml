import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

import Quickshell.Bluetooth

/** Devices nearby. The phone looks for them, and can be found itself, while this shows. */
SettingSection {
    id: pair
    symbol: "bluetooth_searching"
    title: I18nService.tr("Available devices")
    readonly property bool looking: BluetoothStatus.enabled && (Bluetooth.defaultAdapter?.discovering ?? false)

    onVisibleChanged: if (visible && BluetoothStatus.enabled) BluetoothStatus.startDiscovery()

    SettingRow {
        symbol: "smartphone"
        title: I18nService.tr("Device name")
        note: Bluetooth.defaultAdapter?.name || I18nService.tr("Unknown")
        tappable: false
    }
    SettingRow {
        symbol: pair.looking ? "close" : "refresh"
        title: pair.looking ? I18nService.tr("Looking for devices…") : I18nService.tr("Look again")
        onTapped: pair.looking ? BluetoothStatus.stopDiscovery() : BluetoothStatus.startDiscovery()
        MaterialLoadingIndicator { visible: pair.looking; loading: visible; implicitSize: 36 * Appearance.effectiveScale }
    }
    Repeater {
        model: BluetoothStatus.unpairedDevices
        SettingRow {
            required property var modelData
            readonly property bool pairing: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || BluetoothStatus.pairingAddress === modelData.address
            symbol: BluetoothStatus.deviceTypeIcon(modelData)
            title: modelData.name || I18nService.tr("Unknown Device")
            note: pairing ? I18nService.tr("Pairing...") : modelData.address
            onTapped: BluetoothStatus.pairAndTrust(modelData)
        }
    }
}
