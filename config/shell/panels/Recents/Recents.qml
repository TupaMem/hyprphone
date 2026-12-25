import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"
import "../../widgets"
import "."

/**
 * Hyprphone: home and Recents, one continuous motion as on Android.
 *
 * A swipe from the bottom edge shrinks the whole desktop under the finger; a rest turns it
 * into a card in Recents with its neighbours beside it, a flick sends it home, back down
 * puts it back, sideways brings the desktop next to it. The real desktop stays where it is:
 * this window covers it with the wallpaper and live pictures of the windows, at first
 * exactly in place, so nothing is seen to change hands.
 *
 * In Recents a tap goes to a card, a long press puts its window next to what is on the
 * screen, a card thrown up closes, a tap beside the cards goes home.
 *
 * Everything on it follows from two numbers. `lift`: 0 the desktop as it is, 1 a card in
 * Recents, more is on the way home. `position`: which card is in the middle. The finger
 * sets them, and springs take them over at its speed when it lets go.
 */
Variants {
    model: PhoneConfig.enabled ? Quickshell.screens : []

    PanelWindow {
        id: root
        required property var modelData

        screen: modelData
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        // where the windows are: below the status bar
        readonly property real areaTop: Appearance.sizes.statusBarHeightCurrent
        readonly property real screenW: modelData.width
        readonly property real screenH: modelData.height
        readonly property real areaH: screenH - areaTop
        anchors { top: true; bottom: true; left: true; right: true }
        WlrLayershell.namespace: "hyprphone:recents"
        // Under the status bar, which goes up to Overlay meanwhile (StatusBar.qml), as with
        // the sheets. Over a fullscreen window only Overlay is seen.
        WlrLayershell.layer: HyprlandData.fullscreenActive ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.keyboardFocus: root.mode === "open" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // idle: not on the screen. drag: a finger leads. open: Recents. leave: on the way to
        // a desktop or home, where Hyprland already is.
        property string mode: "idle"
        // mapped while a swipe may start, so the pictures are there with its first pixel
        visible: root.mode !== "idle" || NavGesture.ready
        onModeChanged: NavGesture.onScreen = root.mode !== "idle"
        mask: Region { item: root.mode === "open" ? touch : null }

        // ── Desktops ──
        readonly property var byDesktop: {
            const map = {};
            for (const w of HyprlandData.windowList) {
                const id = w.workspace?.id ?? 0;
                if (id <= 0 || w.mapped === false || w.hidden) continue;
                if (!map[id]) map[id] = [];
                map[id].push(w);
            }
            return map;
        }
        readonly property var desktops: Object.keys(byDesktop).map(Number).sort((a, b) => a - b)
        readonly property int activeDesktop: Hyprland.monitorFor(modelData)?.activeWorkspace?.id ?? HyprlandData.activeWorkspace?.id ?? 0
        // the empty home desktop is right of the last card
        function slotOf(desktop: int): int {
            const i = root.desktops.indexOf(desktop);
            return i >= 0 ? i : root.desktops.length;
        }

        // ── Geometry ──
        readonly property real cardScale: 0.7
        // the finger's way up that makes the desktop a card
        readonly property real cardTravel: 0.3 * screenH
        readonly property real gap: 16 * Appearance.effectiveScale
        readonly property real shownLift: lift.value * catchUp
        readonly property real factor: shownLift <= 1
            ? 1 - (1 - cardScale) * Math.max(-0.05, shownLift)
            : cardScale * (0.55 + 0.45 * Math.exp(-(shownLift - 1) * 1.1))
        readonly property real centerY: {
            const card = areaH * 0.45;
            return shownLift <= 1 ? areaH / 2 + (card - areaH / 2) * shownLift : card - (shownLift - 1) * cardTravel * 0.5;
        }
        readonly property real spacing: screenW * factor + gap

        Spring { id: lift }
        Spring { id: position }
        // the finger's position in cards, from where it took over
        property real grabbedAt: 0
        // the first frames of a drag run from the real desktop to where the finger already is
        property real catchUp: 1
        NumberAnimation on catchUp { id: catchUpAnim; running: false; from: 0; to: 1; duration: 80 }
        // the cards as a whole: they come in from the home screen and fade on the way home
        property real presence: 1
        NumberAnimation on presence { id: presenceAnim; running: false; duration: 200; easing.type: Easing.OutCubic }
        function present(from: real, to: real): void {
            presenceAnim.stop();
            presenceAnim.from = from;
            presenceAnim.to = to;
            presenceAnim.start();
        }

        // ── The first frame ──
        // Shown only when the pictures are there: until then the app itself is on the screen,
        // and it does not flicker. A window that gives none is shown as a card with its icon.
        property bool shown: false
        readonly property bool picturesReady: {
            const card = cards.itemAt(root.slotOf(root.activeDesktop));
            return !card || card.picturesReady;
        }
        onPicturesReadyChanged: root.show(false)
        Timer { id: patience; interval: 150; onTriggered: root.show(true) }
        function show(force: bool): void {
            if (root.shown || root.mode === "idle" || !(force || root.picturesReady)) return;
            root.shown = true;
            catchUpAnim.restart();
        }

        // ── Following the finger ──
        property real liftBase: 0
        function take(): void {
            const open = root.mode === "open";
            root.liftBase = open ? 1 : 0;
            root.mode = "drag";
            presenceAnim.stop();
            root.presence = 1;
            if (!open) {
                const slot = root.slotOf(root.activeDesktop);
                // from the home screen Recents comes in with the newest app; along the edge
                // the finger brings it itself
                const enters = NavGesture.fromHome && !NavGesture.sideways;
                position.jump(enters ? Math.max(0, slot - 1) : slot);
                lift.jump(0);
                if (enters) root.present(0, 1);
                patience.restart();
                root.show(false);
            }
            root.grabbedAt = position.value;
            root.follow();
        }
        function follow(): void {
            if (root.mode !== "drag") return;
            lift.jump(Math.max(0, root.liftBase + NavGesture.up * root.screenW / root.cardTravel));
            const at = root.grabbedAt - NavGesture.dx * root.screenW / root.spacing;
            position.jump(Math.max(-0.4, Math.min(root.desktops.length - 0.6 + (NavGesture.fromHome ? 1 : 0), at)));
        }

        // ── Letting go ──
        // vx, vy: widths per second, right and up
        function settle(toLift: real, toSlot: real, vx: real, vy: real): void {
            const last = Math.max(0, root.desktops.length - 1);
            lift.target = toLift;
            lift.velocity = vy * root.screenW / root.cardTravel;
            position.target = toLift === 1 ? Math.max(0, Math.min(last, toSlot)) : toSlot;
            position.velocity = -vx * root.screenW / root.spacing;
        }
        function leave(toLift: real, toSlot: real, vx: real, vy: real): void {
            root.mode = "leave";
            presenceAnim.stop();
            root.leftAt = Date.now();
            root.settle(toLift, toSlot, vx, vy);
        }
        // Hyprland's own slide between desktops runs under this window; it is over by then
        // (config/hypr/nandoroid/desktops.lua sets 200 ms)
        readonly property int switchTime: 230
        property real leftAt: 0
        function done(): void {
            root.mode = "idle";
            root.shown = false;
            patience.stop();
            lift.jump(0);
            root.presence = 1;
        }

        FrameAnimation {
            running: root.mode === "leave" || (root.mode === "open" && !(lift.settled && position.settled))
            onTriggered: {
                lift.step(frameTime);
                position.step(frameTime);
                // on the way home the card dissolves as it shrinks
                if (lift.target > 1) root.presence = Math.min(root.presence, 1 - Math.max(0, Math.min(1, lift.value - 1)));
                if (root.mode === "leave" && Date.now() - root.leftAt >= root.switchTime
                    && (lift.settled && position.settled || root.presence === 0)) root.done();
            }
        }

        Connections {
            target: NavGesture
            function onReadyChanged() {
                if (NavGesture.ready) HyprlandData.updateWindowList();
            }
            function onStarted() { root.take(); }
            function onDxChanged() { root.follow(); }
            function onUpChanged() { root.follow(); }
            function onEnded(kind, desktop, vx, vy) {
                if (root.mode !== "drag") return;
                if (!root.shown) {
                    // over before the first picture: Hyprland has already done it
                    if (kind !== "recents") { root.done(); return; }
                    root.show(true);
                }
                if (kind === "recents") {
                    root.mode = "open";
                    root.settle(1, Math.round(position.value - vx * 0.15), vx, vy);
                } else if (kind === "home") {
                    root.leave(2.2, position.value, 0, Math.max(vy, 1));
                } else {
                    root.leave(0, root.slotOf(kind === "switch" ? desktop : root.activeDesktop), vx, vy);
                }
            }
            function onRecentsOpenChanged() {
                if (NavGesture.recentsOpen && root.mode !== "open" && root.mode !== "drag") {
                    // without a finger: the corner's diagonal, SUPER+Tab
                    HyprlandData.updateWindowList();
                    const slot = root.slotOf(root.activeDesktop);
                    const fromHome = slot >= root.desktops.length;
                    root.mode = "open";
                    if (!root.shown) {
                        lift.jump(fromHome ? 1 : 0);
                        position.jump(Math.min(slot, Math.max(0, root.desktops.length - 1)));
                    }
                    root.present(fromHome ? 0 : 1, 1);
                    patience.restart();
                    root.show(false);
                    root.settle(1, position.value, 0, 0);
                } else if (!NavGesture.recentsOpen && root.mode === "open") {
                    root.closeTo(root.activeDesktop);
                }
            }
        }

        function closeTo(desktop: int): void {
            const slot = root.slotOf(desktop);
            if (slot >= root.desktops.length) {
                root.leave(2.2, position.value, 0, 0);
            } else {
                root.leave(0, slot, 0, 0);
            }
        }

        // ── In Recents ──
        function open(card: var, window: var): void {
            if (!card || !window) return;
            Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${window.address}`));
            root.leave(0, root.slotOf(card.desktop), 0, 0);
            NavGesture.recentsOpen = false;
        }
        // next to the windows of the desktop Recents was opened over
        function openBeside(card: var, window: var): void {
            if (!card || !window) return;
            const here = root.activeDesktop;
            if (card.desktop === here || !root.desktops.includes(here)) { root.open(card, window); return; }
            Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent(String(here), `address:${window.address}`));
            Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${window.address}`));
            root.leave(0, root.slotOf(here), 0, 0);
            NavGesture.recentsOpen = false;
        }
        // the empty desktop right of all others, as in touch/src/desktop.rs
        function goHome(): void {
            let home = root.desktops.length ? root.desktops[root.desktops.length - 1] + 1 : root.activeDesktop;
            if (home > 10) for (home = 1; root.desktops.includes(home); home++);
            if (root.desktops.includes(root.activeDesktop)) Hyprland.dispatch(HyprlandCompat.dspWorkspace(String(home)));
            root.leave(2.2, position.value, 0, 0);
            NavGesture.recentsOpen = false;
        }
        function close(card: var): void {
            card.closing = true;
            for (const w of card.windows) Hyprland.dispatch(HyprlandCompat.dspClose(`address:${w.address}`));
        }
        onDesktopsChanged: {
            if (root.mode !== "open") return;
            position.target = Math.max(0, Math.min(root.desktops.length - 1, Math.round(position.target)));
            // the last card thrown away: nothing left to show
            if (root.desktops.length === 0) NavGesture.recentsOpen = false;
        }

        Item {
            id: stage
            anchors.fill: parent
            opacity: root.shown ? 1 : 0
            focus: root.mode === "open"
            Keys.onEscapePressed: NavGesture.recentsOpen = false

            // The wallpaper as the desktop shows it (panels/Background), and a shade over it.
            // Never see-through: the app itself would show behind its own shrunk card.
            Rectangle {
                anchors.fill: parent
                color: "#0b0e14"
            }
            Image {
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(root.screenW, root.screenH)
                source: Config.ready ? Config.options.appearance.background.wallpaperPath : ""
            }
            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: 0.45 * Math.min(1, root.shownLift) * root.presence
            }

            Item {
                y: root.areaTop
                width: root.screenW
                height: root.areaH

                Repeater {
                    id: cards
                    // numbers, so that a card stays the same when the window list is read again
                    model: ScriptModel { values: root.desktops }

                    RecentsCard {
                        id: card
                        required property int modelData
                        required property int index
                        // cards beside a closed one move up
                        property real slot: index
                        Behavior on slot {
                            enabled: root.mode === "open"
                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                        }
                        readonly property real distance: Math.abs(slot - position.value)

                        desktop: modelData
                        windows: root.byDesktop[modelData] ?? []
                        areaTop: root.areaTop
                        factor: root.factor
                        width: root.screenW * factor
                        height: root.areaH * factor
                        x: root.screenW / 2 + (slot - position.value) * root.spacing - width / 2
                        y: root.centerY - height / 2
                        visible: distance < 2 && !!modelData
                        // pictures of the cards in sight and of the next one, moving only in sight
                        wanted: root.visible && distance < 2.5
                        live: root.visible && distance < 1.5
                        titleOpacity: Math.max(0, Math.min(1, (root.shownLift - 0.6) / 0.4)) * (1 - Math.min(1, Math.max(0, root.shownLift - 1.2) * 3))
                        opacity: root.presence * (1 - Math.min(1, -lift / (height * 0.9)))

                        Behavior on lift {
                            enabled: !touch.pressed
                            NumberAnimation { id: liftAnim; duration: 200; easing.type: Easing.OutCubic }
                        }
                        onLiftChanged: if (closing && !sent && lift < -height) { sent = true; root.close(card); }
                        property bool sent: false
                        // an app that asks before it closes keeps its card
                        Timer {
                            running: card.sent
                            interval: 1500
                            onTriggered: { card.sent = false; card.closing = false; card.lift = 0; }
                        }
                    }
                }

                StyledText {
                    anchors.centerIn: parent
                    visible: root.mode === "open" && root.desktops.length === 0
                    text: I18nService.tr("No recent apps")
                    color: "white"
                    font.pixelSize: Math.round(16 * Appearance.effectiveScale)
                }

                MouseArea {
                    id: touch
                    anchors.fill: parent
                    enabled: root.mode === "open"

                    property real startX: 0
                    property real startY: 0
                    property string axis: ""
                    property var card: null
                    property real lastX: 0
                    property real lastY: 0
                    property real lastAt: 0
                    property real vx: 0
                    property real vy: 0

                    function cardAt(x: real, y: real): var {
                        for (let i = 0; i < cards.count; i++) {
                            const c = cards.itemAt(i);
                            if (c && c.visible && x >= c.x && x < c.x + c.width && y >= c.y && y < c.y + c.height) return c;
                        }
                        return null;
                    }

                    onPressed: mouse => {
                        startX = lastX = mouse.x;
                        startY = lastY = mouse.y;
                        lastAt = Date.now();
                        vx = vy = 0;
                        axis = "";
                        card = cardAt(mouse.x, mouse.y);
                        // a finger stops the strip where it is
                        position.jump(position.value);
                        root.grabbedAt = position.value;
                    }
                    onPositionChanged: mouse => {
                        const dx = mouse.x - startX, dy = mouse.y - startY;
                        const now = Date.now(), dt = Math.max(1, now - lastAt) / 1000;
                        vx = 0.5 * vx + 0.5 * (mouse.x - lastX) / dt;
                        vy = 0.5 * vy + 0.5 * (mouse.y - lastY) / dt;
                        lastX = mouse.x;
                        lastY = mouse.y;
                        lastAt = now;
                        if (axis === "" && Math.hypot(dx, dy) > 10 * Appearance.effectiveScale)
                            axis = Math.abs(dx) > Math.abs(dy) ? "x" : "y";
                        if (axis === "x") {
                            const at = root.grabbedAt - dx / root.spacing;
                            position.jump(Math.max(-0.4, Math.min(root.desktops.length - 0.6, at)));
                        } else if (axis === "y" && card) {
                            card.lift = Math.min(0, dy);
                        }
                    }
                    onReleased: mouse => {
                        if (root.mode !== "open") return; // the long press has done it
                        if (Date.now() - lastAt > 80) vx = vy = 0;
                        if (axis === "x") {
                            root.settle(1, Math.round(position.value - 0.25 * vx / root.spacing), vx / root.screenW, 0);
                        } else {
                            root.settle(1, Math.round(position.value), 0, 0);
                            if (axis === "y" && card) {
                                const away = vy < -600 * Appearance.effectiveScale || (vy < 200 && -card.lift > 0.3 * card.height);
                                card.closing = away;
                                card.lift = away ? -card.height * 1.3 : 0;
                            } else if (axis === "" && card) {
                                root.open(card, card.windowAt(mouse.x - card.x, mouse.y - card.y));
                            } else if (axis === "") {
                                root.goHome();
                            }
                        }
                    }
                    onPressAndHold: mouse => {
                        if (axis === "" && card) root.openBeside(card, card.windowAt(mouse.x - card.x, mouse.y - card.y));
                    }
                    onCanceled: {
                        if (root.mode !== "open") return;
                        if (card) card.lift = 0;
                        root.settle(1, Math.round(position.value), 0, 0);
                    }
                }

                RippleButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: root.areaH - height - 56 * Appearance.effectiveScale
                    implicitWidth: 128 * Appearance.effectiveScale
                    implicitHeight: 44 * Appearance.effectiveScale
                    buttonRadius: height / 2
                    buttonText: I18nService.tr("Close all")
                    visible: opacity > 0
                    opacity: root.mode === "open" && root.desktops.length > 0 ? Math.max(0, Math.min(1, root.shownLift * 2 - 1)) * root.presence : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    onClicked: {
                        for (let i = 0; i < cards.count; i++) {
                            const c = cards.itemAt(i);
                            if (c && !c.closing) { c.closing = true; c.lift = -c.height * 1.3; }
                        }
                    }
                }
            }
        }
    }
}
