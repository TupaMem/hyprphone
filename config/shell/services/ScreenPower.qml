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

    readonly property int seconds: Config.ready ? Config.options.screen.offAfter : 0

    // One monitor for each time, never a changed one: after a change of its timeout
    // Quickshell's IdleMonitor can go on listening to the notification it has deleted.
    Variants {
        model: root.seconds > 0 ? [root.seconds] : []
        IdleMonitor {
            required property int modelData
            timeout: modelData
            // "Keep awake" and a playing video hold it
            respectInhibitors: true
            onIsIdleChanged: if (isIdle) Quickshell.execDetached(["sh", PhoneControls.script, "sleep", "on"])
        }
    }

    // hyprphone-screen writes the level to come back to into this file each time it goes dark
    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hyprphone-screen.level`
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); root.wentOff(); }
    }
}
