import QtQuick
import Quickshell.Hyprland
import "../../../services"

/** Brightness and volume, for whichever sliders a layout draws. */
QtObject {
    readonly property var monitor: Brightness.getMonitorByName(Hyprland.focusedMonitor?.name ?? "") ?? Brightness.monitors[0] ?? null
    readonly property real brightness: monitor?.brightness ?? 0
    readonly property string brightnessIcon: brightness > 0.6 ? "brightness_high" : brightness > 0.25 ? "brightness_medium" : "brightness_low"
    readonly property real volume: Audio.muted ? 0 : (Audio.volume ?? 0)
    readonly property string volumeIcon: Audio.muted ? "volume_off" : volume > 0.5 ? "volume_up" : volume > 0 ? "volume_down" : "volume_mute"

    function setBrightness(v: real): void {
        if (Hyprsunset.gamma !== 100) Hyprsunset.resetGamma();
        monitor?.setBrightness(v);
    }
    function setVolume(v: real): void {
        if (Audio.muted) Audio.setMuted(false);
        Audio.setVolume(v);
    }
}
