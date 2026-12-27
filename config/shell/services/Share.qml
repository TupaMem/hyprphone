pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "."

/**
 * Handing a picture on. Linux has no common way for that as Android has, so this offers what
 * is there: devices of KDE Connect, apps known to take a file for sending, messengers (the
 * picture is copied and the messenger opened, it is pasted there), and the apps that open
 * pictures. The sheet is panels/Share/ShareSheet.qml.
 */
Singleton {
    id: root

    property string path: ""
    property var devices: [] // [{ id, name }]
    property var openers: [] // desktop ids
    property string editor: ""
    readonly property bool looking: finder.running
    // something that carries a file away from the phone
    readonly property bool canSend: root.devices.length > 0 || root._senders().length > 0

    function show(path: string): void {
        root.path = path;
        root.look();
        GlobalStates.shareOpen = true;
    }
    // asked before the sheet opens too, so that its list is there with it
    function look(): void { finder.running = true; }

    Process {
        id: finder
        command: ["sh", Quickshell.shellPath("scripts/share.sh"), "targets"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").map(l => l.split("\t"));
                root.devices = lines.filter(l => l[0] === "device").map(l => ({ id: l[1], name: l[2] }));
                root.openers = lines.filter(l => l[0] === "app").map(l => l[1]);
                const editors = lines.filter(l => l[0] === "edit").map(l => l[1]);
                const satty = Config.ready && Config.options.regionSelector?.annotation?.useSatty;
                root.editor = editors.find(e => e === (satty ? "satty" : "swappy")) ?? editors[0] ?? "";
            }
        }
    }

    // Apps that send a file given on the command line
    readonly property var _sending: [
        { id: /localsend/i, args: path => [path] },
        { id: /thunderbird/i, args: path => ["-compose", `attachment='${root.url(path)}'`] }
    ]
    function url(path: string): string { return "file://" + path.split("/").map(encodeURIComponent).join("/"); }

    function _entries(): var { return Array.from(DesktopEntries.applications.values).filter(e => !e.noDisplay); }
    // not the Android ones: their container sees neither our files nor our clipboard
    function _ours(entry): bool { return !entry.id.startsWith("eidolon-android") && !String(entry.command[0]).includes("eidolon-android"); }
    function _senders(): var {
        return root._entries().map(e => ({ entry: e, how: root._sending.find(s => s.id.test(e.id)) })).filter(t => t.how && root._ours(t.entry));
    }

    /** The sheet's list: { name, icon or symbol, run }, what sends first. */
    readonly property var targets: {
        const path = root.path;
        const app = (entry, run, note) => ({ name: entry.name, icon: entry.icon, symbol: "", note: note ?? "", run: run });
        const senders = root._senders();
        const messengers = root._entries().filter(e => root._ours(e)
            && Array.from(e.categories ?? []).some(c => c === "InstantMessaging" || c === "Chat")
            // takes files by its own button only
            && !/chatty/i.test(e.id));
        const taken = senders.map(s => s.entry.id).concat(messengers.map(e => e.id));
        return [
            { name: I18nService.tr("Copy"), icon: "", symbol: "content_copy", note: "", run: () => {
                Screenshot.copy(path);
                SnackbarService.show(I18nService.tr("Image copied to clipboard"));
            } }
        ].concat(
            root.devices.map(d => ({ name: d.name, icon: "", symbol: "devices", note: "", run: () => root._toDevice(d, path) })),
            senders.map(s => app(s.entry, () => root._start(s.entry, [s.entry.command[0]].concat(s.how.args(path))))),
            messengers.map(e => app(e, () => {
                Screenshot.copy(path);
                root._start(e, Array.from(e.command));
                SnackbarService.show(I18nService.tr("Copied: paste it into a chat"), "", null, 6000);
            })),
            root.openers.filter(id => !taken.includes(id)).map(id => DesktopEntries.byId(id)).filter(e => e && root._ours(e))
                .map(e => app(e, () => root._start(e, Array.from(e.command).concat([/%[uU]/.test(e.execString) ? root.url(path) : path]))))
        );
    }
    function _start(entry, command): void {
        GlobalStates.closeAllPanels();
        LauncherSearch.launchApp({ id: entry.id }, { command: command, execute: () => Quickshell.execDetached(command) });
    }

    function _toDevice(device, path: string): void {
        if (sender.running) return;
        sender.name = device.name;
        sender.command = ["sh", Quickshell.shellPath("scripts/share.sh"), "device", device.id, path];
        sender.running = true;
    }
    Process {
        id: sender
        property string name
        onExited: exitCode => SnackbarService.show((exitCode === 0 ? I18nService.tr("Sent to %1") : I18nService.tr("%1 did not take the picture")).arg(sender.name))
    }

    /** The search by picture: it has to be on the internet for that, and is put there. */
    function searchByPicture(path: string): void {
        SnackbarService.show(I18nService.tr("Uploading the picture"));
        Quickshell.execDetached(["sh", "-c", 'link="$(curl -sf -F "files[]=@$1" "$2" | jq -r ".files[0].url // empty")" && [ -n "$link" ] && exec xdg-open "$3$link"; notify-send -a hyprphone "$4"',
            "sh", path, "https://uguu.se/upload", Config.options.search?.imageSearch?.imageSearchEngineBaseUrl || "https://lens.google.com/uploadbyurl?url=",
            I18nService.tr("The picture could not be uploaded")]);
    }
}
