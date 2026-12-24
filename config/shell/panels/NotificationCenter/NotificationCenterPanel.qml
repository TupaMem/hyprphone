import QtQuick
import Quickshell
import "../../core"
import "../../widgets/phone"

Variants {
    model: Quickshell.screens

    TopSheet {
        id: sheet
        name: "notification-center"
        open: GlobalStates.notificationCenterOpen && GlobalStates.activeScreen === modelData
        contentHeight: panel.implicitHeight
        onDismissed: GlobalStates.notificationCenterOpen = false

        NotificationCenterContent {
            id: panel
            anchors.fill: parent
            onClosed: GlobalStates.notificationCenterOpen = false
        }
    }
}
