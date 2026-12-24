import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"

/**
 * hyprphone: the swipe up from the bottom edge over a window, followed by the finger
 * as in Android: the screen shrinks into a card. Rest and it opens recents; flick or
 * let go high and the window is put away; let go low and it springs back.
 */
PanelWindow {
    id: panel
    screen: GlobalStates.activeScreen
    visible: true
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region {} // the finger stays with whoever has it

    readonly property var windows: HyprlandData.windowList.filter(
        w => w.mapped && w.workspace.id === HyprlandData.activeWorkspace?.id)
    // how far up the finger is from where it came down, of the screen height
    readonly property real pulled: Math.max(0, DrawerPull.startY - DrawerPull.fingerY)
    property real progress: DrawerPull.appActive ? pulled : progress
    property bool captured: false
    property real restY: 1
    signal done()

    // the card: 1 full screen, smaller as the finger goes up; its bottom rides the finger
    readonly property real s: 1 - Math.min(0.55, progress * 1.1)

    Connections {
        target: DrawerPull
        function onFingerYChanged() {
            if (Math.abs(DrawerPull.fingerY - panel.restY) > 0.008) { panel.restY = DrawerPull.fingerY; hold.restart(); }
        }
        function onAppReleased(y, speed) {
            hold.stop();
            const up = DrawerPull.startY - y;
            if (speed > 0.8 || (up > 0.18 && speed > -0.3)) away.start();
            else back.start();
        }
    }
    Timer {
        id: hold
        interval: 220
        running: true
        onTriggered: {
            if (!DrawerPull.appActive) return;
            if (panel.pulled < 0.12) { restart(); return; }
            DrawerPull.appActive = false; // the lift means nothing any more
            GlobalStates.closeAllPanels();
            GlobalStates.recentsOpen = true;
            panel.done();
        }
    }
    SequentialAnimation {
        id: back
        NumberAnimation { target: panel; property: "progress"; to: 0; duration: 200; easing.type: Easing.OutCubic }
        ScriptAction { script: panel.done() }
    }
    SequentialAnimation {
        id: away
        ParallelAnimation {
            NumberAnimation { target: card; property: "drop"; to: 1; duration: 220; easing.type: Easing.InCubic }
            NumberAnimation { target: card; property: "opacity"; to: 0; duration: 220 }
            NumberAnimation { target: shade; property: "opacity"; to: 0; duration: 220 }
        }
        ScriptAction {
            script: {
                const w = panel.windows.slice().sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0];
                if (w) Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent("special:minimized", `address:${w.address}`));
                gone.start();
            }
        }
    }
    Timer { id: gone; interval: 120; onTriggered: panel.done() } // until the window has left

    // nothing is covered before there is a picture to show instead
    Rectangle { id: shade; anchors.fill: parent; color: "#0b0e14"; visible: panel.captured }

    Item {
        id: card
        property real drop: 0
        visible: panel.captured
        width: panel.width * panel.s * (1 - 0.6 * drop)
        height: panel.height * panel.s * (1 - 0.6 * drop)
        x: (panel.width - width) / 2
        y: (1 - panel.progress) * panel.height - panel.height * panel.s + drop * panel.height * 0.5

        Repeater {
            model: panel.windows
            delegate: ClippingRectangle {
                id: slot
                required property var modelData
                readonly property real k: card.width / panel.width
                x: (modelData.at[0] - panel.screen.x) * k
                y: (modelData.at[1] - panel.screen.y) * k
                width: modelData.size[0] * k
                height: modelData.size[1] * k
                radius: 22 * Math.min(1, panel.progress * 6)
                color: "transparent"
                ScreencopyView {
                    anchors.fill: parent
                    captureSource: ToplevelManager.toplevels.values.find(
                        t => `0x${t.HyprlandToplevel.address}` === slot.modelData.address) ?? null
                    live: false
                    onHasContentChanged: if (hasContent) panel.captured = true
                }
            }
        }
    }
}
