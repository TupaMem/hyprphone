pragma Singleton
pragma ComponentBehavior: Bound

import "../core"
import "../services"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Notifications

/**
 * Notification service — wraps NotificationServer for real D-Bus notifications.
 * Persistent storage, unread counter, popup management.
 *
 * IMPORTANT: No other notification daemon (Dunst/Mako/Swaync) should be running.
 */
Singleton {
    id: root

    // hyprphone: what came since the shade was last open. Kept with each notification, so
    // that one put away takes only itself out of the count.
    readonly property int unread: list.filter(n => !n.seen).length
    // the apps they are from, the newest first
    readonly property var newApps: appNameList.filter(name => groupsByAppName[name].notifications.some(n => !n.seen))
    // Which module of the bar carries the unread badge. One that is not in the bar cannot, so
    // without the distro icon it is the status icons; on the phone the bar shows the apps' own
    // icons by the clock instead (StatusBar/NewNotifications).
    readonly property string badgeHost: {
        const host = Config.options.notifications.hostModule, bar = Config.options.statusBar;
        const inBar = [...bar.leftModules, ...bar.rightModules].includes("distroIcon");
        if (PhoneConfig.enabled && bar.moduleStyle !== "m3") return "apps";
        return host === "distroIcon" && !inBar ? "statusIconsGroup" : host;
    }
    property var filePath: Directories.notificationsPath
    property list<QtObject> list: []
    property var activePopup: null
    property var popupList: list.filter(n => n.popup) // Still used for sidebar/history logic
    property int mode: 0 // 0=Normal, 1=Silent, 2=DND
    property bool silent: false
    property int idOffset: 0

    onModeChanged: {
        if (mode === 2 && !silent) silent = true;
        if (mode !== 2 && silent) silent = false;
        // Persist full mode (0=Normal, 1=Silent, 2=DND) — dndActive only covers DND
        if (Config.ready && Config.options.system) Config.options.system.notificationMode = mode;
    }

    // Restore persisted mode once config is available
    Connections {
        target: Config
        function onReadyChanged() {
            if (!Config.ready || !Config.options.system) return;
            if (Config.options.system.notificationMode !== undefined)
                root.mode = Config.options.system.notificationMode;
        }
    }
    onSilentChanged: {
        if (silent && mode !== 2) mode = 2;
        if (!silent && mode === 2) mode = 0;
    }

    onListChanged: if (list.length === 0) activePopup = null;

    // ── Grouping Logic ──
    property var groupsByAppName: {
        const groups = {};
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            const name = n.isRestartRequired ? I18nService.tr("System") : (n.appName || I18nService.tr("Unknown"));
            if (!groups[name]) {
                groups[name] = {
                    appName: name,
                    appIcon: n.isRestartRequired ? "restart_alt" : root.iconOf(n),
                    time: n.time,
                    notifications: []
                };
            }
            groups[name].notifications.push(n);
            if (n.time > groups[name].time) groups[name].time = n.time;
        }
        return groups;
    }

    property var popupGroupsByAppName: {
        const groups = {};
        const popupList = list.filter(n => n.popup);
        for (let i = 0; i < popupList.length; i++) {
            const n = popupList[i];
            const name = n.isRestartRequired ? I18nService.tr("System") : (n.appName || I18nService.tr("Unknown"));
            if (!groups[name]) {
                groups[name] = {
                    appName: name,
                    appIcon: n.isRestartRequired ? "restart_alt" : root.iconOf(n),
                    time: n.time,
                    notifications: []
                };
            }
            groups[name].notifications.push(n);
            if (n.time > groups[name].time) groups[name].time = n.time;
        }
        return groups;
    }

    property var priorityApps: ["Telegram", "WhatsApp", "Discord", "Signal", "Messenger", "Instagram", "Messages"]
    
    function sortApps(apps, groups) {
        return apps.sort((a, b) => {
            const anyRestartA = groups[a]?.notifications.some(n => n.isRestartRequired) || false;
            const anyRestartB = groups[b]?.notifications.some(n => n.isRestartRequired) || false;
            
            if (anyRestartA && !anyRestartB) return -1;
            if (!anyRestartA && anyRestartB) return 1;

            const timeA = groups[a]?.time || 0;
            const timeB = groups[b]?.time || 0;
            return timeB - timeA; // Newest first
        });
    }

    property var appNameList: sortApps(Object.keys(groupsByAppName), groupsByAppName)
    property var popupAppNameList: sortApps(Object.keys(popupGroupsByAppName), popupGroupsByAppName)

    function getCountForApp(appId) {
        if (!appId) return 0;
        let count = 0;
        const lowerId = appId.toLowerCase();
        
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            const name = (n.appName || "").toLowerCase();
            // Fuzzy match: check if appName is in appId or vice versa
            if (name !== "" && (lowerId.includes(name) || name.includes(lowerId))) {
                count++;
            }
        }
        return count;
    }

    // ── Notification wrapper component ──
    // ── Notification wrapper component ──
    component Notif: QtObject {
        required property int notificationId
        property Notification notification
        property bool popup: false
        property bool isTransient: notification?.hints?.transient ?? false
        
        // Stored fields - bindings allow auto-update from live notification. 
        // When loaded from file, these will be overwritten by direct assignment.
        property string appIcon: notification?.appIcon ?? ""
        property string appName: notification?.appName ?? ""
        property string body: notification?.body ?? ""
        property string image: notification?.image ?? ""
        property string summary: notification?.summary ?? ""
        property string urgency: notification?.urgency?.toString() ?? "normal"
        property double time
        property Timer timer
        property bool expanded: false
        property bool isRestartRequired: false
        property string desktopEntry: notification?.desktopEntry ?? ""
        property bool seen: false // the shade was open since it came

        property list<var> actions: []

        // Sync from live notification when it arrives/changes
        onNotificationChanged: {
            if (notification === null) {
                // Live notification closed — remove from list
                root.discardNotification(notificationId);
            }
        }
    }



    // ── Popup timeout timer component ──
    component NotifTimer: Timer {
        required property int notificationId
        interval: Config.options.notifications.popup_ms
        running: true
        onTriggered: {
            const index = root.list.findIndex(n => n.notificationId === notificationId);
            const notif = root.list[index];
            if (notif?.isTransient) root.discardNotification(notificationId);
            else root.timeoutNotification(notificationId);
            Qt.callLater(() => destroy());
        }
    }

    Component { id: notifComponent; Notif {} }
    Component { id: notifTimerComponent; NotifTimer {} }

    // ── D-Bus Notification Server ──
    NotificationServer {
        id: notifServer
        actionsSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true

        onNotification: (notification) => {
            notification.tracked = true;
            
            // Strictly clear existing popup state before adding a new one
            if (root.activePopup) {
                root.activePopup.popup = false;
                root.activePopup = null;
            }

            const summaryLower = (notification.summary || "").toLowerCase();
            const bodyLower = (notification.body || "").toLowerCase();
            const appNameLower = (notification.appName || "").toLowerCase();
            
            // Check if this is a system/PC/device restart requirement
            let isRestart = false;

            // 1. Explicit system restart/reboot triggers
            const systemRestartPhrases = [
                "restart pc", "restart system", "restart computer", "restart device",
                "reboot pc", "reboot system", "reboot computer", "reboot device",
                "system restart", "system reboot", "kernel update",
                "system needs to be restarted", "computer needs to be restarted",
                "device needs to be restarted"
            ];
            const hasExplicitSystemRestart = systemRestartPhrases.some(phrase => 
                summaryLower.includes(phrase) || bodyLower.includes(phrase)
            );

            // 2. Generic restart/reboot keywords that might indicate system restart
            const genericRestartKeywords = ["restart", "reboot", "kernel update", "needs to be restarted"];
            const hasGenericRestart = genericRestartKeywords.some(kw => 
                summaryLower.includes(kw) || bodyLower.includes(kw)
            );

            // 3. Exclude indicators that point to an application restart
            const appPattern = /\b(app|apps|application|applications|vesktop|discord|spotify|steam|firefox|chrome|chromium|brave|slack|signal|telegram|service|quickshell|hyprland|cava|extension)\b/i;
            const isAppRelated = appPattern.test(summaryLower) || appPattern.test(bodyLower) || appPattern.test(appNameLower);

            if (hasExplicitSystemRestart) {
                isRestart = true;
            } else if (hasGenericRestart && !isAppRelated) {
                // If it's not app-related and has a restart keyword, check if it's sent by a system app/empty app name
                const systemApps = ["", "system", "systemd", "update", "package", "software", "discover", "pkcon", "pacman", "dnf", "yay", "nandoroid", "notify-send", "bash", "sh"];
                const isSystemApp = systemApps.some(app => appNameLower.includes(app));
                if (isSystemApp) {
                    isRestart = true;
                }
            }

            const mappedActions = notification.actions
                ? notification.actions.map(a => ({identifier: a.identifier, text: a.text}))
                : [];

            const newNotif = notifComponent.createObject(root, {
                "notificationId": notification.id + root.idOffset,
                "notification": notification,
                "appIcon":  notification.appIcon  ?? "",
                "appName":  notification.appName  ?? "",
                "body":     notification.body     ?? "",
                "image":    notification.image    ?? "",
                "summary":  notification.summary  ?? "",
                "urgency":  notification.urgency?.toString() ?? "normal",
                "time":     Date.now(),
                "isRestartRequired": isRestart,
                "desktopEntry": notification.desktopEntry ?? "",
                "seen": GlobalStates.notificationCenterOpen,
                "actions":  mappedActions
            });
            
            // Add to list and handle popup state
            root.list = [...root.list, newNotif];

            // with the list itself open the new one is already in view
            if (root.mode !== 2 && !GlobalStates.notificationCenterOpen) {
                newNotif.popup = true;
                root.activePopup = newNotif;
                // Play sound only in normal mode, and only for internal
                // notifications — external apps bring their own sounds
                if (root.mode === 0 && appNameLower === "nandoroid") Audio.playNotificationSound();
                // Internal nandoroid notifications always follow the configured
                // popup duration; senders' explicit -t values (e.g. 60s for
                // actionable alarms) must not override the user's setting
                const isInternal = appNameLower === "nandoroid";
                if (isInternal || notification.expireTimeout !== 0) {
                    newNotif.timer = notifTimerComponent.createObject(root, {
                        "notificationId": newNotif.notificationId,
                        "interval": (isInternal || notification.expireTimeout < 0)
                            ? Config.options.notifications.popup_ms
                            : notification.expireTimeout,
                    });
                }
            }

            notifFileView.setText(stringifyList(root.list));
        }
    }

    Connections {
        target: GlobalStates
        function onNotificationCenterOpenChanged() { if (GlobalStates.notificationCenterOpen) root.shadeOpened(); }
        // pulled on the right it has them too
        function onQuickSettingsOpenChanged() { if (GlobalStates.quickSettingsOpen) root.shadeOpened(); }
    }

    // ── Public API ──
    function shadeOpened() {
        if (root.activePopup) root.timeoutNotification(root.activePopup.notificationId);
        root.markAllRead();
    }
    function markAllRead() {
        if (root.unread === 0) return;
        root.list.forEach(n => n.seen = true);
        notifFileView.setText(stringifyList(root.list));
    }

    function discardNotification(id) {
        const index = root.list.findIndex(n => n.notificationId === id);
        if (index === -1) return;

        const notif = root.list[index];
        if (notif.timer) { 
            notif.timer.stop(); 
            let t = notif.timer; 
            Qt.callLater(() => { if(t) t.destroy(); }); 
        }

        // Dismiss from D-Bus server
        const serverId = notif.notificationId - root.idOffset;
        const serverNotif = notifServer.trackedNotifications.values.find(n => n.id === serverId);
        if (serverNotif) serverNotif.dismiss();

        notif.popup = false; 
        if (root.activePopup && root.activePopup.notificationId === id) {
            root.activePopup = null;
        }
        
        root.list.splice(index, 1);
        root.list = [...root.list]; // Direct trigger
        notifFileView.setText(stringifyList(root.list));
    }

    function discardAllNotifications() {
        root.activePopup = null;
        root.list.forEach(n => { if (n.timer) n.timer.stop(); });
        root.list = [];
        notifFileView.setText(stringifyList(root.list));
        notifServer.trackedNotifications.values.forEach(n => n.dismiss());
    }

    function timeoutNotification(id) {
        const index = root.list.findIndex(n => n.notificationId === id);
        if (root.list[index] != null) {
            root.list[index].popup = false;
            if (root.activePopup && root.activePopup.notificationId === id) {
                root.activePopup = null;
            }
        }
    }

    // ── Opening what a notification is about ──
    // The desktop entry of the app that sent it: by the id it gives itself, its name, its icon
    function entryOf(n): var {
        for (const id of [n?.desktopEntry, n?.appName, n?.appIcon]) {
            const entry = id && !/[\/:]/.test(id) ? TaskbarApps.resolveEntry(id.replace(/\.desktop$/, "")) : null;
            if (entry) return entry;
        }
        return null;
    }
    // An app that sends no icon, or one the theme does not have, still has its own
    function iconOf(n): string {
        const own = n?.appIcon ?? "";
        if (own !== "" && (/[\/:]/.test(own) || Quickshell.iconPath(own, true) !== "")) return own;
        return root.entryOf(n)?.icon || own;
    }
    // Its window: the one named after what the notification is about (a chat), else the last used
    function windowOf(n): var {
        const entry = root.entryOf(n);
        const names = [n.desktopEntry, n.appName, entry?.id, entry?.startupClass, entry?.name]
            .filter(name => name).map(name => name.toLowerCase().replace(/\.desktop$/, ""));
        const own = name => {
            if (!name) return false;
            const low = name.toLowerCase();
            return names.includes(low) || names.includes(low.split(".").pop())
                || entry !== null && TaskbarApps.resolveEntry(name)?.id === entry.id;
        };
        const windows = HyprlandData.windowList.filter(w => w.mapped !== false && (own(w.class) || own(w.initialClass)))
            .sort((a, b) => a.focusHistoryID - b.focusHistoryID);
        const about = (n.summary || "").toLowerCase();
        return windows.find(w => about !== "" && (w.title || "").toLowerCase().includes(about)) ?? windows[0] ?? null;
    }
    // The page of the shell that one of its own notifications is about
    function pageOf(n): var {
        if ((n.appName || "").toLowerCase() !== "nandoroid") return null;
        const text = (n.summary + " " + n.body).toLowerCase();
        const about = (...words) => words.some(word => text.includes(word));
        if (about("update")) return () => {
            SettingsPages.open("about", "");
            GlobalStates.settingsAboutView = "update"; // directly to the Update sub-page
        };
        if (about("schedule", "event", "alarm")) return () => GlobalStates.dashboardOpen = true;
        if (about("wallpaper", "theming")) return () => SettingsPages.open("customize", "");
        if (about("audio", "sound")) return () => SettingsPages.open("audio", "");
        if (about("settings", "system")) return () => GlobalStates.settingsOpen = true;
        return null;
    }
    function hasDefault(n): bool { return n.actions.some(a => a.identifier === "default" || a.identifier === ""); }
    // whether a tap leads anywhere; where it does not, it unfolds the text instead
    function canOpen(n): bool {
        return !!n && !n.isRestartRequired && (root.pageOf(n) !== null || root.hasDefault(n) || root.entryOf(n) !== null || root.windowOf(n) !== null);
    }

    // Opens the app: its window comes to the front, wherever it was put away; the app is told
    // which notification it was; one that is not running starts. False: nothing to open.
    function open(id): bool {
        const n = root.list.find(n => n.notificationId === id);
        if (!root.canOpen(n)) return false;
        GlobalStates.closeAllPanels();
        const page = root.pageOf(n), entry = root.entryOf(n), window = root.windowOf(n);
        const live = notifServer.trackedNotifications.values.find(s => s.id + root.idOffset === id);
        const action = live?.actions.find(a => a.identifier === "default" || a.identifier === "") ?? null;
        const stays = live?.resident ?? false;
        if (page) page();
        else {
            if (window) {
                const task = Tasks.list.find(t => t.windows.some(w => w.address === window.address));
                if (task) Tasks.show(task.key, HyprlandData.activeWorkspace?.id ?? 1, window);
                else Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${window.address}`));
            }
            if (action) action.invoke();
            // the app may have quit since, and nobody hears the action
            if (!window && entry) action ? answer.wait(entry) : LauncherSearch.launchApp(entry);
        }
        if (stays) root.timeoutNotification(id);
        else root.discardNotification(id);
        return true;
    }
    Timer {
        id: answer
        interval: 1500
        property var entry: null
        property string front: ""
        function wait(entry): void {
            answer.entry = entry;
            answer.front = (HyprlandData.windowList.find(w => w.focusHistoryID === 0)?.address ?? "").replace(/^0x/, "");
            restart();
        }
        onTriggered: if (entry) LauncherSearch.launchApp(entry)
    }
    Connections {
        target: Hyprland
        enabled: answer.running
        // Something else came to the front: the action was heard. The window that was there
        // gets the focus back from the shade, which says nothing.
        function onRawEvent(event) {
            if (event.name === "openwindow" || event.name === "activewindowv2" && event.data !== "" && event.data !== answer.front) answer.stop();
        }
    }

    function attemptInvokeAction(id, actionIdentifier) {
        if (actionIdentifier === "default" && root.open(id)) return;
        const serverIndex = notifServer.trackedNotifications.values.findIndex(
            n => n.id + root.idOffset === id
        );
        
        if (serverIndex !== -1) {
            const notif = notifServer.trackedNotifications.values[serverIndex];
            
            // notify-send stops listening after ~60s; dismiss via hints
            // so the button works no matter when it is pressed.
            if (actionIdentifier === "dismiss" && notif.hints) {
                const alarmId = notif.hints["nandoroid-alarm-id"];
                if (alarmId !== undefined && alarmId !== "") {
                    const occKey = notif.hints["nandoroid-occurrence-key"] || "";
                    AlarmService.dismissUpcomingOccurrence(String(alarmId), String(occKey));
                }
            }
            const action = notif.actions.find(a => a.identifier === actionIdentifier);
            if (action) action.invoke();
        }
        root.discardNotification(id);
    }

    // ── Serialization ──
    function stringifyList(list) {
        return JSON.stringify(list.map(n => ({
            notificationId: n.notificationId,
            appIcon: n.appIcon,
            appName: n.appName,
            body: n.body,
            image: n.image,
            summary: n.summary,
            time: n.time,
            urgency: n.urgency,
            isRestartRequired: n.isRestartRequired,
            desktopEntry: n.desktopEntry,
            seen: n.seen,
            actions: n.actions ? n.actions.map(a => ({identifier: a.identifier, text: a.text})) : []
        })), null, 2);
    }

    // ── Persistent storage ──
    Component.onCompleted: notifFileView.reload()

    FileView {
        id: notifFileView
        path: Qt.resolvedUrl(root.filePath)
        onLoaded: {
            try {
                const fileContents = notifFileView.text();
                const parsed = JSON.parse(fileContents);
                root.list = parsed.map(n => notifComponent.createObject(root, {
                    "notificationId": n.notificationId,
                    "appIcon": n.appIcon ?? "",
                    "appName": n.appName ?? "",
                    "body": n.body ?? "",
                    "image": n.image ?? "",
                    "summary": n.summary ?? "",
                    "time": n.time ?? 0,
                    "urgency": n.urgency ?? "normal",
                    "isRestartRequired": n.isRestartRequired ?? false,
                    "desktopEntry": n.desktopEntry ?? "",
                    "seen": n.seen ?? true,
                    "actions": n.actions ? n.actions.map(a => ({identifier: a.identifier, text: a.text})) : []
                }));
                // Find max ID to avoid collisions
                let maxId = 0;
                root.list.forEach(n => { maxId = Math.max(maxId, n.notificationId); });
                root.idOffset = maxId;
            } catch (e) {

                root.list = [];
            }
        }
        onLoadFailed: (error) => {
            if (error == FileViewError.FileNotFound) {

                root.list = [];
                notifFileView.setText("[]");
            } else {

            }
        }
    }
}
