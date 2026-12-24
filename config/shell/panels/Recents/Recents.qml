import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"
import "../../widgets"

/**
 * hyprphone: Android-like recents, one card a workspace and one for each window
 * put away by the home swipe. A window swiped up closes, a tap on it goes there
 * (or brings it back), a tap beside the cards leaves.
 *
 * The swipe up from the bottom edge is this same surface: the current card starts as
 * the whole screen and follows the finger. It follows until the lift: a flick puts the window
 * away, anything slower opens recents, a barely moved one springs back. The panel is always loaded, so no part of a gesture is lost.
 */
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: panel
        required property var modelData
        screen: modelData
        visible: GlobalStates.recentsOpen && GlobalStates.activeScreen === modelData
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:recents" // no_anim in nandoroid.lua

        // one card's size in the list; `zoom` scales the list so that 1 / part fills the screen
        readonly property real part: 0.68
        property real zoom: 1 / part
        property real drop: 0
        property real fade: 1 // the cards
        property real veil: 1 // the backdrop
        property bool pulling: false
        // nothing is covered before there is a picture to show instead
        property bool ready: false
        readonly property real pulled: Math.max(0, DrawerPull.startY - DrawerPull.fingerY)
        Timer { id: cover; interval: 200; onTriggered: panel.ready = true }
        // every opening starts from the full screen
        onVisibleChanged: {
            grow.stop(); slideIn.stop(); homing.stop(); back.stop(); away.stop(); enter.stop();
            if (!visible) return;
            zoom = 1 / part; drop = 0; fade = 1; veil = 1; leaving = false; frozen = null; ready = false; waiting = false;
            cover.restart();
            HyprlandData.updateAll();
            Qt.callLater(settle);
            fromEmpty = !windows.some(w => w.workspace.id === HyprlandData.activeWorkspace?.id);
            slide = fromEmpty ? 1 : 0;
            if (!pulling && fromEmpty) zoom = 1;
            if (!pulling) settleTo(1, 280); // zoom out of the screen
        }
        // a pull on an empty desktop shows nothing until it is held
        readonly property bool empty: pulling && !windows.some(w => w.workspace.id === HyprlandData.activeWorkspace?.id)
        // zoom and drop while the finger holds the card
        readonly property real shownZoom: pulling ? Math.max(1, (1 - 1.1 * pulled) / part) : zoom
        readonly property real shownDrop: pulling
            ? (1 - pulled) * height - height / 2 - height * part * shownZoom / 2 : drop * height

        // with no window on screen there is nothing to shrink: the cards come in from the left
        property bool fromEmpty: false
        property real slide: 0
        NumberAnimation { id: slideIn; target: panel; property: "slide"; to: 0; duration: 300; easing.type: Easing.OutCubic }
        // the move to card size waits for the picture, or nobody would see it
        property bool waiting: false
        function settleTo(z, ms) {
            grow.duration = ms; grow.to = z; homing.duration = ms;
            waiting = !ready;
            if (ready) start();
        }
        onReadyChanged: if (ready && waiting) { waiting = false; start(); }
        function start() { grow.restart(); homing.restart(); slideIn.restart(); }
        NumberAnimation { id: grow; target: panel; property: "zoom"; easing.type: Easing.OutCubic }
        // take the card where the finger left it
        function release() {
            zoom = fromEmpty ? 1 : shownZoom;
            drop = fromEmpty ? 0 : shownDrop / height;
            pulling = false;
        }

        Connections {
            target: DrawerPull
            function onAppActiveChanged() {
                if (!DrawerPull.appActive) return;
                // over the drawer, a panel or recents itself, home only closes it
                const open = GlobalStates.launcherOpen || GlobalStates.quickSettingsOpen
                    || GlobalStates.notificationCenterOpen || GlobalStates.recentsOpen;
                GlobalStates.closeAllPanels();
                if (open || GlobalStates.activeScreen !== panel.modelData) return;
                panel.pulling = true;
                GlobalStates.recentsOpen = true;
            }
            function onAppReleased(y, speed) {
                if (!panel.pulling) return; // held: recents is open already
                const up = DrawerPull.startY - y;
                // nothing on screen to put away or to spring back
                if (panel.fromEmpty && (speed > 0.8 || up <= 0.08 || speed <= -0.5)) { panel.close(); return; }
                panel.release();
                if (speed > 0.8) {
                    // under the cover, so Hyprland's own animation is not seen
                    const w = panel.windows.filter(w => w.workspace.id === HyprlandData.activeWorkspace?.id)
                        .sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0];
                    panel.leaving = true;
                    panel.frozen = panel.windows;
                    if (w) Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent("special:minimized", `address:${w.address}`));
                    away.start();
                } else if (up > 0.08 && speed > -0.5) {
                    panel.settleTo(1, 260);
                } else back.start();
            }
        }
        property bool leaving: false
        NumberAnimation { id: homing; target: panel; property: "drop"; to: 0; duration: 220; easing.type: Easing.OutCubic }
        SequentialAnimation {
            id: back
            ParallelAnimation {
                NumberAnimation { target: panel; property: "zoom"; to: 1 / panel.part; duration: 180; easing.type: Easing.OutCubic }
                NumberAnimation { target: panel; property: "drop"; to: 0; duration: 180; easing.type: Easing.OutCubic }
            }
            ScriptAction { script: panel.close() }
        }
        SequentialAnimation {
            id: away
            ParallelAnimation {
                NumberAnimation { target: panel; property: "zoom"; to: 0.25; duration: 250; easing.type: Easing.OutCubic }
                NumberAnimation { target: panel; property: "drop"; to: 0.45; duration: 250; easing.type: Easing.OutCubic }
                NumberAnimation { target: panel; property: "fade"; to: 0; duration: 250 }
            }
            PauseAnimation { duration: 450 } // the window has left by now
            NumberAnimation { target: panel; property: "veil"; to: 0; duration: 150 }
            ScriptAction { script: panel.close() }
        }
        // a tapped card grows back into the screen
        SequentialAnimation {
            id: enter
            NumberAnimation { target: panel; property: "zoom"; to: 1 / panel.part; duration: 220; easing.type: Easing.OutCubic }
            ScriptAction { script: panel.close() }
        }

        // the desktop as it looks without the window, dimmed only behind the cards
        Rectangle {
            anchors.fill: parent
            color: "#0b0e14"
            // solid almost at once: behind a see-through one the real window shows
            // under its own card
            opacity: !panel.ready || panel.empty ? 0 : panel.veil * Math.min(1, panel.pulling ? panel.pulled * 30
                : panel.fromEmpty ? (1 - panel.slide) * 3
                : (1 / panel.part - panel.shownZoom) * 30)

            Image {
                anchors.fill: parent
                source: Config.options.appearance.background.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(panel.screen.width, panel.screen.height)
                asynchronous: true
            }
            Rectangle {
                anchors.fill: parent
                color: "#0b0e14"
                opacity: panel.pulling || panel.leaving ? 0 : 0.6
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }
        }

        // held still while a window leaves: its card would be rebuilt under the animation
        property var frozen: null
        readonly property var windows: frozen ?? HyprlandData.windowList.filter(
            w => w.mapped && (w.workspace.id > 0 || w.workspace.name === "special:minimized"))
        function cardOf(w) { return w.workspace.id > 0 ? String(w.workspace.id) : w.address }
        // workspaces in order, then the windows put away
        readonly property var workspaces: Array.from(new Set(windows.slice().sort(
            (a, b) => (a.workspace.id > 0 ? a.workspace.id : 1e9) - (b.workspace.id > 0 ? b.workspace.id : 1e9)).map(cardOf)))
        property string shown: String(HyprlandData.activeWorkspace?.id ?? 1)

        function close() { GlobalStates.recentsOpen = false }
        function closeWindow(address) { Hyprland.dispatch(HyprlandCompat.dspClose(`address:${address}`)) }
        function go(w) {
            if (w.workspace.id < 0)
                Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent(HyprlandData.activeWorkspace?.id ?? 1, `address:${w.address}`));
            Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${w.address}`));
            cards.currentIndex = workspaces.indexOf(cardOf(w));
            enter.start();
        }
        // the card last shown, else the last one
        function settle() {
            const i = workspaces.indexOf(shown);
            cards.currentIndex = i >= 0 ? i : workspaces.length - 1;
            cards.positionViewAtIndex(cards.currentIndex, ListView.SnapPosition);
        }
        onWorkspacesChanged: Qt.callLater(settle)
        MouseArea { anchors.fill: parent; onClicked: panel.close() }

        StyledText {
            anchors.centerIn: parent
            visible: panel.workspaces.length === 0
            text: I18nService.tr("No open windows")
            color: "white"
        }

        ListView {
            id: cards
            opacity: panel.ready && !panel.empty ? panel.fade : 0
            scale: panel.shownZoom
            transform: Translate { x: -panel.slide * panel.width; y: panel.shownDrop }
            readonly property real cardWidth: panel.width * panel.part
            readonly property real ratio: cardWidth / panel.width
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: panel.height * ratio
            orientation: ListView.Horizontal
            spacing: 16
            model: panel.visible ? panel.workspaces : [] // nothing is captured while closed
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: (width - cardWidth) / 2
            preferredHighlightEnd: preferredHighlightBegin + cardWidth
            highlightMoveDuration: 200
            onMovementEnded: panel.shown = panel.workspaces[currentIndex] ?? panel.shown

            delegate: Item {
                id: card
                required property string modelData
                width: cards.cardWidth
                height: cards.height

                Repeater {
                    model: panel.windows.filter(w => panel.cardOf(w) === card.modelData)
                    delegate: Item {
                        id: slot
                        required property var modelData
                        readonly property var toplevel: ToplevelManager.toplevels.values.find(
                            t => `0x${t.HyprlandToplevel.address}` === modelData.address) ?? null
                        x: (modelData.at[0] - panel.screen.x) * cards.ratio
                        y: (modelData.at[1] - panel.screen.y) * cards.ratio
                        width: modelData.size[0] * cards.ratio
                        height: modelData.size[1] * cards.ratio

                        ClippingRectangle {
                            id: face
                            width: parent.width
                            height: parent.height
                            radius: 14
                            color: Appearance.colors.colLayer1
                            opacity: 1 + Math.min(0, y) / (height * 1.5)

                            ScreencopyView {
                                id: preview
                                property bool again: false
                                anchors.fill: parent
                                captureSource: again ? null : slot.toplevel
                                live: card.ListView.isCurrentItem && !panel.pulling && !panel.leaving
                                onHasContentChanged: if (hasContent && card.ListView.isCurrentItem) panel.ready = true
                            }
                            // a still window that was being resized gave no frame: ask again
                            Timer {
                                interval: 700; running: true; repeat: true
                                onTriggered: {
                                    if (preview.hasContent) stop();
                                    else { preview.again = true; preview.again = false; }
                                }
                            }
                            IconImage {
                                anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 6 }
                                implicitSize: 28
                                source: Quickshell.iconPath(AppSearch.guessIcon(slot.modelData.class), true) // "" if none
                                visible: source != ""
                            }
                            Behavior on y { enabled: !touch.drag.active; NumberAnimation { duration: 150 } }

                            MouseArea {
                                id: touch
                                anchors.fill: parent
                                drag.target: face
                                drag.axis: Drag.YAxis
                                drag.maximumY: 0
                                onReleased: {
                                    if (face.y < -face.height * 0.25) {
                                        panel.closeWindow(slot.modelData.address);
                                        face.y = -panel.height;
                                        back.restart(); // still here: the app refused
                                    } else face.y = 0;
                                }
                                onClicked: panel.go(slot.modelData)
                            }
                            Timer { id: back; interval: 1500; onTriggered: face.y = 0 }
                        }
                    }
                }
            }
        }

        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 72 }
            visible: panel.workspaces.length > 0 && !panel.pulling && !panel.leaving && panel.zoom < 1.05
            width: label.implicitWidth + 40
            height: 44
            radius: 22
            color: Appearance.colors.colLayer1
            StyledText { id: label; anchors.centerIn: parent; text: I18nService.tr("Close all") }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    panel.windows.forEach(w => panel.closeWindow(w.address));
                    panel.close();
                }
            }
        }
    }
}
