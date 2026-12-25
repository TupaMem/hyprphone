pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// hyprphone: Android's tasks over Hyprland's workspaces. A task is the windows of one
// desktop. Home puts them away together into a special workspace of their own: alone there
// they keep their size (an Android app is not resized) and a split comes back as it was.
Singleton {
    id: root

    readonly property string prefix: "special:min-"
    // address -> when it was last the app in use; reassigned, never changed in place
    property var stamps: ({})

    // special:minimized: put away by touch-shell itself while the shell was not running
    function parked(w): bool {
        return w.workspace.name.startsWith(root.prefix) || w.workspace.name === "special:minimized";
    }
    // oldest first; `key` (one of its windows) stays the same wherever the task lies
    readonly property var list: {
        const groups = {};
        for (const w of HyprlandData.windowList) {
            if (w.mapped === false || w.hidden || !w.workspace) continue;
            if (w.workspace.id <= 0 && !root.parked(w)) continue;
            const at = w.workspace.id > 0 ? String(w.workspace.id) : w.workspace.name;
            (groups[at] = groups[at] ?? []).push(w);
        }
        const stamp = t => Math.max(...t.windows.map(w => root.stamps[w.address] ?? 0));
        return Object.keys(groups).map(at => ({
            desktop: parseInt(at) || 0,
            key: groups[at].map(w => w.address).sort()[0],
            windows: groups[at]
        })).sort((a, b) => stamp(a) - stamp(b) || a.key.localeCompare(b.key));
    }
    // the task on a desktop, "" when it is empty
    function on(desktop: int): string {
        return root.list.find(t => t.desktop === desktop)?.key ?? "";
    }
    function windowsOf(key: string): var {
        return root.list.find(t => t.key === key)?.windows ?? [];
    }
    // new windows are the newest
    function note(): void {
        const next = {};
        for (const w of HyprlandData.windowList)
            next[w.address] = root.stamps[w.address] ?? Date.now() - (w.focusHistoryID ?? 0);
        root.stamps = next;
    }
    Component.onCompleted: note()
    Connections {
        target: HyprlandData
        function onWindowListChanged() { root.note(); }
    }
    // the task on this desktop is the one in use: it goes to the end of the list
    function use(desktop: int): void {
        const next = Object.assign({}, root.stamps);
        for (const w of root.windowsOf(root.on(desktop))) next[w.address] = Date.now();
        root.stamps = next;
    }

    // in the order they lie on the screen, so that a split comes out the same way round
    function placed(ws): var {
        return ws.slice().sort((a, b) => a.at[1] - b.at[1] || a.at[0] - b.at[0]);
    }
    function park(desktop: int): void {
        const to = root.prefix + Date.now();
        for (const w of root.placed(root.windowsOf(root.on(desktop))))
            Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent(to, `address:${w.address}`));
    }
    // a task to the desktop in front, in place of what is on it
    function show(key: string, desktop: int, window: var): void {
        const windows = root.windowsOf(key);
        if (!windows.length) return;
        const w = window ?? windows.slice().sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0];
        if (root.parked(w)) {
            root.park(desktop);
            for (const o of root.placed(windows))
                Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent(String(desktop), `address:${o.address}`));
        }
        Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${w.address}`));
    }

    // Something focused a window that is put away (a tapped notification, an app started
    // again): Hyprland lays its special workspace over the screen. Bring the window here.
    property string surfaced: ""
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activespecial") return;
            const name = event.data.slice(0, event.data.lastIndexOf(","));
            if (!name.startsWith(root.prefix) && name !== "special:minimized") return;
            root.surfaced = name;
            surface.restart();
        }
    }
    Timer {
        id: surface
        interval: 120
        onTriggered: {
            const task = root.list.find(t => t.windows.some(w => w.workspace.name === root.surfaced));
            Hyprland.dispatch(HyprlandCompat.dspToggleSpecial(root.surfaced.slice("special:".length)));
            if (task) root.show(task.key, HyprlandData.activeWorkspace?.id ?? 1, null);
        }
    }

    // Windows asked to close. No picture of them may be asked for from here on: Hyprland
    // drops a capture of a window that is gone without saying so, and the shell's next word
    // about it is a protocol error that ends the shell. So first stop, then close.
    property var closing: []
    function close(addresses: var): void {
        root.closing = root.closing.concat(addresses);
        closeNow.restart();
    }
    Timer {
        id: closeNow
        interval: 80
        onTriggered: {
            for (const a of root.closing) Hyprland.dispatch(HyprlandCompat.dspClose(`address:${a}`));
            keep.restart();
        }
    }
    // an app that asks before it closes is pictured again
    Timer {
        id: keep
        interval: 1500
        onTriggered: root.closing = []
    }
}
