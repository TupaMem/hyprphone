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

/**
 * Functional Network Settings page.
 * Provides WiFi scanning, listing, and connection management.
 */
SettingPage {
    id: root
    title: currentView === "saved" ? I18nService.tr("Saved Networks") : I18nService.tr("Network & Internet")
    function back(): bool {
        if (currentView === "main") return false;
        currentView = "main";
        return true;
    }


    property string currentView: "main" // or "saved"

    // Details card lives at window level; selection is kept in GlobalStates.
    function openDetails(ap) {
        GlobalStates.openNetworkDetails(ap);
    }
    // Saved list passes plain SSIDs; open the live AP when in range,
    // otherwise a placeholder (scan fields empty, no auto-close).
    function openSavedDetails(ssid) {
        const match = Network.friendlyWifiNetworks.find(n => n.ssid === ssid);
        if (match) {
            GlobalStates.openNetworkDetails(match);
            return;
        }
        GlobalStates.openNetworkDetails({
            ssid: ssid, strength: 0, frequency: 0, security: "",
            bssid: "", active: false, isSaved: true,
            priority: Network.savedPriorities[ssid] || 0,
            isPlaceholder: true
        });
    }
    function closeDetails() {
        GlobalStates.closeNetworkDetails();
    }
    // Password prompt is a fullscreen Polkit-style overlay with its own PanelWindow.
    function openPassword(ap) {
        GlobalStates.openNetworkPassword(ap);
    }
    function closePassword() {
        GlobalStates.closeNetworkPassword();
    }

    onVisibleChanged: {
        if (visible) Network.update()
        else {
            root.currentView = "main";
            GlobalStates.closeNetworkDetails();
            GlobalStates.closeNetworkPassword();
        }
    }

    // Reset scroll when changing views
    onCurrentViewChanged: {
        contentY = 0
        if (currentView !== "main") GlobalStates.closeNetworkDetails()
    }

    // Close details if the network disappears from scan or gets forgotten.
    Connections {
        target: Network
        function onWifiNetworksChanged() {
            const t = GlobalStates.networkDetailsTarget;
            if (!t || t.isPlaceholder) return;
            if (!Network.friendlyWifiNetworks.includes(t)) {
                GlobalStates.closeNetworkDetails();
            }
        }
        function onSavedConnectionsChanged() {
            const t = GlobalStates.networkDetailsTarget;
            if (t && !t.active && !Network.savedConnections.includes(t.ssid)) {
                GlobalStates.closeNetworkDetails();
            }
        }
    }

    NetworkMainView { visible: root.currentView === "main" }
    NetworkSavedView { visible: root.currentView === "saved" }
}
