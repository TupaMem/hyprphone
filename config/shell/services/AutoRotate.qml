pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../core"

/**
 * Turns the screen with the phone while auto-rotate is on. Orientation comes from
 * iio-sensor-proxy (monitor-sensor), the turn is a Hyprland monitor transform. Switched
 * off, the screen stays the way it is, as on Android.
 *
 * Never run on the phone: its accelerometer has no driver yet. touch-shell reads the
 * touchscreen itself and does not know about the transform, so its edge gestures will
 * need the same turn.
 */
Singleton {
    id: root

    readonly property bool wanted: Config.ready && Config.options.quickSettings.autoRotate
    readonly property bool active: wanted && PhoneControls.available("rotate")
    property string orientation: "normal"

    readonly property var transforms: ({ "normal": 0, "left-up": 1, "bottom-up": 2, "right-up": 3 })

    function toggle(): void { Config.options.quickSettings.autoRotate = !wanted; }

    function apply(): void {
        const transform = root.transforms[root.orientation];
        const monitor = Hyprland.focusedMonitor;
        if (transform === undefined || !monitor) return;
        const scale = monitor.scale;
        Quickshell.execDetached(HyprlandCompat.isLua
            ? ["hyprctl", "eval", `hl.monitor({ output = "${monitor.name}", mode = "preferred", position = "auto", scale = "${scale}", transform = ${transform} })`]
            : ["hyprctl", "keyword", "monitor", `${monitor.name},preferred,auto,${scale},transform,${transform}`]);
    }

    Process {
        command: ["monitor-sensor", "--accel"]
        running: root.active
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/orientation(?: changed)?: ([a-z-]+)/);
                if (!m || m[1] === root.orientation || root.transforms[m[1]] === undefined) return;
                root.orientation = m[1];
                root.apply();
            }
        }
    }
}
