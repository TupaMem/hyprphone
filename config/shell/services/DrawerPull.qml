pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// hyprphone: a swipe up on an empty desktop, streamed by the touch-shell daemon
// (touch/src/main.rs) over $XDG_RUNTIME_DIR/hyprphone-touch.sock. While `active`, the app
// drawer follows how far the finger has travelled from `startY`; on release it opens or
// falls back by the finger's speed and position, as in Android's launchers.
Singleton {
    id: root

    // true while a finger pulls the drawer up
    property bool active: false
    // where the finger came down and where it is, as fractions of the screen: 0 top, 1 bottom
    property real startY: 1
    property real fingerY: 1
    // whether the shell hears touch-shell; without it a swipe falls back to the old toggle
    readonly property bool connected: sock.connected
    // the finger lifted at `y` moving up at `speed` screens per second (down is negative)
    signal released(real y, real speed)
    // the same pull over a window (AppPull.qml); it uses startY and fingerY too
    property bool appActive: false
    signal appReleased(real y, real speed)

    function frac(v: string, fallback: real): real {
        const f = parseFloat(v);
        return isNaN(f) ? fallback : Math.max(0, Math.min(1, f));
    }

    function handle(line: string): void {
        const p = line.trim().split(" ");
        if (p[0] === "app" && p.length >= 3) {
            if (!root.appActive) root.startY = root.frac(p[1], 1);
            root.fingerY = root.frac(p[2], 1);
            root.appActive = true;
        } else if (root.appActive && (p[0] === "release" || p[0] === "cancel")) {
            const v = parseFloat(p[2]);
            if (p[0] === "release") root.appReleased(root.frac(p[1], 1), isNaN(v) ? 0 : v);
            else root.appReleased(1, -1);
            root.appActive = false;
        } else if (p[0] === "pull" && p.length >= 2) {
            // `pull Y0 Y`; an older touch-shell sends `pull Y` from the bottom edge
            const y = root.frac(p[p.length - 1], 1);
            if (!root.active) root.startY = p.length >= 3 ? root.frac(p[1], 1) : 1;
            root.fingerY = y;
            root.active = true;
        } else if (p[0] === "release" && p.length >= 3) {
            const v = parseFloat(p[2]);
            // released first: an opening drawer goes straight from the finger to open
            root.released(root.frac(p[1], 1), isNaN(v) ? 0 : v);
            root.active = false;
        } else if (p[0] === "cancel") {
            root.released(1, -1);
            root.active = false;
        }
    }

    Socket {
        id: sock
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/hyprphone-touch.sock"
        connected: true
        parser: SplitParser {
            onRead: line => root.handle(line)
        }
        onConnectedChanged: {
            console.info("hyprphone: drawer stream", connected ? "connected" : "lost");
            if (!connected && root.active) root.handle("cancel");
        }
    }

    // Keep trying while not connected. A failed connect changes nothing, so retrying only
    // when the connection drops missed the common case: the shell starting before
    // touch-shell (at login, after a reboot), which left the drawer on the old toggle.
    Timer {
        interval: 1000
        repeat: true
        running: !sock.connected
        onTriggered: sock.connected = true
    }
}
