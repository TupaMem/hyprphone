import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"
import "../../widgets"

/**
 * hyprphone: Android's Back. An arrow comes out of the side under the finger; let go past
 * the threshold (the arrow lights up) and it goes back: an open panel closes, otherwise
 * the app gets Escape (eidolon-android-window turns that into Android's Back).
 * touch-shell reads the finger, so it works over every panel; the EdgeStrips only keep the
 * touch from the app.
 */
PanelWindow {
    id: root

    readonly property bool pulling: DrawerPull.kind === "back"
    readonly property real travel: Math.max(0, DrawerPull.travelX) * width
    readonly property real threshold: 48 * Appearance.effectiveScale
    readonly property bool armed: travel > threshold
    property bool leaving: false

    screen: Quickshell.screens[0]
    visible: pulling || leaving
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    mask: Region {}
    WlrLayershell.namespace: "quickshell:back"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    function back() {
        if (OnScreenKeyboard.visible) { OnScreenKeyboard.hide(); return; }
        if (GlobalStates.anyPanelOpen) { GlobalStates.closeAllPanels(); return; }
        const w = Tasks.here()[0];
        // after another window closed nothing has the focus, and the key would be lost
        if (w && !HyprlandData.activeWindow?.address) Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${w.address}`));
        Quickshell.execDetached(["wtype", "-k", "Escape"]);
    }

    Connections {
        target: DrawerPull
        function onBackReleased(travel) {
            root.leaving = true;
            gone.restart();
            if (travel * root.width > root.threshold) root.back();
        }
    }
    Timer { id: gone; interval: 160; onTriggered: root.leaving = false }

    Rectangle {
        readonly property bool onRight: DrawerPull.side > 0.5
        property real out: root.pulling ? Math.min(1, root.travel / root.threshold) : 0
        width: 44 * Appearance.effectiveScale
        height: width
        radius: width / 2
        x: onRight ? root.width - out * (width + 12) : out * (width + 12) - width
        y: Math.max(0, Math.min(root.height - height, DrawerPull.fingerY * root.height - height / 2))
        color: root.armed ? Appearance.colors.colPrimary : Appearance.colors.colLayer1
        Behavior on color { ColorAnimation { duration: 100 } }
        Behavior on out { enabled: !root.pulling; NumberAnimation { duration: 150 } }
        MaterialSymbol {
            anchors.centerIn: parent
            text: parent.onRight ? "chevron_right" : "chevron_left"
            iconSize: 28 * Appearance.effectiveScale
            color: root.armed ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
        }
    }
}
