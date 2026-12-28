pragma Singleton

// The night light, through hyprsunset, and gamma dimming for below-zero brightness.
// Adapted from the 'ii' example (Hyprsunset.qml); when it turns on by itself: NightTime.

import QtQuick
import "../core"
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property bool ready: Config.ready
    readonly property int colorTemperature: ready ? Config.options.nightMode.colorTemperature : 4000
    readonly property bool active: ready && Config.options.nightMode.active
    readonly property int neutral: 6500 // no change of colours

    // Gamma dimming (for brightness below zero). 100 = normal, 25 = minimum dim.
    readonly property real gammaLowerLimit: 25
    property real gamma: 100

    signal gammaChangeAttempt()

    function toggle(newActive = undefined): void {
        if (root.ready) Config.options.nightMode.active = newActive ?? !root.active;
    }

    // ── The colours on the screen ──
    // Between the plain ones and the chosen warmth, by how far the night is (NightTime)
    readonly property int wanted: trying.running ? root.colorTemperature
        : root.active ? Math.round(root.neutral - (root.neutral - root.colorTemperature) * NightTime.strength) : root.neutral
    onWantedChanged: root._glide()
    onReadyChanged: Qt.callLater(root._glide)
    Component.onCompleted: Qt.callLater(root._glide) // a restarted shell brings it back

    // The warmth is being chosen: it shows at once, and for a moment also while it is off
    function choose(kelvin: int): void {
        if (!root.ready) return;
        trying.restart();
        Config.options.nightMode.colorTemperature = kelvin;
    }
    Timer { id: trying; interval: 2000 }

    property int _shown: root.neutral
    property int _going: -1
    property bool _begun: false
    function _glide(): void {
        if (!root.ready || root._going === root.wanted) return;
        if (glider.running) {
            // on from where it is, as soon as it has stopped; a single step is over by itself
            if (glider.steps > 1) { glider.signal(15); root._going = -1; }
            return;
        }
        // at once while a finger moves it, and at the start of the shell
        glider.steps = trying.running || !root._begun ? 1 : Math.max(1, Math.min(24, Math.round(Math.abs(root.wanted - root._shown) / 25)));
        root._begun = true;
        root._going = root.wanted;
        glider.command = ["sh", Quickshell.shellPath("scripts/night-light.sh"), root._shown, root.wanted, glider.steps, Math.round(root.gamma)].map(String);
        glider.running = true;
    }
    Process {
        id: glider
        property int steps: 1
        stdout: SplitParser { onRead: at => root._shown = parseInt(at) }
        stderr: SplitParser { onRead: line => console.warn("[night light]", line) }
        onExited: Qt.callLater(root._glide)
    }

    // ── Gamma dimming (brightness below zero) ──

    function setGamma(value) {
        root.gamma = Math.max(root.gammaLowerLimit, Math.min(100, value));
        root.gammaChangeAttempt();
        Quickshell.execDetached(["bash", "-c", `hyprctl hyprsunset gamma ${Math.round(root.gamma)} 2>/dev/null || (pkill hyprsunset 2>/dev/null; hyprsunset --gamma ${Math.round(root.gamma)} &)`]);
    }

    function resetGamma() {
        root.setGamma(100);
    }
}
