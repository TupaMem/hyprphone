pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../core"

/**
 * Turns the screen with the phone while auto-rotate is on. The orientation comes from Sensors,
 * the turn is a Hyprland monitor transform, with the same one for the touchscreen: Hyprland
 * does not derive that. touch-shell reads the touchscreen itself and is told (`turn`). Switched
 * off, the screen stays the way it is, as on Android; upside down is left out, as there.
 */
Singleton {
    id: root

    readonly property bool wanted: PhoneConfig.enabled && Config.ready && Config.options.quickSettings.autoRotate
    readonly property bool active: wanted && PhoneControls.available("rotate")
    // Hyprland's transform as it is now; -1 until this has set one
    property int transform: -1

    readonly property var transforms: ({ "normal": 0, "left-up": 1, "right-up": 3 })

    function toggle(): void { Config.options.quickSettings.autoRotate = !wanted; }
    onWantedChanged: if (!wanted) steady.stop()

    function apply(): void {
        const monitor = Hyprland.focusedMonitor;
        if (root.transform < 0 || !monitor) return;
        const t = root.transform, scale = monitor.scale;
        Quickshell.execDetached(HyprlandCompat.isLua
            ? ["hyprctl", "eval", `hl.monitor({ output = "${monitor.name}", mode = "preferred", position = "auto", scale = "${scale}", transform = ${t} }) hl.config({ input = { touchdevice = { transform = ${t} } } })`]
            : ["hyprctl", "--batch", `keyword monitor ${monitor.name},preferred,auto,${scale},transform,${t} ; keyword input:touchdevice:transform ${t}`]);
        root._tell();
    }
    function _tell(): void { if (root.transform >= 0) TouchStream.say(`turn ${root.transform}`); }

    Binding { target: Sensors; property: "wantAccel"; value: root.wanted }
    Connections {
        target: Sensors
        function onOrientation(way: string): void {
            const t = root.transforms[way];
            if (t === undefined || t === root.transform) steady.stop();
            else if (!steady.running || steady.to !== t) { steady.to = t; steady.restart(); }
        }
    }
    // held that way, not passing through
    Timer {
        id: steady
        property int to: 0
        interval: 400
        onTriggered: {
            // after a restart of the shell the screen may lie that way already
            const there = root.transform < 0 && (Hyprland.focusedMonitor?.lastIpcObject?.transform ?? 0) === to;
            root.transform = to;
            if (there) root._tell();
            else root.apply();
        }
    }

    // both are gone when Hyprland reads its config again, and touch-shell may be a new one
    Connections {
        target: Hyprland
        function onRawEvent(event): void { if (event.name === "configreloaded" && root.transform > 0) root.apply(); }
    }
    Connections {
        target: TouchStream
        function onHeard(word: string): void { if (word === "hello") root._tell(); }
    }
}
