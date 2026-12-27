import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import "../../../../core/functions" as Functions
import "."
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Bluetooth

/**
 * Functional Bluetooth Settings page.
 * Provides adapter management and device listing/pairing.
 */
SettingPage {
    id: root
    title: currentView === "pair" ? I18nService.tr("Pair new device") : I18nService.tr("Bluetooth")
    function back(): bool {
        if (currentView === "main") return false;
        currentView = "main";
        return true;
    }


    property string currentView: "main" // "main" or "pair"

    function openPairView() {
        root.currentView = "pair";
    }
    function closePairView() {
        root.currentView = "main";
    }

    // Device details island lives at window level (Settings.qml); selection
    // is kept in GlobalStates, mirroring the Network page.
    function openDetails(device) {
        GlobalStates.openBluetoothDetails(device);
    }
    function closeDetails() {
        GlobalStates.closeBluetoothDetails();
    }
    // Close the details island when its device is forgotten or vanishes.
    function closeIfDeviceGone() {
        const t = GlobalStates.bluetoothDetailsTarget;
        if (!t) return;
        const stillThere = [...BluetoothStatus.connectedDevices, ...BluetoothStatus.pairedButNotConnectedDevices]
            .some(d => d.address === t.address);
        if (!stillThere) GlobalStates.closeBluetoothDetails();
    }

    // Deep link from QuickSettings: jump straight into pairing mode.
    function checkPairMode() {
        if (GlobalStates.settingsBluetoothPairMode) {
            root.currentView = "pair";
        }
    }
    Component.onCompleted: checkPairMode()

    onVisibleChanged: {
        if (visible) checkPairMode()
        else {
            root.currentView = "main";
            BluetoothStatus.stopDiscovery();
            root.closeDetails();
        }
    }

    // Reset scroll and stop scanning when changing views
    onCurrentViewChanged: {
        contentY = 0
        if (currentView !== "pair") BluetoothStatus.stopDiscovery()
        if (currentView !== "main") root.closeDetails()
    }

    Connections {
        target: GlobalStates
        function onSettingsBluetoothPairModeChanged() {
            if (GlobalStates.settingsBluetoothPairMode) {
                root.currentView = "pair";
            }
        }
    }

    Connections {
        target: BluetoothStatus
        function onEnabledChanged() {
            if (!BluetoothStatus.enabled) {
                root.currentView = "main";
                root.closeDetails();
            }
        }
        // Return to the device list once pairing finishes successfully.
        function onDeviceConnected(device) {
            root.currentView = "main";
        }
        // Auto-close the details island when its device is forgotten.
        function onConnectedDevicesChanged() { root.closeIfDeviceGone() }
        function onPairedButNotConnectedDevicesChanged() { root.closeIfDeviceGone() }
    }

    BluetoothMainView { visible: root.currentView === "main" }
    BluetoothPairView { visible: root.currentView === "pair" }
}
