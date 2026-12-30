pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

/**
 * State of the phone's own controls (mobile data, airplane mode, hotspot, auto-rotate,
 * flashlight, battery saver, sleep). All knowledge of the device is in
 * scripts/hyprphone-ctl.sh; this runs it and keeps what it answered.
 *
 * A control whose backend is missing is "unavailable" with a reason, and comes alive on
 * the next refresh once the backend is there.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/hyprphone-ctl.sh")

    // name -> { state: "on"|"off"|"unavailable", detail }
    property var states: ({})
    // name -> the state being switched to
    property var pending: ({})

    signal failed(string name, string message)

    function isOn(name: string): bool {
        const p = root.pending[name];
        return p !== undefined ? p === "on" : root.states[name]?.state === "on";
    }
    function isBusy(name: string): bool { return root.pending[name] !== undefined; }
    // text the control has to show, such as the network name
    function detail(name: string): string {
        const s = root.states[name];
        return s && s.state !== "unavailable" ? s.detail : "";
    }
    // why the control cannot be used, "" when it can
    function reason(name: string): string {
        const s = root.states[name];
        if (!s) return I18nService.tr("Checking…");
        return s.state === "unavailable" ? root.reasonText(s.detail) : "";
    }
    function available(name: string): bool { return root.states[name] !== undefined && root.states[name].state !== "unavailable"; }

    function reasonText(code: string): string {
        switch (code) {
        case "no-networkmanager": return I18nService.tr("No network service");
        case "no-modem":          return I18nService.tr("No modem");
        case "no-sim":            return I18nService.tr("No SIM card");
        case "airplane":          return I18nService.tr("Airplane mode is on");
        case "no-wifi":           return I18nService.tr("No Wi-Fi");
        case "no-ap":             return I18nService.tr("Not supported by Wi-Fi");
        case "no-accelerometer":  return I18nService.tr("No rotation sensor");
        case "no-light-sensor":   return I18nService.tr("No light sensor");
        case "no-flashlight":     return I18nService.tr("No flashlight driver");
        case "no-permission":     return I18nService.tr("No permission");
        case "no-saver":          return I18nService.tr("No power saver service");
        case "no-screen-service": return I18nService.tr("Screen service is off");
        default:                  return I18nService.tr("Not available");
        }
    }

    function set(name: string, on: bool): void {
        if (!root.available(name) || root.isBusy(name)) return;
        root.pending = Object.assign({}, root.pending, { [name]: on ? "on" : "off" });
        switcher.createObject(root, { name: name, on: on }).running = true;
    }
    function toggle(name: string): void { root.set(name, !root.isOn(name)); }

    function refresh(): void {
        if (statusProc.running) statusProc.again = true;
        else statusProc.running = true;
    }

    function finished(name: string, on: bool, exitCode: int, message: string): void {
        const p = Object.assign({}, root.pending);
        delete p[name];
        if (exitCode === 0) {
            // shown at once; the refresh below corrects it if the device disagrees
            root.states = Object.assign({}, root.states, { [name]: { state: on ? "on" : "off", detail: "" } });
            if (name === "airplane") root.airplaneBluetooth(on);
        } else {
            const text = message.trim().split("\n").pop();
            console.warn(`[PhoneControls] ${name} ${on ? "on" : "off"} failed (${exitCode}): ${text}`);
            root.failed(name, text);
        }
        root.pending = p;
        root.refresh();
    }

    // Airplane mode in the script covers NetworkManager's radios. Bluetooth has its own
    // service with a saved preference, so it is switched here, and back only if it was on.
    function airplaneBluetooth(on: bool): void {
        const qs = Config.options.quickSettings;
        if (on) {
            qs.airplaneBluetooth = BluetoothStatus.enabled;
            if (BluetoothStatus.enabled) BluetoothStatus.enable(false);
        } else if (qs.airplaneBluetooth) {
            qs.airplaneBluetooth = false;
            BluetoothStatus.enable(true);
        }
    }

    Component {
        id: switcher
        Process {
            id: proc
            required property string name
            required property bool on
            command: ["sh", root.script, name, on ? "on" : "off"]
            stderr: StdioCollector { id: errors }
            onExited: (exitCode, exitStatus) => {
                root.finished(proc.name, proc.on, exitCode, errors.text);
                proc.destroy();
            }
        }
    }

    Process {
        id: statusProc
        property bool again: false
        command: ["sh", root.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = {};
                for (const line of text.trim().split("\n")) {
                    const m = line.match(/^([a-z]+)=(on|off|unavailable)\|(.*)$/);
                    if (m) next[m[1]] = { state: m[2], detail: m[3] };
                }
                root.states = next;
            }
        }
        onExited: {
            if (!again) return;
            again = false;
            Qt.callLater(root.refresh);
        }
    }

    // while the panel is open the tiles follow the device; otherwise only the first look
    Timer {
        interval: 4000
        repeat: true
        running: GlobalStates.quickSettingsOpen || GlobalStates.sessionOpen
            || GlobalStates.shadeTwoSwipes && GlobalStates.notificationCenterOpen // its first tiles
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Component.onCompleted: refresh()
}
