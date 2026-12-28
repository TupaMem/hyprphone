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
    // the card is flying home: the dock is already there, waiting for it
    property bool goingHome: false
    // A card is still on its way home. A swipe from the bottom edge takes hold of it, though
    // Hyprland is already on the empty desktop, where such a swipe would pull the drawer.
    property bool inFlight: false
    onInFlightChanged: TouchStream.say("flight " + (inFlight ? 1 : 0))

    signal started()
    // kind: home, recents, cancel, next or prev (the task beside); speeds in widths per second
    signal ended(string kind, int desktop, real vx, real vy)

    function toggleRecents(): void {
        root.recentsOpen = !root.recentsOpen;
    }

    onRecentsOpenChanged: {
        if (recentsOpen) GlobalStates.closeAllPanels();
        else if (AppLaunch.beside !== "") GlobalStates.launcherOpen = false;
    }

    // a panel that opens takes the place of Recents; the drawer Recents itself asked for an
    // app does not
    readonly property bool panelOpen: GlobalStates.launcherOpen && AppLaunch.beside === "" || GlobalStates.quickSettingsOpen
        || GlobalStates.notificationCenterOpen || GlobalStates.sessionOpen
        || GlobalStates.dashboardOpen || GlobalStates.wallpaperSelectorOpen
    onPanelOpenChanged: if (panelOpen) root.recentsOpen = false

    // nothing stays open behind the lock screen
    readonly property bool behindLock: root.recentsOpen && GlobalStates.screenLocked
    onBehindLockChanged: if (behindLock) Qt.callLater(() => root.recentsOpen = false)

    function num(v): real {
        const f = parseFloat(v);
        return isNaN(f) ? 0 : f;
    }

    // Touch reports do not come in step with frames: each frame draws the finger where it
    // was at one moment, between two reports or a little past the last. Ported from AOSP's
    // InputConsumer::resampleTouchState (Apache License 2.0), with its 5 ms latency.
    property var samples: []
    FrameAnimation {
        running: root.active
        onTriggered: root.resample(Date.now() - 5)
    }
    function resample(at: real): void {
        const n = root.samples.length;
        if (n < 2) return;
        let i = n - 1;
        while (i > 1 && root.samples[i - 1].t > at) i--;
        const a = root.samples[i - 1], b = root.samples[i], step = b.t - a.t;
        if (at > b.t) {
            // past the last report: guess ahead, but only from a sound pair and not far
            if (step < 2 || step > 20) return root.put(b.dx, b.up);
            at = Math.min(at, b.t + Math.min(step / 2, 8));
        }
        const k = step > 0 ? Math.max(0, (at - a.t) / step) : 1;
        root.put(a.dx + (b.dx - a.dx) * k, a.up + (b.up - a.up) * k);
    }
    function put(dx: real, up: real): void {
        if (dx === root.dx && up === root.up) return;
        root.dx = dx;
        root.up = up;
        MotionLog.note("finger.nav", up);
    }

    function nav(args: list<string>): void {
        switch (args[0]) {
        case "ready":
            root.ready = args[1] === "1";
            break;
        case "start":
            root.samples = [];
            root.dx = 0;
            root.up = 0;
            root.paused = false;
            root.fromHome = args[1] === "1";
            root.sideways = args[2] === "1";
            root.active = true;
            root.started();
            break;
        case "move": {
            const s = { dx: root.num(args[1]), up: root.num(args[2]), t: root.num(args[3]) || Date.now() };
            root.samples = root.samples.concat([s]).slice(-6);
            if (root.samples.length === 1) root.put(s.dx, s.up);
            break;
        }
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
        // let go from where the finger really is
        const last = root.samples[root.samples.length - 1];
        if (last) root.put(last.dx, last.up);
        root.active = false;
        MotionLog.note("release", vy);
        // a swipe over Recents that comes to nothing leaves Recents
        if (kind === "cancel" && root.recentsOpen) kind = "recents";
        root.ended(kind, desktop, vx, vy);
        if (kind === "home" && !root.fromHome) Tasks.park(HyprlandData.activeWorkspace?.id ?? 0);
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
