import QtQuick
import Quickshell
import "../../core"
import "../../widgets/phone"

/** Clock and calendar, as a sheet over the whole screen. */
Variants {
    model: Quickshell.screens

    TopSheet {
        id: sheet
        name: "dashboard"
        open: GlobalStates.dashboardOpen && GlobalStates.activeScreen === modelData
        contentHeight: roomHeight
        onDismissed: GlobalStates.dashboardOpen = false

        DashboardContent {
            anchors.fill: parent
            onClosed: GlobalStates.dashboardOpen = false
        }
    }
}
