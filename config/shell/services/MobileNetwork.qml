pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// hyprphone: mobile network state for the status bar, from ModemManager (mmcli).
// Without a modem (or without ModemManager) `available` stays false and the bar
// shows no mobile icon.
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

    Timer {
        interval: 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!poll.running) poll.running = true
    }
}
