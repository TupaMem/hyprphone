pragma Singleton

import QtQuick
import Quickshell
import "../core"
import "."

// hyprphone: a finger that something of the shell follows, streamed by touch-shell
// (TouchStream). One pull at a time:
//   pull  up on an empty desktop, above the bottom edge: the app drawer (Launcher.qml);
//         the desktop itself says so (deskUp)
//   top   down from the status bar: the shades (widgets/phone/TopSheet.qml)
// What follows it decides on release by the finger's speed and position, as in Android.
Singleton {
    id: root

    property string kind: "" // the pull going on, "" none
    readonly property bool active: kind === "pull"
    // where the finger came down and where it is, as fractions of the screen: 0 top, 1 bottom
    property real startY: 1
    property real fingerY: 1
    // top: where it started across the screen, 0 left to 1 right
    property real side: 0

    // the finger lifted at `y` moving up at `speed` screens per second (down is negative);
    // sent while `kind` still holds, so what follows goes on from where it is
    signal released(real y, real speed)
    signal topReleased(real y, real speed)
    // the sheet a swipe down on the desktop pulls, "" for the status bar's (by the half)
    property string target: ""
    function deskPull(target: string, startY: real, y: real): void {
        root.target = target;
        root.startY = startY;
        root.fingerY = y;
        root.kind = "top";
    }
    function deskUp(startY: real, y: real): void {
        root.startY = startY;
        root.fingerY = y;
        root.kind = "pull";
    }
    // speed in screens per second, up is positive, as touch-shell says it
    function deskRelease(speed: real): void { root.end(root.fingerY, speed); }

    function frac(v: string, fallback: real): real {
        const f = parseFloat(v);
        return isNaN(f) ? fallback : Math.max(0, Math.min(1, f));
    }

    function end(y: real, speed: real): void {
        if (root.kind !== "") MotionLog.note("release", speed);
        if (root.kind === "pull") root.released(y, speed);
        else if (root.kind === "top") root.topReleased(y, speed);
        root.kind = "";
    }

    Connections {
        target: TouchStream
        function onHeard(word, args) {
            if (word === "pull" && args.length >= 2) {
                // a scroll in a panel on an empty desktop is the panel's, and a widget that is
                // being moved up is no swipe
                if (!root.active && (GlobalStates.anyPanelOpen || NavGesture.recentsOpen || GlobalStates.widgetsEditing)) return;
                root.startY = root.frac(args[0], 1);
                root.fingerY = root.frac(args[1], 1);
                root.kind = "pull";
                MotionLog.note("finger.pull", root.fingerY);
            } else if (word === "top" && args.length >= 3) {
                root.target = "";
                root.side = root.frac(args[0], 0);
                root.startY = root.frac(args[1], 0);
                root.fingerY = root.frac(args[2], 0);
                root.kind = "top";
                MotionLog.note("finger.top", root.fingerY);
            } else if (word === "release" && args.length >= 2) {
                const v = parseFloat(args[1]);
                root.end(root.frac(args[0], 1), isNaN(v) ? 0 : v);
            } else if (word === "cancel" || word === "lost") {
                // back to where it came from
                root.end(root.kind === "top" ? 0 : 1, root.kind === "top" ? 1 : -1);
            }
        }
    }
}
