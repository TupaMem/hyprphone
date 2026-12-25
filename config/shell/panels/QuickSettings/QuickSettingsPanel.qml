import QtQuick
import Quickshell
import "../../core"
import "../../widgets/phone"
import "phone"

Variants {
    model: Quickshell.screens

    TopSheet {
        id: sheet
        pullable: true
        rightHalf: true
        onPulledOpen: { GlobalStates.closeAllPanels(); GlobalStates.quickSettingsOpen = true; }
        name: "quick-settings"
        open: GlobalStates.quickSettingsOpen && GlobalStates.activeScreen === modelData
        contentHeight: panel.implicitHeight
        onOpenChanged: if (!open) GlobalStates.quickSettingsEditMode = false
        onDismissed: GlobalStates.quickSettingsOpen = false

        PhoneQuickSettings {
            id: panel
            anchors.fill: parent
            onClosed: GlobalStates.quickSettingsOpen = false
        }
    }
}
