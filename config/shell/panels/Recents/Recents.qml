import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"
import "../../widgets"

/**
 * hyprphone: home and recents as in Android, one surface for both. A card is a task: the
 * windows of a workspace, or the windows put away together by a home swipe (Tasks.qml),
 * the one used last on the right.
 *
 * The swipe from the bottom edge: the current card starts as the whole screen and follows
 * the finger. A flick up goes home, a rest before the lift opens recents, sideways goes to
 * the neighbouring task, anything less springs back.
 * In recents: a tap goes to a card, a long press puts it next to what is on screen, a swipe
 * up closes that window, home or a tap beside the cards goes home, Back returns.
 */
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: panel
        required property var modelData
        screen: modelData
        // `up` outlives recentsOpen: the way out plays after everybody else sees it closed
        readonly property bool want: GlobalStates.recentsOpen && GlobalStates.activeScreen === modelData
        property bool up: false
        property bool closing: false
        visible: up
        // the way out is only a picture: touches go to what is below
        mask: Region { item: closing ? null : everything }
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:recents" // no_anim in nandoroid.lua

        // --- where the cards are ------------------------------------------------------
        // one card's size in the list; `zoom` scales the list so that 1 / part fills the screen
        readonly property real part: 0.68
        readonly property real full: 1 / part
        property real zoom: full
        property real drop: 0  // down, in screens
        property real shove: 0 // sideways, in screens
        property real fade: 1  // the cards
        property real veil: 1  // the backdrop
        // with no window on screen there is nothing to shrink: the cards come in from the left
        property bool fromEmpty: false
        property real slide: 0
        // the finger holds the current card
        property bool pulling: false
        readonly property real pulled: Math.max(0, DrawerPull.startY - DrawerPull.fingerY)
        readonly property real shownZoom: pulling ? Math.max(1, (1 - 1.1 * pulled) * full) : zoom
        readonly property real shownDrop: pulling ? (1 - pulled) - 0.5 - part * shownZoom / 2 : drop
        readonly property real shownShove: pulling ? DrawerPull.travelX : shove
        // from one full-screen card to the next
        readonly property real pitch: 1 + cards.spacing * full / width

        // Nothing is covered before there is a picture to show instead, and no animation
        // starts before that: nobody would see it.
        property bool ready: false
        property var pending: null
        Timer { id: cover; interval: 200; onTriggered: panel.ready = true }
        onReadyChanged: if (ready && pending) { const f = pending; pending = null; f(); }
        function whenReady(f) { if (ready) f(); else pending = f; }

        // --- in and out ---------------------------------------------------------------
        onWantChanged: {
            if (want) begin();
            else if (up && !closing) goBack(); // closed by somebody else: Back, another panel
        }
        function begin() {
            for (const a of [move, slideIn, away, enter, fadeOut]) a.stop();
            pending = null; closing = false; frozen = null; ready = false; had = false; enterShove.to = 0;
            zoom = full; drop = 0; shove = 0; fade = 1; veil = 1;
            // right after a sideways swipe the order stays, so the next one goes further
            held = Date.now() - switchedAt < 5000 ? lastOrder : [];
            fromEmpty = Tasks.here().length === 0;
            slide = fromEmpty ? 1 : 0;
            up = true;
            cover.restart();
            HyprlandData.updateAll();
            Qt.callLater(settle);
            if (!pulling) toCards();
        }
        function toCards() {
            if (fromEmpty) zoom = 1;
            whenReady(() => { moveTo(1, 280); slideIn.restart(); });
        }
        // the way out begins: nobody else sees recents as open, the picture holds still
        function leave() {
            closing = true;
            frozen = Tasks.windows;
            GlobalStates.recentsOpen = false;
        }
        function finish() {
            pulling = false; pending = null; up = false; closing = false; frozen = null;
        }
        function goHome() {
            leave();
            whenReady(() => { Tasks.park(); away.restart(); });
        }
        function goBack() {
            leave();
            const i = cardsOf.indexOf(current());
            if (i < 0) { fadeOut.restart(); return; }
            cards.currentIndex = i;
            whenReady(() => enter.restart());
        }
        function go(w, beside) {
            leave();
            cards.currentIndex = cardsOf.indexOf(Tasks.key(w));
            whenReady(() => { Tasks.show(w, beside); enter.restart(); });
        }
        function goSideways(step) {
            const i = cards.currentIndex + step;
            const w = tasks.find(t => t.key === cardsOf[i])?.windows[0];
            if (!w) { goBack(); return; }
            lastOrder = [].concat(...tasks.map(t => t.windows.map(o => o.address)));
            switchedAt = Date.now();
            leave();
            whenReady(() => { Tasks.show(w, false); enterShove.to = -step * pitch; enter.restart(); });
        }

        function moveTo(z, ms) { moveZoom.to = z; move.ms = ms; move.restart(); }
        ParallelAnimation {
            id: move
            property int ms: 260
            NumberAnimation { id: moveZoom; target: panel; property: "zoom"; duration: move.ms; easing.type: Easing.OutCubic }
            NumberAnimation { target: panel; property: "drop"; to: 0; duration: move.ms; easing.type: Easing.OutCubic }
            NumberAnimation { target: panel; property: "shove"; to: 0; duration: move.ms; easing.type: Easing.OutCubic }
        }
        NumberAnimation { id: slideIn; target: panel; property: "slide"; to: 0; duration: 300; easing.type: Easing.OutCubic }
        // home: the card goes on up to the dock and out
        SequentialAnimation {
            id: away
            ParallelAnimation {
                NumberAnimation { target: panel; property: "zoom"; to: 0.25; duration: 260; easing.type: Easing.OutCubic }
                NumberAnimation { target: panel; property: "drop"; to: 0.45; duration: 260; easing.type: Easing.OutCubic }
                NumberAnimation { target: panel; property: "fade"; to: 0; duration: 220 }
            }
            PauseAnimation { duration: 300 } // under the cover, so Hyprland's own animation is not seen
            NumberAnimation { target: panel; property: "veil"; to: 0; duration: 150 }
            ScriptAction { script: panel.finish() }
        }
        // the current card grows into the screen
        SequentialAnimation {
            id: enter
            ParallelAnimation {
                NumberAnimation { target: panel; property: "zoom"; to: panel.full; duration: 220; easing.type: Easing.OutCubic }
                NumberAnimation { target: panel; property: "drop"; to: 0; duration: 220; easing.type: Easing.OutCubic }
                NumberAnimation { id: enterShove; target: panel; property: "shove"; duration: 220; easing.type: Easing.OutCubic }
            }
            PauseAnimation { duration: 250 }
            ParallelAnimation {
                NumberAnimation { target: panel; property: "fade"; to: 0; duration: 120 }
                NumberAnimation { target: panel; property: "veil"; to: 0; duration: 120 }
            }
            ScriptAction { script: panel.finish() }
        }
        SequentialAnimation {
            id: fadeOut
            ParallelAnimation {
                NumberAnimation { target: panel; property: "fade"; to: 0; duration: 150 }
                NumberAnimation { target: panel; property: "veil"; to: 0; duration: 150 }
            }
            ScriptAction { script: panel.finish() }
        }

        Connections {
            target: DrawerPull
            // the drawer is wanted: no waiting for the picture of the last home swipe
            function onActiveChanged() { if (DrawerPull.active && panel.closing) panel.finish(); }
            function onAppActiveChanged() {
                if (!DrawerPull.appActive || GlobalStates.activeScreen !== panel.modelData) return;
                if (GlobalStates.recentsOpen) { panel.goHome(); return; }
                // over the drawer or a shade home only closes it
                if (GlobalStates.anyPanelOpen) { GlobalStates.closeAllPanels(); return; }
                panel.pulling = true;
                GlobalStates.recentsOpen = true;
            }
            function onAppReleased(y, speed) {
                if (!panel.pulling) return;
                const up = DrawerPull.startY - y, dx = DrawerPull.travelX;
                // go on from where the finger left the card
                panel.zoom = panel.fromEmpty ? 1 : panel.shownZoom;
                panel.drop = panel.fromEmpty ? 0 : panel.shownDrop;
                panel.shove = panel.fromEmpty ? 0 : panel.shownShove;
                panel.pulling = false;
                const springs = up <= 0.08 || speed < -0.35;
                const sideways = Math.abs(dx) > 0.15 && Math.abs(dx) * panel.width > up * panel.height;
                if (panel.fromEmpty) {
                    if (up > 0.08 && Math.abs(speed) <= 0.35) panel.toCards();
                    else { panel.leave(); panel.finish(); } // home already
                } else if (sideways) panel.goSideways(dx > 0 ? -1 : 1);
                else if (speed > 0.35) panel.goHome();
                else if (!springs) panel.whenReady(() => panel.moveTo(1, 260));
                else panel.goBack();
                // the keyboard belongs to the app that is left
                if ((sideways || speed > 0.35 || !springs) && OnScreenKeyboard.visible) OnScreenKeyboard.hide();
            }
        }

        // --- the tasks ----------------------------------------------------------------
        // held still on the way out: the cards would be rebuilt under the animation
        property var frozen: null
        readonly property var windows: frozen ?? Tasks.windows
        // addresses in the order kept over quick sideways swipes
        property var held: []
        property var lastOrder: []
        property real switchedAt: 0
        // [{key, windows}], the one used last at the end
        readonly property var tasks: {
            const by = {};
            for (const w of windows) {
                const k = Tasks.key(w);
                if (!by[k]) by[k] = [];
                by[k].push(w);
            }
            const age = w => { const i = held.indexOf(w.address); return i < 0 ? 1000 + (w.focusHistoryID < 0 ? 999 : w.focusHistoryID) : -i; };
            return Object.keys(by).map(k => ({
                key: k,
                windows: by[k].sort((a, b) => a.focusHistoryID - b.focusHistoryID),
                age: held.length ? age(by[k][0]) : Math.min(...by[k].map(w => w.focusHistoryID < 0 ? 999 : w.focusHistoryID))
            })).sort((a, b) => b.age - a.age);
        }
        readonly property var cardsOf: tasks.map(t => t.key)
        property bool had: false
        onCardsOfChanged: {
            if (cardsOf.length) had = true;
            if (cover.running) Qt.callLater(settle);
            // the last card is closed: home, as in Android
            else if (up && !pulling && !closing && had && !cardsOf.length) { leave(); fadeOut.restart(); }
        }
        // the card of what is on screen
        function current(): string {
            const w = Tasks.here()[0];
            return w ? Tasks.key(w) : "";
        }
        // the card on screen, else the one used last
        function settle() {
            const i = cardsOf.indexOf(current());
            cards.currentIndex = i >= 0 ? i : cardsOf.length - 1;
            cards.positionViewAtIndex(cards.currentIndex, ListView.SnapPosition);
        }

        // --- drawing --------------------------------------------------------------------
        Item { id: everything; anchors.fill: parent }

        // The desktop as it looks without the window, below the status bar, which stays;
        // dimmed behind the cards.
        Item {
            anchors.fill: parent
            anchors.topMargin: HyprlandData.fullscreenActive ? 0 : Appearance.sizes.statusBarHeightCurrent
            clip: true
            // solid almost at once: behind a see-through one the real window shows
            // under its own card
            opacity: !panel.ready || (panel.pulling && panel.fromEmpty) ? 0 : panel.veil * Math.min(1,
                panel.pulling ? (panel.pulled + Math.abs(panel.shownShove)) * 30
                : panel.fromEmpty && !panel.closing ? (1 - panel.slide) * 3 : 1)

            Rectangle { anchors.fill: parent; color: "#0b0e14" }
            Image {
                y: -parent.anchors.topMargin
                width: panel.width
                height: panel.height
                source: Config.options.appearance.background.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(panel.screen.width, panel.screen.height)
                asynchronous: true
            }
            Rectangle {
                anchors.fill: parent
                color: "#0b0e14"
                opacity: panel.pulling || panel.closing ? 0 : 0.6
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }
        }

        MouseArea { anchors.fill: parent; onClicked: if (!panel.closing) panel.goHome() }

        StyledText {
            anchors.centerIn: parent
            visible: panel.ready && !panel.pulling && !panel.closing && !panel.had
            text: I18nService.tr("No open windows")
            color: "white"
        }

        ListView {
            id: cards
            opacity: panel.ready && !(panel.pulling && panel.fromEmpty) ? panel.fade : 0
            scale: panel.shownZoom
            transform: Translate {
                x: (panel.shownShove - panel.slide) * panel.width
                y: panel.shownDrop * panel.height
            }
            readonly property real cardWidth: panel.width * panel.part
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: panel.height * panel.part
            orientation: ListView.Horizontal
            spacing: 16
            // nothing is captured while closed; only what changed is rebuilt
            model: ScriptModel { values: panel.up ? panel.cardsOf : [] }
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: (width - cardWidth) / 2
            preferredHighlightEnd: preferredHighlightBegin + cardWidth
            highlightMoveDuration: 200
            removeDisplaced: Transition { NumberAnimation { property: "x"; duration: 200; easing.type: Easing.OutCubic } }

            delegate: Item {
                id: card
                required property string modelData
                width: cards.cardWidth
                height: cards.height

                Repeater {
                    model: ScriptModel {
                        values: panel.tasks.find(t => t.key === card.modelData)?.windows.map(w => w.address) ?? []
                    }
                    delegate: Item {
                        id: slot
                        required property string modelData
                        readonly property var win: panel.windows.find(w => w.address === modelData) ?? null
                        readonly property var toplevel: ToplevelManager.toplevels.values.find(
                            t => `0x${t.HyprlandToplevel.address}` === modelData) ?? null
                        x: ((win?.at[0] ?? 0) - panel.screen.x) * panel.part
                        y: ((win?.at[1] ?? 0) - panel.screen.y) * panel.part
                        width: (win?.size[0] ?? 0) * panel.part
                        height: (win?.size[1] ?? 0) * panel.part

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
                                live: card.ListView.isCurrentItem && !panel.pulling && !panel.closing
                                onHasContentChanged: if (hasContent && card.ListView.isCurrentItem) panel.ready = true
                            }
                            // a still window that was being resized gave no frame: ask again
                            Timer {
                                interval: 700; running: panel.up && !preview.hasContent; repeat: true
                                onTriggered: { preview.again = true; preview.again = false; }
                            }
                            IconImage {
                                anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 6 }
                                implicitSize: 28
                                source: Quickshell.iconPath(AppSearch.guessIcon(slot.win?.class ?? ""), true) // "" if none
                                // part of the card, not of the window on its way in or out
                                visible: source != ""
                                opacity: Math.max(0, Math.min(1, (panel.full - panel.shownZoom) * 4))
                            }
                            Behavior on y { enabled: !touch.drag.active; NumberAnimation { duration: 150 } }

                            MouseArea {
                                id: touch
                                anchors.fill: parent
                                drag.target: face
                                drag.axis: Drag.YAxis
                                drag.maximumY: 0
                                property real speed: 0 // up, px per ms
                                property real lastY: 0
                                property real lastT: 0
                                onPressed: { speed = 0; lastY = 0; lastT = Date.now(); }
                                onPositionChanged: {
                                    const t = Date.now();
                                    if (t <= lastT) return;
                                    speed = 0.5 * speed + 0.5 * (lastY - face.y) / (t - lastT);
                                    lastY = face.y; lastT = t;
                                }
                                onReleased: {
                                    const flick = speed > 0.5 && Date.now() - lastT < 80 && face.y < -20;
                                    if (flick || face.y < -face.height * 0.25) {
                                        Hyprland.dispatch(HyprlandCompat.dspClose(`address:${slot.modelData}`));
                                        face.y = -panel.height;
                                        back.restart(); // still here: the app refused
                                    } else face.y = 0;
                                }
                                onCanceled: face.y = 0
                                onClicked: if (slot.win && !panel.closing) panel.go(slot.win, false)
                                onPressAndHold: if (slot.win && !panel.closing && face.y === 0) panel.go(slot.win, true)
                            }
                            Timer { id: back; interval: 1500; onTriggered: face.y = 0 }
                        }
                    }
                }
            }
        }

        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 72 }
            visible: panel.cardsOf.length > 0 && !panel.pulling && !panel.closing && panel.zoom < 1.05
            width: label.implicitWidth + 40
            height: 44
            radius: 22
            color: Appearance.colors.colLayer1
            StyledText { id: label; anchors.centerIn: parent; text: I18nService.tr("Close all") }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    panel.windows.forEach(w => Hyprland.dispatch(HyprlandCompat.dspClose(`address:${w.address}`)));
                    panel.leave();
                    fadeOut.restart();
                }
            }
        }
    }
}
