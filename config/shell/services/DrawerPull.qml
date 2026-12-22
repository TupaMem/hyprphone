pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// hyprphone: the swipe up from the bottom edge on an empty desktop, streamed by the
// touch-shell daemon (touch/src/main.rs) over $XDG_RUNTIME_DIR/hyprphone-touch.sock.
// The app drawer follows `fingerY` while `active`, then opens or falls back on release.
Singleton {
    id: root

    // true while a finger pulls the drawer up
    property bool active: false
    // finger height as a fraction of the screen: 0 top, 1 bottom
    property real fingerY: 1
    // the finger lifted at `y` moving up at `speed` screens per second (down is negative)
    signal released(real y, real speed)

    function handle(line: string): void {
        const p = line.trim().split(" ");
        if (p[0] === "pull" && p.length >= 2) {
            root.fingerY = Math.max(0, Math.min(1, parseFloat(p[1])));
            root.active = true;
        } else if (p[0] === "release" && p.length >= 3) {
            const y = parseFloat(p[1]), v = parseFloat(p[2]);
            // released first: an opening drawer goes straight from the finger to open
            root.released(isNaN(y) ? 1 : y, isNaN(v) ? 0 : v);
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
            if (!connected) {
                if (root.active) root.handle("cancel");
                retry.restart();
            }
        }
    }

    // touch-shell starts after the shell or restarts: keep trying
    Timer {
        id: retry
        interval: 2000
        onTriggered: {
            sock.connected = true;
            if (!sock.connected) retry.restart();
        }
    }
}
