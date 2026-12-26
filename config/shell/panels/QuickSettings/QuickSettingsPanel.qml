import QtQuick
import Quickshell
import "../../core"
import "../../services"
import "../../widgets"
import "../../widgets/phone"
import "../NotificationCenter"
import "phone"

/**
 * The shade, one sheet as in Android: quick settings over the notifications. Pulled on the
 * left it opens as notifications, and pulled down once more the quick settings unfold;
 * swiped up they fold away again. Pulled on the right it opens unfolded, the notifications
 * in the room that is left, and a swipe up puts it away.
 */
Variants {
    model: Quickshell.screens

    TopSheet {
        id: sheet
        readonly property real s: Appearance.effectiveScale
        pullable: true
        name: "quick-settings"
        alias: "notification-center"
        swipeAnywhere: true
        open: (GlobalStates.quickSettingsOpen || GlobalStates.notificationCenterOpen) && GlobalStates.activeScreen === modelData

        // which of the two it is, or is being pulled out as
        readonly property bool unfolded: dragging
            ? (DrawerPull.target !== "" ? DrawerPull.target === "quick-settings" : DrawerPull.side > 0.5)
            : GlobalStates.quickSettingsOpen
        // 0 notifications, 1 quick settings unfolded
        readonly property real e: Math.max(0, Math.min(1, unfold.value))
        Spring { id: unfold; rest: 0.002; give: 0.03; response: 0.4; damping: 0.85 }
        function place(): void {
            // on its way out it keeps its shape
            if (dragging) unfold.jump(unfolded ? 1 : 0);
            else if (open) unfold.glideTo(unfolded ? 1 : 0);
        }
        onUnfoldedChanged: place()
        onDraggingChanged: if (dragging) place()
        // coming down, it is already in its shape
        onVisibleChanged: if (visible && !dragging) unfold.jump(unfolded ? 1 : 0)
        onOpenChanged: if (!open) GlobalStates.quickSettingsEditMode = false

        // the quick settings take the whole sheet while they edit or show a page
        readonly property bool whole: GlobalStates.quickSettingsEditMode || panel.page !== ""
        readonly property real quickHeight: whole ? roomHeight : Math.min(panel.implicitHeight, roomHeight - 200 * s)
        contentHeight: (1 - e) * Math.min(list.implicitHeight, roomHeight) + e * roomHeight

        stretchDown: !GlobalStates.quickSettingsOpen
        stretchUp: GlobalStates.quickSettingsOpen && GlobalStates.shadeFromNotifications
        property real stretchFrom: 0
        onStretchStarted: stretchFrom = unfold.value
        onStretch: dy => unfold.jump(Math.max(0, Math.min(1, stretchFrom + dy / quickHeight)))
        onStretched: (dy, v) => {
            // a flick decides, else a third of the way
            const down = stretchFrom < 0.5;
            const go = down ? v > 400 * s || v > -400 * s && dy > quickHeight / 3
                            : v < -400 * s || v < 400 * s && dy < -quickHeight / 3;
            if (go) down ? GlobalStates.showQuickSettings() : GlobalStates.showNotifications();
            unfold.glideTo(unfolded ? 1 : 0);
        }

        onPulledOpen: right => {
            GlobalStates.closeAllPanels();
            if (right) GlobalStates.quickSettingsOpen = true;
            else GlobalStates.notificationCenterOpen = true;
        }
        onDismissed: {
            GlobalStates.quickSettingsOpen = false;
            GlobalStates.notificationCenterOpen = false;
        }

        Item {
            id: quick
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: sheet.e * sheet.quickHeight
            visible: sheet.e > 0
            opacity: sheet.e
            clip: true
            PhoneQuickSettings {
                id: panel
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: sheet.quickHeight
                onClosed: sheet.dismissed()
            }
        }
        NotificationCenterContent {
            id: list
            anchors { left: parent.left; right: parent.right; top: quick.bottom; bottom: parent.bottom }
            visible: !sheet.whole
            headerShown: 1 - sheet.e
            onClosed: sheet.dismissed()
        }
    }
}
