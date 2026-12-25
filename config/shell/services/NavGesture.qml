pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../core"
import "."

// hyprphone: the swipe from the bottom edge (home, Recents, the desktop beside), as
// touch-shell tells it. touch-shell decides where the swipe leads and switches the desktop
// in Hyprland; panels/Recents draws it. Lengths are fractions of the screen's width.
Singleton {
    id: root

    // a finger is on the bottom edge and may start a swipe: time to get pictures
    property bool ready: false
    // a swipe is under way
    property bool active: false
    // it began on an empty desktop
    property bool fromHome: false
    // it began along the edge rather than upwards
    property bool sideways: false
    property real dx: 0
    property real up: 0
    // resting: lifting now shows Recents
    property bool paused: false

    // Recents is on the screen without a finger
    property bool recentsOpen: false
    // panels/Recents covers the desktop: the status bar goes above it, the dock away
    property bool onScreen: false
    // A card is still on its way home. A swipe from the bottom edge takes hold of it, though
    // Hyprland is already on the empty desktop, where such a swipe would pull the drawer.
    property bool inFlight: false
    onInFlightChanged: TouchStream.say("flight " + (inFlight ? 1 : 0))

    signal started()
    // kind: home, recents, cancel or switch (to `desktop`); speeds in widths per second
    signal ended(string kind, int desktop, real vx, real vy)

    function toggleRecents(): void {
        root.recentsOpen = !root.recentsOpen;
    }

    onRecentsOpenChanged: if (recentsOpen) GlobalStates.closeAllPanels()

    // a panel that opens takes the place of Recents
    readonly property bool panelOpen: GlobalStates.launcherOpen || GlobalStates.quickSettingsOpen
        || GlobalStates.notificationCenterOpen || GlobalStates.sessionOpen
        || GlobalStates.dashboardOpen || GlobalStates.wallpaperSelectorOpen
    onPanelOpenChanged: if (panelOpen) root.recentsOpen = false

    // nothing stays open behind the lock screen
    readonly property bool behindLock: root.recentsOpen && GlobalStates.screenLocked
    onBehindLockChanged: if (behindLock) Qt.callLater(() => root.recentsOpen = false)

    // An earlier version put windows away on hidden workspaces at a home swipe. Any still
    // there after an update get a desktop of their own, or nobody would find them again.
    Timer {
        running: PhoneConfig.enabled
        interval: 3000
        onTriggered: {
            const away = {};
            let last = 0;
            for (const w of HyprlandData.windowList) {
                const name = w.workspace?.name ?? "";
                if (name.startsWith("special:min")) away[name] = [...(away[name] ?? []), w.address];
                else last = Math.max(last, w.workspace?.id ?? 0);
            }
            for (const name in away) {
                last++;
                for (const a of away[name]) Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent(String(last), `address:${a}`));
            }
        }
    }

    function num(v): real {
        const f = parseFloat(v);
        return isNaN(f) ? 0 : f;
    }

    function nav(args: list<string>): void {
        switch (args[0]) {
        case "ready":
            root.ready = args[1] === "1";
            break;
        case "start":
            root.dx = 0;
            root.up = 0;
            root.paused = false;
            root.fromHome = args[1] === "1";
            root.sideways = args[2] === "1";
            root.active = true;
            root.started();
            break;
        case "move":
            root.dx = root.num(args[1]);
            root.up = root.num(args[2]);
            MotionLog.note("finger.nav", root.up);
            break;
        case "pause":
            root.paused = args[1] === "1";
            break;
        case "end":
            root.finish(args[1], parseInt(args[2]) || 0, root.num(args[3]), root.num(args[4]));
            break;
        }
    }

    function finish(kind: string, desktop: int, vx: real, vy: real): void {
        root.ready = false;
        if (!root.active) return;
        root.active = false;
        MotionLog.note("release", vy);
        // a swipe over Recents that comes to nothing leaves Recents
        if (kind === "cancel" && root.recentsOpen) kind = "recents";
        root.ended(kind, desktop, vx, vy);
        root.recentsOpen = kind === "recents";
    }

    Connections {
        target: TouchStream
        function onHeard(word, args) {
            if (word === "nav") root.nav(args);
            else if (word === "recents") root.toggleRecents();
            else if (word === "lost") root.finish("cancel", 0, 0, 0);
        }
    }
}
