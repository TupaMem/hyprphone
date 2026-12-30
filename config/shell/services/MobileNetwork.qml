pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// hyprphone: mobile network state for the status bar, from ModemManager (mmcli).
// Without a modem (or without ModemManager) `available` stays false and the bar
// shows no mobile icon. ModemManager is asked when it says that something changed,
// not on a timer, so a quiet network leaves the processor asleep.
Singleton {
    id: root

    property bool available: false
    property bool hasSim: false
    property bool registered: false
    property int signal: 0          // 0-100
    property string tech: ""        // "5G", "LTE", "3G", "2G" or ""
    property string operator: ""
    property bool roaming: false

    readonly property int bars: !registered ? 0 : (signal >= 75 ? 4 : signal >= 50 ? 3 : signal >= 25 ? 2 : signal > 0 ? 1 : 0)
    readonly property string materialSymbol: !hasSim ? "signal_cellular_nodata"
        : (!registered ? "signal_cellular_off" : `signal_cellular_${bars}_bar`)

    function techLabel(raw) {
        const t = raw.toLowerCase();
        if (t.includes("5gnr")) return "5G";
        if (t.includes("lte")) return "LTE";
        if (t.includes("umts") || t.includes("hspa") || t.includes("hsdpa") || t.includes("hsupa") || t.includes("evdo")) return "3G";
        if (t.includes("gsm") || t.includes("gprs") || t.includes("edge") || t.includes("1xrtt")) return "2G";
        return "";
    }

    Process {
        id: poll
        command: ["sh", "-c",
            "command -v mmcli >/dev/null || exit 0; "
            + "m=$(mmcli -L 2>/dev/null | grep -o '/Modem/[0-9]*' | head -n1); [ -n \"$m\" ] || exit 0; "
            + "mmcli -m \"${m##*/}\" -K 2>/dev/null"]
        property var lines: []
        stdout: SplitParser {
            onRead: data => poll.lines.push(data)
        }
        onStarted: lines = []
        onExited: {
            if (root._again) { root._again = false; root.soon(300); }
            const kv = {};
            for (const l of lines) {
                const i = l.indexOf(":");
                if (i > 0) kv[l.slice(0, i).trim()] = l.slice(i + 1).trim();
            }
            root.available = Object.keys(kv).length > 0;
            const state = kv["modem.generic.state"] || "";
            const sim = kv["modem.generic.sim"] || "--";
            root.hasSim = root.available && sim !== "--" && state !== "failed";
            root.registered = ["registered", "connecting", "connected"].includes(state);
            const name = kv["modem.3gpp.operator-name"] || "--";
            root.operator = name === "--" ? "" : name;
            root.roaming = kv["modem.3gpp.registration-state"] === "roaming";
            root.signal = parseInt(kv["modem.generic.signal-quality.value"] || "0") || 0;
            root.tech = root.techLabel(kv["modem.generic.access-technologies.value[1]"] || "");
        }
    }

    property bool _again: false   // something changed while mmcli was answering
    function refresh(): void {
        if (poll.running) root._again = true;
        else poll.running = true;
    }
    // the nearest time wins, so a stream of signals cannot put it off for ever
    function soon(ms: int): void {
        if (settle.running && settle.interval <= ms) return;
        settle.interval = ms;
        settle.restart();
    }
    Timer { id: settle; onTriggered: root.refresh() }

    // Calls by number, ModemManager's state of each. Talking: dialling, ringing at the other
    // end, or active; not one that rings here, waits or is held.
    property var _calls: ({})
    readonly property bool talking: Object.values(_calls).some(s => s === 1 || s === 2 || s === 4)

    // One line of gdbus. The modem and its place in the network matter, not the traffic
    // counters, the messages or the calls; the bare signal strength can wait for 10 s.
    function heard(line: string): void {
        const modem = /^\/org\/freedesktop\/ModemManager1\/Modem\/\d+: org\.freedesktop\.(DBus\.Properties\.PropertiesChanged \('org\.freedesktop\.ModemManager1\.Modem(\.Modem3gpp)?'|ModemManager1\.Modem\.StateChanged )/;
        const call = line.match(/^\/org\/freedesktop\/ModemManager1\/Call\/(\d+): org\.freedesktop\.ModemManager1\.Call\.StateChanged \((?:int32 )?-?\d+, (-?\d+),/);
        if (call) {
            const calls = Object.assign({}, root._calls);
            if (call[2] === "7") delete calls[call[1]]; // terminated
            else calls[call[1]] = parseInt(call[2]);
            root._calls = calls;
        } else if (modem.test(line)) root.soon(/\{'SignalQuality': <[^>]*>\}/.test(line) ? 10000 : 300);
        else if (/^\/org\/freedesktop\/ModemManager1: .*\.Interfaces(Added|Removed) /.test(line) || line.startsWith("The name ")) root.soon(300);
    }
    Process {
        id: watch
        running: true
        environment: ({ LC_ALL: "C" })
        command: ["sh", "-c", "command -v mmcli >/dev/null || exit 3; exec gdbus monitor --system --dest org.freedesktop.ModemManager1"]
        stdout: SplitParser { onRead: data => root.heard(data) }
        // no gdbus or no system bus: ask every 10 s, as without events
        onExited: exitCode => { root._calls = ({}); retry.interval = exitCode === 3 ? 60000 : 10000; retry.restart(); }
    }
    Timer { id: retry; onTriggered: { root.refresh(); watch.running = true; } }
    Component.onCompleted: root.refresh()
}
