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
 * the neighbouring task, anything less springs back. The card has weight: it goes on at the
 * speed it was let go at, and a new swipe catches it on its way.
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
        // The card under the finger, or on its way: its lower edge and place across in screens,
        // and its size. Each is a spring, so speed and place carry over whatever comes next.
        Spring { id: foot; to: 1; rest: 0.001; give: 0.012; response: panel.heavyFoot; damping: panel.firm }
        Spring { id: side; rest: 0.001; give: 0.02; response: panel.heavy; damping: panel.firm }
        Spring { id: size; to: panel.full; rest: 0.0015; give: 0.02; response: panel.heavy; damping: panel.firm }
        // seconds and swing (see Spring) of what goes on: home is the longest way
        property real heavy: 0.36
        property real heavyFoot: 0.36
        property real firm: 1
        readonly property real zoom: size.value
        readonly property real drop: foot.value - 0.5 - part * zoom / 2 // down, in screens
        readonly property real shove: side.value // sideways, in screens
        property real fade: 1  // the cards
        property real veil: 1  // the backdrop
        // with no window on screen there is nothing to shrink: the cards come in from the left
        property bool fromEmpty: false
        Spring { id: entry; rest: 0.001; damping: 0.9 }
        readonly property real slide: entry.value
        // the finger holds the current card
        property bool pulling: false
        readonly property real pulled: Math.max(0, DrawerPull.startY - DrawerPull.fingerY)
        // where it has the card
        readonly property real fingerFoot: 1 - pulled
        readonly property real fingerZoom: Math.max(1, (1 - 1.1 * pulled) * full)
        onFingerFootChanged: if (pulling) { foot.hold(fingerFoot); size.hold(fingerZoom); }
        readonly property real fingerSide: DrawerPull.travelX
        onFingerSideChanged: if (pulling) side.hold(fingerSide)
        function grab(keep) {
            foot.grab(fingerFoot, keep); size.grab(fingerZoom, keep); side.grab(fingerSide, keep);
        }
        // the card goes there from where it is, at the speed it has
        function send(toFoot, toZoom, toSide, seconds, damping, footSeconds) {
            heavy = seconds; heavyFoot = footSeconds ?? seconds; firm = damping;
            foot.glideTo(toFoot); size.glideTo(toZoom); side.glideTo(toSide);
        }
        // the dock comes up when the picture goes (Dock.qml)
        readonly property bool covering: up && closing && veil === 1
        onCoveringChanged: DrawerPull.covered = covering
        readonly property bool moving: foot.running || side.running || size.running
        onMovingChanged: if (!moving && closing) landed()
        // for tests/motion
        readonly property real cardBottom: foot.value * height
        readonly property real cardX: (0.5 + shove - slide) * width
        onCardBottomChanged: if (up) MotionLog.note("card.bottom", cardBottom)
        onCardXChanged: if (up) MotionLog.note("card.x", cardX)
        onZoomChanged: if (up) MotionLog.note("card.width", zoom * part * width)
        onVeilChanged: if (up) MotionLog.note("veil", veil)
        onUpChanged: MotionLog.note("up", up ? 1 : 0)
        // from one full-screen card to the next
        readonly property real pitch: 1 + cards.spacing * full / width

        // Nothing is covered before there is a picture to show instead, and no animation
        // starts before that: nobody would see it.
        property bool ready: false
        property var pending: null
        Timer { id: cover; interval: 200; onTriggered: panel.ready = true }
        onReadyChanged: {
            if (!ready) return;
            if (pulling) grab(false); // from the whole screen to the finger, not at once
            if (pending) { const f = pending; pending = null; f(); }
        }
        function whenReady(f) { if (ready) f(); else pending = f; }

        // --- in and out ---------------------------------------------------------------
        onWantChanged: {
            if (want) { if (!caught) begin(); }
            else if (up && !closing) goBack(); // closed by somebody else: Back, another panel
        }
        function begin() {
            for (const a of [appear, fadeOut, uncover]) a.stop();
            pending = null; closing = false; frozen = null; ready = false; had = false; step = 0; caught = false; parked = false; askedAt = 0;
            foot.jump(1); size.jump(full); side.jump(0); fade = 1; veil = 1;
            // right after a sideways swipe the order stays, so the next one goes further
            held = Date.now() - switchedAt < 5000 ? lastOrder : [];
            fromEmpty = Tasks.here().length === 0;
            entry.jump(fromEmpty ? 1 : 0);
            up = true;
            cover.restart();
            HyprlandData.updateAll();
            Qt.callLater(settle);
            if (!pulling) toCards();
        }
        readonly property real listFoot: 0.5 + part / 2
        function toCards() {
            if (fromEmpty) { size.jump(1); foot.jump(listFoot); side.jump(0); }
            whenReady(() => { send(listFoot, 1, 0, 0.38, 0.84); entry.glideTo(0); });
        }
        // the way out begins: nobody else sees recents as open, the picture holds still
        function leave() {
            closing = true;
            caught = false;
            frozen = frozen ?? Tasks.windows;
            GlobalStates.recentsOpen = false;
        }
        function finish() {
            for (const a of [appear, fadeOut, uncover]) a.stop();
            pulling = false; pending = null; up = false; closing = false; frozen = null; caught = false; parked = false;
        }
        // the card goes on up as far as its speed carries it, and falls into the dock
        function goHome() {
            leave();
            whenReady(() => {
                if (!parked) { Tasks.park(); parked = true; ask(560); }
                fadeCards.restart();
                // it shrinks at once but turns down slowly, so the throw is seen
                send(1.0, 0.25, 0, 0.42, 1, 0.58);
                landed();
            });
        }
        // the current card grows into the screen
        function goBack() {
            const w = taskAt(cards.currentIndex);
            if (parked && w) { go(w, false); return; } // home was called off after all
            const i = caught ? cards.currentIndex : cardsOf.indexOf(current());
            leave();
            if (i < 0) { fadeOut.restart(); return; }
            cards.currentIndex = i;
            whenReady(() => send(1, full, 0, 0.34, 1));
        }
        function go(w, beside) {
            leave();
            cards.currentIndex = cardsOf.indexOf(cardOf(w));
            whenReady(() => { show(w, beside); send(1, full, 0, 0.34, 1); });
        }
        function goSideways(by) {
            const w = taskAt(cards.currentIndex + by);
            if (!w) { goBack(); return; }
            lastOrder = [].concat(...tasks.map(t => t.windows.map(o => o.address)));
            switchedAt = Date.now();
            leave();
            step = by;
            whenReady(() => { show(w, false); send(1, full, -by * pitch, 0.34, 1); });
        }
        function show(w, beside) {
            // the cards on their way out are a still picture: the window may be elsewhere now
            Tasks.show(Tasks.windows.find(o => o.address === w.address) ?? w, beside);
            parked = false;
            ask(470);
        }

        // Hyprland was asked to move windows and does it with an animation of its own under
        // the picture, which stays this long so that it is not seen (ms).
        property real askedAt: 0
        property int askedFor: 0
        function ask(ms) { askedAt = Date.now(); askedFor = ms; }
        // the windows of the current card were put away
        property bool parked: false
        // the card has arrived: show what is below
        function landed() {
            if (fadeOut.running) return;
            uncover.interval = Math.max(1, askedAt + askedFor - Date.now());
            uncover.restart();
        }
        Timer { id: uncover; onTriggered: if (panel.closing && (!panel.moving || panel.fade === 0)) fadeOut.restart() }
        // home: the card is gone by the time it reaches the dock
        NumberAnimation { id: fadeCards; target: panel; property: "fade"; to: 0; duration: 300; easing.type: Easing.InQuad }
        NumberAnimation { id: appear; target: panel; property: "fade"; to: 1; duration: 100 }
        SequentialAnimation {
            id: fadeOut
            ParallelAnimation {
                NumberAnimation { target: panel; property: "fade"; to: 0; duration: 130 }
                NumberAnimation { target: panel; property: "veil"; to: 0; duration: 130 }
            }
            ScriptAction { script: panel.finish() }
        }

        // A new swipe takes hold of a card that is still on its way out: it stays under the
        // finger from where it is, and the lift decides anew.
        readonly property bool inFlight: up && closing && ready && veil === 1 && !fadeOut.running && !fromEmpty
        property bool caught: false
        property int step: 0 // the sideways way out goes to that neighbour
        function takeHold() {
            caught = true;
            uncover.stop(); fadeCards.stop();
            if (fade < 1) appear.restart();
            if (step) {
                // the neighbour is the current card now, where it is on the screen
                const x = side.value + step * (part + cards.spacing / width) * zoom;
                cards.currentIndex += step;
                cards.positionViewAtIndex(cards.currentIndex, ListView.SnapPosition);
                side.jump(x);
                step = 0;
                held = lastOrder;
            }
            closing = false;
            pulling = true;
            grab(true);
            GlobalStates.recentsOpen = true;
        }

        Connections {
            target: DrawerPull
            // the drawer is wanted: no waiting for the picture of the last home swipe
            function onActiveChanged() { if (DrawerPull.active && panel.closing) panel.finish(); }
            function onAppActiveChanged() {
                if (!DrawerPull.appActive || GlobalStates.activeScreen !== panel.modelData) return;
                if (GlobalStates.recentsOpen) { panel.goHome(); return; }
                if (panel.inFlight) { panel.takeHold(); return; }
                // over the drawer or a shade home only closes it
                if (GlobalStates.anyPanelOpen) { GlobalStates.closeAllPanels(); return; }
                panel.pulling = true;
                GlobalStates.recentsOpen = true;
            }
            function onAppReleased(y, speed, across) {
                if (!panel.pulling) return;
                const up = DrawerPull.startY - y, dx = DrawerPull.travelX;
                // it goes on from where the finger left the card, as fast
                panel.pulling = false;
                foot.release(-speed);
                size.release(panel.fingerZoom > 1 ? -1.1 * panel.full * speed : 0);
                side.release(across);
                const springs = up <= 0.08 || speed < -0.35;
                const sideways = Math.abs(dx) > 0.15 && Math.abs(dx) * panel.width > up * panel.height;
                if (panel.fromEmpty) {
                    if (up > 0.08 && Math.abs(speed) <= 0.35) panel.toCards();
                    else { panel.leave(); panel.finish(); } // home already
                } else if (sideways) panel.goSideways(dx > 0 ? -1 : 1);
                else if (speed > 0.35) panel.goHome();
                else if (!springs) {
                    const k = panel.cardsOf[cards.currentIndex];
                    panel.frozen = null;
                    if (panel.caught) cards.currentIndex = panel.cardsOf.indexOf(k);
                    panel.toCards();
                }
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
        // A card is known by the first of its windows' addresses, not by where they are: it
        // stays the same card (and picture) when home puts them away.
        function cardOf(w): string {
            return tasks.find(t => t.windows.some(o => o.address === w.address))?.key ?? "";
        }
        function taskAt(i) { return tasks.find(t => t.key === cardsOf[i])?.windows[0] ?? null; }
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
                key: by[k].map(w => w.address).sort()[0],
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
            return w ? cardOf(w) : "";
        }
        // the card on screen, else the one used last
        function settle() {
            const i = parked ? cards.currentIndex : cardsOf.indexOf(current());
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
                panel.pulling ? (1 - panel.zoom / panel.full + Math.abs(panel.shove)) * 30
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
            scale: panel.zoom
            transform: Translate {
                x: (panel.shove - panel.slide) * panel.width
                y: panel.drop * panel.height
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
            // the finger and the way out place the list themselves
            highlightMoveDuration: panel.pulling || panel.closing ? 0 : 200
            // the others close up with a little swing
            removeDisplaced: Transition {
                NumberAnimation { property: "x"; duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial }
            }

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
                            y: touch.held ? grip.y : fly.value
                            onYChanged: MotionLog.note("throw", y)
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
                                opacity: Math.max(0, Math.min(1, (panel.full - panel.zoom) * 4))
                            }
                            Spring { id: fly; damping: 0.8 }
                            Speedometer { id: pace }
                            Item { id: grip }

                            MouseArea {
                                id: touch
                                anchors.fill: parent
                                drag.target: grip
                                drag.axis: Drag.YAxis
                                drag.maximumY: 0
                                property bool held: false
                                // out of sight: the window closes and the others close up
                                property bool thrown: false
                                readonly property bool gone: thrown && face.y < -face.height
                                onGoneChanged: if (gone) {
                                    Hyprland.dispatch(HyprlandCompat.dspClose(`address:${slot.modelData}`));
                                    back.restart(); // still here: the app refused
                                }
                                // also on its way back or out: it stops under the finger
                                onPressed: { grip.y = Math.min(0, fly.value); fly.jump(grip.y); held = true; thrown = false; pace.reset(grip.y); }
                                onPositionChanged: pace.add(grip.y)
                                onReleased: {
                                    const v = pace.speed(), y = grip.y;
                                    MotionLog.note("release", -v);
                                    fly.jump(y);
                                    fly.release(v);
                                    if (y < -20 && v < -500 || y < -face.height * 0.25 && v < 500) {
                                        fly.response = 0.6;
                                        fly.glideTo(-1.2 * face.height);
                                        thrown = true;
                                    } else { fly.response = 0.36; fly.glideTo(0); }
                                    held = false;
                                }
                                onCanceled: { held = false; fly.glideTo(0); }
                                onClicked: if (slot.win && !panel.closing) panel.go(slot.win, false)
                                onPressAndHold: if (slot.win && !panel.closing && !drag.active && face.y === 0) panel.go(slot.win, true)
                            }
                            Timer { id: back; interval: 1500; onTriggered: { touch.thrown = false; fly.response = 0.36; fly.glideTo(0); } }
                        }
                    }
                }
            }
        }

        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 72 }
            readonly property bool shown: panel.cardsOf.length > 0 && !panel.pulling && !panel.closing && panel.zoom < 1.1
            visible: opacity > 0
            opacity: shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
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
