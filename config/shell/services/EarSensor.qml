pragma Singleton
import QtQuick
import Quickshell
import "../core"

/**
 * An ear at the phone in a call: the screen goes dark and takes no touch, and comes back when
 * the phone is taken away or the call ends. Not locked (hyprphone-screen near, far); a press
 * of the power key lights it all the same. Calls are those of the modem.
 */
Singleton {
    id: root

    property bool atEar: false

    function _tell(near: bool): void {
        if (near === root.atEar) return;
        root.atEar = near;
        Quickshell.execDetached([ScreenPower.screen, near ? "near" : "far"]);
    }
    Binding { target: Sensors; property: "wantNear"; value: PhoneConfig.enabled && MobileNetwork.talking }
    Connections {
        target: Sensors
        function onNear(yes: bool): void { root._tell(yes); }
    }
    Connections {
        target: MobileNetwork
        function onTalkingChanged(): void { if (!MobileNetwork.talking) root._tell(false); }
    }
}
