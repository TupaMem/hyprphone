pragma Singleton
import "../core"
import "../services"
import Quickshell
import QtQuick

Singleton {
    id: root

    // the lock waits for the power menu to go
    Timer { id: lockDelayTimer; interval: 200; onTriggered: root.lockRequested() }
    // panels/Lock/Lock.qml locks, or says why it can't
    signal lockRequested()

    function lock() {
        if (GlobalStates.sessionOpen) lockDelayTimer.start();
        else root.lockRequested();
    }

    // hyprphone: the screen goes off and eidolon-power's daemon suspends the phone later;
    // systemctl suspend would drop Wi-Fi first (see scripts/hyprphone-ctl.sh, "sleep")
    function suspend() {
        if (PhoneConfig.enabled) {
            PhoneControls.set("sleep", true);
            return;
        }
        Quickshell.execDetached(["bash", "-c", "systemctl suspend || loginctl suspend"]);
    }

    function logout() {
        Quickshell.execDetached(["hyprctl", "dispatch", HyprlandCompat.dsp("exit", "exit")]);
    }

    function restartShell() {
        Quickshell.execDetached(["setsid", "bash", Quickshell.shellPath("scripts/restartshell.sh")]);
    }

    function launchTaskManager() {
        Quickshell.execDetached(["bash", "-c", "missioncenter || gnome-system-monitor || plasma-systemmonitor"]);
    }

    function hibernate() {
        Quickshell.execDetached(["bash", "-c", "systemctl hibernate || loginctl hibernate"]);
    }

    function poweroff() {
        Quickshell.execDetached(["bash", "-c", "systemctl poweroff || loginctl poweroff"]);
    }

    function reboot() {
        Quickshell.execDetached(["bash", "-c", "reboot || loginctl reboot"]);
    }

    function rebootToFirmware() {
        Quickshell.execDetached(["bash", "-c", "systemctl reboot --firmware-setup || loginctl reboot --firmware-setup"]);
    }
}
