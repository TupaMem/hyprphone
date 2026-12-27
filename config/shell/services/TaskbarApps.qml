pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/functions/launcherSearch.js" as Rules
import "../services"

/**
 * TaskbarApps Service
 * Fixed: Ensured new apps are immediately detected and added to the model.
 */
Singleton {
    id: root

    property var _entryCache: ({})
    property list<string> unpinnedOrder: []
    // Bumped on every pin change so UI bindings (e.g. launcher favorites) can re-evaluate.
    property int pinVersion: 0

    // Resolve any app id (desktop entry id, window class/appId, or display name)
    // into the matching DesktopEntry. Falls back to a robust multi-step lookup
    // instead of the weak built-in heuristicLookup().
    function resolveEntry(appId) {
        if (!appId) return null;
        if (_entryCache[appId]) return _entryCache[appId];
        const entry = root.lookupEntry(appId);
        if (entry) _entryCache[appId] = entry;
        return entry;
    }

    function lookupEntry(appId) {
        const lowId = appId.toLowerCase();

        const exact = DesktopEntries.byId(appId);
        if (exact && !exact.noDisplay) return exact;
        // Remember a NoDisplay exact match as fallback (e.g. hidden spotify.desktop
        // shadowing the visible spotify-adblock.desktop that shares StartupWMClass).

        // Window classes that differ from desktop entry ids (e.g. brave-browser -> brave-desktop)
        if (AppSearch.substitutions && AppSearch.substitutions[lowId]) {
            const sub = DesktopEntries.byId(AppSearch.substitutions[lowId]);
            if (sub && !sub.noDisplay) return sub;
        }

        // DesktopEntries.applications already excludes NoDisplay entries, so the
        // scans below always prefer visible entries over hidden ones.
        const apps = Array.from(DesktopEntries.applications.values);

        // StartupWMClass / id match
        for (const app of apps) {
            if (app.startupClass && app.startupClass.toLowerCase() === lowId) return app;
            if (app.id && app.id.toLowerCase() === lowId) return app;
        }

        // Exact display-name match (e.g. window class "Brave Browser" -> entry named "Brave Browser")
        for (const app of apps) {
            if (app.name && app.name.toLowerCase() === lowId) return app;
            if (app.genericName && app.genericName.toLowerCase() === lowId) return app;
        }

        // Executable basename match (e.g. window class "code" -> entry executing "code")
        for (const app of apps) {
            if (app.command && app.command.length > 0) {
                const execBase = String(app.command[0]).split("/").pop().toLowerCase();
                if (execBase === lowId) return app;
            }
        }

        return exact || null;
    }

    function getDesktopEntry(appId) {
        return root.resolveEntry(appId);
    }

    // Canonical identity used for matching pins and running apps.
    function resolveId(appId) {
        if (!appId) return appId;
        const entry = root.resolveEntry(appId);
        return entry ? entry.id.toLowerCase() : appId.toLowerCase();
    }

    // Normalize a running window's appId to its desktop entry id so pinned
    // favorites and running windows of the same app always merge.
    function normalizeAppId(appId) {
        return root.resolveId(appId);
    }

    // ── hyprphone: whose pins they are ──
    // The user's own, or, until the first one is made by hand, the apps a phone has in its
    // dock, picked out of what is installed: a new browser turns up there by itself.
    readonly property bool pinsChosen: !PhoneConfig.enabled || (Config.ready && Config.options.dock.pinsChosen)
    readonly property var firstPins: root.pinsChosen ? [] : Rules.dockApps(Array.from(DesktopEntries.applications.values)
        .filter(e => !e.noDisplay).map(e => ({ id: e.id, name: e.name, categories: Array.from(e.categories ?? []) })))
    readonly property var pins: !Config.ready ? [] : root.pinsChosen ? Array.from(Config.options.dock.pinnedApps ?? []) : root.firstPins
    // Resolved, lower case. A pin whose app is not installed is not shown, but stays in the
    // list: the app may only be away while it is being updated.
    readonly property var seenPins: {
        DesktopEntries.applications.values.length;
        return root.pins.filter(p => !PhoneConfig.enabled || root.resolveEntry(p)).map(p => root.resolveId(p).toLowerCase());
    }
    function setPins(list): void {
        Config.options.dock.pinnedApps = list;
        Config.options.dock.pinsChosen = true;
        root.pinVersion++;
    }

    // An older config: the dock had buttons for Recents, screenshots and the drawer, all on
    // by default, and kitty and dolphin pinned. Settings > Home screen > Dock brings the
    // buttons back; pins that are not those two were made by the user and stay.
    readonly property int savedVersion: Config.ready ? Config.options.dock.phoneVersion : 2
    onSavedVersionChanged: Qt.callLater(root.migrate)
    Component.onCompleted: Qt.callLater(root.migrate)
    function migrate(): void {
        const dock = Config.options.dock;
        if (!PhoneConfig.enabled || !Config.ready || dock.phoneVersion >= 2) return;
        if (dock.phoneVersion < 1) {
            dock.showOverview = false;
            dock.showScreenshots = false;
            dock.showLauncher = false;
            dock.pinsChosen = Array.from(dock.pinnedApps).join() !== "kitty,org.kde.dolphin";
        }
        // icons in the apps' own colours, also where the muted ones were saved as the default
        dock.monochromeIcons = false;
        dock.phoneVersion = 2;
    }

    function isPinned(appId) {
        if (!Config.ready) return false;
        const id = root.resolveId(appId);
        // Resolve both sides so legacy pins (e.g. "spotify") match their canonical id (e.g. "spotify-adblock").
        return root.pins.map(p => root.resolveId(p).toLowerCase()).indexOf(id) !== -1;
    }

    // What the dock knows of an app, also of one that is not in it
    function appFor(appId): var {
        const id = root.resolveId(appId);
        return root.apps.find(a => a.appId === id) ?? { appId: id, pinned: false, toplevels: [] };
    }

    // The shell's own windows (Settings, System Monitor) are not an app that could be
    // pinned, started or stopped
    function isShell(appId): bool { return /^(org\.)?quickshell$/i.test(appId ?? ""); }

    // The app's windows as Hyprland knows them, those put away included
    function windowsOf(appId): var {
        return HyprlandData.windowList.filter(w => root.resolveId(w.class) === appId);
    }
    function closeWindows(app): void {
        const addresses = root.windowsOf(app.appId).map(w => w.address);
        if (addresses.length > 0) Tasks.close(addresses);
        else for (const t of app.toplevels) t.close();
    }
    // at once and without asking the app: what it had not saved is lost
    function forceStop(appId): void {
        if (root.isShell(appId)) return;
        const pids = new Set(root.windowsOf(appId).map(w => w.pid).filter(p => p > 1));
        if (pids.size > 0) Quickshell.execDetached(["kill", "-9", ...Array.from(pids, String)]);
    }

    function togglePin(appId) {
        if (!Config.ready || !appId) return;
        const entry = root.resolveEntry(appId);
        const storeId = entry ? entry.id : appId;
        const storeLow = storeId.toLowerCase();

        // Normalize existing pins to their canonical ids first (migrates legacy entries).
        let pinned = root.pins.map(p => root.resolveId(p));

        const idx = pinned.map(p => p.toLowerCase()).indexOf(storeLow);
        if (idx !== -1) pinned.splice(idx, 1);
        else pinned.push(storeId);
        root.setPins(pinned);
    }

    // is there a place to move to on that side
    function canMove(appId, direction): bool {
        const id = root.resolveId(appId);
        const row = root.seenPins.includes(id) ? root.seenPins : root.unpinnedOrder;
        const at = row.indexOf(id);
        return at !== -1 && row[at + direction] !== undefined;
    }

    function moveApp(appId, direction) {
        if (!appId || !Config.ready) return;
        const lowId = appId.toLowerCase();
        const pinned = root.pins.map(p => root.resolveId(p).toLowerCase());

        if (pinned.includes(lowId)) {
            const moved = Rules.movePin(pinned, root.seenPins, lowId, direction);
            if (moved) root.setPins(moved);
        } else {
            const unpinned = Array.from(root.unpinnedOrder);
            const idx = unpinned.indexOf(lowId);
            if (idx === -1) return;
            const target = idx + direction;
            if (target >= 0 && target < unpinned.length) {
                unpinned.splice(idx, 1);
                unpinned.splice(target, 0, lowId);
                root.unpinnedOrder = unpinned;
            }
        }
    }

    // Main Model Binding
    property list<var> apps: {
        if (!Config.ready) return [];
        
        // FORCED TRIGGERS: Ensure any change in toplevels triggers a rebuild
        const _count = ToplevelManager.toplevels.values.length; 
        const _toplevels = ToplevelManager.toplevels.values;
        const _entryCount = DesktopEntries.applications.values.length;
        const pinnedApps = root.pins;
        const ignoredRegexStrings = Config.options.dock.ignoredAppRegexes ?? [];
        const ignoredRegexes = ignoredRegexStrings.map(pattern => new RegExp(pattern, "i"));

        // Normalize pinned ids to their canonical desktop entry ids so they merge
        // with running windows and launch the right (visible) entry.
        // E.g. pinned "spotify" becomes "spotify-adblock" because spotify.desktop is NoDisplay.
        const normalizedPinned = pinnedApps.map(p => root.resolveId(p));
        const normalizedPinnedSet = normalizedPinned.map(p => p.toLowerCase());
        if (root.pinsChosen && pinnedApps.some((p, i) => p.toLowerCase() !== normalizedPinned[i])) {
            Qt.callLater(() => { Config.options.dock.pinnedApps = normalizedPinned; });
        }

        const map = new Map();
        let currentRunningIds = [];

        // 1. Process Pinned Apps
        for (const appId of normalizedPinned) {
            const id = appId.toLowerCase();
            if (!map.has(id)) {
                map.set(id, { appId: id, pinned: true, toplevels: [] });
            }
        }

        // 2. Process Running Windows (Wayland Toplevels)
        for (const toplevel of _toplevels) {
            if (!toplevel || !toplevel.appId) continue;
            if (ignoredRegexes.some(re => re.test(toplevel.appId))) continue;
            
            const id = root.normalizeAppId(toplevel.appId);
            if (!currentRunningIds.includes(id)) currentRunningIds.push(id);

            if (!map.has(id)) {
                map.set(id, { appId: id, pinned: false, toplevels: [] });
            }
            
            // Add toplevel if not already present in the list for this appId
            const existingToplevels = map.get(id).toplevels;
            if (!existingToplevels.includes(toplevel)) {
                existingToplevels.push(toplevel);
            }
        }

        // 3. Sync unpinnedOrder
        let updatedUnpinnedOrder = root.unpinnedOrder.filter(id => {
            // Keep if still running and not pinned
            return currentRunningIds.includes(id) && !normalizedPinnedSet.includes(id);
        });

        // Add any NEWLY opened apps to the end of the unpinned order
        for (const id of currentRunningIds) {
            if (!normalizedPinnedSet.includes(id) && !updatedUnpinnedOrder.includes(id)) {
                updatedUnpinnedOrder.push(id);
            }
        }

        // Apply unpinned order update if it changed
        if (JSON.stringify(updatedUnpinnedOrder) !== JSON.stringify(root.unpinnedOrder)) {
            Qt.callLater(() => { root.unpinnedOrder = updatedUnpinnedOrder; });
        }

        // 4. Final Ordered List of IDs
        let orderedIds = [];
        for (const id of normalizedPinnedSet)
            if (root.seenPins.includes(id) || map.get(id).toplevels.length > 0) orderedIds.push(id);
        for (const id of updatedUnpinnedOrder) {
            if (!orderedIds.includes(id)) orderedIds.push(id);
        }

        // 5. Map to persistent Pool Objects
        let finalResult = [];
        for (const id of orderedIds) {
            const data = map.get(id);
            if (!data) continue;

            let wrapper = null;
            for (let i = 0; i < pool.length; i++) {
                if (pool[i] && pool[i].appId === id) {
                    wrapper = pool[i];
                    break;
                }
            }

            if (!wrapper) {
                wrapper = appEntryComp.createObject(root, { appId: id });
                pool.push(wrapper);
            }

            wrapper.toplevels = data.toplevels;
            wrapper.pinned = data.pinned;
            finalResult.push(wrapper);
        }

        // 6. Cleanup Pool (Deferred)
        // hyprphone: against the newest list. Two updates in a row (two windows at once) left
        // this one with the older list, and what the newer one had just made was destroyed:
        // empty buttons in the dock.
        current.list = finalResult;
        Qt.callLater(() => {
            for (let i = pool.length - 1; i >= 0; i--) {
                if (pool[i] && !current.list.includes(pool[i])) {
                    const old = pool.splice(i, 1)[0];
                    if (old) old.destroy();
                }
            }
        });

        return finalResult;
    }

    property var pool: []
    readonly property var current: ({ list: [] }) // the list `apps` returned last

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            root._entryCache = {};
        }
    }

    Component {
        id: appEntryComp
        QtObject {
            property string appId: ""
            property list<var> toplevels: []
            property bool pinned: false
        }
    }
}
