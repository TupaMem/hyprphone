pragma Singleton

import QtQuick
import Quickshell
import "../core"
import "."

// hyprphone: Back, the swipe inwards from a side edge. touch-shell reads the swipe, hides
// the keyboard and presses the app's own Back (rules per app: touch/data/back.json and
// ~/.config/nandoroid/back.json). What is open in the shell itself is closed here, and an app
// with nothing to go back to is put away here, by the same motion as the swipe home.
//
// A panel that follows the finger binds to `panelPull` while it is the one in front:
//   transform: Translate { y: BackNavigation.front === "quickSettings" ? -h * BackNavigation.panelPull : 0 }
Singleton {
    id: root

    // a swipe is under way, from the left or the right edge
    property bool active: false
    property bool fromLeft: true
    // the finger's height on the screen, 0 top to 1 bottom, and its way inwards in screen widths
    property real fingerY: 0.5
    property real pulled: 0
    // past the threshold: lifting now goes back
    property bool armed: false
    // who Back goes to: keyboard, shell, app, or home: the app in front is put away
    property string target: "app"

    // The shell's panels, front first: what is open, and how Back closes it
    readonly property var panels: [
        { name: "polkit", open: PolkitService.active, close: () => PolkitService.cancel() },
        { name: "regionSelector", open: GlobalStates.regionSelectorOpen, close: () => GlobalStates.regionSelectorOpen = false },
        { name: "accentPicker", open: GlobalStates.accentPickerOpen, close: () => GlobalStates.accentPickerOpen = false },
        { name: "trayOverflow", open: GlobalStates.trayOverflowOpen, close: () => GlobalStates.trayOverflowOpen = false },
        { name: "mediaNotch", open: GlobalStates.mediaNotchOpen, close: () => GlobalStates.mediaNotchOpen = false },
        { name: "levels", open: Osd.shown && Osd.unfolded, close: () => Osd.hide() },
        { name: "dockMenu", open: GlobalStates.dockMenuOpen, close: () => GlobalStates.dockMenuOpen = false },
        { name: "desktopMenu", open: GlobalStates.desktopContextMenuOpen, close: () => GlobalStates.desktopContextMenuOpen = false },
        { name: "datePicker", open: GlobalStates.datePickerOpen, close: () => GlobalStates.datePickerOpen = false },
        { name: "timePicker", open: GlobalStates.timePickerOpen, close: () => GlobalStates.timePickerOpen = false },
        { name: "networkPassword", open: GlobalStates.networkPasswordDialogOpen, close: () => GlobalStates.closeNetworkPassword() },
        { name: "addNetwork", open: GlobalStates.addNetworkDialogOpen, close: () => GlobalStates.addNetworkDialogOpen = false },
        { name: "dialog", open: DialogService.active, close: () => DialogService.escapeHandler ? DialogService.escapeHandler() : DialogService.cancel() },
        { name: "share", open: GlobalStates.shareOpen, close: () => GlobalStates.shareOpen = false },
        { name: "session", open: GlobalStates.sessionOpen, close: () => GlobalStates.sessionOpen = false },
        { name: "quickSettingsEdit", open: GlobalStates.quickSettingsOpen && GlobalStates.quickSettingsEditMode, close: () => GlobalStates.quickSettingsEditMode = false },
        { name: "quickSettings", open: GlobalStates.quickSettingsOpen, close: () => GlobalStates.quickSettingsBack() },
        { name: "notifications", open: GlobalStates.notificationCenterOpen, close: () => GlobalStates.notificationCenterOpen = false },
        { name: "calendarEditor", open: GlobalStates.dashboardOpen && GlobalStates.calendarEditing, close: () => GlobalStates.calendarEditing = false },
        { name: "dashboard", open: GlobalStates.dashboardOpen, close: () => GlobalStates.dashboardOpen = false },
        { name: "launcher", open: GlobalStates.launcherOpen, close: () => GlobalStates.launcherOpen = false },
        { name: "screenshotView", open: GlobalStates.screenshotGalleryOpen && GlobalStates.screenshotShown, close: () => GlobalStates.screenshotShown = false },
        { name: "screenshots", open: GlobalStates.screenshotGalleryOpen, close: () => GlobalStates.screenshotGalleryOpen = false },
        { name: "overview", open: GlobalStates.overviewOpen, close: () => GlobalStates.overviewOpen = false },
        { name: "recents", open: NavGesture.recentsOpen, close: () => NavGesture.recentsOpen = false },
        { name: "wallpaper", open: GlobalStates.wallpaperSelectorOpen, close: () => GlobalStates.wallpaperSelectorOpen = false },
        { name: "widgetsAdding", open: GlobalStates.widgetsAdding, close: () => GlobalStates.widgetsAdding = false },
        { name: "widgets", open: GlobalStates.widgetsEditing, close: () => GlobalStates.widgetsEditing = false },
        { name: "terminalMenu", open: TerminalMenu.open, close: () => TerminalMenu.dismiss() }
    ]
    readonly property string front: root.panels.find(p => p.open)?.name ?? ""
    // 0 to 1: how far the panel in front has given way to the finger
    readonly property real panelPull: root.active && root.target === "shell" ? Math.min(1, root.pulled / 0.5) : 0

    // touch-shell asks nobody during a swipe, so it is told beforehand
    readonly property bool locked: GlobalStates.screenLocked
    onFrontChanged: root.tell()
    onLockedChanged: root.tell()
    function tell(): void {
        TouchStream.say("back " + (root.front !== "" ? 1 : 0));
        TouchStream.say("panel " + (root.front !== "" && root.front !== "recents" && root.front !== "terminalMenu" ? 1 : 0));
        TouchStream.say("locked " + (root.locked ? 1 : 0));
    }

    function goBack(): void {
        root.panels.find(p => p.open)?.close();
    }

    // ── Putting the app away ──
    // The finger draws the app up a little, which shows beforehand where this leads; lifting
    // sends it home or lets it back (NavGesture, panels/Recents).
    readonly property bool leadsHome: root.active && root.target === "home"
    onLeadsHomeChanged: {
        if (!root.leadsHome) return;
        NavGesture.ready = true;
        NavGesture.nav(["start", "0", "0"]);
    }
    function peek(): void {
        if (root.leadsHome) NavGesture.nav(["move", "0", String(0.16 * (1 - Math.exp(-root.pulled * 6))), String(Date.now())]);
    }

    Connections {
        target: TouchStream
        function onHeard(word, args) {
            if (word === "hello") {
                root.tell();
            } else if (word === "lost") {
                root.active = false;
            } else if (word === "panels") {
                GlobalStates.closeAllPanels();
                // a dialog or a menu is no panel to it, but the swipe up is meant for it too
                // Recents under the app picker is where that leads
                if (root.front !== "" && root.front !== "recents") root.goBack();
            } else if (word === "back") {
                switch (args[0]) {
                case "start":
                    root.fromLeft = args[1] === "left";
                    root.fingerY = NavGesture.num(args[2]);
                    root.target = args[3] ?? "app";
                    root.pulled = 0;
                    root.armed = false;
                    root.active = true;
                    break;
                case "move":
                    root.pulled = NavGesture.num(args[1]);
                    MotionLog.note("finger.back", root.pulled);
                    root.fingerY = NavGesture.num(args[2]);
                    root.peek();
                    break;
                case "armed":
                    root.armed = args[1] === "1";
                    break;
                case "end":
                    MotionLog.note("release", 0);
                    // closed first: a panel goes straight on from where the finger left it
                    if (args[1] === "1" && root.target === "shell") root.goBack();
                    if (root.leadsHome) NavGesture.nav(["end", args[1] === "1" ? "home" : "cancel", "0", "0", "0"]);
                    root.active = false;
                    break;
                }
            }
        }
    }
}
