pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * hyprphone: the sound of a phone call that is on, as Eidolon's eidolon-call-audio tells it.
 *
 * A call's voice goes from the modem to the speaker past PipeWire, so its volume is no sink's.
 * The file below is there while a call sounds. Elsewhere there is none: `active` stays false
 * and everything is as without this.
 */
Singleton {
    id: root

    property bool active: false
    property string route: ""    // "earpiece", "speaker", "headset", ...
    property int volume: 0       // 1 to steps
    property int steps: 1
    // the last volume that was asked for and not answered yet, or 0
    property int _asked: 0
    readonly property int level: root._asked > 0 ? root._asked : root.volume

    /** Louder or quieter where the call is; another route has a volume of its own. */
    signal moved()

    function read(text: string): void {
        let call = null;
        try { call = JSON.parse(text); } catch (e) {}
        const active = call !== null && typeof call === "object" && call.steps > 0;
        const moved = active && root.active && root.route === String(call.route) && root.volume !== call.volume;
        root.route = active ? String(call.route) : "";
        root.steps = active ? call.steps : 1;
        root.volume = active ? call.volume : 0;
        if (!active || !teller.running) root._asked = 0;
        root.active = active;
        if (moved) root.moved();
    }
    FileView {
        id: file
        path: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/eidolon-call.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.read(text())
        onLoadFailed: root.read("")
    }

    /** From 0 to 1. A finger on a slider says more than Android can follow: the last one counts. */
    function setVolume(v: real): void {
        const wanted = Math.max(1, Math.min(root.steps, Math.round(v * root.steps)));
        if (!root.active || wanted === root.level) return;
        root._asked = wanted;
        if (!teller.running) _tell();
    }
    function _tell(): void {
        teller.told = root._asked;
        teller.command = ["busctl", "--user", "--quiet", "call", "org.mobian_project.CallAudio", "/org/mobian_project/CallAudio",
            "org.eidolon.CallAudio1", "SetVolume", "s", String(root._asked)];
        teller.running = true;
    }
    Process {
        id: teller
        property int told
        onExited: {
            if (root._asked > 0 && root._asked !== told) root._tell();
            else root._asked = 0;
        }
    }
}
