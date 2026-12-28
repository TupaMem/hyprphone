pragma Singleton

import QtQuick
import Quickshell
import "../core"
import "../core/functions/tasks.js" as Rules

// hyprphone: an app is being started from an icon; panels/Gestures/LaunchSplash grows its
// window out of there.
Singleton {
    id: root

    // `from`: the icon on the screen, logical px; `launch` starts the app
    signal started(rect from, string icon, var launch)
    // the card hides the drawer now: it goes at once, a slide would be seen over the app
    property bool covering: false

    // ── Beside the windows of a task ──
    // panels/Recents opens the drawer to pick an app for one of its cards. Recents stays
    // under it, so Back leads there. `beside` is the task until an app is chosen, `picker`
    // stands as long as that drawer is seen.
    property string beside: ""
    property string besideName: ""
    property bool picker: false
    // where its window will be; empty: the whole screen below the status bar
    property rect into: Qt.rect(0, 0, 0, 0)
    signal chosen(string task)

    function pick(task: string, name: string): void {
        root.beside = task;
        root.besideName = name;
        GlobalStates.launcherOpen = true;
    }
    Connections {
        target: GlobalStates
        function onLauncherOpenChanged() {
            if (GlobalStates.launcherOpen) root.picker = root.beside !== "";
            else root.beside = "";
        }
    }
    // An icon in the drawer was tapped. Returns what starts the app; null: nothing to start,
    // the picker is already on its way out.
    function choose(app): var {
        const task = root.beside;
        if (!task) {
            root.into = Qt.rect(0, 0, 0, 0);
            Tasks.expectNothing();
            return root.picker ? null : () => app.execute();
        }
        const at = Rules.nextTo(Tasks.windowsOf(task));
        root.into = at ? Qt.rect(at.x, at.y, at.w, at.h) : Qt.rect(0, 0, 0, 0);
        root.chosen(task);
        GlobalStates.launcherOpen = false;
        return () => Tasks.add(task, app);
    }
}
