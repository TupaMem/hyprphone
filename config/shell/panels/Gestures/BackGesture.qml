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
    // how far the arrow is out, 1 at the threshold: it follows the finger that far and then
    // only gives way a little
    readonly property real reach: {
        const t = travel / threshold;
        return t <= 1 ? t : 1 + 0.4 * (1 - 1 / (1 + 0.6 * (t - 1)));
    }
    onReachChanged: if (pulling) out.hold(reach)
    onPullingChanged: if (pulling) out.grab(reach, false)
    onArmedChanged: pop.glideTo(armed && pulling ? 1 : 0)
    Spring { id: out; response: 0.26; rest: 0.005; give: 0.1 }
    Spring { id: pop; response: 0.22; damping: 0.5; rest: 0.01 }

    screen: Quickshell.screens[0]
    visible: pulling || out.running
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
        function onBackReleased(travel, across) {
            out.release(root.reach < 1 ? across * root.width / root.threshold : 0);
            out.glideTo(0);
            pop.glideTo(0);
            if (travel * root.width > root.threshold) root.back();
        }
    }

    Rectangle {
        readonly property bool onRight: DrawerPull.side > 0.5
        readonly property real shown: Math.max(0, out.value) * (width + 12)
        onShownChanged: MotionLog.note("arrow", shown)
        width: 44 * Appearance.effectiveScale
        height: width
        radius: width / 2
        x: onRight ? root.width - shown : shown - width
        scale: 1 + 0.14 * pop.value
        y: Math.max(0, Math.min(root.height - height, DrawerPull.fingerY * root.height - height / 2))
        color: root.armed ? Appearance.colors.colPrimary : Appearance.colors.colLayer1
        Behavior on color { ColorAnimation { duration: 100 } }
        MaterialSymbol {
            anchors.centerIn: parent
            text: parent.onRight ? "chevron_right" : "chevron_left"
            iconSize: 28 * Appearance.effectiveScale
            color: root.armed ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
        }
    }
}
