pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// hyprphone: Android's tasks over Hyprland's workspaces. Home puts all windows of the
// workspace away together, into a special workspace of their own: alone there they keep
// their size (an Android app is not resized) and a split comes back as it was.
Singleton {
    id: root

    readonly property string prefix: "special:min-"
    // special:minimized: put away by touch-shell itself while the shell was not running
    readonly property var windows: HyprlandData.windowList.filter(
        w => w.mapped && (w.workspace.id > 0 || root.parked(w)))

    function parked(w): bool {
        return w.workspace.name.startsWith(root.prefix) || w.workspace.name === "special:minimized";
    }
    // windows with the same key belong together
    function key(w): string {
        return w.workspace.name === "special:minimized" ? w.address : w.workspace.name;
    }
    function here(): var {
        return root.windows.filter(w => w.workspace.id === HyprlandData.activeWorkspace?.id)
            .sort((a, b) => a.focusHistoryID - b.focusHistoryID);
    }
    // in the order they lie on the screen, so that a split comes out the same way round
    function placed(ws): var {
        return ws.slice().sort((a, b) => a.at[1] - b.at[1] || a.at[0] - b.at[0]);
    }
    function park(): void {
        const to = root.prefix + Date.now();
        for (const w of root.placed(root.here()))
            Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent(to, `address:${w.address}`));
    }
    // go to a window, in place of what is on screen or (beside) next to it
    function show(w, beside: bool): void {
        if (root.parked(w)) {
            const group = root.placed(root.windows.filter(o => root.key(o) === root.key(w)));
            if (!beside) root.park();
            for (const o of group)
                Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent(HyprlandData.activeWorkspace?.id ?? 1, `address:${o.address}`));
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
            const w = root.windows.filter(w => w.workspace.name === root.surfaced)
                .sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0];
            Hyprland.dispatch(HyprlandCompat.dspToggleSpecial(root.surfaced.slice("special:".length)));
            if (w) root.show(w, false);
        }
    }
}
