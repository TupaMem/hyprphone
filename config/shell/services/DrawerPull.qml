pragma Singleton

import QtQuick
import Quickshell
import "."

// hyprphone: a swipe up on an empty desktop, streamed by touch-shell (TouchStream). While
// `active`, the app drawer follows how far the finger has travelled from `startY`; on
// release it opens or falls back by the finger's speed and position, as in Android's
// launchers.
Singleton {
    id: root

    // true while a finger pulls the drawer up
    property bool active: false
    // where the finger came down and where it is, as fractions of the screen: 0 top, 1 bottom
    property real startY: 1
    property real fingerY: 1
    // the finger lifted at `y` moving up at `speed` screens per second (down is negative)
    signal released(real y, real speed)

    function frac(v: string, fallback: real): real {
        const f = parseFloat(v);
        return isNaN(f) ? fallback : Math.max(0, Math.min(1, f));
    }

    function cancel(): void {
        if (!root.active) return;
        root.released(1, -1);
        root.active = false;
    }

    Connections {
        target: TouchStream
        function onHeard(word, args) {
            if (word === "pull" && args.length >= 1) {
                // `pull Y0 Y`
                const y = root.frac(args[args.length - 1], 1);
                if (!root.active) root.startY = args.length >= 2 ? root.frac(args[0], 1) : 1;
                root.fingerY = y;
                root.active = true;
            } else if (word === "release" && args.length >= 2) {
                const v = parseFloat(args[1]);
                // released first: an opening drawer goes straight from the finger to open
                root.released(root.frac(args[0], 1), isNaN(v) ? 0 : v);
                root.active = false;
            } else if (word === "cancel" || word === "lost") {
                root.cancel();
            }
        }
    }
}
