pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"

/**
 * hyprphone: alarms, timers and reminders while the phone sleeps.
 *
 * QML timers stand still in a suspend and are late by its length afterwards. So the
 * earliest moment of all services is also given to eidolon-power, whose alarm wakes the
 * phone and calls check() here; the services then look at the clock. Without
 * eidolon-power everything is as before.
 */
Singleton {
    id: root

    // ms since the epoch, Infinity for none
    readonly property double next: Math.min(AlarmService.wakeAt, TimerService.wakeAt, ReminderService.wakeAt)
    onNextChanged: settle.restart()

    function check(): void {
        AlarmService.check();
        SmartAutomation.runThenSchedule();
        // TimerService ticks by the wall clock and needs only the phone awake
    }

    IpcHandler {
        target: "wakeups"
        function check(): void { root.check(); }
        function next(): string { return isFinite(root.next) ? root.stamp(root.next) : "none"; }
    }

    // ── The alarm of the phone's clock ──
    // One at a time and in order: a late "off" must not take back a newer alarm.
    function stamp(ms: double): string {
        return Qt.formatDateTime(new Date(Math.ceil(ms / 1000) * 1000), "yyyy-MM-dd HH:mm:ss");
    }
    property string _set: ""
    function _arm(): void {
        const want = isFinite(root.next) ? root.stamp(root.next) : "off";
        if (armer.running || want === root._set) return;
        root._set = want;
        const call = want === "off" ? [] : ["quickshell", "-c", "nandoroid", "ipc", "call", "wakeups", "check"];
        armer.command = ["sh", "-c", 'command -v eidolon-power >/dev/null || exit 0; exec eidolon-power alarm hyprphone "$@"', "sh", want].concat(call);
        armer.running = true;
    }
    Component.onCompleted: settle.restart()   // also takes back what an earlier shell set
    Timer { id: settle; interval: 300; onTriggered: root._arm() }
    Process {
        id: armer
        stderr: StdioCollector { id: errors }
        onExited: exitCode => {
            if (exitCode !== 0) console.warn(`[Wakeups] no wake from sleep at ${root._set}: ${errors.text.trim()}`);
            settle.restart();
        }
    }

    // ── The screen of a phone that rings ──
    // Lit, or nobody sees what rings and the touchscreen stays off (hyprphone-screen).
    function lightScreen(): void {
        if (PhoneConfig.enabled) lighter.running = true;
    }
    property bool _lit: false
    Process {
        id: lighter
        command: ["sh", "-c", 's="$HOME/.local/bin/hyprphone-screen"; case "$("$s" status 2>/dev/null)" in off*) "$s" on >/dev/null && echo lit ;; esac']
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "lit") root._lit = true }
    }
    // Nobody came: ScreenPower's own watch counts from a touch and would leave it on.
    Variants {
        model: root._lit ? [AlarmService.maxRingMinutes * 60] : []
        IdleMonitor {
            required property int modelData
            timeout: modelData
            respectInhibitors: false
            onIsIdleChanged: if (isIdle) Quickshell.execDetached(["sh", PhoneControls.script, "sleep", "on"])
        }
    }
    Connections {
        target: ScreenPower
        function onWentOff() { root._lit = false; }
    }
}
