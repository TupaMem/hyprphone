pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"

/**
 * When the screen goes dark. The power key belongs to hyprphone-screen, a program of its
 * own; this turns the screen off through it after a while without a touch, and tells the
 * lock whenever it has gone off, whoever asked for it.
 */
Singleton {
    id: root
    signal wentOff()

    // Neither dark nor covered at an ear. hyprphone-screen says so on each change (`veil` in
    // shell.qml); one that was lost is made good by the next touch.
    property bool lit: true
    // Something besides the lock screen is on show. Work that only fills the desktop and the
    // panels waits for it (docs in README, "What runs under the lock").
    readonly property bool inUse: lit && !GlobalStates.screenLocked
    Process {
        running: PhoneConfig.enabled // the shell may start while it is dark
        command: [root.screen, "status"]
        stdout: StdioCollector { onStreamFinished: if (text.startsWith("off")) root.lit = false }
    }

    readonly property int seconds: Config.ready ? Config.options.screen.offAfter : 0

    // the screen dims this long before it goes off
    readonly property int warning: Math.min(3, Math.floor(seconds / 2))
    // Gestures at the edges stay with touch-shell, so the compositor sees no input: each
    // one starts the count again, with new monitors.
    property int gestures: 0
    readonly property string screen: `${Quickshell.env("HOME")}/.local/bin/hyprphone-screen`
    Connections {
        target: TouchStream
        function onHeard(word, args) {
            if (word !== "release" && !((word === "nav" || word === "back") && (args[0] === "start" || args[0] === "end"))) return;
            if (word !== "hello" && word !== "lost") root.lit = true;
            root.gestures++;
            Quickshell.execDetached([root.screen, "undim"]);
        }
    }

    // One monitor for each time, never a changed one: after a change of its timeout
    // Quickshell's IdleMonitor can go on listening to the notification it has deleted.
    Variants {
        model: root.seconds > 0 ? [`${root.seconds} ${root.gestures}`] : []
        Scope {
            required property string modelData
            IdleMonitor {
                timeout: root.seconds - root.warning
                // "Keep awake" and a playing video hold it
                respectInhibitors: true
                onIsIdleChanged: Quickshell.execDetached([root.screen, isIdle ? "dim" : "undim"])
            }
            IdleMonitor {
                timeout: root.seconds
                respectInhibitors: true
                onIsIdleChanged: if (isIdle) Quickshell.execDetached(["sh", PhoneControls.script, "sleep", "on"])
            }
        }
    }

    // hyprphone-screen writes the level to come back to into this file each time it goes dark
    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hyprphone-screen.level`
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); root.lit = false; root.wentOff(); }
    }
}
