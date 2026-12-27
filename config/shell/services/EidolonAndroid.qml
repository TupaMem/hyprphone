pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * The settings of Eidolon's small Android, through its command eidolon-android. What a
 * setting takes and when it counts, Eidolon knows (docs/ANDROID_APPS.md there); `values`
 * is what the command printed, key by key.
 */
Singleton {
    id: root

    property bool present: false // the command is there
    property var values: ({})
    property var pending: ({})   // key -> the value being set
    property string error: ""
    property bool watching: false // the page is open: look now and then

    readonly property string state: values.state ?? ""  // none, stopped, starting, drivers, booting, apps, asleep
    readonly property bool ready: values.dpi_default !== undefined
    readonly property string restart: values.restart ?? "" // what has to start again: "", apps, container

    // the value in force, or `fallback` where nothing is set
    function value(key: string, fallback: string): string {
        const v = root.pending[key] ?? root.values[key] ?? "";
        return v === "" || v === "default" ? fallback : v;
    }

    function refresh(): void { root.ask(["settings"]); }
    function set(key: string, value: string): void {
        root.pending = Object.assign({}, root.pending, { [key]: value });
        root.ask(["set", key, value]);
    }
    function restartNow(what: string): void { root.ask(["restart", what]); }
    /** The same, after saying what it takes along. */
    function askRestart(what: string): void {
        const whole = what === "container", lost = whole ? Number(root.values.in_ram ?? 0) : 0;
        DialogService.requestConfirmation({
            titleText: whole ? I18nService.tr("Restart Android whole?") : I18nService.tr("Restart Android's apps?"),
            messageText: (whole ? I18nService.tr("Open Android apps close, sound and Bluetooth stop for about a minute.")
                : I18nService.tr("Open Android apps close. They are back in up to 4 minutes; sound and Bluetooth go on."))
                + (lost > 0 ? " " + I18nService.trn("%1 app installed from a file will be gone.", "%1 apps installed from files will be gone.", lost) : ""),
            iconText: "restart_alt", confirmText: I18nService.tr("Restart Android"), isDestructive: lost > 0
        }, () => root.restartNow(what), null);
    }
    function reset(): void { for (const k of ["dpi", "font", "theme", "locale", "screen", "keep"]) if (root.values[k]) root.set(k, "default"); }

    // one after the other
    property var queue: []
    function ask(args: var): void {
        const same = a => a[0] === args[0] && (args[0] !== "set" || a[1] === args[1]);
        root.queue = root.queue.filter(a => !same(a)).concat([args]);
        root.next();
    }
    function next(): void {
        if (asker.running || root.queue.length === 0) return;
        asker.args = root.queue[0];
        root.queue = root.queue.slice(1);
        asker.running = true;
    }
    Process {
        id: asker
        property var args: ["settings"]
        command: ["sh", "-c", 'command -v eidolon-android >/dev/null || exit 3; exec eidolon-android "$@"', "sh"].concat(args)
        stdout: StdioCollector { id: out }
        stderr: StdioCollector { id: err }
        onExited: exitCode => {
            const [what, key] = args;
            if (exitCode === 3) { root.present = false; root.queue = []; return; }
            root.present = true;
            if (what === "settings") {
                if (exitCode === 0) root.values = out.text.trim().split("\n").reduce((all, l) => { all[l.slice(0, l.indexOf("="))] = l.slice(l.indexOf("=") + 1); return all; }, {});
                else if (root.values.state === undefined) root.values = { state: "none" };
                // shown until the first answer that knows it
                if (!root.queue.some(a => a[0] === "set")) root.pending = ({});
            } else {
                root.error = exitCode === 0 ? "" : I18nService.tr("Android did not take it");
                if (exitCode !== 0) { console.warn(`[EidolonAndroid] ${args.join(" ")}: ${err.text.trim()}`); const p = Object.assign({}, root.pending); delete p[key]; root.pending = p; }
                if (!root.queue.some(a => a[0] === "settings")) root.queue = root.queue.concat([["settings"]]);
            }
            Qt.callLater(root.next);
        }
    }
    Component.onCompleted: refresh()
    Timer { interval: 5000; repeat: true; running: root.watching && root.present; onTriggered: root.refresh() }
}
