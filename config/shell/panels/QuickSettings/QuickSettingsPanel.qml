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
 * With `phone.shade` "twoSwipes" either side opens the notifications, with the first rows of
 * tiles above them; the second swipe down unfolds the rest, a swipe up folds it again.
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
        readonly property bool twoSwipes: GlobalStates.shadeTwoSwipes
        readonly property bool unfolded: dragging
            ? !twoSwipes && (DrawerPull.target !== "" ? DrawerPull.target === "quick-settings" : DrawerPull.side > 0.5)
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
        onOpenChanged: {
            if (open) place(); // opened again while still on its way out, maybe as the other one
            else GlobalStates.quickSettingsEditMode = false;
        }

        // the quick settings take the whole sheet while they edit or show a page
        readonly property bool whole: GlobalStates.quickSettingsEditMode || panel.page !== ""
        readonly property real tilesHeight: Math.min(panel.implicitHeight, roomHeight - 200 * s)
        readonly property real quickHeight: !whole ? tilesHeight
            : twoSwipes ? tilesHeight + (roomHeight - tilesHeight) * e : roomHeight
        contentHeight: (1 - e) * Math.min((twoSwipes ? quickHeight : 0) + list.implicitHeight, roomHeight) + e * roomHeight

        stretchDown: !GlobalStates.quickSettingsOpen
        stretchUp: GlobalStates.quickSettingsOpen && GlobalStates.shadeFromNotifications && !(twoSwipes && whole)
        property real stretchFrom: 0
        property real stretchWay: 1 // the finger's way (px) from folded to unfolded
        onStretchStarted: {
            stretchWay = Math.max(1, twoSwipes ? Math.min(panel.stretch, roomHeight - 200 * s) : quickHeight);
            stretchFrom = e;
            unfold.grab(e, true);
        }
        onStretch: dy => unfold.hold(Math.max(0, Math.min(1, stretchFrom + dy / stretchWay)))
        onStretched: (dy, v) => {
            // a flick decides, else a third of the way
            const down = stretchFrom < 0.5;
            const go = down ? v > 400 * s || v > -400 * s && dy > stretchWay / 3
                            : v < -400 * s || v < 400 * s && dy < -stretchWay / 3;
            unfold.release(v / stretchWay);
            if (go) down ? GlobalStates.showQuickSettings() : GlobalStates.showNotifications();
            unfold.glideTo(unfolded ? 1 : 0);
        }

        onPulledOpen: right => {
            GlobalStates.closeAllPanels();
            if (right && !twoSwipes) GlobalStates.quickSettingsOpen = true;
            else GlobalStates.notificationCenterOpen = true;
        }
        onDismissed: {
            GlobalStates.quickSettingsOpen = false;
            GlobalStates.notificationCenterOpen = false;
        }

        Item {
            id: quick
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: sheet.twoSwipes ? sheet.quickHeight : sheet.e * sheet.quickHeight
            visible: height > 0
            opacity: sheet.twoSwipes ? 1 : sheet.e
            clip: true
            PhoneQuickSettings {
                id: panel
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: sheet.quickHeight
                unfold: sheet.twoSwipes ? sheet.e : 1
                onClosed: sheet.dismissed()
            }
        }
        NotificationCenterContent {
            id: list
            anchors { left: parent.left; right: parent.right; top: quick.bottom; bottom: parent.bottom }
            visible: !sheet.whole
            headerShown: sheet.twoSwipes ? 0 : 1 - sheet.e
            playerShown: sheet.twoSwipes && QuickToggles.list.some(t => t.type === "media") ? 1 - sheet.e : 1
            onClosed: sheet.dismissed()
        }
    }
}
