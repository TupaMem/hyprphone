pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../core/functions/tasks.js" as Rules

// hyprphone: Android's tasks over Hyprland's workspaces. A task is the windows of one
// desktop. Home puts them away together into a special workspace of their own: alone there
// they keep their size (an Android app is not resized) and a split comes back as it was.
Singleton {
    id: root

    readonly property string prefix: "special:min-"
    // address -> when its task was last the one in use
    property var stamps: ({})
    // which key each task has (core/functions/tasks.js)
    property var names: ({ at: {}, of: {} })

    // special:minimized: put away by touch-shell itself while the shell was not running
    function parked(w): bool {
        return w.workspace.name.startsWith(root.prefix) || w.workspace.name === "special:minimized";
    }
    // oldest first; `key` stays the same as long as the task has a window, wherever it lies
    property var list: []
    function read(): void {
        const groups = {}, addresses = {}, stamps = {}, now = Date.now();
        for (const w of HyprlandData.windowList) {
            if (w.mapped === false || w.hidden || !w.workspace) continue;
            if (w.workspace.id <= 0 && !root.parked(w)) continue;
            const at = w.workspace.id > 0 ? String(w.workspace.id) : w.workspace.name;
            (groups[at] = groups[at] ?? []).push(w);
            (addresses[at] = addresses[at] ?? []).push(w.address);
        }
        root.names = Rules.names(addresses, root.names);
        // New windows are the newest. One for all windows of a task: closing one of them does
        // not change its place in the list.
        for (const at in groups) {
            const last = Math.max(...groups[at].map(w => root.stamps[w.address] ?? now - (w.focusHistoryID ?? 0)));
            for (const w of groups[at]) stamps[w.address] = last;
        }
        root.stamps = stamps;
        root.arrange(Object.keys(groups).map(at => ({ desktop: parseInt(at) || 0, key: root.names.at[at], windows: groups[at] })));
    }
    function arrange(tasks: var): void {
        const stamp = t => root.stamps[t.windows[0].address];
        root.list = tasks.sort((a, b) => stamp(a) - stamp(b) || a.key.localeCompare(b.key));
    }
    // the task on a desktop, "" when it is empty
    function on(desktop: int): string {
        return root.list.find(t => t.desktop === desktop)?.key ?? "";
    }
    function windowsOf(key: string): var {
        return root.list.find(t => t.key === key)?.windows ?? [];
    }
    Component.onCompleted: read()
    Connections {
        target: HyprlandData
        function onWindowListChanged() { root.read(); }
    }
    // the task on this desktop is the one in use: it goes to the end of the list
    function use(desktop: int): void {
        for (const w of root.windowsOf(root.on(desktop))) root.stamps[w.address] = Date.now();
        root.arrange(root.list.slice());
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
            const picked = task?.windows.find(w => root.awaited?.old.includes(w.address));
            if (picked) root.bring(picked);
            else if (task) root.show(task.key, HyprlandData.activeWorkspace?.id ?? 1, null);
        }
    }

    // ── An app picked for a task ──
    // Its window opens on a desktop of its own as any other, unless Hyprland is told that it
    // is expected (expect in config/hypr/nandoroid/desktops.lua): then it goes to the task's
    // windows, however late it comes and wherever they are by then. An app that shows its
    // open window instead of a new one has that window brought here.
    property var awaited: null // { key, old: [the app's windows elsewhere] }
    property bool expecting: false // Hyprland has been told
    function add(key: string, app: var): void {
        const beside = root.windowsOf(key).map(w => w.address), id = TaskbarApps.resolveId(app.id);
        if (beside.length > 0) {
            const entry = TaskbarApps.resolveEntry(app.id);
            root.awaited = { key: key, old: TaskbarApps.windowsOf(id).map(w => w.address).filter(a => !beside.includes(a)) };
            root.expect([app.id, entry?.id, entry?.startupClass, String(entry?.command?.[0] ?? "").split("/").pop()], beside);
            overdue.restart();
        }
        app.execute();
    }
    function expect(names: var, beside: var): void {
        const list = of => `{ ${of.filter(x => !!x).map(x => JSON.stringify(String(x))).join(", ")} }`;
        root.expecting = beside.length > 0;
        // loaded with an older config, desktops.lua does not know the word yet
        if (HyprlandCompat.isLua) Hyprland.dispatch(`function() local d = package.loaded["nandoroid/desktops"] `
            + `if d and d.expect then d.expect(${list(names)}, ${list(beside)}) end end`);
    }
    function expectNothing(): void {
        root.awaited = null;
        if (root.expecting) root.expect([], []);
    }
    function bring(w: var): void {
        const to = root.windowsOf(root.awaited.key)[0]?.workspace;
        root.expectNothing();
        if (!to) return;
        Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent(to.id > 0 ? String(to.id) : to.name, `address:${w.address}`));
        if (to.id > 0) Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${w.address}`));
    }
    Connections {
        target: Hyprland
        enabled: root.awaited !== null
        function onRawEvent(event) {
            if (event.name === "openwindow") root.awaited = null;
            else if (event.name === "activewindowv2" || event.name === "urgent") {
                const w = HyprlandData.windowByAddress[`0x${event.data}`];
                // a parked one comes up with its special workspace, see `surface`
                if (w && root.awaited.old.includes(w.address) && !(root.parked(w) && event.name !== "urgent")) root.bring(w);
            }
        }
    }
    // neither a new window nor a word from the old one
    Timer {
        id: overdue
        interval: 4000
        onTriggered: {
            const w = (root.awaited?.old ?? []).map(a => HyprlandData.windowByAddress[a]).filter(w => !!w)
                .sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0];
            if (w) root.bring(w);
            root.awaited = null;
        }
    }
    // the user went on: a window that opens late still finds its place, an old one stays
    Connections {
        target: NavGesture
        function onStarted() { root.awaited = null; }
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
