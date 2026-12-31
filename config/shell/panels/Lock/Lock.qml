pragma ComponentBehavior: Bound
import "../../core"
import "../../services"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Locks the session. Nothing but this lock's own surface shows while it is on, so it
 * draws all it needs itself, the keyboard included.
 */
Scope {
    id: root

    readonly property bool automatic: Config.ready && Config.options.lock.auto

    // awake from the moment the keys come up, so that the unlock finds the apps running
    Binding { target: AppSleep; property: "behindLock"; value: GlobalStates.screenLocked && !LockContext.entering }

    function lock(): void {
        if (GlobalStates.screenLocked) return;
        // nobody could open it again
        if (LockContext.cannotUnlock) {
            SnackbarService.show(I18nService.tr("Set a password first: run passwd in a terminal"));
            LockContext.lookAgain();
            return;
        }
        GlobalStates.screenLocked = true;
    }

    WlSessionLock {
        locked: GlobalStates.screenLocked
        surface: Component {
            WlSessionLockSurface {
                color: "black"
                LockSurface { anchors.fill: parent }
            }
        }
    }

    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            const locked = GlobalStates.screenLocked;
            marker.setText(locked ? "1" : "0");
            if (!locked) return LockContext.end();
            LockContext.begin();
            root.putAway();
        }
    }

    // Gestures still reach the shell while it is locked: what they open would lie in wait
    // behind the lock.
    readonly property var behind: ["launcherOpen", "notificationCenterOpen", "quickSettingsOpen", "overviewOpen", "dashboardOpen", "wallpaperSelectorOpen"]
    function putAway(): void { root.behind.forEach(name => { if (GlobalStates[name]) GlobalStates[name] = false; }); }
    readonly property bool somethingBehind: GlobalStates.screenLocked && root.behind.some(name => GlobalStates[name])
    onSomethingBehindChanged: if (somethingBehind) Qt.callLater(root.putAway)

    Connections {
        target: LockContext
        function onUnlocked() {
            opener.what = LockContext.openAfter;
            LockContext.openAfter = 0;
            GlobalStates.screenLocked = false;
            if (opener.what !== 0) opener.restart();
        }
    }
    // once the lock has let go of the screen; one that opens nothing is shown in the shade
    Timer {
        id: opener
        property int what: 0
        interval: 200
        onTriggered: if (!GlobalStates.screenLocked && !Notifications.open(what)) GlobalStates.showNotifications()
    }

    Connections {
        target: Session
        function onLockRequested() { root.lock(); }
    }

    Connections {
        target: ScreenPower
        function onWentOff() { if (root.automatic) root.lock(); }
    }

    // "1" locked, "0" unlocked; gone after a reboot. A shell that comes back after a crash
    // locks again (Hyprland's misc.allow_session_lock_restore lets it take over), and with
    // the automatic lock the first start does too.
    FileView {
        id: marker
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hyprphone-locked`
        blockLoading: true
        printErrors: false
    }
    property bool started: false
    function start(): void {
        if (started || !Config.ready) return;
        started = true;
        const last = marker.text().trim();
        if (last === "1") GlobalStates.screenLocked = true;
        else if (last === "" && root.automatic) root.lock();
    }
    Component.onCompleted: start()
    Connections { target: Config; function onReadyChanged() { root.start(); } }

    GlobalShortcut {
        name: "lock"
        description: "Lock the screen"
        onPressed: root.lock()
    }

    IpcHandler {
        target: "lock"
        function activate(): void { root.lock(); }
    }
}
