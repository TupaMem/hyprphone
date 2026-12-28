pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Qt.labs.folderlistmodel
import "../core"
import "../core/functions"
import "../core/functions/launcherSearch.js" as Rules

Singleton {
    id: root

    property string query: ""
    property var clipboardHistory: []
    property var usageData: ({})
    readonly property string clipboardThumbnailDir: "/tmp/nandoroid/clipboard"

    property var _pendingDeleteRaws: []

    onClipboardHistoryChanged: {
        if (!clipboardHistory || clipboardHistory.length === 0) return;
        Quickshell.execDetached(["mkdir", "-p", root.clipboardThumbnailDir]);
        clipboardHistory.forEach(entry => {
            if (entry.isImage) {
                const thumbPath = root.clipboardThumbnailDir + "/" + entry.id + ".png";
                Quickshell.execDetached(["sh", "-c", 'test -f "$2" || cliphist decode "$1" > "$2"', "sh", entry.id, thumbPath]);
            }
        });
    }

    function deleteClipboardItem(item) {
        if (!item || !item.rawValue) return;
        const raw = item.rawValue;
        if (root._pendingDeleteRaws.indexOf(raw) === -1) {
            root._pendingDeleteRaws = root._pendingDeleteRaws.concat([raw]);
        }
        const filtered = root.clipboardHistory.filter(e => e.raw !== raw);
        if (filtered.length !== root.clipboardHistory.length) {
            root.clipboardHistory = filtered;
        } else {
            const id = item.id ? item.id.replace("clip-", "") : "";
            if (id) {
                const byId = root.clipboardHistory.filter(e => e.id !== id);
                if (byId.length !== root.clipboardHistory.length) root.clipboardHistory = byId;
            }
        }
        if (item.isImage) {
            const imgId = item.id ? item.id.replace("clip-", "") : "";
            if (imgId) Quickshell.execDetached(["rm", "-f", root.clipboardThumbnailDir + "/" + imgId + ".png"]);
        }
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist delete', "sh", raw]);
        deleteRefreshTimer.restart();
        deleteRetryTimer.restart();
        pendingClearTimer.restart();
    }
    
    function closeAll() {
        GlobalStates.launcherOpen = false;
    }

    // ── Fuzzy helpers: typo-tolerant (fzy-style sequential + levenshtein ≤2) ──
    // Returns -1 if no match, else score (higher = better). Handles typo ringan.
    function levenshtein(a, b, maxDist) {
        if (maxDist !== undefined && Math.abs(a.length - b.length) > maxDist) return maxDist + 1;
        if (a.length === 0) return b.length;
        if (b.length === 0) return a.length;
        // Swap to keep `a` shorter for less memory
        if (a.length > b.length) { const t = a; a = b; b = t; }
        let prev = new Array(a.length + 1);
        let curr = new Array(a.length + 1);
        for (let i = 0; i <= a.length; i++) prev[i] = i;
        for (let j = 1; j <= b.length; j++) {
            curr[0] = j;
            let minInRow = curr[0];
            const bj = b.charCodeAt(j - 1);
            for (let i = 1; i <= a.length; i++) {
                const cost = a.charCodeAt(i - 1) === bj ? 0 : 1;
                const del = prev[i] + 1;
                const ins = curr[i - 1] + 1;
                const sub = prev[i - 1] + cost;
                let v = del < ins ? del : ins;
                v = v < sub ? v : sub;
                // Damerau transposition (adjacent swap)
                if (j > 1 && i > 1 && a.charCodeAt(i - 1) === b.charCodeAt(j - 2) && a.charCodeAt(i - 2) === bj) {
                    const tr = prev[i - 2] + 1;
                    if (tr < v) v = tr;
                }
                curr[i] = v;
                if (v < minInRow) minInRow = v;
            }
            if (maxDist !== undefined && minInRow > maxDist) return maxDist + 1;
            const tmp = prev; prev = curr; curr = tmp;
        }
        return prev[a.length];
    }

    function fuzzyScore(query, target) {
        if (!query || !target) return -1;
        const q = query.toLowerCase();
        const t = target.toLowerCase();
        if (t.includes(q)) {
            // Exact substring: bonus besar, apalagi di prefix
            let s = 100 + q.length * 2;
            if (t.startsWith(q)) s += 30;
            else if (t.includes(" " + q)) s += 15;
            // Penalti target panjang (biar yang pendek rank atas)
            s -= Math.floor(t.length * 0.2);
            return s;
        }
        // Fzy-style: karakter query harus muncul berurutan di target
        let qi = 0, ti = 0, score = 0, consecutive = 0, firstMatch = -1;
        while (qi < q.length && ti < t.length) {
            if (q.charCodeAt(qi) === t.charCodeAt(ti)) {
                if (firstMatch < 0) firstMatch = ti;
                score += 10 + consecutive * 5;
                if (ti > 0 && (t[ti - 1] === " " || t[ti - 1] === "/" || t[ti - 1] === "-" || t[ti - 1] === "_")) score += 8;
                consecutive++;
                qi++;
            } else {
                if (consecutive > 0) score -= 1;
                consecutive = 0;
            }
            ti++;
        }
        if (qi === q.length) {
            // Semua karakter ketemu berurutan
            score -= firstMatch;
            score -= Math.floor((t.length - q.length) * 0.5);
            return score;
        }
        // Typo 1-2 huruf: levenshtein ≤2 (handle `blutooth`/`toggl`/`muit`)
        const maxDist = q.length <= 4 ? 1 : 2;
        // Cek per kata di target biar `enble` bisa match `enable` tanpa harus match full string
        const words = t.split(/[\s\/\-_]+/);
        for (let w = 0; w < words.length; w++) {
            const wd = words[w];
            if (Math.abs(wd.length - q.length) > maxDist) continue;
            const d = root.levenshtein(q, wd, maxDist);
            if (d <= maxDist) {
                // Skor turun sesuai jarak
                return 40 - d * 15 - Math.floor(wd.length * 0.3);
            }
        }
        // Fallback: cek full target dengan jarak lebih longgar untuk query pendek
        if (q.length >= 3 && t.length <= 30) {
            const d2 = root.levenshtein(q, t, maxDist);
            if (d2 <= maxDist) return 30 - d2 * 12;
        }
        return -1;
    }

    function bestFuzzyScore(query, haystacks) {
        if (!query) return 100;
        let best = -1;
        for (let i = 0; i < haystacks.length; i++) {
            const h = haystacks[i];
            if (!h) continue;
            const s = root.fuzzyScore(query, h);
            if (s > best) best = s;
        }
        return best;
    }

    // ── hyprphone: searching without signs ──
    // On the desktop a sign in front of the words chooses what is searched. Here plain
    // words find apps, settings and actions together, and a chip under the field
    // (LauncherModes.qml) stands for the sign. `query` keeps the sign, so both ways, typed
    // and tapped, are the same to the rest of the shell; the field shows `typed`.
    readonly property var modes: {
        if (!PhoneConfig.enabled || !Config.ready || AppLaunch.picker) return [];
        const s = Config.options.search;
        return [
            { id: "actions", name: I18nService.tr("Actions"), icon: "bolt", sign: s.commandPrefix, hint: I18nService.tr("Search actions") },
            { id: "settings", name: I18nService.tr("Settings"), icon: "settings", sign: s.settingsPrefix, hint: I18nService.tr("Search settings") },
            { id: "files", name: I18nService.tr("Files"), icon: "folder", sign: s.filePrefix, hint: I18nService.tr("Search files by name") },
            { id: "clipboard", name: I18nService.tr("Clipboard"), icon: "content_paste", sign: s.clipboardPrefix, hint: I18nService.tr("Search the clipboard") },
            { id: "emoji", name: I18nService.tr("Emoji"), icon: "mood", sign: s.emojiPrefix, hint: I18nService.tr("Search emoji") },
            { id: "web", name: I18nService.tr("Web"), icon: "public", sign: s.webPrefix, hint: I18nService.tr("Search the web") }
        ].filter(m => m.sign !== "");
    }
    readonly property var mode: root.modeOf(root.query)
    readonly property string typed: root.query.slice(root.modeOf(root.query)?.sign.length ?? 0)
    function modeOf(query: string): var { return root.modes.find(m => query.startsWith(m.sign)) ?? null; }
    function type(text: string): void { root.query = (root.mode?.sign ?? "") + text; }
    // a tap on the chosen one leaves it
    function chooseMode(id: string): void {
        const next = root.modes.find(m => m.id === id && m !== root.mode);
        root.query = (next?.sign ?? "") + root.typed;
    }
    // what an empty list says
    readonly property string emptyText: root.mode && root.typed.trim() === "" ? root.mode.hint
        : I18nService.tr("Nothing found")

    // The tiles of the quick settings are the phone's switches; these commands say the same
    // as one of them, as a page of Settings or as the power menu, or are for a desktop.
    readonly property var notOnPhone: ["cmd-reboot", "cmd-poweroff", "cmd-logout", "cmd-suspend", "cmd-shell-restart", "cmd-shell-restart-fix",
        "cmd-overview", "cmd-wallpaper", "cmd-bluetooth", "cmd-network", "cmd-dark", "cmd-caffeine", "cmd-dnd", "cmd-nightlight",
        "cmd-wifi", "cmd-bluetooth-toggle", "cmd-warp", "cmd-audio-output", "cmd-audio-input", "cmd-power-profile", "cmd-gamemode",
        "cmd-easyeffects", "cmd-musicrec", "cmd-clip-clear-old", "cmd-clip-clear-new", "tool-picker", "tool-record-full"]
    readonly property var phoneActions: {
        const tiles = QuickToggles.all.filter(t => !t.hidden && t.type !== "media").map(t => ({
            name: t.name, key: t.key, subtitle: t.statusText || I18nService.tr("Action"), id: "tile-" + t.type, icon: t.on ? t.icon : t.iconOff, isPlugin: true, emoji: "",
            keepOpen: !t.closesPanel, // the line says what became of it
            execute: () => root.runTile(t)
        }));
        const commands = root.quickCommands.concat(root.quickTools)
            .filter(c => c.available !== false && !root.notOnPhone.includes(c.id));
        return root.named([{
            name: /*tr*/ "Power menu", subtitle: /*tr*/ "Restart, power off, log out", id: "cmd-power", icon: "power_settings_new", isPlugin: true, emoji: "",
            execute: () => { GlobalStates.sessionOpen = true; root.closeAll(); }
        }]).concat(tiles, commands);
    }
    function runTile(tile): void {
        if (!tile.available) SnackbarService.showInert(`${tile.name}: ${tile.reason}`);
        else if (tile.closesPanel) General.delayedAction(300, () => tile.run());
        else tile.run();
    }
    // [{ item, rank }], best first
    function findActions(q: string): var {
        return Rules.find(q, root.phoneActions.map(a => ({
            names: [a.key, a.name], words: [...(a.keywords ?? []), ...Rules.wordsFor(a.key)], result: a
        }))).map(f => ({ rank: f.rank, result: f.item.result }));
    }
    // the pages of Settings and the sections in them
    readonly property var settingsItems: {
        const seen = new Set(), items = [];
        const add = (page, name, words) => {
            const key = page.id + "|" + name;
            if (seen.has(key)) return;
            seen.add(key);
            const whole = name === page.canonical;
            items.push({
                names: whole ? [name, page.name] : [name, I18nService.tr(name)],
                words: words.concat(Rules.wordsFor(name)),
                result: {
                    name: whole ? page.name : I18nService.tr(name), subtitle: whole ? I18nService.tr("Settings") : `${I18nService.tr("Settings")} · ${page.name}`,
                    id: "settings-" + key, icon: page.icon, isPlugin: true, emoji: "",
                    execute: () => {
                        SearchRegistry.pendingJump = { pageIndex: SettingsPages.indexOf(page.id), query: whole ? "" : name };
                        root.showSettings();
                        root.closeAll();
                    }
                }
            });
        };
        for (const page of SettingsPages.list) if (page.visible !== false) add(page, page.canonical, []);
        for (const s of SearchRegistry.sections) if (s.kind !== "page") add(SettingsPages.list[s.pageIndex], s.canonical, s.aliases);
        return items;
    }
    // Settings may be open on a desktop of its own, or put away
    function showSettings(): void {
        const w = HyprlandData.windowList.find(w => w.title === "Settings" && TaskbarApps.isShell(w.class));
        if (GlobalStates.settingsOpen && w) Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${w.address}`));
        else GlobalStates.settingsOpen = true;
    }
    function findSettings(q: string): var {
        return Rules.find(q, root.settingsItems).map(f => ({ rank: f.rank, result: f.item.result }));
    }
    // An app by its name, by what it is ("browser") or by its id, most used first within
    // one rank; only when nothing at all answers, by a looser likeness.
    function findApps(q: string): var {
        const items = root.allApps.map(a => ({ names: [a.name], words: a.words, app: a }));
        return Rules.find(q, items).sort((a, b) => b.rank - a.rank
            || (Config.options.search.enableUsageTracking ? b.item.app.smartScore - a.item.app.smartScore : 0) || a.i - b.i)
            .map(f => f.item.app);
    }
    function looseApps(q: string): var {
        return root.allApps.map(app => ({ app, score: root.fuzzyScore(q, app.name) })).filter(s => s.score >= 0)
            .sort((a, b) => b.score - a.score).slice(0, 8).map(s => s.app);
    }
    // for a place beside other windows (AppLaunch): apps only
    function appsToAdd(q: string): var {
        const found = q === "" ? root.allApps : root.findApps(q);
        return (found.length > 0 ? found : root.looseApps(q)).filter(a => !a.isPlugin);
    }
    // "volume 40"
    function levelResult(q: string): var {
        const l = Rules.level(q);
        if (!l) return [];
        const sound = l.what === "volume";
        return [{
            name: (sound ? I18nService.tr("Set volume to %1%") : I18nService.tr("Set brightness to %1%")).replace("%1", l.percent), subtitle: "",
            id: "level-" + l.what, icon: sound ? "volume_up" : "light_mode", isPlugin: true, emoji: "",
            execute: () => {
                if (sound) Audio.setVolume(l.percent / 100);
                else (Brightness.getMonitorByName(Hyprland.focusedMonitor?.name) ?? Brightness.monitors[0])?.setBrightness(l.percent / 100);
                root.closeAll();
            }
        }];
    }
    function phoneResults(q: string): var {
        const more = root.findActions(q).concat(root.findSettings(q)).sort((a, b) => b.rank - a.rank).slice(0, 8).map(f => f.result);
        const found = root.levelResult(q).concat(root.findApps(q), more);
        return found.length > 0 ? found : root.looseApps(q);
    }
    // a switch shows how it stands: look, when a search begins
    readonly property bool searching: PhoneConfig.enabled && GlobalStates.launcherOpen && root.query !== ""
    onSearchingChanged: if (searching) PhoneControls.refresh()

    // Everything copied so far, gone for good
    function wipeClipboard(): void {
        const wipe = () => Quickshell.execDetached(["cliphist", "wipe"]);
        root.closeAll();
        if (!PhoneConfig.enabled) return wipe();
        DialogService.requestConfirmation({
            titleText: I18nService.tr("Clear the clipboard history?"), messageText: I18nService.tr("Everything copied so far will be gone."),
            iconText: "delete_sweep", confirmText: I18nService.tr("Clear"), isDestructive: true
        }, wipe, null);
    }

    // The names below stay in English as `key`, for the search; what is shown is translated
    function named(list: var): var {
        return list.map(c => Object.assign({}, c, { key: c.name, name: I18nService.tr(c.name), subtitle: I18nService.tr(c.subtitle) }));
    }

    readonly property var quickCommands: root.named([
        { name: /*tr*/ "Lock Screen", subtitle: /*tr*/ "Session Action", id: "cmd-lock", icon: "lock", isPlugin: true, emoji: "", execute: () => { Session.lock(); root.closeAll(); } },
        { name: /*tr*/ "Reboot System", subtitle: /*tr*/ "Session Action", id: "cmd-reboot", icon: "restart_alt", isPlugin: true, emoji: "", execute: () => { Session.reboot(); root.closeAll(); } },
        { name: /*tr*/ "Power Off", subtitle: /*tr*/ "Session Action", id: "cmd-poweroff", icon: "power_settings_new", isPlugin: true, emoji: "", execute: () => { Session.poweroff(); root.closeAll(); } },
        { name: /*tr*/ "Log Out", subtitle: /*tr*/ "Exit Hyprland", id: "cmd-logout", icon: "logout", isPlugin: true, emoji: "", execute: () => { Session.logout(); root.closeAll(); } },
        { name: /*tr*/ "Suspend", subtitle: /*tr*/ "Session Action", id: "cmd-suspend", icon: "bedtime", isPlugin: true, emoji: "", execute: () => { Session.suspend(); root.closeAll(); } },
        { name: /*tr*/ "Hibernate", subtitle: /*tr*/ "Session Action", id: "cmd-hibernate", icon: "save", isPlugin: true, emoji: "", available: !PhoneConfig.enabled, execute: () => { Session.hibernate(); root.closeAll(); } },
        { name: /*tr*/ "Clock and Calendar", subtitle: /*tr*/ "Shell Interface", id: "cmd-dashboard", icon: "calendar_clock", isPlugin: true, emoji: "", execute: () => { GlobalStates.dashboardOpen = true; root.closeAll(); } },
        { name: /*tr*/ "Open Settings", subtitle: /*tr*/ "Shell Interface", id: "cmd-settings", icon: "settings", isPlugin: true, emoji: "", execute: () => { root.showSettings(); root.closeAll(); } },
        { name: /*tr*/ "System Monitor", subtitle: /*tr*/ "Shell Interface", id: "cmd-monitor", icon: "monitoring", isPlugin: true, emoji: "", execute: () => { GlobalStates.systemMonitorOpen = true; root.closeAll(); } },
        { name: /*tr*/ "Workspace Overview", subtitle: /*tr*/ "Shell Interface", id: "cmd-overview", icon: "grid_view", isPlugin: true, emoji: "", execute: () => { GlobalStates.overviewOpen = true; root.closeAll(); } },
        { name: /*tr*/ "Customize", subtitle: /*tr*/ "Shell Interface", id: "cmd-wallpaper", icon: "palette", isPlugin: true, emoji: "", execute: () => { SettingsPages.open("customize", ""); root.closeAll(); } },
        { name: /*tr*/ "Bluetooth Settings", subtitle: /*tr*/ "Shell Interface", id: "cmd-bluetooth", icon: "bluetooth", isPlugin: true, emoji: "", execute: () => { SettingsPages.open("bluetooth", ""); root.closeAll(); } },
        { name: /*tr*/ "Network Settings", subtitle: /*tr*/ "Shell Interface", id: "cmd-network", icon: "wifi", isPlugin: true, emoji: "", execute: () => { SettingsPages.open("network", ""); root.closeAll(); } },
        { name: (Config.ready && Config.options.appearance.background.darkmode) ? /*tr*/ "Disable Dark Mode" : /*tr*/ "Enable Dark Mode", subtitle: /*tr*/ "Appearance", id: "cmd-dark", icon: "dark_mode", isPlugin: true, emoji: "", keywords: ["dark mode","light mode","theme","appearance"], execute: () => { Wallpapers.toggleDarkMode(); root.closeAll(); } },
        { name: (Config.ready && Config.options.quickSettings.caffeineActive) ? /*tr*/ "Disable Keep Awake" : /*tr*/ "Enable Keep Awake", subtitle: /*tr*/ "System", id: "cmd-caffeine", icon: "coffee", isPlugin: true, emoji: "", keywords: ["keep awake","caffeine","prevent sleep","stay awake"], execute: () => { Config.options.quickSettings.caffeineActive = !Config.options.quickSettings.caffeineActive; root.closeAll(); } },
        { name: Notifications.mode === 2 ? /*tr*/ "Disable Do Not Disturb" : /*tr*/ "Enable Do Not Disturb", subtitle: /*tr*/ "Notifications", id: "cmd-dnd", icon: "notifications_paused", isPlugin: true, emoji: "", keywords: ["do not disturb","dnd","notifications","silent"], execute: () => { Notifications.mode = Notifications.mode === 2 ? 0 : 2; root.closeAll(); } },
        { name: Hyprsunset.active ? /*tr*/ "Disable Night Light" : /*tr*/ "Enable Night Light", subtitle: /*tr*/ "Appearance", id: "cmd-nightlight", icon: "nightlight", isPlugin: true, emoji: "", keywords: ["night light","night mode","hyprsunset","blue light"], execute: () => { Hyprsunset.toggle(); root.closeAll(); } },
        { name: /*tr*/ "Set Volume...", subtitle: /*tr*/ "Type a number (0-100)", id: "cmd-vol-hint", icon: "volume_up", isPlugin: true, emoji: "", keepOpen: true, execute: () => { root.query = Config.options.search.commandPrefix + "volume "; } },
        { name: /*tr*/ "Set Brightness...", subtitle: /*tr*/ "Type a number (0-100)", id: "cmd-bri-hint", icon: "light_mode", isPlugin: true, emoji: "", keepOpen: true, execute: () => { root.query = Config.options.search.commandPrefix + "brightness "; } },
        { name: /*tr*/ "Edit Config", subtitle: /*tr*/ "Configuration File", id: "cmd-edit-config", icon: "edit_note", isPlugin: true, emoji: "", execute: () => { Quickshell.execDetached(["xdg-open", Directories.home.replace("file://", "") + "/.config/nandoroid/config.json"]); root.closeAll(); } },
        { name: /*tr*/ "Clear All Clipboard", subtitle: /*tr*/ "Clipboard Action", id: "cmd-clip-wipe", icon: "delete_sweep", isPlugin: true, emoji: "", execute: () => root.wipeClipboard() },
        { name: /*tr*/ "Clear Old Clipboard", subtitle: /*tr*/ "Keep 100 newest", id: "cmd-clip-clear-old", icon: "mop", isPlugin: true, emoji: "", execute: () => { Quickshell.execDetached(["sh", "-c", "cliphist list | tail -n +101 | cliphist delete"]); root.closeAll(); } },
        { name: /*tr*/ "Clear New Clipboard", subtitle: /*tr*/ "Clear last 10 entries", id: "cmd-clip-clear-new", icon: "history", isPlugin: true, emoji: "", execute: () => { Quickshell.execDetached(["sh", "-c", "cliphist list | head -n 10 | cliphist delete"]); root.closeAll(); } },
        { name: /*tr*/ "Restart Shell", subtitle: /*tr*/ "Maintenance (Fast)", id: "cmd-shell-restart", icon: "refresh", isPlugin: true, emoji: "", execute: () => { Quickshell.execDetached([Directories.home.replace("file://", "") + "/.config/quickshell/nandoroid/scripts/restartshell.sh"]); root.closeAll(); } },
        { name: /*tr*/ "Restart Shell (Fix Tray)", subtitle: /*tr*/ "Maintenance (Deep)", id: "cmd-shell-restart-fix", icon: "build", isPlugin: true, emoji: "", execute: () => { Quickshell.execDetached([Directories.home.replace("file://", "") + "/.config/quickshell/nandoroid/scripts/restart_fix.sh"]); root.closeAll(); } },
        // ── Toggles (parity with QuickSettings) ──
        { name: Network.wifiEnabled ? /*tr*/ "Disable Wi-Fi" : /*tr*/ "Enable Wi-Fi", subtitle: /*tr*/ "Network", id: "cmd-wifi", icon: "wifi", isPlugin: true, emoji: "", keywords: ["wifi","wireless","enable wifi","disable wifi","turn on wifi","turn off wifi"], execute: () => { Network.toggleWifi(); root.closeAll(); } },
        { name: BluetoothStatus.enabled ? /*tr*/ "Disable Bluetooth" : /*tr*/ "Enable Bluetooth", subtitle: /*tr*/ "Network", id: "cmd-bluetooth-toggle", icon: "bluetooth", isPlugin: true, emoji: "", keywords: ["bluetooth","enable bluetooth","disable bluetooth","bt"], execute: () => { BluetoothStatus.toggle(); root.closeAll(); } },
        { name: Network.warpConnected ? /*tr*/ "Disconnect WARP VPN" : /*tr*/ "Connect WARP VPN", subtitle: /*tr*/ "Cloudflare WARP", id: "cmd-warp", icon: "cloud", isPlugin: true, emoji: "", available: Network.warpCLIInstalled, keywords: ["warp","vpn","cloudflare","warp vpn","cloudflare warp","connect warp","disconnect warp"], execute: () => { Network.toggleWarp(); root.closeAll(); } },
        { name: Audio.muted ? /*tr*/ "Unmute Audio Output" : /*tr*/ "Mute Audio Output", subtitle: /*tr*/ "Audio", id: "cmd-audio-output", icon: "volume_up", isPlugin: true, emoji: "", keywords: ["audio","mute audio","unmute audio","mute output","speaker","volume mute"], execute: () => { Audio.toggleMute(); root.closeAll(); } },
        { name: Audio.microphoneMuted ? /*tr*/ "Unmute Microphone" : /*tr*/ "Mute Microphone", subtitle: /*tr*/ "Audio", id: "cmd-audio-input", icon: "mic", isPlugin: true, emoji: "", keywords: ["microphone","mic","mute mic","unmute mic","mute microphone","audio input"], execute: () => { Audio.toggleMicMute(); root.closeAll(); } },
        { name: /*tr*/ "Switch Power Profile", subtitle: /*tr*/ "System", id: "cmd-power-profile", icon: "bolt", isPlugin: true, emoji: "", keywords: ["power profile","performance","balanced","power saving","battery profile"], execute: () => { PowerProfileService.cycle(); root.closeAll(); } },
        { name: GameMode.active ? /*tr*/ "Disable Game Mode" : /*tr*/ "Enable Game Mode", subtitle: /*tr*/ "System", id: "cmd-gamemode", icon: "gamepad", isPlugin: true, emoji: "", keywords: ["game mode","gamemode","gaming"], execute: () => { GameMode.toggle(); root.closeAll(); } },
        { name: EasyEffects.active ? /*tr*/ "Disable EasyEffects" : /*tr*/ "Enable EasyEffects", subtitle: /*tr*/ "Audio", id: "cmd-easyeffects", icon: "graphic_eq", isPlugin: true, emoji: "", available: EasyEffects.available, keywords: ["easyeffects","easy effects","equalizer","audio effects"], execute: () => { EasyEffects.toggle(); root.closeAll(); } },
        { name: ConservationMode.active ? /*tr*/ "Disable Conservation Mode" : /*tr*/ "Enable Conservation Mode", subtitle: /*tr*/ "System", id: "cmd-conservation", icon: "battery_charging_80", isPlugin: true, emoji: "", available: ConservationMode.available, keywords: ["conservation","conservation mode","battery conservation","lenovo"], execute: () => { ConservationMode.toggle(); root.closeAll(); } },
        { name: SongRec.running ? /*tr*/ "Stop Music Recognition" : /*tr*/ "Start Music Recognition", subtitle: /*tr*/ "Audio", id: "cmd-musicrec", icon: "music_note", isPlugin: true, emoji: "", keywords: ["music recognition","songrec","shazam","identify music","recognize music"], execute: () => { SongRec.toggleRunning(); root.closeAll(); } }
    ])

    readonly property var quickTools: root.named([
        { name: /*tr*/ "Screen Snip", subtitle: /*tr*/ "Tool", id: "tool-snip", icon: "content_cut", isPlugin: true, emoji: "", execute: () => { root.closeAll(); General.delayedAction(300, () => RegionService.screenshot()); } },
        { name: /*tr*/ "Color Picker", subtitle: /*tr*/ "Tool", id: "tool-picker", icon: "colorize", isPlugin: true, emoji: "", execute: () => { root.closeAll(); General.delayedAction(300, () => Quickshell.execDetached(["hyprpicker", "-a"])); } },
        { name: /*tr*/ "OCR", subtitle: /*tr*/ "Tool", id: "tool-ocr", icon: "text_snippet", isPlugin: true, emoji: "", execute: () => { root.closeAll(); General.delayedAction(300, () => RegionService.ocr()); } },
        { name: /*tr*/ "QR Scanner", subtitle: /*tr*/ "Tool", id: "tool-qr", icon: "qr_code_scanner", isPlugin: true, emoji: "", execute: () => { root.closeAll(); General.delayedAction(300, () => RegionService.qrcode()); } },
        { name: /*tr*/ "Lens Search", subtitle: /*tr*/ "Tool", id: "tool-lens", icon: "image_search", isPlugin: true, emoji: "", execute: () => { root.closeAll(); General.delayedAction(300, () => RegionService.search()); } },
        { name: /*tr*/ "Screen Record", subtitle: /*tr*/ "Tool", id: "tool-record", icon: "videocam", isPlugin: true, emoji: "", execute: () => { root.closeAll(); General.delayedAction(300, () => RegionService.record()); } },
        { name: /*tr*/ "Record w/ Sound", subtitle: /*tr*/ "Tool", id: "tool-record-sound", icon: "mic", isPlugin: true, emoji: "", execute: () => { root.closeAll(); General.delayedAction(300, () => RegionService.recordWithSound()); } },
        { name: /*tr*/ "Record Fullscreen", subtitle: /*tr*/ "Tool", id: "tool-record-full", icon: "fullscreen", isPlugin: true, emoji: "", execute: () => { root.closeAll(); General.delayedAction(300, () => RegionService.recordFullscreenWithSound()); } }
    ])

    readonly property var matugenSchemes: MatugenPreviewService.matugenSchemes

    // Model for listing an arbitrary folder's images (used by the "<wall <dir>" path)
    FolderListModel {
        id: wallFolderModel
        showDirs: false
        showDotAndDotDot: false
        sortField: FolderListModel.Name
        sortCaseSensitive: false
        nameFilters: Wallpapers.imagePatterns
    }

    // Lazy-load limit for wallpaper browsing; grows via loadMoreWallpapers() on scroll.
    property int wallLimit: 30
    // Total candidates available in the current wall context; guards against pointless growth.
    property int _wallTotal: 0
    function loadMoreWallpapers() {
        if (root.wallLimit >= root._wallTotal) return;
        root.wallLimit += 30;
    }

    // Build candidate results for the "dwall"/"lwall" sub-commands (target: "desktop" or "lock")
    function buildWallCommandResults(arg, target) {
        const out = [];
        const folderModel = Wallpapers.folderModel;
        const apply = (fp) => {
            if (target === "lock") Wallpapers.selectForLockscreen("file://" + fp);
            else Wallpapers.select("file://" + fp);
            root.closeAll();
        };
        if (arg === "") {
            root._wallTotal = folderModel.count;
            const count = Math.min(folderModel.count, root.wallLimit);
            for (let i = 0; i < count; i++) {
                const fp = FileUtils.trimFileProtocol(folderModel.get(i, "filePath"));
                const fn = folderModel.get(i, "fileName");
                if (!fp || fp === "") continue;
                out.push({
                    name: fn,
                    subtitle: FileUtils.shortenHomePath(fp),
                    id: "wall-" + fp, icon: "wallpaper", isPlugin: true, emoji: "",
                    isImage: true, imagePath: FileUtils.trimFileProtocol(fp),
                    execute: () => apply(fp)
                });
            }
            return out;
        }

        // Direct path → resolve (~ expands to $HOME)
        if (arg.includes("/")) {
            const resolved = FileUtils.expandHomePath(arg);
            const isImageFile = Wallpapers.imagePatterns.some(p => resolved.toLowerCase().endsWith(p.slice(1)));
            if (!isImageFile) {
                // Treat as a directory: list its image files so it's clear what's inside
                const dirUrl = resolved.startsWith("file://") ? resolved : "file://" + resolved;
                if (wallFolderModel.folder !== dirUrl) wallFolderModel.folder = dirUrl;
                root._wallTotal = wallFolderModel.count;
                const dirCount = Math.min(wallFolderModel.count, root.wallLimit);
                for (let i = 0; i < dirCount; i++) {
                    const fp = FileUtils.trimFileProtocol(wallFolderModel.get(i, "filePath"));
                    const fn = wallFolderModel.get(i, "fileName");
                    if (!fp || fp === "") continue;
                    out.push({
                        name: fn,
                        subtitle: FileUtils.shortenHomePath(fp),
                        id: "wall-dir-" + fp, icon: "wallpaper", isPlugin: true, emoji: "",
                        isImage: true, imagePath: FileUtils.trimFileProtocol(fp),
                        execute: () => apply(fp)
                    });
                }
                if (wallFolderModel.count > 0) return out;
            }
            // Single file (or empty/loading folder) → apply as-is
            out.push({
                name: I18nService.tr("Apply %1").replace("%1", FileUtils.fileNameForPath(resolved)),
                subtitle: FileUtils.shortenHomePath(resolved),
                id: "wall-path-" + resolved, icon: "wallpaper", isPlugin: true, emoji: "",
                isImage: true, imagePath: FileUtils.trimFileProtocol(resolved),
                execute: () => apply(resolved)
            });
            return out;
        }

        // Fuzzy match against known wallpapers (default folder + favorites)
        const lowered = arg.toLowerCase();
        const wallHome = FileUtils.trimFileProtocol(Wallpapers.directory);
        const seen = new Set();
        const candidates = [];
        for (let i = 0; i < folderModel.count; i++) {
            const fp = FileUtils.trimFileProtocol(folderModel.get(i, "filePath"));
            const fn = folderModel.get(i, "fileName");
            if (!fp || fp === "" || seen.has(fp)) continue;
            seen.add(fp);
            if (fn && fn.toLowerCase().includes(lowered)) candidates.push({ name: fn, path: fp });
        }
        for (const fav of Wallpapers.favorites) {
            const cleanFav = FileUtils.trimFileProtocol(fav);
            const fn = FileUtils.fileNameForPath(cleanFav);
            if (cleanFav === "" || seen.has(cleanFav)) continue;
            seen.add(cleanFav);
            if (fn && fn.toLowerCase().includes(lowered)) candidates.push({ name: fn, path: cleanFav });
        }
        candidates.sort((a, b) => {
            const aStarts = a.name.toLowerCase().startsWith(lowered);
            const bStarts = b.name.toLowerCase().startsWith(lowered);
            if (aStarts && !bStarts) return -1;
            if (!aStarts && bStarts) return 1;
            return a.name.localeCompare(b.name);
        });

        root._wallTotal = candidates.length;
        const count = Math.min(candidates.length, root.wallLimit);
        for (const c of candidates.slice(0, count)) {
            out.push({
                name: c.name,
                subtitle: FileUtils.shortenHomePath(c.path),
                id: "wall-" + c.path, icon: "wallpaper", isPlugin: true, emoji: "",
                isImage: true, imagePath: FileUtils.trimFileProtocol(c.path),
                execute: () => apply(c.path)
            });
        }
        if (candidates.length === 0) {
            out.push({
                name: I18nService.tr("No matching wallpaper"),
                subtitle: I18nService.tr('No image named "%1" in %2').replace("%1", arg).replace("%2", FileUtils.shortenHomePath(wallHome)),
                id: "wall-none", icon: "search_off", isPlugin: true, emoji: "", execute: () => {}
            });
        }
        return out;
    }

    // Build candidate results for the "color ..." sub-command (shared preview cache)
    function buildColorCommandResults(arg) {
        const out = [];
        const loweredArg = arg.toLowerCase();
        let matched = root.matugenSchemes;
        if (loweredArg !== "") {
            // Use fuzzy for typo-tolerant
            const scored = [];
            for (const s of root.matugenSchemes) {
                const score = root.bestFuzzyScore(loweredArg, [s.name, s.id]);
                if (score >= 0) scored.push({ s, score });
            }
            scored.sort((a,b) => b.score - a.score || a.s.name.localeCompare(b.s.name));
            matched = scored.map(x => x.s);
            if (matched.length === 0) {
                out.push({
                    name: I18nService.tr("No matching scheme"),
                    subtitle: I18nService.tr("Try %1").arg('"' + Config.options.search.settingsPrefix + 'color tonal spot"'),
                    id: "color-none", icon: "palette", isPlugin: true, emoji: "", execute: () => {}
                });
                return out;
            }
        }
        if (matched.length === 0) {
            out.push({
                name: I18nService.tr("No matching scheme"),
                subtitle: I18nService.tr("Try %1").arg('"' + Config.options.search.settingsPrefix + 'color tonal spot"'),
                id: "color-none", icon: "palette", isPlugin: true, emoji: "", execute: () => {}
            });
            return out;
        }
        for (const s of matched) {
            const isCurrent = Config.ready && Config.options.appearance.background.matugen && Config.options.appearance.background.matugenScheme === s.id;
            const key = "desktop_" + s.id;
            const preview = MatugenPreviewService.previews[key] || [];
            out.push({
                name: I18nService.tr(s.name),
                subtitle: (isCurrent ? I18nService.tr("Current") + " · " : "") + s.id,
                id: "color-" + s.id, icon: "palette", isPlugin: true, emoji: "",
                isColor: true, colorPreview: preview,
                execute: () => { Wallpapers.applyScheme(s.id); root.closeAll(); }
            });
        }
        return out;
    }

    function buildBasicColorResults(arg) {
        const out = [];
        const lowered = arg.toLowerCase();
        let list = MatugenPreviewService.basicColors;
        if (lowered !== "") {
            const scored = [];
            for (const c of MatugenPreviewService.basicColors) {
                const score = root.bestFuzzyScore(lowered, [c.name, c.file]);
                if (score >= 0) scored.push({ c, score });
            }
            scored.sort((a,b) => b.score - a.score || a.c.name.localeCompare(b.c.name));
            list = scored.map(x => x.c);
            if (list.length === 0) {
                out.push({
                    name: I18nService.tr("No matching basic color"),
                    subtitle: I18nService.tr("Try %1").arg('"' + Config.options.search.settingsPrefix + 'bcolor dracula"'),
                    id: "bcolor-none", icon: "palette", isPlugin: true, emoji: "", execute: () => {}
                });
                return out;
            }
        }
        for (const c of list) {
            const isCurrent = Config.ready && !Config.options.appearance.background.matugen && Config.options.appearance.background.matugenThemeFile === c.file;
            out.push({
                name: c.name,
                subtitle: (isCurrent ? I18nService.tr("Current") + " · " : "") + c.file,
                id: "bcolor-" + c.file, icon: "palette", isPlugin: true, emoji: "",
                isBasicColor: true, colorPreview: c.colors,
                execute: () => {
                    Config.options.appearance.background.matugen = false;
                    Config.options.appearance.background.matugenScheme = "";
                    Config.options.appearance.background.matugenSource = "";
                    Wallpapers.applyTheme(c.file);
                    root.closeAll();
                }
            });
        }
        return out;
    }

    Timer {
        id: fileSearchTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!Config.ready || !Config.options.search) return;
            const term = root.query.trim().slice(Config.options.search.filePrefix.length).trim();
            if (term.length > 0) {
                fileSearchProc.runSearch(term);
            } else {
                fileSearchProc.results = [];
                _triggerVal++;
            }
        }
    }

    Process {
        id: fileSearchProc
        running: false
        property var results: []
        property string found: "" // the words `results` are for
        property string term: ""
        command: ["fd", "-i", "-t", "f", "--max-results", "20", "", "/home"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n").filter(l => l.length > 0);
                fileSearchProc.found = fileSearchProc.term;
                fileSearchProc.results = lines.map(path => {
                    const parts = path.split("/");
                    const name = parts[parts.length - 1];
                    return {
                        name: name,
                        subtitle: path,
                        id: "file-" + path,
                        icon: "insert_drive_file",
                        isPlugin: true,
                        emoji: "",
                        execute: () => { 
                            Quickshell.execDetached(["xdg-open", path]); 
                            root.closeAll(); 
                        }
                    };
                });
                _triggerVal++;
            }
        }
        function runSearch(term) {
            running = false;
            const home = FileUtils.trimFileProtocol(Directories.home.toString());
            fileSearchProc.term = term;
            // hyprphone: fd is not among the packages the phone gets
            command = ["sh", "-c", 'if command -v fd >/dev/null; then exec fd -i -F -t f --max-results 20 -- "$1" "$2"; fi\n'
                + 'find "$2" -name ".*" -prune -o -type f -iname "*$1*" -print 2>/dev/null | head -n 20', "sh", term, home];
            running = true;
        }
    }

    onQueryChanged: {
        root.wallLimit = 30;
        if (Config.ready && Config.options.search && query.trim().startsWith(Config.options.search.filePrefix)) {
            fileSearchTimer.restart();
        }
        if (Config.ready && Config.options.search) {
            const q = query.trim().toLowerCase();
            const p = Config.options.search.settingsPrefix.toLowerCase();
            if (q.startsWith(p + "color") || q.startsWith(p + "bcolor")) {
                MatugenPreviewService.refreshPreviews();
            }
        }
    }

    Process {
        id: cliphistProc
        command: ["cliphist", "-preview-width", "500", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n").filter(l => l.trim().length > 0);
                const parsed = lines.slice(0, 50).map(line => {
                    const id = line.split("\t")[0];
                    const isImage = line.includes("[[ binary data");
                    return { id: id, raw: line, isImage: isImage };
                });
                const unfiltered = parsed;
                let newHistory = parsed;
                if (root._pendingDeleteRaws.length > 0) {
                    const pend = root._pendingDeleteRaws;
                    newHistory = newHistory.filter(e => pend.indexOf(e.raw) === -1);
                }
                if (JSON.stringify(newHistory) !== JSON.stringify(root.clipboardHistory)) {
                    root.clipboardHistory = newHistory;
                }
                if (root._pendingDeleteRaws.length > 0) {
                    const stillPending = root._pendingDeleteRaws.filter(raw => unfiltered.some(e => e.raw === raw));
                    if (stillPending.length !== root._pendingDeleteRaws.length) {
                        root._pendingDeleteRaws = stillPending;
                    }
                }
            }
        }
    }

    Timer {
        id: deleteRefreshTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (cliphistProc.running) { restart(); return; }
            cliphistProc.running = true;
        }
    }
    Timer {
        id: deleteRetryTimer
        interval: 700
        repeat: false
        onTriggered: {
            if (cliphistProc.running) { restart(); return; }
            cliphistProc.running = true;
        }
    }
    Timer {
        id: pendingClearTimer
        interval: 2500
        repeat: false
        onTriggered: {
            if (root._pendingDeleteRaws.length > 0) {
                root._pendingDeleteRaws = [];
                if (!cliphistProc.running) cliphistProc.running = true;
            }
        }
    }

    Timer {
        id: cliphistTimer
        interval: 2500
        running: GlobalStates.launcherOpen
        repeat: true
        onTriggered: {
            if (deleteRefreshTimer.running || deleteRetryTimer.running) return;
            cliphistProc.running = true;
        }
    }

    FileView {
        id: usageFile
        path: Quickshell.shellPath("data/app_usage.json")
        watchChanges: true
        onLoaded: {
            try {
                root.usageData = JSON.parse(text());
            } catch(e) {
                root.usageData = {};
            }
            triggerUpdate();
        }
    }

    // hyprphone: start apps through Hyprland's exec, so they run as the compositor's
    // children with its environment and window rules, not as children of the shell.
    // Quickshell's own launch stays as the fallback off Hyprland. Apps marked
    // Terminal=true open in the first terminal found (the shell's launch skips that).
    function _shQuote(a) {
        return "'" + String(a).replace(/'/g, "'\\''") + "'";
    }
    // `action`: one of the entry's own shortcuts ("New private window") instead of the app
    function launchApp(entry, action = null) {
        const onHyprland = !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE");
        const what = action ?? entry;
        const args = what && what.command ? Array.from(what.command) : [];
        if (!PhoneConfig.enabled || !onHyprland || args.length === 0) {
            what.execute();
            return;
        }
        let cmd = args.map(root._shQuote).join(" ");
        // A scope of its own, so eidolon-power can freeze it while the screen is off.
        // Not an Android window: its frames have to be taken as they come.
        const own = !String(args[0]).includes("eidolon-android");
        const run = own ? "run=; command -v eidolon-app >/dev/null && run='eidolon-app -n "
            + String(entry.id).replace(/[^A-Za-z0-9_.-]/g, "-") + " --'; " : "run=; ";
        if (entry.runInTerminal)
            cmd = run + "if command -v kitty >/dev/null; then exec $run kitty " + cmd
                + "; elif command -v foot >/dev/null; then exec $run foot " + cmd
                + "; else exec $run alacritty -e " + cmd + "; fi";
        else cmd = run + "exec $run " + cmd;
        if (entry.workingDirectory)
            cmd = "cd " + root._shQuote(entry.workingDirectory) + " && " + cmd;
        const lua = cmd.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
        Hyprland.dispatch(HyprlandCompat.isLua ? `hl.dsp.exec_cmd("${lua}")` : `exec ${cmd}`);
    }

    function recordExecution(appId) {
        if (!appId || !Config.options.search.enableUsageTracking) return;
        
        let currentUsage = root.usageData[appId];
        
        // Migrate old format (number) to new format (object)
        if (typeof currentUsage === "number") {
            currentUsage = { total: currentUsage, history: [] };
        } else if (!currentUsage || typeof currentUsage !== "object") {
            currentUsage = { total: 0, history: [] };
        }
        
        const now = Date.now();
        currentUsage.total += 1;
        
        if (!Array.isArray(currentUsage.history)) {
            currentUsage.history = [];
        }
        currentUsage.history.push(now);
        
        // Clean up history older than 30 days
        const thirtyDaysAgo = now - (30 * 24 * 60 * 60 * 1000);
        currentUsage.history = currentUsage.history.filter(t => t > thirtyDaysAgo);
        
        root.usageData[appId] = currentUsage;
        
        const dataStr = JSON.stringify(root.usageData);
        const path = Quickshell.shellPath("data/app_usage.json");
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" > "$2"', "sh", dataStr, path]);
        triggerUpdate();
    }

    property var allApps: []
    property string selectedCategory: "All"
    
    Timer {
        id: debounceUpdateTimer
        interval: 500
        repeat: false
        onTriggered: root.updateAppModel()
    }

    function triggerUpdate() {
        debounceUpdateTimer.restart()
    }

    readonly property var categories: {
        const cats = new Set([/*tr*/ "All"]);
        allApps.forEach(app => {
            if (app.category && app.category !== "Application" && app.category !== "Other") {
                cats.add(app.category);
            }
        });
        const sortedCats = Array.from(cats).sort((a, b) => {
            if (a === "All") return -1;
            if (b === "All") return 1;
            return I18nService.tr(a).localeCompare(I18nService.tr(b));
        });
        if (allApps.some(app => app.category === "Other")) sortedCats.push("Other");
        return sortedCats;
    }
    
    Timer {
        id: retryTimer
        interval: 2000
        running: allApps.length < 5
        repeat: true
        onTriggered: triggerUpdate()
    }
    
    Component.onCompleted: {
        triggerUpdate()
        cliphistProc.running = true
        usageFile.reload()
        recentEmojiFile.reload()
    }

    Connections {
        target: GlobalStates
        function onLauncherOpenChanged() {
            if (GlobalStates.launcherOpen) {
                if (allApps.length === 0) triggerUpdate();
                cliphistProc.running = true;
            }
        }
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { triggerUpdate() }
    }

    // Re-sort immediately when usage tracking is toggled
    Connections {
        target: Config.options.search
        function onEnableUsageTrackingChanged() { triggerUpdate() }
    }

    // how much an app is used, the last days counting more
    function smartScore(id): real {
        const usage = root.usageData[id];
        let score = 0;
        if (typeof usage === "number") {
            score = usage;
        } else if (usage && typeof usage === "object") {
            let total = usage.total || 0;
            let todayCount = 0;
            let weekCount = 0;
            const now = Date.now();
            const oneDay = 24 * 60 * 60 * 1000;
            const sevenDays = 7 * oneDay;
            
            if (Array.isArray(usage.history)) {
                for (let i = 0; i < usage.history.length; i++) {
                    const t = usage.history[i];
                    if (now - t <= oneDay) todayCount++;
                    if (now - t <= sevenDays) weekCount++;
                }
            }
            score = (total * 1) + (weekCount * 5) + (todayCount * 10);
        }
        return score;
    }

    // hyprphone: the shell's own gallery, with the apps like Android's Photos
    function screenshotsApp(): var {
        const id = "hyprphone-screenshots";
        return {
            name: I18nService.tr("Screenshots"), subtitle: "", icon: "photo_library", id: id, isPlugin: true, emoji: "", category: "Graphics",
            smartScore: root.smartScore(id), words: Rules.wordsFor("Screenshots"),
            execute: () => { root.recordExecution(id); GlobalStates.screenshotGalleryOpen = true; }
        };
    }

    function updateAppModel() {
        const apps = Array.from(DesktopEntries.applications.values);
        if (apps.length === 0) return;
        
        const uniqueApps = new Map();
        for (const app of apps) {
            if (!uniqueApps.has(app.id)) uniqueApps.set(app.id, app);
        }
        
        const mapped = Array.from(uniqueApps.values()).map(app => {
            let category = /*tr*/ "Other";
            
            if (app.categories && Array.isArray(app.categories)) {
                const cats = app.categories;
                if (cats.includes("Game")) category = /*tr*/ "Games";
                else if (cats.includes("Development")) category = /*tr*/ "Development";
                else if (cats.includes("Office")) category = /*tr*/ "Office";
                else if (cats.includes("Network") || cats.includes("WebBrowser")) category = /*tr*/ "Internet";
                else if (cats.includes("AudioVideo") || cats.includes("Audio") || cats.includes("Video")) category = /*tr*/ "Multimedia";
                else if (cats.includes("Settings")) category = /*tr*/ "Settings";
                else if (cats.includes("System")) category = /*tr*/ "System";
                else if (cats.includes("Graphics")) category = /*tr*/ "Graphics";
                else if (cats.includes("Utility")) category = /*tr*/ "Utility";
            }
            
            if (category === "Other") {
                const id = app.id.toLowerCase();
                const name = app.name.toLowerCase();
                if (id.includes("game") || id.includes("steam") || id.includes("retroarch")) category = "Games";
                else if (id.includes("code") || id.includes("vsc") || id.includes("studio") || id.includes("devel") || id.includes("python") || id.includes("rust")) category = "Development";
                else if (id.includes("office") || id.includes("word") || id.includes("excel") || id.includes("calc") || id.includes("pdf") || id.includes("note")) category = "Office";
                else if (id.includes("browser") || id.includes("firefox") || id.includes("chrome") || id.includes("internet") || id.includes("mail")) category = "Internet";
                else if (id.includes("player") || id.includes("vlc") || id.includes("mpv") || id.includes("music") || id.includes("video") || id.includes("audio")) category = "Multimedia";
                else if (id.includes("setting") || id.includes("config") || id.includes("control") || id.includes("tweak")) category = "Settings";
                else if (id.includes("terminal") || id.includes("system") || id.includes("monitor") || id.includes("file") || id.includes("manage")) category = "System";
                else if (id.includes("graphic") || id.includes("draw") || id.includes("paint") || id.includes("photo") || id.includes("gimp") || id.includes("inkscape")) category = "Graphics";
            }

            return {
                name: app.name,
                icon: app.icon || "application-x-executable",
                id: app.id,
                execute: () => { recordExecution(app.id); root.launchApp(app); },
                isPlugin: false,
                subtitle: app.id,
                category: category,
                emoji: "",
                smartScore: root.smartScore(app.id),
                // what else it is found by; an id without its "org." and ".desktop"
                words: [app.genericName, ...Array.from(app.keywords ?? []), ...app.id.split(".").slice(app.id.includes(".") ? 1 : 0)]
            };
        }).concat(PhoneConfig.enabled ? [root.screenshotsApp()] : []).sort((a, b) => {
            if (Config.options.search.enableUsageTracking && b.smartScore !== a.smartScore) return b.smartScore - a.smartScore;
            return a.name.localeCompare(b.name);
        });
        
        allApps = mapped;
        _triggerVal++;

    }
    
    property int _triggerVal: 0

    Process {
        id: mathProc
        property string result: ""
        command: ["qalc", "-t"]
        stdout: StdioCollector {
            onStreamFinished: { mathProc.result = this.text.trim(); }
        }
        function calculate(expr) {
            running = false;
            command = ["qalc", "-t", expr];
            running = true;
        }
    }

    property var emojiList: []
    property bool emojisLoaded: false
    property string selectedEmojiCategory: ""
    property var recentEmojis: []

    readonly property var emojiCategories: {
        const byCat = {};
        const order = [];
        for (const item of root.emojiList) {
            if (!byCat[item.category]) {
                byCat[item.category] = [];
                order.push(item.category);
            }
            byCat[item.category].push(item);
        }
        const arr = [];
        for (const name of order) arr.push({ name, emojis: byCat[name] });
        return arr;
    }

    readonly property var emojiTabs: {
        const tabs = [];
        if (root.recentEmojis.length > 0) tabs.push("Recent");
        for (const cat of root.emojiCategories) tabs.push(cat.name);
        return tabs;
    }

    FileView {
        id: emojiFile
        path: Quickshell.shellPath("data/emojis.txt")
        watchChanges: true
        onLoaded: {
            const lines = text().split("\n");
            const list = [];
            for (const line of lines) {
                const parts = line.split("\t");
                if (parts.length >= 3) list.push({ emoji: parts[0], category: parts[1], name: parts[2] });
            }
            emojiList = list;
            emojisLoaded = true;
            if (!root.selectedEmojiCategory && root.emojiTabs.length > 0) {
                root.selectedEmojiCategory = root.recentEmojis.length > 0 ? "Recent" : root.emojiTabs[0];
            }
        }
    }

    FileView {
        id: recentEmojiFile
        path: Quickshell.shellPath("data/emoji_recent.json")
        watchChanges: true
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                if (Array.isArray(parsed)) root.recentEmojis = parsed.slice(0, 40);
            } catch(e) {
                root.recentEmojis = [];
            }
            if (!root.selectedEmojiCategory && root.emojiTabs.length > 0) {
                root.selectedEmojiCategory = root.recentEmojis.length > 0 ? "Recent" : root.emojiTabs[0];
            }
        }
    }

    readonly property bool isEmojiMode: {
        if (!Config.ready || !Config.options.search) return false;
        return root.query.trim().startsWith(Config.options.search.emojiPrefix);
    }

    readonly property bool isClipboardMode: {
        if (!Config.ready || !Config.options.search) return false;
        return root.query.trim().startsWith(Config.options.search.clipboardPrefix);
    }

    readonly property bool isWallMode: {
        if (!Config.ready || !Config.options.search) return false;
        const q = root.query.trim().toLowerCase();
        const p = Config.options.search.settingsPrefix.toLowerCase();
        if (!q.startsWith(p)) return false;
        const after = q.slice(p.length).trim();
        // on the phone "wall" is the beginning of "wallpaper", a word like any other
        if (PhoneConfig.enabled) return /^[dl]?wall\s/.test(root.query.toLowerCase().slice(p.length));
        return after.startsWith("wall") || after.startsWith("dwall") || after.startsWith("lwall");
    }

    readonly property string emojiQuery: root.isEmojiMode ? root.query.trim().slice(Config.options.search.emojiPrefix.length).trim().toLowerCase() : ""

    readonly property var emojiSections: {
        if (!root.isEmojiMode || root.emojiList.length === 0) return [];
        const sections = [];
        if (root.recentEmojis.length > 0) sections.push({ label: "Recent Emoji", emojis: root.recentEmojis });
        for (const cat of root.emojiCategories) sections.push({ label: cat.name, emojis: cat.emojis });
        return sections;
    }

    readonly property var emojiSearchResults: {
        if (!root.isEmojiMode || root.emojiList.length === 0 || root.emojiQuery === "") return [];
        const q = root.emojiQuery;
        const found = [];
        for (const item of root.emojiList) {
            if (item.name.toLowerCase().includes(q) || item.category.toLowerCase().includes(q)) found.push(item);
        }
        found.sort((a, b) => {
            const aStarts = a.name.toLowerCase().startsWith(q);
            const bStarts = b.name.toLowerCase().startsWith(q);
            if (aStarts && !bStarts) return -1;
            if (!aStarts && bStarts) return 1;
            return a.name.localeCompare(b.name);
        });
        return found.slice(0, 150);
    }

    function recordEmojiUse(item) {
        if (!item || !item.emoji) return;
        const recents = root.recentEmojis.filter(r => r.emoji !== item.emoji);
        recents.unshift({ emoji: item.emoji, category: item.category || "", name: item.name || "" });
        root.recentEmojis = recents.slice(0, 40);
        if (!root.selectedEmojiCategory && root.emojiTabs.length > 0) {
            root.selectedEmojiCategory = "Recent";
        }
        const dataStr = JSON.stringify(root.recentEmojis);
        const path = Quickshell.shellPath("data/emoji_recent.json");
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" > "$2"', "sh", dataStr, path]);
    }

    function useEmoji(item) {
        if (!item) return;
        Quickshell.clipboardText = item.emoji;
        SnackbarService.show(I18nService.tr("Emoji copied to clipboard"));
        root.recordEmojiUse(item);
        root.closeAll();
    }

    readonly property bool isPluginSearch: {
        const stripped = query.trim();
        if (!Config.ready || !Config.options.search) return false;
        return [
            Config.options.search.mathPrefix,
            Config.options.search.webPrefix,
            Config.options.search.emojiPrefix,
            Config.options.search.clipboardPrefix,
            Config.options.search.filePrefix,
            Config.options.search.commandPrefix,
            Config.options.search.toolsPrefix,
            Config.options.search.settingsPrefix
        ].some(p => stripped.startsWith(p));
    }

    readonly property var results: {
        const strippedQuery = query.trim();
        const isClipboard = strippedQuery.startsWith(Config.options.search.clipboardPrefix);
        if (isClipboard) clipboardHistory; 
        _triggerVal
        if (AppLaunch.picker) return root.appsToAdd(strippedQuery);
        
        if (strippedQuery === "") {
            if (Config.ready && Config.options.search && Config.options.search.enableGrouping && selectedCategory !== "All") {
                return allApps.filter(app => app.category === selectedCategory);
            }
            return allApps;
        }

        const results = [];
        if (!Config.ready || !Config.options.search) return allApps;

        if (strippedQuery.startsWith(Config.options.search.mathPrefix)) {
            const mathExpr = strippedQuery.slice(Config.options.search.mathPrefix.length).trim();
            if (mathExpr.length > 0) {
                mathProc.calculate(mathExpr);
                results.push({
                    name: I18nService.tr("Math Result"),
                    subtitle: mathExpr + " = " + (mathProc.result || "..."),
                    id: "math-result", icon: "calculate", isPlugin: true, emoji: "",
                    execute: () => { Quickshell.clipboardText = mathProc.result; SnackbarService.show(I18nService.tr("Result copied to clipboard")); root.closeAll(); }
                });
            }
        } else if (strippedQuery.startsWith(Config.options.search.webPrefix)) {
            const webQuery = strippedQuery.slice(Config.options.search.webPrefix.length).trim();
            if (webQuery.length > 0) {
                results.push({
                    name: I18nService.tr("Search Web"), subtitle: webQuery, id: "web-search", icon: "public", isPlugin: true, emoji: "",
                    execute: () => { Qt.openUrlExternally("https://www.google.com/search?q=" + encodeURIComponent(webQuery)); root.closeAll(); }
                });
            }
        } else if (strippedQuery.startsWith(Config.options.search.emojiPrefix)) {
            const emojiQuery = strippedQuery.slice(Config.options.search.emojiPrefix.length).toLowerCase().trim();
            const emojiResults = [];
            for (const item of emojiList) {
                if (item.name.includes(emojiQuery) || emojiQuery === "") {
                    emojiResults.push({
                        name: item.name, subtitle: I18nService.tr(item.category || "Emoji"), emoji: item.emoji, category: "Emoji", id: "emoji-" + item.name, icon: "face", isPlugin: true,
                        execute: () => { root.useEmoji(item); }
                    });
                }
            }
            emojiResults.sort((a, b) => {
                const aStarts = a.name.toLowerCase().startsWith(emojiQuery);
                const bStarts = b.name.toLowerCase().startsWith(emojiQuery);
                if (aStarts && !bStarts) return -1;
                if (!aStarts && bStarts) return 1;
                return a.name.localeCompare(b.name);
            });
            results.push(...emojiResults.slice(0, 50));
        } else if (strippedQuery.startsWith(Config.options.search.clipboardPrefix)) {
            const clipQuery = strippedQuery.slice(Config.options.search.clipboardPrefix.length).toLowerCase().trim();
            const clipResults = [];
            for (const entryObj of clipboardHistory) {
                const entry = entryObj.raw;
                const cleanName = entry.replace(/^\d+\t/, "").trim();
                if (cleanName.toLowerCase().includes(clipQuery) || clipQuery === "") {
                    const thumbPath = entryObj.isImage ? (root.clipboardThumbnailDir + "/" + entryObj.id + ".png") : "";
                    let displayName = cleanName;
                    if (entryObj.isImage) {
                        const match = cleanName.match(/\[\[ binary data (.*?) \]\]/);
                        if (match && match[1]) {
                            displayName = match[1];
                        }
                    }
                    clipResults.push({
                        name: displayName,
                        subtitle: entryObj.isImage ? I18nService.tr("Image") : "",
                        rawValue: entry, id: "clip-" + entryObj.id, icon: entryObj.isImage ? "image" : "content_paste",
                        isPlugin: true, isImage: entryObj.isImage, imagePath: thumbPath, emoji: "",
                        execute: () => {
                            Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "sh", entryObj.id]);
                            root.closeAll();
                        }
                    });
                }
            }
            if (clipQuery !== "") {
                clipResults.sort((a, b) => {
                    const aStarts = a.subtitle.toLowerCase().startsWith(clipQuery);
                    const bStarts = b.subtitle.toLowerCase().startsWith(clipQuery);
                    if (aStarts && !bStarts) return -1;
                    if (!aStarts && bStarts) return 1;
                    
                    // If both start with query or both don't, maintain chronological order
                    // We use the numeric ID from cliphist (higher is newer)
                    const idA = parseInt(a.id.replace("clip-", ""));
                    const idB = parseInt(b.id.replace("clip-", ""));
                    return idB - idA;
                });
            }
            results.push(...clipResults.slice(0, 50));
        } else if (strippedQuery.startsWith(Config.options.search.commandPrefix)) {
            const cmdQuery = strippedQuery.slice(Config.options.search.commandPrefix.length).toLowerCase().trim();
            const cmdResults = [];
            if (PhoneConfig.enabled) {
                return cmdQuery === "" ? root.phoneActions.slice().sort((a, b) => a.name.localeCompare(b.name))
                    : root.levelResult(cmdQuery).concat(root.findActions(cmdQuery).map(f => f.result));
            }

            if (cmdQuery.startsWith("vol ") || cmdQuery.startsWith("volume ")) {
                const volStr = cmdQuery.replace("volume ", "").replace("vol ", "").trim();
                const volNum = parseInt(volStr);
                if (!isNaN(volNum) && volNum >= 0 && volNum <= 100) {
                    cmdResults.push({
                        name: I18nService.tr("Set volume to %1%").arg(volNum), subtitle: I18nService.tr("Audio"), id: "cmd-vol-" + volNum, icon: "volume_up", isPlugin: true, emoji: "",
                        execute: () => { 
                            Audio.setVolume(volNum / 100);
                            root.closeAll(); 
                        }
                    });
                }
            }

            if (cmdQuery.startsWith("bri ") || cmdQuery.startsWith("brightness ")) {
                const briStr = cmdQuery.replace("brightness ", "").replace("bri ", "").trim();
                const briNum = parseInt(briStr);
                if (!isNaN(briNum) && briNum >= 0 && briNum <= 100) {
                    cmdResults.push({
                        name: I18nService.tr("Set brightness to %1%").arg(briNum), subtitle: I18nService.tr("Display"), id: "cmd-bri-" + briNum, icon: "light_mode", isPlugin: true, emoji: "",
                        execute: () => { 
                            const focusedName = Hyprland.focusedMonitor?.name;
                            const monitor = Brightness.getMonitorByName(focusedName);
                            if (monitor) monitor.setBrightness(briNum / 100);
                            else if (Brightness.monitors.length > 0) Brightness.monitors[0].setBrightness(briNum / 100);
                            root.closeAll(); 
                        }
                    });
                }
            }

            // Search both commands and tools under the command prefix (fuzzy, typo-tolerant)
            // Touch deps so results re-evaluates when install state or toggle state changes
            const _warpAvail = Network.warpCLIInstalled;
            const _warpConn = Network.warpConnected;
            const _eeAvail = EasyEffects.available;
            const _eeActive = EasyEffects.active;
            const _consAvail = ConservationMode.available;
            const _consActive = ConservationMode.active;
            const _wifiEn = Network.wifiEnabled;
            const _btEn = BluetoothStatus.enabled;
            const _audioMuted = Audio.muted;
            const _micMuted = Audio.microphoneMuted;
            const _gameActive = GameMode.active;
            const _songRunning = SongRec.running;
            const _darkMode = Config.ready ? Config.options.appearance.background.darkmode : false;
            const _caffeine = Config.ready ? Config.options.quickSettings.caffeineActive : false;
            const _dndMode = Notifications.mode;
            const _nightActive = Hyprsunset.active;
            void _warpAvail; void _warpConn; void _eeAvail; void _eeActive; void _consAvail; void _consActive;
            void _wifiEn; void _btEn; void _audioMuted; void _micMuted; void _gameActive; void _songRunning;
            void _darkMode; void _caffeine; void _dndMode; void _nightActive;

            const allCommandsAndTools = root.quickCommands.concat(root.quickTools);
            if (cmdQuery === "") {
                for (const cmd of allCommandsAndTools) {
                    if (cmd.available === false) continue;
                    cmdResults.push(cmd);
                }
                cmdResults.sort((a, b) => a.name.localeCompare(b.name));
            } else {
                const scored = [];
                for (const cmd of allCommandsAndTools) {
                    if (cmd.available === false) continue;
                    const haystacks = [cmd.key, cmd.name, cmd.subtitle, cmd.id];
                    if (cmd.keywords) haystacks.push(...cmd.keywords);
                    const score = root.bestFuzzyScore(cmdQuery, haystacks);
                    if (score >= 0) scored.push({ cmd, score });
                }
                scored.sort((a, b) => b.score - a.score || a.cmd.name.localeCompare(b.cmd.name));
                for (const s of scored) cmdResults.push(s.cmd);
            }
            results.push(...cmdResults);
        } else if (strippedQuery.startsWith(Config.options.search.toolsPrefix)) {
            const toolQuery = strippedQuery.slice(Config.options.search.toolsPrefix.length).toLowerCase().trim();
            const toolResults = [];
            if (toolQuery === "") {
                for (const tool of root.quickTools) toolResults.push(tool);
                toolResults.sort((a, b) => a.name.localeCompare(b.name));
            } else {
                const scored = [];
                for (const tool of root.quickTools) {
                    const haystacks = [tool.key, tool.name, tool.subtitle, tool.id];
                    if (tool.keywords) haystacks.push(...tool.keywords);
                    const score = root.bestFuzzyScore(toolQuery, haystacks);
                    if (score >= 0) scored.push({ tool, score });
                }
                scored.sort((a, b) => b.score - a.score || a.tool.name.localeCompare(b.tool.name));
                for (const s of scored) toolResults.push(s.tool);
            }
            results.push(...toolResults);
        } else if (strippedQuery.startsWith(Config.options.search.settingsPrefix)) {
            const settingsQuery = strippedQuery.slice(Config.options.search.settingsPrefix.length).trim();
            const lowerSettingsQuery = settingsQuery.toLowerCase();
            if (PhoneConfig.enabled && !root.isWallMode && !/^b?color\s/.test(lowerSettingsQuery)) {
                return lowerSettingsQuery === "" ? root.settingsItems.filter(i => i.result.subtitle === I18nService.tr("Settings")).map(i => i.result)
                    : root.findSettings(lowerSettingsQuery).map(f => f.result);
            }
            if (lowerSettingsQuery === "lwall" || lowerSettingsQuery.startsWith("lwall ")) {
                results.push(...root.buildWallCommandResults(settingsQuery.slice(5).trim(), "lock"));
            } else if (lowerSettingsQuery === "dwall" || lowerSettingsQuery.startsWith("dwall ")) {
                results.push(...root.buildWallCommandResults(settingsQuery.slice(5).trim(), "desktop"));
            } else if (lowerSettingsQuery === "wall" || lowerSettingsQuery.startsWith("wall ")) {
                results.push(...root.buildWallCommandResults(settingsQuery.slice(4).trim(), "desktop"));
            } else if (lowerSettingsQuery === "bcolor" || lowerSettingsQuery.startsWith("bcolor ")) {
                results.push(...root.buildBasicColorResults(settingsQuery.slice("bcolor".length).trim()));
            } else if (lowerSettingsQuery === "color" || lowerSettingsQuery.startsWith("color ")) {
                results.push(...root.buildColorCommandResults(settingsQuery.slice("color".length).trim()));
            } else if (settingsQuery.length === 0) {
                results.push({
                    name: I18nService.tr("Set Desktop Wallpaper"), subtitle: I18nService.tr('Type "%1dwall <name or path>"').replace("%1", Config.options.search.settingsPrefix), id: "wall-hint", icon: "wallpaper", isPlugin: true, emoji: "", keepOpen: true, execute: () => { root.query = Config.options.search.settingsPrefix + "dwall "; }
                });
                results.push({
                    name: I18nService.tr("Set Lock Screen Wallpaper"), subtitle: I18nService.tr('Type "%1lwall <name or path>"').replace("%1", Config.options.search.settingsPrefix), id: "lwall-hint", icon: "lock", isPlugin: true, emoji: "", keepOpen: true, execute: () => { root.query = Config.options.search.settingsPrefix + "lwall "; }
                });
                results.push({
                    name: I18nService.tr("Set Color Scheme"), subtitle: I18nService.tr('Type "%1color <scheme>"').replace("%1", Config.options.search.settingsPrefix), id: "color-hint", icon: "palette", isPlugin: true, emoji: "", keepOpen: true, execute: () => { root.query = Config.options.search.settingsPrefix + "color "; }
                });
                results.push({
                    name: I18nService.tr("Set Basic Color"), subtitle: I18nService.tr('Type "%1bcolor <name>"').replace("%1", Config.options.search.settingsPrefix), id: "bcolor-hint", icon: "palette", isPlugin: true, emoji: "", keepOpen: true, execute: () => { root.query = Config.options.search.settingsPrefix + "bcolor "; }
                });
                const allSettings = SearchRegistry.getAllResults();
                for (const res of allSettings) {
                    results.push({
                        name: res.name,
                        subtitle: res.where,
                        id: "settings-all-" + res.pageIndex + "-" + res.matchedString,
                        icon: "settings",
                        isPlugin: true,
                        emoji: "",
                        execute: () => {
                            SearchRegistry.pendingJump = { pageIndex: res.pageIndex, query: res.matchedString };
                            GlobalStates.settingsOpen = true;
                            root.closeAll();
                        }
                    });
                }
            } else {
                const settingsResults = SearchRegistry.getResultsRanked(settingsQuery);
                for (const res of settingsResults) {
                    results.push({
                        name: res.name,
                        subtitle: res.where,
                        id: "settings-" + res.pageIndex + "-" + res.matchedString,
                        icon: "settings",
                        isPlugin: true,
                        emoji: "",
                        execute: () => {
                            SearchRegistry.pendingJump = { pageIndex: res.pageIndex, query: res.matchedString };
                            GlobalStates.settingsOpen = true;
                            root.closeAll();
                        }
                    });
                }
                if (settingsResults.length === 0) {
                    results.push({
                        name: I18nService.tr("No settings found"), subtitle: I18nService.tr("Try a different search term"), id: "settings-none", icon: "search_off", isPlugin: true, emoji: "", execute: () => {}
                    });
                }
            }
        } else if (strippedQuery.startsWith(Config.options.search.filePrefix)) {
            const fileQuery = strippedQuery.slice(Config.options.search.filePrefix.length).toLowerCase().trim();
            const fileResults = fileSearchProc.results.slice();
            fileResults.sort((a, b) => {
                const aStarts = a.name.toLowerCase().startsWith(fileQuery);
                const bStarts = b.name.toLowerCase().startsWith(fileQuery);
                if (aStarts && !bStarts) return -1;
                if (!aStarts && bStarts) return 1;
                return a.name.localeCompare(b.name);
            });
            results.push(...fileResults);
            if (fileSearchProc.results.length === 0 && strippedQuery.length > 1 && fileSearchProc.found.toLowerCase() !== fileQuery) {
                 results.push({
                    name: I18nService.tr("Searching Files..."), subtitle: I18nService.tr("Please wait"), id: "file-searching", icon: "search", isPlugin: true, emoji: "", execute: () => {}
                });
            }
        }

        if (!isPluginSearch) {
            const loweredQuery = strippedQuery.toLowerCase();
            if (loweredQuery === "") {
                // No query: already handled above (allApps)
            } else if (PhoneConfig.enabled) {
                return root.phoneResults(loweredQuery);
            } else {
                // Fuzzy, typo-tolerant for apps (still respects smartScore)
                const scoredApps = [];
                for (const app of allApps) {
                    const haystacks = [app.name, app.id];
                    const score = root.bestFuzzyScore(loweredQuery, haystacks);
                    if (score >= 0) scoredApps.push({ app, score });
                }
                // If fuzzy finds nothing, fallback to empty (will later fallback to allApps via final return)
                scoredApps.sort((a, b) => {
                    if (b.score !== a.score) return b.score - a.score;
                    if (Config.options.search.enableUsageTracking) {
                        if (b.app.smartScore !== a.app.smartScore) return b.app.smartScore - a.app.smartScore;
                    }
                    return a.app.name.localeCompare(b.app.name);
                });
                const filteredApps = scoredApps.map(x => x.app);
                results.push(...filteredApps);
            }
        }

        return (results.length > 0 || strippedQuery === "" || PhoneConfig.enabled) ? results : allApps;
    }
}
