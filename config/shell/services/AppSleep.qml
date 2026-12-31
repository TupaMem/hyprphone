pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

/**
 * Apps sleep on behind the lock screen. In the dark Eidolon's power service (eidolon-power, its
 * docs/POWER.md "Partial sleep") freezes them, and the light wakes them again, unless this says
 * that the lock covers them: a look at the time then wakes nothing.
 *
 * It says so with the PID of this shell in a file. When the shell dies the PID is gone and
 * the light wakes the apps as before, so none stays asleep without a way to wake it. The keyboard, the
 * rescue picker and hyprphone-screen are services and never sleep. Without eidolon-power nobody reads the file.
 */
Singleton {
    id: root

    property bool behindLock: false // set by panels/Lock/Lock.qml

    // whether there is a power service that knows the file; it makes this folder
    readonly property string service: "/run/eidolon-apps"
    property bool available: false
    function lookAgain(): void { looker.running = true; }

    readonly property bool covered: behindLock && Config.ready && Config.options.lock.appsSleep && !awhile.running

    // The player was asked for something from the lock. Once it plays, the sound keeps it awake.
    function wake(): void { if (root.behindLock) awhile.restart(); }
    Timer { id: awhile; interval: 60000 }

    onCoveredChanged: tell()
    Component.onCompleted: tell() // the file of a shell that was reloaded while locked has the same PID
    function tell(): void {
        // The order matters: whoever freezes an app looks at the file afterwards.
        file.setText(root.covered ? `${Quickshell.processId}\n` : "\n");
        if (!root.covered) Quickshell.execDetached(["sh", "-c", `[ ! -d ${root.service} ] || exec eidolon-power thaw`]);
    }
    FileView {
        id: file
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/eidolon-apps-covered`
        blockWrites: true
        printErrors: false
    }
    Process {
        id: looker
        running: true
        command: ["test", "-d", root.service]
        onExited: exitCode => root.available = exitCode === 0
    }
}
