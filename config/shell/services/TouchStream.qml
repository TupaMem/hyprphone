pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// hyprphone: the line to touch-shell (touch/src/engine.rs lists what it says), which reads
// all touch gestures. DrawerPull, NavGesture and BackNavigation each take their own words.
Singleton {
    id: root

    readonly property bool connected: sock.connected
    // it does Back itself; an older touch-shell never says hello
    property bool doesBack: false
    // it holds the touchscreen, so the app sees nothing of a gesture
    property bool holdsTouch: false

    signal heard(string word, list<string> args)

    function say(line: string): void {
        if (!sock.connected) return;
        sock.write(line + "\n");
        sock.flush();
    }

    Socket {
        id: sock
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/hyprphone-touch.sock"
        connected: true
        parser: SplitParser {
            onRead: line => {
                const p = line.trim().split(" ");
                if (p[0] === "hello") {
                    root.doesBack = true;
                    root.holdsTouch = p[1] === "owner";
                }
                root.heard(p[0], p.slice(1));
            }
        }
        onConnectedChanged: {
            console.info("hyprphone: touch-shell", connected ? "connected" : "lost");
            if (!connected) {
                root.doesBack = false;
                root.holdsTouch = false;
                root.heard("lost", []);
            }
        }
    }

    // Keep trying while not connected. A failed connect changes nothing, so retrying only
    // when the connection drops missed the common case: the shell starting before
    // touch-shell (at login, after a reboot).
    Timer {
        interval: 1000
        repeat: true
        running: !sock.connected
        onTriggered: sock.connected = true
    }
}
