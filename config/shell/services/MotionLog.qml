pragma Singleton

import QtQuick
import Quickshell

// hyprphone: where moving things are, frame by frame, for tests/motion/motion.sh, which
// films a gesture and works out from this whether it stutters, lags or changes speed at the
// lift. Off unless that asks (`ipc call motion start`, `stop` returns the lines).
// A line is `MS NAME VALUE`: logical pixels, or 0..1 for the veil.
Singleton {
    id: root

    property bool on: false
    property var lines: []

    function start(): void { root.lines = []; root.on = true; }
    function stop(): string { root.on = false; return root.lines.join("\n"); }
    function note(name: string, value: real): void {
        if (root.on) root.lines.push(`${Date.now()} ${name} ${value.toFixed(3)}`);
    }
}
