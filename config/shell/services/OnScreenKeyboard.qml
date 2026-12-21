pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// hyprphone: the on-screen keyboard is hyprphone-kbd, a separate program, so it keeps
// working if the shell crashes. This only reads its state and asks it to show or hide.
Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string helper: (Quickshell.env("HOME") || "") + "/.local/bin/hyprphone-keyboard"

    // true while the keyboard is on screen; height is in logical px
    property bool visible: false
    property int height: 0

    function show() {
        Quickshell.execDetached(["sh", "-c", 'exec "$0" show', root.helper]);
    }
    function hide() {
        Quickshell.execDetached(["sh", "-c", 'exec "$0" hide', root.helper]);
    }

    // Touching the keyboard is touching another program's window, which ends Hyprland
    // focus grabs; panels use this to tell such a touch from a tap outside them.
    function touchedRecently(): bool {
        touchView.reload();
        const t = parseInt(touchView.text().trim());
        return !isNaN(t) && Math.abs(Date.now() - t) < 1500;
    }

    FileView {
        id: visibleView
        path: root.runtimeDir + "/hyprphone-kbd.visible"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const lines = text().trim().split("\n");
            root.visible = lines[0] === "1";
            root.height = root.visible && lines.length > 1 ? (parseInt(lines[1]) || 0) : 0;
        }
        onLoadFailed: {
            root.visible = false;
            root.height = 0;
        }
    }

    FileView {
        id: touchView
        path: root.runtimeDir + "/hyprphone-kbd.touch"
        blockLoading: true
        printErrors: false
    }
}
