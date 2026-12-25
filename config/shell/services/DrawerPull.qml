pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// hyprphone: the finger, streamed by the touch-shell daemon (touch/src/main.rs) over
// $XDG_RUNTIME_DIR/hyprphone-touch.sock. One pull at a time:
//   pull  up on an empty desktop: the app drawer (Launcher.qml)
//   app   from the bottom edge: home, recents, the neighbouring app (Recents.qml)
//   top   down from the status bar: the shades (widgets/phone/TopSheet.qml)
//   back  inward from a side (BackGesture.qml)
// What follows it decides on release by the finger's speed and position, as in Android.
Singleton {
    id: root

    property string kind: "" // the pull going on, "" none
    readonly property bool active: kind === "pull"
    readonly property bool appActive: kind === "app"
    // where the finger came down and where it is, as fractions of the screen: 0 top, 1 bottom
    property real startY: 1
    property real fingerY: 1
    // app: how far sideways; back: how far inward; fractions of the width
    property real travelX: 0
    // top: where it started across the screen; back: 0 left side, 1 right side
    property real side: 0
    // a card is still on its way out over the desktop (Recents.qml)
    property bool covered: false
    // whether the shell hears touch-shell; without it a swipe falls back to the old toggle
    readonly property bool connected: sock.connected

    // the finger lifted at `y` moving up at `speed` screens per second (down is negative) and
    // sideways at `across` widths per second (app: to the right, back: inward);
    // sent while `kind` still holds, so what follows goes on from where it is
    signal released(real y, real speed)
    signal appReleased(real y, real speed, real across)
    signal topReleased(real y, real speed)
    signal backReleased(real travel, real across)

    function frac(v: string, fallback: real): real {
        const f = parseFloat(v);
        return isNaN(f) ? fallback : Math.max(-1, Math.min(1, f));
    }

    function end(y: real, speed: real, across: real): void {
        const k = root.kind;
        if (k !== "") MotionLog.note("release", speed);
        if (k === "pull") root.released(y, speed);
        else if (k === "app") root.appReleased(y, speed, across);
        else if (k === "top") root.topReleased(y, speed);
        else if (k === "back") root.backReleased(root.travelX, root.side > 0.5 ? -across : across);
        root.kind = "";
    }

    function handle(line: string): void {
        const p = line.trim().split(" ");
        if (p[0] === "release") {
            const v = parseFloat(p[2]), across = parseFloat(p[3]);
            root.end(root.frac(p[1], 1), isNaN(v) ? 0 : v, isNaN(across) ? 0 : across);
            return;
        }
        if (p[0] === "cancel") {
            root.travelX = 0;
            root.end(root.kind === "top" ? 0 : 1, root.kind === "top" ? 1 : -1, 0);
            return;
        }
        // nothing moves behind the lock screen
        if (GlobalStates.screenLocked) { root.kind = ""; return; }
        const n = i => root.frac(p[i], 0);
        if (p[0] === "pull") {
            // a scroll in a panel on an empty desktop is the panel's
            if (!root.active && GlobalStates.anyPanelOpen) return;
            root.startY = n(1); root.fingerY = n(2);
        } else if (p[0] === "app") {
            root.startY = n(1); root.fingerY = n(2); root.travelX = n(3);
        } else if (p[0] === "top") {
            root.side = n(1); root.startY = n(2); root.fingerY = n(3);
        } else if (p[0] === "back") {
            root.side = n(1); root.travelX = n(2); root.fingerY = n(3);
        } else return;
        root.kind = p[0];
        MotionLog.note("finger." + p[0], root.fingerY);
    }

    Socket {
        id: sock
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/hyprphone-touch.sock"
        connected: true
        parser: SplitParser {
            onRead: line => root.handle(line)
        }
        onConnectedChanged: {
            console.info("hyprphone: touch stream", connected ? "connected" : "lost");
            if (!connected) root.handle("cancel");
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
